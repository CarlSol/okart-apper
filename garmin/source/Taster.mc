import Toybox.Lang;
import Toybox.WatchUi;

// Knappene, og fingeren på skjermen. Under løpet gjør ikke skjermen noe: en regndråpe eller en jakkeerme skal ikke kunne ødelegge løpet.
// Bare i «Se på kartet» kan fingeren flytte på kartet, og der finnes det ikke noe som kan gå galt.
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
        } else if (k == WatchUi.KEY_MENU) {
            _app.knapp(K_LANG);
        }
        return true; // også de andre, så klokka ikke gjør noe av seg selv
    }

    function onSwipe(e as WatchUi.SwipeEvent) as Boolean {
        if (_app.fingerAv()) {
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
        if (_app.skjerm == S_SE) { // tegnene i kanten står ved knappene de hører til, og virker også med fingeren
            var c = e.getCoordinates();
            var b = _app.bredde;
            if (c[1] > b * 0.875) {
                _app.knapp(K_START);
            } else if (c[0] < b * 0.27 && c[1] > b * 0.36) {
                _app.knapp(c[1] < b * 0.61 ? K_OPP : K_NED);
            } else if (c[0] > b * 0.75 && c[1] > b * 0.6) {
                _app.knapp(K_TILBAKE);
            }
            return true;
        }
        if (_app.fingerAv() || _app.skjerm == S_BEKREFT) { // det som ikke kan gjøres om, krever knappen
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

    function onDrag(e as WatchUi.DragEvent) as Boolean {
        var c = e.getCoordinates();
        _app.dra(e.getType(), c[0], c[1]);
        return true;
    }

    function onHold(e as WatchUi.ClickEvent) as Boolean {
        return true;
    }
}
