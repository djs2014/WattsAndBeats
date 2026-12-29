import Toybox.Application;
import Toybox.Lang;
import Toybox.Math;
import Toybox.WatchUi;
import Toybox.Activity;

// Anaerobic Work Capacity (W') Model
// Also with Aerobic depletion and recovery, but simplified.
// A typical cyclist burns roughly $600\text{--}900\text{ kJ}$ per hour.
// After the first $1,000\text{ kJ}$ (when easy-access muscle glycogen begins running lower),
//we can scale down the maximum available capacity by about $10\%$ to $15\%$ per $1,000\text{ kJ}$.
class AnaerobicWork {
    // W' represents a rider's Anaerobic Work Capacity = MAX_W_PRIME
    // Trained Amateur: $\sim 15,000 \text{ J}$ ($15 \text{ kJ}$)
    // Punchy / Sprinter / Elite: Up to $25,000\text{--}30,000 \text{ J}$ ($25\text{--}30 \text{ kJ}$)
    private var USER_CONFIGURED_MAX_W as Float = 15000.0f; // in Joules
    private var MAX_W_PRIME_CALIBRATED as Float = USER_CONFIGURED_MAX_W; // in Joules (with fatigue adjustments)
    private var MAX_W_PRIME as Float = 15000.0f; // in Joules (with fatigue adjustments and long-ride decay)

    private var wPrimeRemaining as Float = MAX_W_PRIME; // in Joules
    private var mPower3s as Array<Float> = [0.0f, 0.0f, 0.0f] as Array<Float>;
    private var mPower3sIdx as Number = 0;
    private var mPower3sCount as Number = 0;
    private var mLastTimerTimeMs as Number = -1;
    private var mInRideFatigueFactor as Float = 1.0f;
    private var mRedBurnSeconds as Number = 0;

    function initialize() {
        // Calculate Exponential Recovery Base for Skiba Model
        // Precompute (1.0 - e^(-1/TAU)) to eliminate runtime Math.pow calls on 1 Hz ticks
        calculateExpRecoveryBase(0.0f);
    }

    private var _userFTP as Number = 250;
    function setUserFtp(ftp as Number) as Void {
        if (ftp > 0) {
            _userFTP = ftp;
        }
    }
    function getUserFtp() as Number {
        return _userFTP;
    }

    private var USER_MAX_HR as Number = 0; // TODO
    function setUserMaxHeartRate(maxHR as Number) as Void {
        if (maxHR > 0) {
            USER_MAX_HR = maxHR;
        }
    }

    hidden var staminaRatio as Float = 1.0f; // Ratio of remaining W' to fresh USER_CONFIGURED_MAX_W
    hidden var wPrimeBalanceRatio as Float = 1.0f; // Ratio of remaining W' to current MAX_W_PRIME

    // Constants for Skiba W' Recovery Model
    private var TAU = 300.0f; // Recovery time in seconds (300s = 5 mins for moderate recovery)
    private var mCalibratedTAU = 300.0f;
    private var EXP_RECOVERY_BASE = 0.0033277f;
    private var mLagPenalty as Float = 0.0f;

    function setTauSec(tauSec as Float) as Void {
        if (tauSec < 60.0f) {
            tauSec = 60.0f;
        } else if (tauSec > 900.0f) {
            tauSec = 900.0f;
        }
        TAU = tauSec;
        calculateExpRecoveryBase(mLagPenalty);
    }

    function getTauSec() as Float {
        return TAU;
    }
    private function calculateExpRecoveryBase(lagPenalty as Float) as Void {
        if (TAU <= 0) {
            TAU = 300.0f; // Default to 5 minutes if invalid
        }
        if (mFatigueFactor <= 0.0f) {
            mFatigueFactor = 1.0f; // Default to no fatigue if invalid
        }
        var calibratedTAU = (TAU / mFatigueFactor).toFloat(); // Adjust recovery time based on fatigue factor
        if (lagPenalty > 0.0f) {
            calibratedTAU = calibratedTAU * lagPenalty; // Apply cardiovascular lag penalty if provided
        }
        mCalibratedTAU = calibratedTAU;

        var exponentValue = -1.0f / mCalibratedTAU;
        EXP_RECOVERY_BASE = 1.0f - Math.pow(Math.E, exponentValue).toFloat();
    }

    function updateWPrime(info as Activity.Info) as Void {
        var timerTimeMs =
            info has :timerTime && info.timerTime != null
                ? (info.timerTime as Number)
                : null;
        var power =
            info has :currentPower && info.currentPower != null
                ? (info.currentPower as Numeric).toFloat()
                : null;
        var hr =
            info has :currentHeartRate && info.currentHeartRate != null
                ? (info.currentHeartRate as Numeric).toFloat()
                : null;
        updateWPrimeValues(power, hr, timerTimeMs);
    }

