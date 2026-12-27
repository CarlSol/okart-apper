import Toybox.Lang;

// Når varselet ved en post skal gå videre, og når det skal slutte. Ingen lyd eller GPS her, så det kan prøves på en PC.
//
// Varselet kommer i korte biter, og klokka får én bit om gangen. Garmin sier ikke om et nytt mønster tar over for det som går, eller må vente.
// Med korte biter er det likt: det som er igjen når løperen er på vei bort, er høyst én bit.

const VARSEL_METER = 15.0; // så langt fra stedet der varselet begynte, skal det være helt ferdig
const STAAR_METER = 8.0; // GPS-en vandrer litt også når løperen står stille
const STAAR_FART = 1.5; // meter i sekundet

module Postvarsel {
    //! Er en bit til ferdig før løperen er for langt unna? borte er meter ved den siste målingen, siden er ms etter den, og bit er hvor lenge biten varer
    function videre(borte as Float, fart as Float, siden as Number, bit as Number) as Boolean {
        return borte + fart * ((siden + bit) / 1000.0) <= VARSEL_METER;
    }

    //! Står løperen fortsatt ved posten? Bare da kommer varselet én gang til
    function staar(borte as Float, fart as Float) as Boolean {
        return borte <= STAAR_METER && fart < STAAR_FART;
    }
}

//! Farten nå, av de siste målingene
class Fart {
    private var _x as Array<Float>;
    private var _y as Array<Float>;
    private var _tid as Array<Number>;
    private var _antall as Number = 0;

    function initialize() {
        _x = new [4] as Array<Float>;
        _y = new [4] as Array<Float>;
        _tid = new [4] as Array<Number>;
    }

    function legg(x as Float, y as Float, naa as Number) as Void {
        if (_antall > 0 && naa - _tid[_antall - 1] > 5000) {
            _antall = 0;
        }
        if (_antall == 4) {
            for (var i = 1; i < 4; i++) {
                _x[i - 1] = _x[i];
                _y[i - 1] = _y[i];
                _tid[i - 1] = _tid[i];
            }
            _antall = 3;
        }
        _x[_antall] = x;
        _y[_antall] = y;
        _tid[_antall] = naa;
        _antall++;
    }

    //! Meter i sekundet de siste to til tre sekundene. Vet vi det ikke, regner vi med at løperen løper
    function naa() as Float {
        var s = _antall - 1;
        for (var i = s - 1; i >= 0; i--) {
            var ms = _tid[s] - _tid[i];
            if (ms >= 1900) {
                return Regning.avstand(_x[i], _y[i], _x[s], _y[s]) / (ms / 1000.0);
            }
        }
        return 3.0;
    }
}
