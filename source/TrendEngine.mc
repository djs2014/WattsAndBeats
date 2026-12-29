import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

class TrendEngine {
    var buffer180 as Number = 180; // 3 minutes
    var lockStep1800 as Number = 1800; // 30 minutes in seconds
    // Rolling average window for EF and Torque calculations (in seconds)
    var smoothingWindowSec as Number = 30; // 30-second blocks for rolling average calculations

    var hasFirstBaseline = false;

    var powerHistory as Array<Number> = new [buffer180] as Array<Number>;
    var hrHistory as Array<Number> = new [buffer180] as Array<Number>;
    var torqueHistory as Array<Float> = new [buffer180] as Array<Float>;
    var writeIndex as Number = 0;

    var isBufferFull as Boolean = false;

    // Global elapsed seconds
    var activitySeconds as Number = 0;
    // Total elapsed seconds of active riding
    var elapsedSeconds = 0;

    // Locked Snapshots (from the previous 30-minute block)
    var lockedEF as Float = 0.0f;
    var lockedVI as Float = 0.0f;
    var lockedTQ as Float = 0.0f;
    var lockNowOnLap as Boolean = false;

    // When to set initialEF
    var setInitialEF as Boolean = false;
    //
    var initialEF as Float = 0.0f;
    var initialEFlockedAt as Number = 0; // Timestamp of when the initial EF was locked

    // Trend Outputs (-1 = Decoupling/Failing, 0 = Steady, 1 = Improving)
    var trendEF as Number = 0;
    var trendVI as Number = 0;
    var trendTQ as Number = 0;

    // Peak and Max tracking variables
    var maxInstantTorque = 0.0f;
    var peakRollingEF = 0.0f;
    var maxRollingVI = 0.0f; // Captures their most chaotic 3-minute surging window

    var useDemoData as Boolean = false;

    // TODO
    var maxTorque as Float = 0.0f;

    var previousPower as Float = 0.0f;
    var previousHR as Float = 0.0f;
    var previousTorque as Float = 0.0f;
    var previousEF as Float = 0.0f;

    function initialize() {}
    
    var blockCompletedTargetRef as Lang.WeakReference?;
    var blockCompletedMethodName as Symbol?;
    function setOnBlockCompleted(
       target as Object, method as Symbol
    ) as Void {
        blockCompletedTargetRef = target.weak();
        blockCompletedMethodName = method;
    }

    function isDemo() as Boolean {
        return useDemoData;
    }
    function setDemo(isDemo as Boolean) as Void {
        useDemoData = isDemo;
        if (isDemo) {
            lockStep1800 = 180;
        }
    }

    //
    function setSmoothingWindowSec(seconds as Number) as Void {
        if (seconds < 5) {
            seconds = 5;
        } else if (seconds > 60) {
            seconds = 60;
        }
        smoothingWindowSec = seconds;
    }
    function getSmoothingWindowSec() as Number {
        return smoothingWindowSec;
    }
    function setLockWindowSec(lockWindowSec as Number) as Void {
        if (lockWindowSec < buffer180) {
            lockWindowSec = buffer180;
        }
        lockStep1800 = lockWindowSec;
    }
   
    function getInitialEFlockedAt() as Number {
        return initialEFlockedAt;
    }
    
    function getLockWindowSec() as Number {
        return lockStep1800;
    }

    function getNormalizedPower() as Number {
        return globalNP;
    }

    function lockInitialEF() as Boolean {
        if (!hasFirstBaseline) {
            System.println(
                "Cannot manually lock initial trend snapshot before first baseline is established"
            );
            return false;
        }
        
        setInitialEF = true;
        return true;
    }
    function lockNow() as Boolean {
        if (!hasFirstBaseline) {
            System.println(
                "Cannot manually lock trend snapshot before first baseline is established"
            );
            return false;
        }

        System.println("Manually locking trend snapshot");
        lockNowOnLap = true;
        return true;
    }

