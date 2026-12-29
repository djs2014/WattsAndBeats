import Toybox.Lang;
import Toybox.Math;
import Toybox.System;

class TauEstimator {

    private var mInRecovery as Boolean = false;
    private var mRecoveryStartTime as Number = 0;
    private var mPeakHr as Float = 0.0;
    private var mHrEndEstimate as Float = 100.0; // Dynamic baseline estimate (e.g., Zone 1/Rest HR)
    
    // Running sums for online linear regression: y = m*x + b
    private var mSumX as Float = 0.0;
    private var mSumY as Float = 0.0;
    private var mSumXX as Float = 0.0;
    private var mSumXY as Float = 0.0;
    private var mCount as Number = 0;

    // Smoothed estimated Tau (default initialized to 60.0s for fit cyclists)
    public var currentTau as Float = 60.0;

    function initialize(estimatedRestingHr as Float) {
        mHrEndEstimate = estimatedRestingHr;
    }

    // Call this every second inside compute(info)
    function update(currentHr as Float, currentSpeed as Float, elapsedTimeSec as Number) as Float {
        // Thresholds: High HR prior to coasting/stopping
        var isCoasting = (currentSpeed < 1.5); // < 5.4 km/h or zero cadence/power if available
        
        if (!mInRecovery) {
            // Trigger condition: Speed drops while HR is elevated (> resting HR + 30 bpm)
            if (isCoasting && currentHr > (mHrEndEstimate + 30.0)) {
                startRecoveryPeriod(currentHr, elapsedTimeSec);
            }
        } else {
            // Abort if rider resumes hard effort or HR spikes back up
            if (!isCoasting || currentHr >= mPeakHr) {
                resetRecovery();
                return currentTau;
            }

            // Process decay point
            var dt = (elapsedTimeSec - mRecoveryStartTime).toFloat();
            var hrDelta = currentHr - mHrEndEstimate;

            // Ensure valid log argument (delta must be strictly positive)
            if (hrDelta > 5.0 && dt > 5.0) {
                var y = Math.ln(hrDelta).toFloat();
                
                mSumX += dt;
                mSumY += y;
                mSumXX += (dt * dt);
                mSumXY += (dt * y);
                mCount++;

                // Compute regression slope once we have enough sample points (>= 15 seconds)
                if (mCount >= 15) {
                    var denominator = (mCount * mSumXX - mSumX * mSumX);
                    if (denominator != 0.0) {
                        var slope = (mCount * mSumXY - mSumX * mSumY) / denominator;
                        
                        // Slope must be negative during recovery
                        if (slope < -0.002) { 
                            var calculatedTau = -1.0 / slope;
                            
                            // Sanity bounds check (20s <= Tau <= 150s)
                            if (calculatedTau >= 20.0 && calculatedTau <= 150.0) {
                                // Apply exponential smoothing (Alpha = 0.2) to update baseline Tau
                                currentTau = (0.2 * calculatedTau) + (0.8 * currentTau);
                            }
                        }
                    }
                }
            }

            // Stop automatically after 60 seconds of continuous recovery data collection
            if (dt >= 60.0) {
                resetRecovery();
            }
        }

        return currentTau;
    }

    private function startRecoveryPeriod(peakHr as Float, currentTime as Number) as Void {
        mInRecovery = true;
        mRecoveryStartTime = currentTime;
        mPeakHr = peakHr;
        mSumX = 0.0;
        mSumY = 0.0;
        mSumXX = 0.0;
        mSumXY = 0.0;
        mCount = 0;
    }

    private function resetRecovery() as Void {
        mInRecovery = false;
        mCount = 0;
    }
}