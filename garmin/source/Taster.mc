import Toybox.Lang;
import Toybox.WatchUi;

// Knappene, og fingeren på skjermen. Under løpet gjør ikke skjermen noe: en regndråpe eller en jakkeerme skal ikke kunne ødelegge løpet.
class Taster extends WatchUi.InputDelegate {
    private var _app as Klokke;

    function initialize(app as Klokke) {
        InputDelegate.initialize();
        _app = app;
    }

    function onKey(e as WatchUi.KeyEvent) as Boolean {
        var k = e.getKey();
        if (k == WatchUi.KEY_ENTER || k == WatchUi.KEY_START) {
            _app.knapp(K_START);
        } else if (k == WatchUi.KEY_ESC || k == WatchUi.KEY_LAP) {
            _app.knapp(K_TILBAKE);
        } else if (k == WatchUi.KEY_UP) {
            _app.knapp(K_OPP);
        } else if (k == WatchUi.KEY_DOWN) {
            _app.knapp(K_NED);
        }
        return true; // også de andre, så klokka ikke gjør noe av seg selv
    }

    function onSwipe(e as WatchUi.SwipeEvent) as Boolean {
        if (_app.iGang()) {
            return true;
        }
        var r = e.getDirection();
        if (r == WatchUi.SWIPE_UP) {
            _app.knapp(K_NED);
        } else if (r == WatchUi.SWIPE_DOWN) {
            _app.knapp(K_OPP);
        } else if (r == WatchUi.SWIPE_RIGHT) {
            _app.knapp(K_TILBAKE);
        }
        return true;
    }

    function onTap(e as WatchUi.ClickEvent) as Boolean {
        if (_app.iGang() || _app.skjerm == S_BEKREFT) { // det som ikke kan gjøres om, krever knappen
            return true;
        }
        var y = e.getCoordinates()[1];
        var valg = _app.valg;
        if (valg != null && y < _app.bredde * 0.31) { // linjen over eller under den valgte
            if (_app.nr > 0) {
                _app.knapp(K_OPP);
            }
        } else if (valg != null && y > _app.bredde * 0.53) {
            if (_app.nr < valg.size() - 1) {
                _app.knapp(K_NED);
            }
        } else {
            _app.knapp(K_START);
        }
        return true;
    }

    function onHold(e as WatchUi.ClickEvent) as Boolean {
        return true;
    }
}
