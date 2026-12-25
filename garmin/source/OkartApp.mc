import Toybox.Application;
import Toybox.Lang;
import Toybox.System;
import Toybox.Timer;
import Toybox.WatchUi;

class OkartApp extends Application.AppBase {
    private var _klokke as Klokke? = null;
    private var _timer as Timer.Timer = new Timer.Timer();

    function initialize() {
        AppBase.initialize();
    }

    function getInitialView() as [Views] or [Views, InputDelegates] {
        var s = System.getDeviceSettings();
        var k = new Klokke(s.screenWidth, s.requiresBurnInProtection);
        _klokke = k;
        _timer.start(method(:tikk), Tid.steg(), true);
        return [new Skjerm(k), new Taster(k)];
    }

    function klokke() as Klokke {
        return _klokke as Klokke;
    }

    function tikk() as Void {
        var k = _klokke;
        if (k != null) {
            k.tikk();
            Prove.tikk(k);
        }
    }

    function onStop(state as Dictionary?) as Void {
        var k = _klokke;
        if (k != null) {
            k.avslutt();
        }
    }
}
