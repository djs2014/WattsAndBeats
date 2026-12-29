import Toybox.Application;
import Toybox.Lang;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.UserProfile;
import Toybox.WatchUi;

class WattsAndBeatsApp extends Application.AppBase {
    function initialize() {
        AppBase.initialize();
    }

    // onStart() is called on application start up
    function onStart(state as Dictionary?) as Void {}

    // onStop() is called when your application is exiting
    function onStop(state as Dictionary?) as Void {}

    //! Return the initial view of your application here
    function getInitialView() as [Views] or [Views, InputDelegates] {
        onSettingsChanged();
        return [new WattsAndBeatsView()];
    }

    //! Return the settings view and delegate for the app
    //! @return Array Pair [View, Delegate]
    function getSettingsView() as [WatchUi.Views] or
        [WatchUi.Views, WatchUi.InputDelegates] or
        Null {
        return [
            new $.DataFieldSettingsView(),
            new $.DataFieldSettingsDelegate(),
        ];
    }

    function onSettingsChanged() {
        if ($.getStorageValue("Urban_gate_distance_m", null) == null) {
            $.StorageSetValue("Urban_gate_distance_m", 5000);
            $.StorageSetValue("Urban_gate_time_sec", 900);
            $.StorageSetValue("EF_warning_threshold_sec", 300); // 5 minutes
            $.StorageSetValue("VI_warning_threshold_sec", 300); // 5 minutes
            $.StorageSetValue("TQ_warning_threshold_sec", 600); // 10 minutes
        }

        if ($.getStorageValue("initial_ef_on_lap", null) != null) {
            Storage.deleteValue("initial_ef_on_lap");
            Storage.deleteValue("initial_ef_sec");
        }

        var reset = $.getStorageValue("resetDefaults", null);
        if (reset == null || (reset as Boolean)) {
            $.StorageSetValue("resetDefaults", false);
            $.StorageSetValue("lock_interval_sec", 1800);
            $.StorageSetValue("smoothing_window_sec", 20);
            
            $.StorageSetValue("demoMode", false);
            $.StorageSetValue("debugMode", false);
            // $.StorageSetValue("lock_onlapkey", false);
            $.StorageSetValue("lock_onautolap", true);
            $.StorageSetValue("beep_onlock", false);

            $.StorageSetValue("Urban_gate_distance_m", 5000);
            $.StorageSetValue("Urban_gate_time_sec", 900);

            $.StorageSetValue("beep_onEFwarning", true);
            $.StorageSetValue("beep_onVIwarning", true);
            $.StorageSetValue("beep_onTQwarning", true);
            $.StorageSetValue("beep_onburnalert", true);
            $.StorageSetValue("EF_warning_threshold_sec", 300); // 5 minutes
            $.StorageSetValue("VI_warning_threshold_sec", 300); // 5 minutes
            $.StorageSetValue("TQ_warning_threshold_sec", 600); // 10 minutes

            $.StorageSetValue("backlight_onalert", false);
            $.StorageSetValue("background_onalert", false);
            $.StorageSetValue("text_whiteonred", true);
            $.StorageSetValue("text_whiteonorange", true);
            $.StorageSetValue("text_whiteonyellow", true);

            $.StorageSetValue("showPauseScreen", true);
            $.StorageSetValue("user_ftp", 250);
            $.StorageSetValue("max_w_prime_j", 15000);
            $.StorageSetValue("user_max_hr", 0);
            $.StorageSetValue("w_prime_tau_sec", 300);
        }

        // TODO
        $.gDebug = $.getStorageValue("debugMode", false) as Boolean;
        $.gShowPauseScreen =
            $.getStorageValue("showPauseScreen", true) as Boolean;

        // TODO $.gLockOnLapKey = $.getStorageValue("lock_onlapkey", false) as Boolean;
        $.gLockOnAutoLap = $.getStorageValue("lock_onautolap", true) as Boolean;
        $.gBeepOnLock = $.getStorageValue("beep_onlock", false) as Boolean;
       
        $.gUrbanGateDistanceMeter =
            $.getStorageValue("Urban_gate_distance_m", 5000) as Number;
        $.gUrbanGateTimeSec =
            $.getStorageValue("Urban_gate_time_sec", 900) as Number;

        $.gBeepOnEFWarning =
            $.getStorageValue("beep_onEFwarning", true) as Boolean;
        $.gBeepOnVIWarning =
            $.getStorageValue("beep_onVIwarning", true) as Boolean;
        $.gBeepOnTQWarning =
            $.getStorageValue("beep_onTQwarning", true) as Boolean;
        $.gBeepOnBurnAlert =
            $.getStorageValue("beep_onburnalert", true) as Boolean;
        $.gEFWarningThresholdSec =
            $.getStorageValue("EF_warning_threshold_sec", 300) as Number;
        $.gVIWarningThresholdSec =
            $.getStorageValue("VI_warning_threshold_sec", 300) as Number;
        $.gTQWarningThresholdSec =
            $.getStorageValue("TQ_warning_threshold_sec", 600) as Number;

        $.gBacklightOnAlert =
            $.getStorageValue("backlight_onalert", false) as Boolean;
        $.gBackgroundOnAlert =
            $.getStorageValue("background_onalert", false) as Boolean;
        $.gTextWhiteOnRed =
            $.getStorageValue("text_whiteonred", true) as Boolean;
        $.gTextWhiteOnOrange =
            $.getStorageValue("text_whiteonorange", true) as Boolean;
        $.gTextWhiteOnYellow =
            $.getStorageValue("text_whiteonyellow", true) as Boolean;

        var trendEngine = getTrendEngine();

        $.gLockIntervalSec =
            $.getStorageValue("lock_interval_sec", $.gLockIntervalSec) as
            Number;
        if (!trendEngine.isDemo()) {
            trendEngine.setLockWindowSec($.gLockIntervalSec);
            var actualIntervalSec = trendEngine.getLockWindowSec();
            if (actualIntervalSec != $.gLockIntervalSec) {
                $.gLockIntervalSec = actualIntervalSec;
                $.StorageSetValue("lock_interval_sec", actualIntervalSec);
            }
        }

        var smoothingWindowSec =
            $.getStorageValue("smoothing_window_sec", 20) as Number;
        trendEngine.setSmoothingWindowSec(smoothingWindowSec);
        var actualSmoothingWindowSec = trendEngine.getSmoothingWindowSec();
        if (actualSmoothingWindowSec != smoothingWindowSec) {
            $.StorageSetValue("smoothing_window_sec", actualSmoothingWindowSec);
        }      

        var anaerobicWork = getAnaerobicWork();
        var userFtp = $.getStorageValue("user_ftp", null);
        if (userFtp == null) {
            userFtp = 250;
            $.StorageSetValue("user_ftp", userFtp);
        }
        anaerobicWork.setUserFtp(userFtp as Number);
        var maxWPrime = $.getStorageValue("max_w_prime_j", null);
        if (maxWPrime == null) {
            maxWPrime = 15000;
            $.StorageSetValue("max_w_prime_j", maxWPrime);
        }
        anaerobicWork.setMaxWPrime((maxWPrime as Number).toFloat());
        var configuredMaxHr = $.getStorageValue("user_max_hr", null);
        if (configuredMaxHr == null) {
            configuredMaxHr = 0;
            $.StorageSetValue("user_max_hr", configuredMaxHr);
        }
        var effectiveMaxHr = configuredMaxHr as Number;
        if (effectiveMaxHr <= 0) {
            effectiveMaxHr = getMaxHrFromProfile(190);
        }
        anaerobicWork.setUserMaxHeartRate(effectiveMaxHr);
        var tauSec = $.getStorageValue("w_prime_tau_sec", null);
        if (tauSec == null) {
            tauSec = 300;
            $.StorageSetValue("w_prime_tau_sec", tauSec);
        }
        anaerobicWork.setTauSec((tauSec as Number).toFloat());

        var demo = $.getStorageValue("demoMode", false) as Boolean;
        if (demo && !trendEngine.isDemo()) {
            trendEngine.setDemo(true);
            trendEngine.reset();
            // Demo will run once; don't abort a running demo when reopening settings
            $.StorageSetValue("demoMode", false);
        }
    }
}