    function updateWPrimeValues(
        currentPower as Float?,
        currentHR as Float?,
        timerTimeMs as Number?
    ) as Void {
        // Ignore power sensor dropouts so W' does not falsely recharge at coasting rate
        if (currentPower == null) {
            return;
        }

        // Measure real elapsed dt from timerTime; skip paused/duplicate ticks and clamp big jumps
        var dt = 1.0f;
        if (timerTimeMs != null) {
            if (mLastTimerTimeMs >= 0) {
                var deltaMs = timerTimeMs - mLastTimerTimeMs;
                if (deltaMs <= 0) {
                    return;
                }
                dt = deltaMs / 1000.0f;
                if (dt > 10.0f) {
                    dt = 1.0f;
                }
            }
            mLastTimerTimeMs = timerTimeMs;
        }

        mPower3s[mPower3sIdx] = currentPower;
        mPower3sIdx = (mPower3sIdx + 1) % 3;
        if (mPower3sCount < 3) {
            mPower3sCount++;
        }
        var safeHR = currentHR != null ? currentHR : 0.0f;

        updateLongRideStaminaValues(currentPower, dt);
        checkFreshnessSignalValues(currentPower, currentHR, _userFTP.toFloat(), USER_MAX_HR, dt);

        var deltaP = currentPower - _userFTP;

        if (deltaP > 0) {
            // --- DEPLETION (Linear) ---
            // Burning energy above FTP (1 Watt-second = 1 Joule)
            wPrimeRemaining -= deltaP * dt;
        } else {
            // --- RECOVERY (Exponential) ---
            // Riding below FTP: Recovery speed scales with how low your power is relative to FTP.
            // Riding at 50% FTP recharges MUCH faster than riding at 95% FTP.

            // Check if the heart rate is lagging near the user's maximum limits
            // e.g., if HR is still higher than 85% of Max HR despite riding easy
            var lagApplied = false;
            if (safeHR > 0 && USER_MAX_HR > 0) {
                var hrIntensity = safeHR / USER_MAX_HR.toFloat();

                if (hrIntensity > 0.85f) {
                    // Cardiovascular lag detected. Slow down recovery speed (increase Tau)
                    // At 90% Max HR, Tau becomes 300 * 1.30 = 390 seconds.
                    mLagPenalty = 1.0f + (hrIntensity - 0.85f) * 2.0f;
                    calculateExpRecoveryBase(mLagPenalty);
                    lagApplied = true;
                }
            }
            if (!lagApplied && mLagPenalty > 0.0f) {
                mLagPenalty = 0.0f;
                calculateExpRecoveryBase(0.0f);
            }

            // Skiba exponential recovery increment over dt seconds:
            var recoveryFactor = (_userFTP - currentPower) / _userFTP.toFloat();
            var expBase =
                dt == 1.0f
                    ? EXP_RECOVERY_BASE
                    : (1.0f - Math.pow(Math.E, -dt / mCalibratedTAU).toFloat());
            var recoveryJoules =
                (MAX_W_PRIME - wPrimeRemaining) * expBase * recoveryFactor;

            wPrimeRemaining += recoveryJoules;
        }

        // Bound limits [0.0, MAX_W_PRIME]
        updateRatios();

        var effort = getEffortWarning();
        if ((effort[:level] as Number) == 2) {
            mRedBurnSeconds++;
        } else {
            mRedBurnSeconds = 0;
        }
    }

    private function getAerobicDecayFactor() as Float {
        var totalKJ = mTotalJoules / 1000.0f;
        if (totalKJ <= 1000.0f) {
            return 1.0f;
        }
        // Lose roughly 12% of maximum capacity per 1000kJ past the first 1000kJ
        var aerobicDecay = 1.0f - 0.12f * ((totalKJ - 1000.0f) / 1000.0f);
        // Clamp the decay so stamina capacity never drops below 25% purely from duration
        if (aerobicDecay < 0.25f) {
            return 0.25f;
        }
        return aerobicDecay;
    }

