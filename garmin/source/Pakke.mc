import Toybox.Lang;

// Løypa slik telefonen sender den: JSON som klokka alt har gjort om til en Dictionary. Navnene er korte, for hvert ord koster minne:
//   v      utgaven av formatet         id, u  hvilken pakke det er, og utgaven av den       rekke  1 = riktig rekkefølge, 0 = postplukk
//   p      én per post: [slag, kode, x, y, tekst, symboler]. x og y er desimeter fra hjørnet av utsnittet, og y går nedover
//   g      tolv tall fra GPS til plass, se Plass.mc                                          r      tallene i reglene, se Regler
//   se, her   0 når løypeleggeren har slått av «Se på kartet» eller «Her er jeg». «Vis veien tilbake» kan aldri slås av
//   navn, kart, km, s, rute, b, f, fe, synfart, pass, om   det skjermene viser. Hent dem fra ordboken når de trengs, så de ikke tar plass under løpet

//! Hva slags sted det er. Tallene er de samme som i pakken
enum {
    SLAG_START = 0,
    SLAG_POST = 1,
    SLAG_MAAL = 2
}

//! Svaret fra Pakke.sjekk
enum {
    PAKKE_OK = 0,
    PAKKE_NY = 1, // laget for en nyere app. Løperen må oppdatere O-kart på klokka
    PAKKE_FEIL = 2 // ikke en løype, eller ikke hel. Løperen må sende den på nytt
}

//! Det løpet trenger fra pakken. Resten av ordboken kan slippes når denne er laget.
class Pakke {
    var id as String;
    var rekke as Boolean;
    var slag as Array<Number>;
    var kode as Array<Number>;
    var x as Array<Float>; // meter
    var y as Array<Float>;
    var gps as Array; // til Plass.sted
    var regler as Regler;
    var seKart as Boolean; // «Se på kartet» er lov i denne løypa
    var seMeg as Boolean; // og «Her er jeg»

    //! Kan klokka bruke dette? Kall den alltid først, for initialize stopper appen hvis noe mangler
    static function sjekk(d as Object?) as Number {
        if (!(d instanceof Dictionary) || !(d["v"] instanceof Number)) {
            return PAKKE_FEIL;
        }
        if ((d["v"] as Number) > 1) {
            return PAKKE_NY;
        }
        var p = d["p"];
        var g = d["g"];
        var r = d["r"];
        if (!(p instanceof Array) || p.size() < 2 || !tallene(g, 12) || !(r instanceof Dictionary) || !(d["id"] instanceof String) || !(d["rekke"] instanceof Number)) {
            return PAKKE_FEIL;
        }
        for (var i = 0; i < p.size(); i++) {
            if (!tallene(p[i], 4)) {
                return PAKKE_FEIL;
            }
        }
        var navn = ["ring", "vid", "bra", "darlig", "grov", "inner", "kort", "lenge", "minst", "fart", "slark", "uten", "hopp", "hull", "vindu", "ute"];
        for (var i = 0; i < navn.size(); i++) {
            if (!erTall(r[navn[i]])) {
                return PAKKE_FEIL;
            }
        }
        return PAKKE_OK;
    }

    //! Er dette en liste som begynner med så mange tall?
    private static function tallene(a as Object?, antall as Number) as Boolean {
        if (!(a instanceof Array) || a.size() < antall) {
            return false;
        }
        for (var i = 0; i < antall; i++) {
            if (!erTall(a[i])) {
                return false;
            }
        }
        return true;
    }

    private static function erTall(v as Object?) as Boolean {
        return v instanceof Number || v instanceof Float || v instanceof Double || v instanceof Long;
    }

    //! Den som lager løypa, kan slå av hjelp. Bare tallet 0 slår av. Mangler feltet, er pakken laget før det fantes, og da er alt lov
    private function lov(d as Dictionary, navn as String) as Boolean {
        var v = d[navn];
        return !(v instanceof Number) || v != 0;
    }

    function initialize(d as Dictionary) {
        seKart = lov(d, "se");
        seMeg = lov(d, "her");
        id = d["id"] as String;
        rekke = (d["rekke"] as Number) == 1;
        gps = d["g"] as Array;
        regler = new Regler(d["r"] as Dictionary);
        var p = d["p"] as Array;
        var n = p.size();
        slag = new [n] as Array<Number>;
        kode = new [n] as Array<Number>;
        x = new [n] as Array<Float>;
        y = new [n] as Array<Float>;
        for (var i = 0; i < n; i++) {
            var q = p[i] as Array;
            slag[i] = (q[0] as Numeric).toNumber();
            kode[i] = (q[1] as Numeric).toNumber();
            x[i] = (q[2] as Numeric).toFloat() / 10.0;
            y[i] = (q[3] as Numeric).toFloat() / 10.0;
        }
    }
}
