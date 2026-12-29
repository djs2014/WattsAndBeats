import Toybox.Application;
import Toybox.Application.Storage;
import Toybox.Lang;
import Toybox.WatchUi;
import Toybox.System;

class DataFieldSettingsMenu extends WatchUi.Menu2 {
  function initialize() {
    Menu2.initialize({ :title => "Settings" });
  }
}

//! Handles menu input and stores the menu data
class DataFieldSettingsMenuDelegate extends WatchUi.Menu2InputDelegate {
  hidden var _currentMenuItem as MenuItem?;
  hidden var _view as DataFieldSettingsView;

  function initialize(view as DataFieldSettingsView) {
    Menu2InputDelegate.initialize();
    _view = view;
  }

  function onSelect(item as MenuItem) as Void {
    _currentMenuItem = item;
    var id = item.getId();

    if (id instanceof String && item instanceof ToggleMenuItem) {
      $.StorageSetValue(id as String, item.isEnabled());
      return;
    }

    if (id instanceof String && id.equals("lock_data")) {
      var lockMenu = new WatchUi.Menu2({ :title => "Lock data settings" });

      var mi;
      mi = new WatchUi.MenuItem(
        "Lock interval sec|180~",
        null,
        "lock_interval_sec",
        null
      );
      mi.setSubLabel($.getStorageNumberAsString(mi.getId() as String));
      lockMenu.addItem(mi);

      mi = new WatchUi.MenuItem(
        "Smoothing window|5~60 (sec)",
        null,
        "smoothing_window_sec",
        null
      );
      mi.setSubLabel($.getStorageNumberAsString(mi.getId() as String));
      lockMenu.addItem(mi);     

      var boolean;
      
      // boolean = $.getStorageValue("start_on_urban_gate_end", true) as Boolean;
      // lockMenu.addItem(
      //   new WatchUi.ToggleMenuItem(
      //     "Start after safe zone",
      //     null,
      //     "start_on_urban_gate_end",
      //     boolean,
      //     null
      //   )
      // );
      
      // ?? doesn't work on edge 1050?
      // boolean = $.getStorageValue("lock_onlapkey", false) as Boolean;
      // lockMenu.addItem(
      //   new WatchUi.ToggleMenuItem(
      //     "Lock on lap key",
      //     null,
      //     "lock_onlapkey",
      //     boolean,
      //     null
      //   )
      // );
      boolean = $.getStorageValue("lock_onautolap", true) as Boolean;
      lockMenu.addItem(
        new WatchUi.ToggleMenuItem(
          "Lock on auto lap",
          null,
          "lock_onautolap",
          boolean,
          null
        )
      );

      WatchUi.pushView(
        lockMenu,
        new $.GeneralMenuDelegate(self, lockMenu),
        WatchUi.SLIDE_UP
      );
      return;
    }

    if (id instanceof String && id.equals("stamina")) {
      var staminaMenu = new WatchUi.Menu2({ :title => "W' / Stamina" });
      var mi;

      mi = new WatchUi.MenuItem("CP / FTP|50~ (W)", null, "user_ftp", null);
      mi.setSubLabel($.getStorageNumberAsString(mi.getId() as String));
      staminaMenu.addItem(mi);

      mi = new WatchUi.MenuItem(
        "Max W'|1000~ (J)",
        null,
        "max_w_prime_j",
        null
      );
      mi.setSubLabel($.getStorageNumberAsString(mi.getId() as String));
      staminaMenu.addItem(mi);

      mi = new WatchUi.MenuItem(
        "Max HR (0=auto)|0~240 (bpm)",
        null,
        "user_max_hr",
        null
      );
      mi.setSubLabel($.getStorageNumberAsString(mi.getId() as String));
      staminaMenu.addItem(mi);

      mi = new WatchUi.MenuItem(
        "Recovery Tau|60~900 (sec)",
        null,
        "w_prime_tau_sec",
        null
      );
      mi.setSubLabel($.getStorageNumberAsString(mi.getId() as String));
      staminaMenu.addItem(mi);

      WatchUi.pushView(
        staminaMenu,
        new $.GeneralMenuDelegate(self, staminaMenu),
        WatchUi.SLIDE_UP
      );
      return;
    }

    if (id instanceof String && id.equals("colors")) {
      var colorsMenu = new WatchUi.Menu2({ :title => "Colors" });
      var boolean;

      boolean = $.getStorageValue("text_whiteonred", true) as Boolean;
      colorsMenu.addItem(
        new WatchUi.ToggleMenuItem(
          "Text White on Red",
          null,
          "text_whiteonred",
          boolean,
          null
        )
      );
      boolean = $.getStorageValue("text_whiteonorange", true) as Boolean;
      colorsMenu.addItem(
        new WatchUi.ToggleMenuItem(
          "Text White on Orange",
          null,
          "text_whiteonorange",
          boolean,
          null
        )
      );
      boolean = $.getStorageValue("text_whiteonyellow", true) as Boolean;
      colorsMenu.addItem(
        new WatchUi.ToggleMenuItem(
          "Text White on Yellow",
          null,
          "text_whiteonyellow",
          boolean,
          null
        )
      );

      WatchUi.pushView(
        colorsMenu,
        new $.GeneralMenuDelegate(self, colorsMenu),
        WatchUi.SLIDE_UP
      );
      return;
    }
    if (id instanceof String && id.equals("alerts")) {
      var alertMenu = new WatchUi.Menu2({ :title => "Alerts" });

      var boolean;
      var mi;

      mi = new WatchUi.MenuItem(
        "Safe zone distance|0~ (meter)",
        null,
        "Urban_gate_distance_m",
        null
      );
      mi.setSubLabel($.getStorageNumberAsString(mi.getId() as String));
      alertMenu.addItem(mi);

      mi = new WatchUi.MenuItem(
        "Safe zone time|0~(sec)", // /0.016666667
        null,
        "Urban_gate_time_sec",
        null
      );
      mi.setSubLabel($.getStorageNumberAsString(mi.getId() as String));
      alertMenu.addItem(mi);

      boolean = $.getStorageValue("backlight_onalert", false) as Boolean;
      alertMenu.addItem(
        new WatchUi.ToggleMenuItem(
          "Backlight on",
          null,
          "backlight_onalert",
          boolean,
          null
        )
      );

      boolean = $.getStorageValue("background_onalert", false) as Boolean;
      alertMenu.addItem(
        new WatchUi.ToggleMenuItem(
          "Change background",
          null,
          "background_onalert",
          boolean,
          null
        )
      );

      boolean = $.getStorageValue("beep_onlock", false) as Boolean;
      alertMenu.addItem(
        new WatchUi.ToggleMenuItem(
          "On lock (beep)",
          null,
          "beep_onlock",
          boolean,
          null
        )
      );

      boolean = $.getStorageValue("beep_onEFwarning", true) as Boolean;
      alertMenu.addItem(
        new WatchUi.ToggleMenuItem(
          "EF warning (beep)",
          null,
          "beep_onEFwarning",
          boolean,
          null
        )
      );
      mi = new WatchUi.MenuItem(
        "Escalation threshold|0~ (sec)",
        null,
        "EF_warning_threshold_sec",
        null
      );
      mi.setSubLabel($.getStorageNumberAsString(mi.getId() as String));
      alertMenu.addItem(mi);

      boolean = $.getStorageValue("beep_onVIwarning", true) as Boolean;
      alertMenu.addItem(
        new WatchUi.ToggleMenuItem(
          "VI warning (beep)",
          null,
          "beep_onVIwarning",
          boolean,
          null
        )
      );

      mi = new WatchUi.MenuItem(
        "Escalation threshold|0~ (sec)",
        null,
        "VI_warning_threshold_sec",
        null
      );
      mi.setSubLabel($.getStorageNumberAsString(mi.getId() as String));
      alertMenu.addItem(mi);

      boolean = $.getStorageValue("beep_onTQwarning", true) as Boolean;
      alertMenu.addItem(
        new WatchUi.ToggleMenuItem(
          "TQ warning (beep)",
          null,
          "beep_onTQwarning",
          boolean,
          null
        )
      );

      mi = new WatchUi.MenuItem(
        "Escalation threshold|0~ (sec)",
        null,
        "TQ_warning_threshold_sec",
        null
      );
      mi.setSubLabel($.getStorageNumberAsString(mi.getId() as String));
      alertMenu.addItem(mi);

      boolean = $.getStorageValue("beep_onburnalert", true) as Boolean;
      alertMenu.addItem(
        new WatchUi.ToggleMenuItem(
          "Burn alert (beep)",
          null,
          "beep_onburnalert",
          boolean,
          null
        )
      );

      WatchUi.pushView(
        alertMenu,
        new $.GeneralMenuDelegate(self, alertMenu),
        WatchUi.SLIDE_UP
      );
      return;
    }
  }

