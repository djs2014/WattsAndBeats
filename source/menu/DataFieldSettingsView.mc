import Toybox.Application.Storage;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;
import Toybox.Application;

var gExitedMenu as Boolean = false;

//! Initial view for the settings
class DataFieldSettingsView extends WatchUi.View {
  //! Constructor
  function initialize() {
    View.initialize();
  }

  //! Update the view
  //! @param dc Device context
  function onUpdate(dc as Dc) as Void {
    dc.clearClip();
    dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
    dc.clear();
    dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);

    var mySettings = System.getDeviceSettings();
    var version = mySettings.monkeyVersion;
    var versionString = Lang.format("$1$.$2$.$3$", version);
    var partNumber = mySettings.partNumber;
    var firmwareVersion = mySettings.firmwareVersion;
    var firmwareVersionString = Lang.format("$1$.$2$", firmwareVersion);

    dc.drawText(
      dc.getWidth() / 2,
      dc.getHeight() / 2 - 30,
      Graphics.FONT_SMALL,
      "Press Menu \nfor settings\nCIQ " + versionString + "\nDevice " + partNumber
      + "\nFirmware " + firmwareVersionString,
      Graphics.TEXT_JUSTIFY_CENTER
    );
  }
}

//! Handle opening the settings menu
class DataFieldSettingsDelegate extends WatchUi.BehaviorDelegate {
  //! Constructor
  function initialize() {
    BehaviorDelegate.initialize();
  }

  //! Handle the menu event
  //! @return true if handled, false otherwise
  function onMenu() as Boolean {
    var menu = new $.DataFieldSettingsMenu();
    var mi;
    
    mi = new WatchUi.MenuItem("Alerts", null, "alerts", null);
    menu.addItem(mi);
    
    mi = new WatchUi.MenuItem("Lock data", null, "lock_data", null);
    menu.addItem(mi);

    mi = new WatchUi.MenuItem("Colors", null, "colors", null);
    menu.addItem(mi);

    mi = new WatchUi.MenuItem("W' / Stamina", null, "stamina", null);
    menu.addItem(mi);


    var boolean = false;

    boolean = $.getStorageValue("demoMode", false) as Boolean;
    menu.addItem(new WatchUi.ToggleMenuItem("Demo", null, "demoMode", boolean, null));

    boolean = $.getStorageValue("debugMode", false) as Boolean;
    menu.addItem(new WatchUi.ToggleMenuItem("Debug", null, "debugMode", boolean, null));

    boolean = $.getStorageValue("showPauseScreen", true) as Boolean;
    menu.addItem(new WatchUi.ToggleMenuItem("Show Pause Screen", null, "showPauseScreen", boolean, null));

    boolean = $.getStorageValue("resetDefaults", false) as Boolean;
    menu.addItem(new WatchUi.ToggleMenuItem("Reset", null, "resetDefaults", boolean, null));

    var view = new $.DataFieldSettingsView();
    WatchUi.pushView(menu, new $.DataFieldSettingsMenuDelegate(view), WatchUi.SLIDE_IMMEDIATE);
    return true;
  }

  function onBack() as Boolean {
    $.gExitedMenu = true;
    getApp().onSettingsChanged();
    return false;
  }
}

function subMenuToggleMenuItem(key as String) as String {  
  return "";
}