    // Debug getters
    var _sumPowerForEF as Float = 0.0f;
    function getSumPowerForEF() as Float {
        return _sumPowerForEF;
    }
    var _validEffortCount as Number = 0;
    function getValidEffortCount() as Number {
        return _validEffortCount;
    }
    var _rollingNP as Number = 0;
    function getRollingNormalizedPower() as Number {
        return _rollingNP;
    }

    // Calculated per second, when activity paused, do not compute!
    function compute(
        cadence as Number,
        power as Number,
        heartRate as Number
    ) as Array<Float or Number>? {
        // Skip TQ calculation if power is 0
        // Skip EF calculation if power is 0
        // Keep VI calculation if power is 0 or HR is 0 Because average power must include 0 values

        // 1. Calculate Instantaneous Torque (Nm)
        var currentTQ = 0.0;
        // 2 * Math.PI / 60 simplifies to a constant of roughly 0.10472
        var angularVelocity = cadence * 0.104719755;
        if (angularVelocity > 0) {
            currentTQ = power / angularVelocity;
            if (currentTQ > maxTorque) {
                maxTorque = currentTQ;
            }
            // System.println(["Power", power, "angularVelocity", angularVelocity, "Torque", currentTQ]);
        }

        // 2. Feed the 180-second Rolling Buffers (not ignoring the zeros)
        var currentIdx = writeIndex;
        powerHistory[currentIdx] = power;
        hrHistory[currentIdx] = heartRate;
        torqueHistory[currentIdx] = currentTQ;

        // Update global NP tracking using powerHistory (O(1), zero allocations)
        globalNP = calculateNormalizedPower(calculatePower30(power, currentIdx));

        writeIndex = (writeIndex + 1) % buffer180;
        if (writeIndex == 0) {
            isBufferFull = true;
        }
        elapsedSeconds++;
        activitySeconds++;

        // 3. Process actual rolling metrics (>Only if we have data)
        var limit = isBufferFull ? buffer180 : writeIndex;
        if (limit < 10) {
            // Wait for baseline data
            return null;
        }

        var sumPowerForVI = 0.0; // Includes zeros
        var sumPowerForEF = 0.0; // Excludes zeros
        var sumHRForEF = 0.0; // Excludes zeros
        var sumTorque = 0.0; // Excludes zeros

        var validEffortCount = 0; // Counts how many seconds we were actually pedaling

        // Unified loop to compute sums for all metrics
        for (var i = 0; i < limit; i++) {
            var p = powerHistory[i];

            // Global tracking for VI (Must include zeros)
            sumPowerForVI += p;

            // Conditional filtering for EF and Torque (Skip zeros)
            if (p > 0) {
                sumPowerForEF += p;
                sumHRForEF += hrHistory[i];
                sumTorque += torqueHistory[i];
                validEffortCount++;
            }
        }

        _sumPowerForEF = sumPowerForEF;
        _validEffortCount = validEffortCount;

        // Compute Actual 3-Min Averages
        // Pacing (VI) uses the full time window
        var actualPowerGlobal = sumPowerForVI / limit;
        // For a 3-minute window, a rough 4th-power scaling works well for pacing trends
        var actualVI = calculateRollingVI(actualPowerGlobal);

        var actualPower;
        var actualHR;
        var actualTQ;
        var actualEF;
        // Efficiency (EF) and Mechanics (Torque) only use working seconds
        if (validEffortCount >= smoothingWindowSec) {
            // was 5
            // Ensure we have a tiny bit of pedaling data
            actualPower = sumPowerForEF / validEffortCount;
            actualHR = sumHRForEF / validEffortCount;
            actualTQ = sumTorque / validEffortCount;
            actualEF = actualHR > 0 ? actualPower / actualHR : 0.0;
            previousPower = actualPower;
            previousHR = actualHR;
            previousTorque = actualTQ;
            previousEF = actualEF;
        } else {
            // If they coasted for almost the entire last 3 minutes,
            // hold the previous valid calculation to prevent diving to 0
            actualPower = previousPower;
            actualHR = previousHR;
            actualTQ = previousTorque;
            actualEF = previousEF;
        }

        // 1. Capture the absolute max torque smash of the ride
        if (currentTQ > maxInstantTorque) {
            maxInstantTorque = currentTQ;
        }

        // 2. Capture the best sustained 3-minute aerobic efficiency block
        if (actualEF > peakRollingEF) {
            peakRollingEF = actualEF;
        }

        // 3. Capture their most erratic pacing window (highest rolling VI)
        if (actualVI > maxRollingVI) {
            maxRollingVI = actualVI;
        }

        // Check lock now
        var lockedThisTick = false;
        if (lockNowOnLap && hasFirstBaseline) {
            System.println("Manually locking trend snapshot on lap key press");
            lockNowOnLap = false; // Reset the flag after locking
            lockedEF = actualEF;
            lockedVI = actualVI;
            lockedTQ = actualTQ;
            elapsedSeconds = 0; // Reset the block timer to give them a full lock window after manual lock
            lockedThisTick = true;
            handleOnBlockCompleted();
        }

        // 4. THE 3-MINUTE (buffer full) AND 30-MINUTE LOCK TRIGGER
        if (!hasFirstBaseline && isBufferFull) {
            hasFirstBaseline = true;
            if (setInitialEF) {
                setInitialEF = false;
                initialEFlockedAt = activitySeconds;
                initialEF = actualEF;
                elapsedSeconds = 0;
            }
            lockedEF = actualEF;
            lockedVI = actualVI;
            lockedTQ = actualTQ;
            if (!lockedThisTick) {
                lockedThisTick = true;
                handleOnBlockCompleted();
            }
        } else if (hasFirstBaseline && setInitialEF) {
            // Set The Baseline Anchor: Once the rider completes their initial baseline window
            // (usually after the first 10 to 15 minutes of steady riding),
            setInitialEF = false;
            initialEFlockedAt = activitySeconds;
            initialEF = actualEF;

            System.println("LOCKING INITIALTREND SNAPSHOT");
            lockedEF = actualEF;
            lockedVI = actualVI;
            lockedTQ = actualTQ;

            elapsedSeconds = 0; // Reset the block timer to give them a full lock window after manual lock
            if (!lockedThisTick) {
                lockedThisTick = true;
                handleOnBlockCompleted();
            }
        } else if (!lockedThisTick && elapsedSeconds > 0 && elapsedSeconds % lockStep1800 == 0) {
            System.println("LOCKING TREND SNAPSHOT");
            lockedEF = actualEF;
            lockedVI = actualVI;
            lockedTQ = actualTQ;
            handleOnBlockCompleted();
        }

        // 5. EVALUATE TRENDS (Compare Actual vs Locked)
        if (lockedEF > 0) {
            // EF Trend: Higher is better (Aerobic improvement or steady state)
            // A 5% drop is the standard scientific definition of Aerobic Decoupling, making it the perfect threshold for a red arrow.
            if (actualEF < lockedEF * 0.95) {
                trendEF = -1;
            } // Cardiorespiratory fatigue / Decoupling
            else if (actualEF > lockedEF * 1.05) {
                trendEF = 1;
            } // Improving efficiency
            else {
                trendEF = 0;
            } // Stable

            // VI Trend: Closer to 1.00 is better pacing
            // A 5% increase (e.g., moving from 1.02 to 1.07) indicates the rider is starting to throw micro-sprints into their pacing and needs a warning.
            if (actualVI > lockedVI * 1.05) {
                trendVI = -1;
            } // Pacing is getting chaotic / surging too much
            else if (actualVI < lockedVI * 0.95) {
                trendVI = 1;
            } // Pacing is smoothing out
            else {
                trendVI = 0; // Stable
            }

            // Torque Trend: Dropping torque at the same power means user is shifting to a spinning cadence
            // A 10% increase at the same power output means their cadence has dropped by roughly 8–10 RPM, meaning they are starting to bog down and drag their legs.
            if (actualTQ > lockedTQ * 1.1) {
                trendTQ = -1; // Torque jumped over 10% -> "Mashing"
            } // Mashing gears too hard (muscle fatigue)
            else if (actualTQ < lockedTQ * 0.9) {
                trendTQ = 1; // Torque dropped over 10% -> "Spinning efficiently"
            } else {
                trendTQ = 0; // Within the stable 10% dead-zone
            }

            // System.println(
            //     "Locked EF: " +
            //         lockedEF.format("%.2f") +
            //         ", Actual EF: " +
            //         actualEF.format("%.2f") +
            //         ", Trend EF: " +
            //         trendEF
            // );
            // System.println(
            //     "Locked VI: " +The 3-Minute (180s) Milestone
            //         lockedVI.format("%.2f") +
            //         ", Actual VI: " +
            //         actualVI.format("%.2f") +
            //         ", Trend VI: " +
            //         trendVI
            // );
            // System.println(
            //     "Locked Torque: " +
            //         lockedTQ.format("%.2f") +
            //         ", Actual Torque: " +
            //         actualTQ.format("%.2f") +
            //         ", Trend Torque: " +
            //         trendTQ
            // );
        }

        return [actualEF, actualVI, actualTQ, trendEF, trendVI, trendTQ];
    }