    private function updateRatios() as Void {
        if (wPrimeRemaining > MAX_W_PRIME) {
            wPrimeRemaining = MAX_W_PRIME;
        }
        if (wPrimeRemaining < 0.0f) {
            wPrimeRemaining = 0.0f;
        }
        wPrimeBalanceRatio =
            MAX_W_PRIME > 0.0f ? wPrimeRemaining / MAX_W_PRIME : 0.0f;
        staminaRatio =
            USER_CONFIGURED_MAX_W > 0.0f
                ? wPrimeRemaining / USER_CONFIGURED_MAX_W
                : 0.0f;
        if (staminaRatio > 1.0f) {
            staminaRatio = 1.0f;
        }
    }

    // Aerobic decay model for long rides: After the first 1000kJ, we start to lose aerobic capacity.
    // Hour 1 (0--700 kJ): The rider stays entirely below FTP. The bar stays solidly locked at 100% Green.
    // Hour 3 (~2000 kJ): Aerobic decay drops capacity ceiling to ~88%.
    // Hour 5 (~3500 kJ): Capacity ceiling drops to ~70%.
    private var mTotalJoules as Float = 0.0f;
    function updateLongRideStamina(info as Activity.Info) as Void {
        if (info.currentPower != null && info.currentPower > 0) {
            updateLongRideStaminaValues(info.currentPower.toFloat(), 1.0f);
        }
    }

    private function updateLongRideStaminaValues(
        currentPower as Float,
        dt as Float
    ) as Void {
        if (currentPower > 0.0f) {
            mTotalJoules += currentPower * dt;
        }
        MAX_W_PRIME =
            MAX_W_PRIME_CALIBRATED *
            mInRideFatigueFactor *
            getAerobicDecayFactor();
    }

    // Joules
    function getWPrimeRemaining() as Float {
        return wPrimeRemaining;
    }

    // W' balance in percent (0.0 - 100.0) relative to current MAX_W_PRIME ceiling
    function getWPrimeBalancePercent() as Float {
        return wPrimeBalanceRatio * 100.0f;
    }

    private function getPower3s() as Float {
        if (mPower3sCount == 0) {
            return 0.0f;
        }
        var sum = 0.0f;
        for (var i = 0; i < mPower3sCount; i++) {
            sum += mPower3s[i];
        }
        return sum / mPower3sCount.toFloat();
    }

    // Time to Exhaustion in seconds using 3s rolling power (> FTP).
    // Returns 0.0 if depleted above FTP, or -1.0 when sustainable (3s power <= FTP).
    function getTimeToExhaustion() as Float {
        var deltaP = getPower3s() - _userFTP;
        if (deltaP <= 0.0f) {
            return -1.0f;
        }
        if (wPrimeRemaining <= 0.0f) {
            return 0.0f;
        }
        return wPrimeRemaining / deltaP;
    }

    // Combined risk/drain score using 3s rolling power, W'%, TTE, and burn rate.
    // level: 0 = ok/recovering, 1 = caution (amber), 2 = too much effort (red)
    function getEffortWarning() as Dictionary<Symbol, Numeric> {
        var pct = getWPrimeBalancePercent();
        var powerAvg = getPower3s();

        if (powerAvg <= _userFTP) {
            return {
                :pct => pct,
                :level => 0,
                :tteSec => -1,
                :burnPctPerSec => 0.0f,
                :drainPct => 0.0f,
            };
        }

        var excess = powerAvg - _userFTP;
        var burnPctPerSec =
            MAX_W_PRIME > 0.0f ? (excess / MAX_W_PRIME) * 100.0f : 0.0f;

        if (wPrimeRemaining <= 0.0f) {
            return {
                :pct => 0.0f,
                :level => 2,
                :tteSec => 0,
                :burnPctPerSec => burnPctPerSec,
                :drainPct => 100.0f,
            };
        }

        var tteSec = wPrimeRemaining / excess;
        var denom = wPrimeRemaining > 1.0f ? wPrimeRemaining : 1.0f;
        var drainPct = (excess / denom) * 100.0f;

        var level = 0;
        if (pct < 15.0f || tteSec < 12.0f || burnPctPerSec > 2.0f) {
            level = 2;
        } else if (pct < 35.0f || tteSec < 30.0f || burnPctPerSec > 1.0f) {
            level = 1;
        }

        return {
            :pct => pct,
            :level => level,
            :tteSec => tteSec.toNumber(),
            :burnPctPerSec => burnPctPerSec,
            :drainPct => drainPct,
        };
    }

    // Debounced red burn alert: requires level == 2 for 3 consecutive seconds
    function isBurnAlertActive() as Boolean {
        return mRedBurnSeconds >= 3;
    }

    // 0.0 - 1.0 relative to fresh USER_CONFIGURED_MAX_W (shows long-ride decay ceiling)
    function getStaminaRatio() as Float {
        return staminaRatio;
    }