  function onSelectedSelection(
    storageKey as String,
    value as Application.PropertyValueType
  ) as Void {
    $.StorageSetValue(storageKey, value);
  }
}

class GeneralMenuDelegate extends WatchUi.Menu2InputDelegate {
  hidden var _delegate as DataFieldSettingsMenuDelegate;
  hidden var _item as MenuItem?;
  hidden var _debug as Boolean = false;

  function initialize(
    delegate as DataFieldSettingsMenuDelegate,
    menu as WatchUi.Menu2
  ) {
    Menu2InputDelegate.initialize();
    _delegate = delegate;
  }

  function onSelect(item as MenuItem) as Void {
    _item = item;
    var id = item.getId() as String;

    if (id instanceof String && item instanceof ToggleMenuItem) {
      $.StorageSetValue(id as String, item.isEnabled());
      // item.setSubLabel($.subMenuToggleMenuItem(id as String));
      return;
    }

    // Numeric input
    var prompt = item.getLabel();
    var value = $.getStorageValue(id as String, 0) as Numeric;
    var view = $.getNumericInputView(prompt, value);
    view.setOnAccept(self, :onAcceptNumericinput);
    view.setOnKeypressed(self, :onNumericinput);

    Toybox.WatchUi.pushView(
      view,
      new $.NumericInputDelegate(view),
      WatchUi.SLIDE_RIGHT
    );
  }