    function handleOnBlockCompleted() as Void {    
        if (blockCompletedMethodName == null) {
        return;
        }
    if (blockCompletedTargetRef != null && blockCompletedTargetRef.stillAlive()) {
      var target = blockCompletedTargetRef.get();

      if (target != null && blockCompletedMethodName != null) {
        var callback = target.method(blockCompletedMethodName);        
        callback.invoke(          [lockedEF, lockedVI, lockedTQ]        );
      }
    }
  }

    function calculateRollingVI(avgPower as Float) as Float {
        // Prevent division by zero if the rider is completely stopped/coasting
        if (avgPower <= 0.0) {
            return 1.0;
        }

        var maxElements = isBufferFull ? buffer180 : writeIndex;
        var startIdx = isBufferFull ? writeIndex : 0;

        // Safety check: We need at least 30 seconds of data to compute a valid NP baseline
        if (maxElements < 30) {
            return 1.0;
        }

        var sumFourthPower = 0.0;
        var stepCount = 0;

        // Step 1 & 2: Loop through the 180s buffer in chronological order using 30-second blocks
        // This replicates the 30-second physiological smoothing window
        for (var i = 0; i <= maxElements - 30; i += 5) {
            // Step by 5 seconds to get a clean rolling sample
            var chunkSum = 0.0;

            // Sum a 30-second block of power
            for (var j = 0; j < 30; j++) {
                chunkSum += powerHistory[(startIdx + i + j) % buffer180];
            }

            // Calculate the average for this 30-second block
            var avg30s = chunkSum / 30.0;

            // Raise that 30s average to the 4th power to heavily penalize surges
            var fourthPower = avg30s * avg30s * avg30s * avg30s;

            sumFourthPower += fourthPower;
            stepCount++;
        }

        if (stepCount == 0) {
            return 1.0;
        }

        // Step 3: Average the 4th power values
        var meanFourthPower = sumFourthPower / stepCount;

        // Step 4: Take the 4th root to convert back to Watts (Normalized Power)
        // Monkey C doesn't have a native Math.root4(), so we use Math.pow(x, 0.25)
        var rollingNP = Math.pow(meanFourthPower, 0.25);

        // Step 5: Calculate and return Variability Index
        var rollingVI = rollingNP / avgPower;

        // Cap the minimum at 1.00 (Math anomalies can occasionally cause 0.999)
        if (rollingVI < 1.0) {
            rollingVI = 1.0;
        }

        return rollingVI;
    }

