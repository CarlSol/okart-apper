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
    var knekk as Array<Array<Float>?>; // punktene streken til hvert sted går gjennom, [x, y, …] i meter, eller null når den er rett. Bare til tegning: aldri i reglene for når en post er tatt
    var knekker as Boolean; // har løypa noen knekk?
    var poeng as Array<Number>?; // i postplukk, når postene har ulike poeng
    private var _lengde as Array<Float>; // meter på strekket til hvert sted, slik nettsiden regner. 0 når det er luftlinja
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
        return Knekk.sjekk(d) ? PAKKE_OK : PAKKE_FEIL;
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
        knekk = new [n] as Array<Array<Float>?>;
        _lengde = new [n] as Array<Float>;
        for (var i = 0; i < n; i++) {
            _lengde[i] = 0.0;
        }
        var k = d["k"] as Array<Array<Number>>?; // én gang gjennom hver liste: klokka stopper en app som bruker for lang tid
        for (var i = 0; k != null && i < k.size(); i++) {
            knekk[k[i][0]] = Knekk.meter(k[i]);
        }
        k = d["kl"] as Array<Array<Number>>?;
        for (var i = 0; k != null && i < k.size(); i++) {
            _lengde[k[i][0]] = k[i][1].toFloat();
        }
        knekker = d["k"] != null;
        poeng = d["po"] as Array<Number>?;
    }

    //! Hvor langt strekket fram til sted i er: luftlinja, men gjennom passeringsstedet når streken knekker dit
    function langt(i as Number) as Float {
        return _lengde[i] > 0.0 ? _lengde[i] : Regning.avstand(x[i - 1], y[i - 1], x[i], y[i]);
    }
}

const KNEKK_STREKK = 8; // punkter på et strekk
const KNEKK_ALLE = 200; // og i hele løypa
const POENG_MEST = 999;

//! Feltene k, kl og po: knekte streker, lengden på dem, og poeng i postplukk. Se «Knekte streker og poeng» i felles/pakke/format.md
module Knekk {
    //! Henger feltene sammen? Ellers skal klokka si nei: en rett strek der arket har en knekk, kan gå gjennom noe farlig
    function sjekk(d as Dictionary) as Boolean {
        var n = (d["p"] as Array).size();
        var rekke = d["rekke"] == 1;
        return (d["k"] == null || rekke && knekkene(d["k"], n, d["s"])) && (d["kl"] == null || rekke && lengdene(d["kl"], n)) && (d["po"] == null || !rekke && poengene(d["po"], d["p"] as Array));
    }

    function knekkene(v as Object?, n as Number, s as Object?) as Boolean {
        if (!(v instanceof Array) || !(s instanceof Array) || s.size() != 2 || !helt(s[0], 0, 10000000) || !helt(s[1], 0, 10000000)) {
            return false;
        }
        var forrige = 0;
        var alle = 0;
        for (var i = 0; i < v.size(); i++) {
            var q = v[i];
            if (!(q instanceof Array) || q.size() < 3 || q.size() % 2 == 0 || q.size() > 1 + 2 * KNEKK_STREKK || !helt(q[0], forrige + 1, n - 1)) {
                return false;
            }
            for (var j = 1; j < q.size(); j++) {
                if (!helt(q[j], 0, s[(j - 1) % 2] as Number)) {
                    return false;
                }
            }
            forrige = q[0] as Number;
            alle += q.size() / 2;
        }
        return alle <= KNEKK_ALLE;
    }

    function lengdene(v as Object?, n as Number) as Boolean {
        if (!(v instanceof Array)) {
            return false;
        }
        var forrige = 0;
        for (var i = 0; i < v.size(); i++) {
            var q = v[i];
            if (!(q instanceof Array) || q.size() != 2 || !helt(q[0], forrige + 1, n - 1) || !helt(q[1], 1, 1000000)) {
                return false;
            }
            forrige = q[0] as Number;
        }
        return true;
    }

    function poengene(v as Object?, p as Array) as Boolean {
        if (!(v instanceof Array) || v.size() != p.size()) {
            return false;
        }
        for (var i = 0; i < v.size(); i++) {
            var post = (p[i] as Array)[0] == SLAG_POST;
            if (!helt(v[i], post ? 1 : 0, post ? POENG_MEST : 0)) {
                return false;
            }
        }
        return true;
    }

    function helt(v as Object?, fra as Number, til as Number) as Boolean {
        return v instanceof Number && v >= fra && v <= til;
    }

    //! Linjen i k for strekket fram til sted i: [i, x, y, …] i desimeter, eller null
    function punkter(d as Dictionary, i as Number) as Array<Number>? {
        var k = d["k"] as Array<Array<Number>>?;
        for (var j = 0; k != null && j < k.size(); j++) {
            if (k[j][0] == i) {
                return k[j];
            }
        }
        return null;
    }

    //! De samme punktene i meter, uten nummeret
    function meter(k as Array<Number>) as Array<Float> {
        var ut = new [k.size() - 1] as Array<Float>;
        for (var j = 1; j < k.size(); j++) {
            ut[j - 1] = k[j] / 10.0;
        }
        return ut;
    }

    //! «1 og 3», «1, 3 og 5» eller «6 av strekkene». Tom tekst når ingen strek knekker
    function hvilke(d as Dictionary) as String {
        var k = d["k"] as Array<Array<Number>>?;
        var n = k == null ? 0 : k.size();
        if (k == null || n == 0) {
            return "";
        }
        var p = d["p"] as Array<Array>;
        var ut = "";
        for (var j = 0; j < n && n <= 5; j++) {
            ut += (j == 0 ? "" : (j == n - 1 ? " og " : ", ")) + (p[k[j][0]][0] == SLAG_MAAL ? "mål" : k[j][0].toString());
        }
        return "Streken " + (n <= 5 ? "til " + ut : "på " + n.toString() + " strekk") + " knekker. Følg streken på kartet.";
    }
}