  function onAcceptNumericinput(value as Numeric, subLabel as String) as Void {
    try {
      if (_item != null) {
        var storageKey = _item.getId() as String;

        Storage.setValue(storageKey, value);
        (_item as MenuItem).setSubLabel(subLabel);
      }
    } catch (ex) {
      ex.printStackTrace();
    }
  }

  function onNumericinput(
    editData as Array<Char>,
    cursorPos as Number,
    insert as Boolean,
    negative as Boolean,
    opt as NumericOptions
  ) as Void {
    // Hack to refresh screen
    WatchUi.popView(WatchUi.SLIDE_IMMEDIATE);
    var view = new $.NumericInputView("", 0);
    view.processOptions(opt);
    view.setEditData(editData, cursorPos, insert, negative);
    view.setOnAccept(self, :onAcceptNumericinput);
    view.setOnKeypressed(self, :onNumericinput);

    Toybox.WatchUi.pushView(
      view,
      new $.NumericInputDelegate(view),
      WatchUi.SLIDE_IMMEDIATE
    );
  }

  //! Handle the back key being pressed

  function onBack() as Void {
    WatchUi.popView(WatchUi.SLIDE_DOWN);
  }

  //! Handle the done item being selected

  function onDone() as Void {
    WatchUi.popView(WatchUi.SLIDE_DOWN);
  }

  // --

  function onSelectedSelection(
    storageKey as String,
    value as Application.PropertyValueType
  ) as Void {
    Storage.setValue(storageKey, value);
  }
}

function getStorageNumberAsString(key as String) as String {
  return (getStorageValue(key, 0) as Number).format("%0d");
}

function getStorageFloatAsString(key as String) as String {
  return (getStorageValue(key, 0) as Float).format("%.1f");
}