    function getSecondsToNextLock() as Number {
        if (elapsedSeconds == 0) {
            return buffer180;
        }
        if (!hasFirstBaseline) {
            // If we haven't even established our first baseline, show a countdown to that instead (180s)
            var secondsIntoCurrentBlock = elapsedSeconds % buffer180;
            return buffer180 - secondsIntoCurrentBlock;
        }
        var secondsIntoCurrentBlock = elapsedSeconds % lockStep1800;
        return lockStep1800 - secondsIntoCurrentBlock;
    }

    function getTrends() as Array<Number> {
        return [trendEF, trendVI, trendTQ];
    }
    function getMaxValues() as Array<Float> {
        return [peakRollingEF, maxRollingVI, maxInstantTorque];
    }
    function getGlobalInitialEF() as Float {
        return initialEF;
    }
    function getElapsedSeconds() as Number {
        return elapsedSeconds;
    }

    function isLocked() as Boolean {
        return lockedEF > 0;
    }

    function isBlockComplete() as Boolean {
        return elapsedSeconds > 0 && elapsedSeconds % lockStep1800 == 0;
    }

    function getBufferSize() as Number {
        return buffer180;
    }

    function reset() as Void {
        powerHistory = new [buffer180] as Array<Number>;
        hrHistory = new [buffer180] as Array<Number>;
        torqueHistory = new [buffer180] as Array<Float>;
        writeIndex = 0;
        isBufferFull = false;
        hasFirstBaseline = false;
        activitySeconds = 0;
        elapsedSeconds = 0;
        lockNowOnLap = false;
        setInitialEF = false;
        initialEF = 0.0f;
        initialEFlockedAt = 0;
        lockedEF = 0.0f;
        lockedVI = 0.0f;
        lockedTQ = 0.0f;
        trendEF = 0;
        trendVI = 0;
        trendTQ = 0;
        maxInstantTorque = 0.0f;
        peakRollingEF = 0.0f;
        maxRollingVI = 0.0f;
        maxTorque = 0.0f;
        previousPower = 0.0f;
        previousHR = 0.0f;
        previousTorque = 0.0f;
        previousEF = 0.0f;
        _sumPowerForEF = 0.0f;
        _validEffortCount = 0;
        // Reset global NP tracking
        globalNP = 0;
        mPower30Sum = 0;
        mPower30Count = 0;
        mSumPowerToFourth = 0.0d;
        mTotalNPSamples = 0l;
    }