function getMaxHrFromProfile(fallback as Number) as Number {
    var profile = UserProfile.getProfile();
    if (profile != null && profile.birthYear != null) {
        var year = Gregorian.info(Time.now(), Time.FORMAT_SHORT).year;
        var age = year - (profile.birthYear as Number);
        if (age >= 10 && age <= 120) {
            return 220 - age;
        }
    }
    return fallback;
}

function getApp() as WattsAndBeatsApp {
    return Application.getApp() as WattsAndBeatsApp;
}
function getTrendEngine() as TrendEngine {
    if (gTrendEngine == null) {
        $.gTrendEngine = new TrendEngine();
    }
    return $.gTrendEngine as TrendEngine;
}
var gTrendEngine as TrendEngine?;

function getAnaerobicWork() as AnaerobicWork {
    if (gAnaerobicWork == null) {
        $.gAnaerobicWork = new AnaerobicWork();
    }
    return $.gAnaerobicWork as AnaerobicWork;
}
var gAnaerobicWork as AnaerobicWork?;

var gDebug as Boolean = false;
var gShowPauseScreen as Boolean = true;
var gLockOnLapKey as Boolean = false;
var gLockOnAutoLap as Boolean = true;
var gLockIntervalSec as Number = 1800;
var gUrbanGateDistanceMeter as Number = 5000;
var gUrbanGateTimeSec as Number = 900;
var gBeepOnLock as Boolean = false;
var gBeepOnEFWarning as Boolean = false;
var gBeepOnVIWarning as Boolean = false;
var gBeepOnTQWarning as Boolean = false;
var gBeepOnBurnAlert as Boolean = true;
var gEFWarningThresholdSec as Number = 300;
var gVIWarningThresholdSec as Number = 300;
var gTQWarningThresholdSec as Number = 600;
var gBacklightOnAlert as Boolean = false;
var gBackgroundOnAlert as Boolean = false;
var gTextWhiteOnRed as Boolean = true;
var gTextWhiteOnOrange as Boolean = true;
var gTextWhiteOnYellow as Boolean = true;