    function getFatigueRatio() as Float {
        return 1.0f - staminaRatio;
    }

    function resetWPrime() as Void {
        mTotalJoules = 0.0f;
        mInRideFatigueFactor = 1.0f;
        mLagPenalty = 0.0f;
        mLastTimerTimeMs = -1;
        mPower3s = [0.0f, 0.0f, 0.0f] as Array<Float>;
        mPower3sIdx = 0;
        mPower3sCount = 0;
        mRedBurnSeconds = 0;
        mSecondsAboveFTP = 0.0f;
        mHasAppliedFatiguePenalty = false;
        MAX_W_PRIME = MAX_W_PRIME_CALIBRATED;
        wPrimeRemaining = MAX_W_PRIME;
        calculateExpRecoveryBase(0.0f);
        updateRatios();
    }

    function setMaxWPrime(maxWPrime as Float) as Void {
        if (maxWPrime <= 0.0f) {
            maxWPrime = 15000.0f; // Default W' if not available
        }
        USER_CONFIGURED_MAX_W = maxWPrime;
        MAX_W_PRIME_CALIBRATED = USER_CONFIGURED_MAX_W * mFatigueFactor;
        MAX_W_PRIME =
            MAX_W_PRIME_CALIBRATED *
            mInRideFatigueFactor *
            getAerobicDecayFactor();
        if (mTotalJoules == 0.0f) {
            wPrimeRemaining = MAX_W_PRIME;
        }
        updateRatios();
    }
    function getuserMaxWPrime() as Float {
        return USER_CONFIGURED_MAX_W;
    }

    hidden var mFatigueFactor as Float = 1.0f; // 1.0 = no fatigue, <1.0 = fatigued

    function applyFatiguePenalty(fatigueFactor as Float) as Void {
        if (fatigueFactor <= 0.0f) {
            return;
        }
        mFatigueFactor = fatigueFactor;

        // Adjust W' Max and slow down recovery speed (Tau)
        MAX_W_PRIME_CALIBRATED = USER_CONFIGURED_MAX_W * fatigueFactor;
        MAX_W_PRIME =
            MAX_W_PRIME_CALIBRATED *
            mInRideFatigueFactor *
            getAerobicDecayFactor();
        calculateExpRecoveryBase(mLagPenalty);

        updateRatios();
    }

    // (Normal/Fresh): Power is at 120% FTP. At second 10, HR is low (lag). At second 60, HR has climbed into Zone 4/5.
    // (Deeply Fatigued): Power is at 120% FTP. At second 60, HR is still trapped in Zone 2 or low Zone 3.
    private var mSecondsAboveFTP as Float = 0.0f;
    private var mHasAppliedFatiguePenalty = false;

    function checkFreshnessSignal(
        info as Activity.Info,
        userFTP as Float,
        maxHR as Number
    ) as Void {
        if (info.currentPower == null || info.currentHeartRate == null) {
            return;
        }
        checkFreshnessSignalValues(
            info.currentPower.toFloat(),
            info.currentHeartRate.toFloat(),
            userFTP,
            maxHR,
            1.0f
        );
    }

    private function checkFreshnessSignalValues(
        currentPower as Float,
        currentHR as Float?,
        userFTP as Float,
        maxHR as Number,
        dt as Float
    ) as Void {
        if (currentHR == null || maxHR == 0) {
            return;
        }

        // 1. Is the rider pushing significantly above FTP?
        if (currentPower > userFTP * 1.15f) {
            mSecondsAboveFTP += dt; // Increment our lag-window timer
        } else {
            mSecondsAboveFTP = 0.0f; // Reset if they back off
        }

        // 2. Evaluate ONLY after the 60-second lag window has passed
        if (mSecondsAboveFTP >= 60.0f && !mHasAppliedFatiguePenalty) {
            // Calculate their current HR intensity relative to Max HR
            var hrIntensity = currentHR / maxHR.toFloat();

            // If they have been smashing it for a full minute, but HR is still below 75% of Max HR
            if (hrIntensity < 0.75f) {
                mHasAppliedFatiguePenalty = true;

                // Trigger a persistent 15% reduction in available W' capacity for this ride
                applyInRideFatiguePenalty(0.85f);
            }
        }
    }

    private function applyInRideFatiguePenalty(factor as Float) as Void {
        mInRideFatigueFactor = mInRideFatigueFactor * factor;
        MAX_W_PRIME =
            MAX_W_PRIME_CALIBRATED *
            mInRideFatigueFactor *
            getAerobicDecayFactor();
        updateRatios();
    }
}