    // Normalized power (reuses powerHistory ring buffer; zero per-second allocations)
    hidden var mPower30Sum as Number = 0;
    hidden var mPower30Count as Number = 0;
    hidden var globalNP as Number = 0;

    // Low-memory running registers for global NP
    hidden var mSumPowerToFourth as Double = 0.0d;
    hidden var mTotalNPSamples as Long = 0l;

    hidden function calculatePower30(power as Number, currentIdx as Number) as Float {
        mPower30Sum += power;
        if (mPower30Count >= 30) {
            var evictIdx = (currentIdx - 30 + buffer180) % buffer180;
            mPower30Sum -= powerHistory[evictIdx];
        } else {
            mPower30Count++;
        }

        if (mPower30Count == 0) {
            return 0.0f;
        }
        return mPower30Sum / mPower30Count.toFloat();
    }

    hidden function calculateNormalizedPower(PowerPer30 as Float) as Number {
        // Only start accumulating data once our initial 30-second window fills up
        if (mPower30Count < 30) {
            return 0;
        }

        // Add the current 30s rolling average (raised to the 4th power) to our lifetime total
        mSumPowerToFourth += Math.pow(PowerPer30, 4);
        mTotalNPSamples++; // Track total seconds spent calculating NP

        // Calculate the mean over the ENTIRE ride duration
        var globalAvg = mSumPowerToFourth / mTotalNPSamples;

        // Return the 4th root
        return Math.pow(globalAvg, 0.25).toNumber();
    }
}
