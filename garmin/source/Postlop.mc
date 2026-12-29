import Toybox.Lang;
import Toybox.Math;

// Når en post er tatt. De samme reglene som «Løp uten postskjermer» på telefonen, prøvd mot den samme fasiten (felles/fasit).
// Her er det ingen skjerm, GPS eller lagring, så reglene kan prøves på en PC uten Garmins program. Se garmin/les-meg.md.
//
// Steder og avstander er meter, og alltid Float. Tider er hele millisekunder fra start, og alltid Number.
// På klokka er 5 / 2 lik 2, for begge er hele tall. Derfor blir alle meterne i Regler gjort om til Float.

//! Det som kan skje, først i hvert svar fra Postlop.maaling
enum {
    HENDT_POST = 1,
    HENDT_MAAL = 2,
    HENDT_ANNEN = 3, // ved en post som ikke er den neste
    HENDT_HULL = 4 // GPS-en har vært borte. Meldes ved den første målingen etterpå
}

//! Slik ble posten tatt
enum {
    TATT_IKKE = 0,
    TATT_GPS = 1,
    TATT_KNAPP = 2,
    TATT_HOPPET = 3 // løperen ga opp å finne den
}

//! Hva Naer sier om en måling
enum {
    MAALING_OK = 0,
    MAALING_HULL = 1, // brukt, men vi begynte på nytt etter et hull
    MAALING_GROV = 2,
    MAALING_GAMMEL = 3,
    MAALING_HOPP = 4 // for langt unna til å være sant
}

//! Er det grunn til å spørre en gang til før «Jeg er ved posten» gjelder?
enum {
    TVIL_NEI = 0,
    TVIL_UTEN = 1, // klokka vet ikke hvor den er
    TVIL_LANGT = 2 // klokka mener løperen er et annet sted
}

const INGEN_POST = -1;

module Regning {
    function avstand(ax as Float, ay as Float, bx as Float, by as Float) as Float {
        var dx = bx - ax;
        var dy = by - ay;
        return Math.sqrt(dx * dx + dy * dy).toFloat();
    }

    //! Plassene i v fra den minste verdien til den største, og like i den rekkefølgen de står. Å sette inn én og én tok så lang tid med 60 poster at klokka kunne stoppe appen
    function sortert(v as Array<Numeric>) as Array<Number> {
        var n = v.size();
        var fra = new [n] as Array<Number>;
        for (var i = 0; i < n; i++) {
            fra[i] = i;
        }
        for (var bit = 1; bit < n; bit *= 2) { // to og to sorterte biter flettes, og bitene blir dobbelt så lange for hver runde
            var til = new [n] as Array<Number>;
            for (var a = 0; a < n; a += 2 * bit) {
                var i = a;
                var midt = a + bit < n ? a + bit : n;
                var k = midt;
                var slutt = midt + bit < n ? midt + bit : n;
                for (var o = a; o < slutt; o++) {
                    if (k >= slutt || i < midt && v[fra[i]] <= v[fra[k]]) {
                        til[o] = fra[i];
                        i++;
                    } else {
                        til[o] = fra[k];
                        k++;
                    }
                }
            }
            fra = til;
        }
        return fra;
    }

    //! Hvor stor del av streken fra a til b som ligger i sirkelen med radius r rundt c, 0 til 1
    function delInne(ax as Float, ay as Float, bx as Float, by as Float, cx as Float, cy as Float, r as Float) as Float {
        var dx = bx - ax;
        var dy = by - ay;
        var fx = ax - cx;
        var fy = ay - cy;
        var a = dx * dx + dy * dy;
        var b = fx * dx + fy * dy;
        var c = fx * fx + fy * fy - r * r;
        if (a < 0.000000001) {
            return c <= 0.0 ? 1.0 : 0.0;
        }
        var d = b * b - a * c;
        if (d <= 0.0) {
            return 0.0;
        }
        var s = Math.sqrt(d).toFloat();
        var fra = (-b - s) / a;
        var til = (-b + s) / a;
        if (fra < 0.0) {
            fra = 0.0;
        }
        if (til > 1.0) {
            til = 1.0;
        }
        return til > fra ? til - fra : 0.0;
    }

    //! «4:07» eller «1:02:33»
    function klokke(ms as Number) as String {
        var s = ms < 0 ? 0 : ms / 1000;
        var t = s / 3600;
        var m = (s / 60) % 60;
        var slutt = ":" + (s % 60).format("%02d");
        return t > 0 ? t.toString() + ":" + m.format("%02d") + slutt : m.toString() + slutt;
    }
}

//! Tallene fra pakken. Klokka har ingen egne, så reglene kan endres uten en ny app. Hva de betyr, står i felles/fasit/les-meg.md.
class Regler {
    var ring as Float;
    var vid as Float;
    var bra as Float;
    var darlig as Float;
    var grov as Float;
    var inner as Float;
    var kort as Float;
    var lenge as Float;
    var minst as Float;
    var fart as Float;
    var slark as Float;
    var uten as Float;
    var ute as Float;
    var vindu as Float;
    var vinduMs as Number;
    var hoppMs as Number;
    var hullMs as Number;

    function initialize(r as Dictionary) {
        ring = tall(r, "ring");
        vid = tall(r, "vid");
        bra = tall(r, "bra");
        darlig = tall(r, "darlig");
        grov = tall(r, "grov");
        inner = tall(r, "inner");
        kort = tall(r, "kort");
        lenge = tall(r, "lenge");
        minst = tall(r, "minst");
        fart = tall(r, "fart");
        slark = tall(r, "slark");
        uten = tall(r, "uten");
        ute = tall(r, "ute");
        vindu = tall(r, "vindu");
        vinduMs = (vindu * 1000).toNumber();
        hoppMs = (tall(r, "hopp") * 1000).toNumber();
        hullMs = (tall(r, "hull") * 1000).toNumber();
    }

    private function tall(r as Dictionary, navn as String) as Float {
        return (r[navn] as Numeric).toFloat();
    }

    //! Den største ringen en post kan få. Lar oss hoppe over poster langt unna uten å regne ut ringen
    function storst() as Float {
        var r = vid > ring ? vid : ring;
        return r > minst ? r : minst;
    }
}

//! En kort rad med målinger, den eldste først. Plassen er satt av på forhånd, så minnet er det samme hele løpet.
class Spor {
    var x as Array<Float>;
    var y as Array<Float>;
    var feil as Array<Float>;
    var tid as Array<Number>;
    var antall as Number = 0;
    private var _plass as Number;

    function initialize(plass as Number) {
        _plass = plass;
        x = new [plass] as Array<Float>;
        y = new [plass] as Array<Float>;
        feil = new [plass] as Array<Float>;
        tid = new [plass] as Array<Number>;
    }

    function tom() as Void {
        antall = 0;
    }

    function legg(px as Float, py as Float, pfeil as Float, ptid as Number) as Void {
        if (antall == _plass) {
            glem(1); // skjer bare når målingene kommer oftere enn to ganger i sekundet. Den første blir, for den sier når det begynte
        }
        x[antall] = px;
        y[antall] = py;
        feil[antall] = pfeil;
        tid[antall] = ptid;
        antall++;
    }

    function glem(nr as Number) as Void {
        antall--;
        for (var i = nr; i < antall; i++) {
            x[i] = x[i + 1];
            y[i] = y[i + 1];
            feil[i] = feil[i + 1];
            tid[i] = tid[i + 1];
        }
    }
}

//! Målingene vi tror på, de siste sekundene. Et enkelt vilt punkt kommer aldri inn.
class Naer {
    private var _r as Regler;
    private var _trodd as Spor;
    private var _tvil as Spor; // et nytt sted som ikke har holdt seg lenge nok ennå
    private var _ring as Float;
    private var _x0 as Float = 0.0; // firkanten målingene ligger i
    private var _y0 as Float = 0.0;
    private var _x1 as Float = 0.0;
    private var _y1 as Float = 0.0;

    function initialize(regler as Regler) {
        _r = regler;
        var lengst = regler.vinduMs > regler.hoppMs ? regler.vinduMs : regler.hoppMs;
        _trodd = new Spor(lengst / 500);
        _tvil = new Spor(lengst / 500);
        _ring = regler.ring;
    }

    //! Tiden til den siste målingen vi trodde på, eller -1
    function sist() as Number {
        return _trodd.antall > 0 ? _trodd.tid[_trodd.antall - 1] : -1;
    }

    //! Tar imot en måling, og svarer med en av MAALING-ene
    function legg(x as Float, y as Float, feil as Float, tid as Number) as Number {
        if (feil > _r.grov) {
            return MAALING_GROV;
        }
        var svar = MAALING_OK;
        var p = _trodd;
        if (p.antall > 0) {
            var s = p.antall - 1;
            var ms = tid - p.tid[s];
            if (ms <= 0) {
                return MAALING_GAMMEL;
            }
            var v = _tvil;
            var sek = ms / 1000.0;
            // Fortere enn dette flytter ingen seg. Mens vi er i tvil, må målingen være nærmere det vi trodde før
            var lov = v.antall > 0 ? 2.0 * _r.slark + _r.fart / 2.0 * sek : _r.slark + _r.fart * sek;
            if (Regning.avstand(x, y, p.x[s], p.y[s]) > lov) {
                if (p.antall < 3) { // helt i starten vet vi ikke hvilken av dem som er riktig, så vi begynner på nytt
                    p.tom();
                    ta(x, y, feil, tid);
                    return MAALING_OK;
                }
                var h = v.antall - 1;
                if (h < 0 || Regning.avstand(x, y, v.x[h], v.y[h]) > _r.slark + _r.fart * ((tid - v.tid[h]) / 1000.0)) {
                    v.tom();
                    v.legg(x, y, feil, tid);
                    return MAALING_HOPP;
                }
                v.legg(x, y, feil, tid);
                if (tid - v.tid[0] < _r.hoppMs || v.antall < 3) {
                    return MAALING_HOPP;
                }
                _trodd = v; // det nye stedet har holdt seg, så det var det gamle som var feil
                _tvil = p;
                _tvil.tom();
                oppdater();
                return MAALING_OK;
            }
            if (ms > _r.hullMs) {
                p.tom();
                svar = MAALING_HULL;
            }
        }
        _tvil.tom();
        ta(x, y, feil, tid);
        return svar;
    }

    private function ta(x as Float, y as Float, feil as Float, tid as Number) as Void {
        var p = _trodd;
        p.legg(x, y, feil, tid);
        while (p.antall > 2 && tid - p.tid[1] > _r.vinduMs) {
            p.glem(0);
        }
        oppdater();
    }

    //! Regner ut det som er likt for alle postene, én gang per måling
    private function oppdater() as Void {
        var p = _trodd;
        _x0 = p.x[0];
        _y0 = p.y[0];
        _x1 = _x0;
        _y1 = _y0;
        for (var i = 1; i < p.antall; i++) {
            var x = p.x[i];
            var y = p.y[i];
            if (x < _x0) {
                _x0 = x;
            } else if (x > _x1) {
                _x1 = x;
            }
            if (y < _y0) {
                _y0 = y;
            } else if (y > _y1) {
                _y1 = y;
            }
        }
        var u = (midten() - _r.bra) / (_r.darlig - _r.bra);
        if (u < 0.0) {
            u = 0.0;
        } else if (u > 1.0) {
            u = 1.0;
        }
        _ring = _r.ring + u * (_r.vid - _r.ring);
    }

    //! Den midterste av de fem siste feilene. Vi teller i stedet for å sortere, så ingenting må kopieres
    private function midten() as Float {
        var f = _trodd.feil;
        var til = _trodd.antall;
        var fra = til > 5 ? til - 5 : 0;
        var plass = (til - fra) / 2;
        for (var i = fra; i < til; i++) {
            var under = 0;
            var like = 0;
            for (var k = fra; k < til; k++) {
                if (f[k] < f[i]) {
                    under++;
                } else if (f[k] == f[i]) {
                    like++;
                }
            }
            if (under <= plass && plass < under + like) {
                return f[i];
            }
        }
        return 0.0;
    }

    //! Radien rundt en post nå. tak er halve veien til den nærmeste andre posten, så to poster aldri kan forveksles
    function ring(tak as Float) as Float {
        var r = _ring < tak ? _ring : tak;
        return r > _r.minst ? r : _r.minst;
    }

    //! Kan noe av sporet være nærmere (cx, cy) enn r? Et raskt nei til de fleste postene, så klokka rekker et postplukk med mange poster
    function kanVaere(cx as Float, cy as Float, r as Float) as Boolean {
        return _trodd.antall > 0 && cx >= _x0 - r && cx <= _x1 + r && cy >= _y0 - r && cy <= _y1 + r;
    }

    //! Har løperen vært ved (cx, cy) etter tiden fra? Svaret må være det samme om vi tar bort hvilken som helst enkelt måling, så ett vilt punkt ikke avgjør noe
    function vedden(cx as Float, cy as Float, tak as Float, fra as Number) as Boolean {
        var p = _trodd;
        var n = p.antall;
        var stor = ring(tak);
        if (n == 0 || Regning.avstand(p.x[n - 1], p.y[n - 1], cx, cy) > stor + _r.fart * _r.vindu) {
            return false;
        }
        var liten = stor * _r.inner;
        var naer = 0.0; // sekunder nær posten
        var inne = 0.0; // sekunder i ringen
        for (var b = 1; b < n; b++) {
            var a = b - 1;
            var ms = p.tid[b] - p.tid[a];
            if (p.tid[a] < fra || ms > _r.hullMs) {
                continue;
            }
            var del = Regning.delInne(p.x[a], p.y[a], p.x[b], p.y[b], cx, cy, stor);
            if (del > 0.0) { // ellers er den heller ikke inne i den lille
                inne += ms / 1000.0 * del;
                naer += ms / 1000.0 * Regning.delInne(p.x[a], p.y[a], p.x[b], p.y[b], cx, cy, liten);
            }
        }
        if (naer < _r.kort && inne < _r.lenge) {
            return false;
        }
        for (var i = 0; i < n; i++) {
            if (!inneUten(i, cx, cy, stor * _r.uten, fra)) {
                return false;
            }
        }
        return true;
    }

    //! Er noe av sporet i sirkelen når måling nr ikke finnes? Leter fra den nyeste, for der er det nesten alltid
    private function inneUten(nr as Number, cx as Float, cy as Float, r as Float, fra as Number) as Boolean {
        var p = _trodd;
        var b = -1;
        for (var a = p.antall - 1; a >= 0; a--) {
            if (a == nr) {
                continue;
            }
            if (p.tid[a] < fra) {
                return false;
            }
            if (b >= 0 && p.tid[b] - p.tid[a] <= _r.hullMs && Regning.delInne(p.x[a], p.y[a], p.x[b], p.y[b], cx, cy, r) > 0.0) {
                return true;
            }
            b = a;
        }
        return false;
    }
}

//! Ett løp på en løype. Tar imot målinger og knappetrykk, og svarer med det som skjedde.
class Postlop {
    var maate as Array<Number>; // en av TATT-ene for hver post, og de tre neste hører til
    var tid as Array<Number>; // da den ble tatt
    var avstand as Array<Number>; // meter fra posten, slik klokka så det. -1 når den ikke visste
    var feil as Array<Number>; // meter, slik klokka meldte den. -1 når den ikke visste
    var start as Number?;
    var slutt as Number?;
    var hull as Array<Number>; // [fra, til, fra, til, …]
    var hjelp as Array<Number>; // når løperen brukte «Her er jeg». Settes av skjermen, og står i resultatet
    var vei as Array<Number>; // og når hun fikk vist veien tilbake
    var meter as Boolean = false; // hun har sett hvor langt det var til posten
    private var _p as Pakke;
    private var _r as Regler;
    private var _naer as Naer;
    private var _tak as Array<Float>; // -1 til den trengs. Å regne ut alle på en gang kan ta for lang tid på en liten klokke
    private var _sagt as Number = INGEN_POST; // posten vi sist sa fra om
    private var _fra as Number = 0; // da forrige post ble tatt. Det løperen gjorde før, teller ikke for den neste

    function initialize(pakke as Pakke) {
        _p = pakke;
        _r = pakke.regler;
        _naer = new Naer(pakke.regler);
        var n = pakke.slag.size();
        maate = fyll(n, TATT_IKKE);
        tid = fyll(n, 0);
        avstand = fyll(n, -1);
        feil = fyll(n, -1);
        hull = [] as Array<Number>;
        hjelp = [] as Array<Number>;
        vei = [] as Array<Number>;
        _tak = new [n] as Array<Float>;
        for (var i = 0; i < n; i++) {
            _tak[i] = -1.0;
        }
    }

    private function fyll(n as Number, verdi as Number) as Array<Number> {
        var a = new [n] as Array<Number>;
        for (var i = 0; i < n; i++) {
            a[i] = verdi;
        }
        return a;
    }

    function begynn(naa as Number) as Void {
        start = naa;
        _fra = naa;
    }

    function avslutt(naa as Number) as Void {
        if (slutt == null) {
            slutt = naa;
        }
    }

    function iGang() as Boolean {
        return start != null && slutt == null;
    }

    //! Er dette en post som ikke er tatt eller hoppet over?
    function igjen(i as Number) as Boolean {
        return _p.slag[i] == SLAG_POST && maate[i] == TATT_IKKE;
    }

    //! Den løperen skal til nå. INGEN_POST i postplukk, der alle som er igjen, er like gode
    function neste() as Number {
        var n = _p.slag.size();
        for (var i = 0; i < n; i++) {
            if (igjen(i)) {
                return _p.rekke ? i : INGEN_POST;
            }
        }
        for (var i = n - 1; i >= 0; i--) {
            if (_p.slag[i] == SLAG_MAAL) {
                return i;
            }
        }
        return INGEN_POST;
    }

    //! Tar imot en måling. Svaret er det som skjedde, som oftest ingenting: [[en av HENDT-ene, hvilken post], …]. Hull har INGEN_POST.
    //! Send høyst en måling i sekundet. Også de dårlige: etter dem er det et hull
    function maaling(x as Float, y as Float, mfeil as Float, naa as Number) as Array<Array<Number>> {
        var ut = [] as Array<Array<Number>>;
        if (!iGang()) {
            return ut;
        }
        var forrige = _naer.sist();
        var svar = _naer.legg(x, y, mfeil, naa);
        if (svar != MAALING_OK && svar != MAALING_HULL) {
            return ut;
        }
        if (svar == MAALING_HULL) {
            hull.add(forrige);
            hull.add(naa);
            ut.add([HENDT_HULL, INGEN_POST]);
        }
        if (_sagt != INGEN_POST && langt(x, y, _sagt) > _naer.ring(tak(_sagt)) * _r.ute) {
            _sagt = INGEN_POST;
        }
        var n = _p.slag.size();
        var maal = neste();
        for (var i = 0; i < n; i++) {
            if ((maal == INGEN_POST ? igjen(i) : i == maal) && ved(i)) {
                ut.add(ta(i, naa, TATT_GPS, [x, y, mfeil]));
                return ut;
            }
        }
        if (_p.rekke && _sagt == INGEN_POST && maal != INGEN_POST) {
            for (var i = 0; i < n; i++) {
                if (!igjen(i) || i == maal || langt(x, y, i) > _r.storst()) {
                    continue;
                }
                if (!samme(i, maal) && langt(x, y, i) <= _naer.ring(tak(i)) && ved(i)) {
                    _sagt = i;
                    ut.add([HENDT_ANNEN, i]);
                    return ut;
                }
            }
        }
        return ut;
    }

    //! Er det grunn til å spørre en gang til før knapp()? p er den siste målingen som [x, y, feil], eller null når den ikke er fersk
    function tviler(i as Number, p as Array<Float>?) as Number {
        if (p == null || p[2] > _r.grov) {
            return TVIL_UTEN;
        }
        return langt(p[0], p[1], i) > _r.vid + 1.6 * p[2] ? TVIL_LANGT : TVIL_NEI; // 1,6 ganger feilen er der løperen nesten helt sikkert er
    }

    //! «Jeg er ved posten». Gjelder alltid, og merkes i resultatet med hvor langt unna klokka mente løperen var
    function knapp(i as Number, naa as Number, p as Array<Float>?) as Array<Number> {
        return ta(i, naa, TATT_KNAPP, p);
    }

    //! Posten som ble tatt sist, når det var med knappen. Bare den kan angres: en post GPS-en så, har løperen vært ved
    function kanAngre() as Number {
        var sist = INGEN_POST;
        for (var i = 0; i < maate.size(); i++) {
            if (tatt(i) && (sist == INGEN_POST || tid[i] >= tid[sist])) {
                sist = i;
            }
        }
        return sist != INGEN_POST && iGang() && maate[sist] == TATT_KNAPP ? sist : INGEN_POST;
    }

    //! Posten er ikke tatt likevel, og løperen skal til den igjen
    function angre(i as Number) as Void {
        maate[i] = TATT_IKKE;
        tid[i] = 0;
        avstand[i] = -1;
        feil[i] = -1;
        _sagt = INGEN_POST;
        finnFra();
    }

    //! Løperen gir opp å finne posten som er den neste
    function hoppOver(i as Number, naa as Number) as Void {
        maate[i] = TATT_HOPPET;
        tid[i] = naa;
        _sagt = INGEN_POST;
    }

    private function ta(i as Number, naa as Number, hvordan as Number, p as Array<Float>?) as Array<Number> {
        maate[i] = hvordan;
        tid[i] = naa;
        if (p != null) {
            avstand[i] = (langt(p[0], p[1], i) + 0.5).toNumber();
            feil[i] = (p[2] + 0.5).toNumber();
        }
        _sagt = i;
        _fra = naa;
        if (_p.slag[i] != SLAG_MAAL) {
            return [HENDT_POST, i];
        }
        slutt = naa;
        return [HENDT_MAAL, i];
    }

    private function langt(x as Float, y as Float, i as Number) as Float {
        return Regning.avstand(x, y, _p.x[i], _p.y[i]);
    }

    private function ved(i as Number) as Boolean {
        return _naer.kanVaere(_p.x[i], _p.y[i], _r.storst()) && _naer.vedden(_p.x[i], _p.y[i], tak(i), _fra);
    }

    //! Halve veien til den nærmeste andre posten. Starten teller ikke, og heller ikke en post som er satt opp to ganger på samme sted
    private function tak(i as Number) as Float {
        if (_tak[i] < 0.0) {
            var minst = 4000000000000.0; // avstanden ganget med seg selv. Med mange poster tett sammen regnes alle ut i det samme draget, så dette skal være raskt
            var x = _p.x;
            var y = _p.y;
            var her = x[i];
            var der = y[i];
            for (var k = 0; k < _tak.size(); k++) {
                var dx = x[k] - her;
                var dy = y[k] - der;
                var d = dx * dx + dy * dy;
                if (d < minst && k != i && _p.slag[k] != SLAG_START && !samme(i, k)) {
                    minst = d;
                }
            }
            _tak[i] = Math.sqrt(minst).toFloat() / 2.0;
        }
        return _tak[i];
    }

    private function samme(i as Number, k as Number) as Boolean {
        return _p.slag[i] == _p.slag[k] && _p.kode[i] == _p.kode[k] && langt(_p.x[i], _p.y[i], k) <= 5.0;
    }

    // ---------- etterpå, og når appen starter på nytt ----------

    //! Det som må lagres for å fortsette etter at appen har stoppet. Kan legges rett i Storage
    function tilstand() as Array {
        return [start, slutt, maate, tid, avstand, feil, hull, hjelp, vei, meter];
    }

    //! Fortsetter der tilstand() ble lagret. Løypa må være den samme
    function fortsett(t as Array) as Void {
        start = t[0] as Number?;
        slutt = t[1] as Number?;
        maate = t[2] as Array<Number>;
        tid = t[3] as Array<Number>;
        avstand = t[4] as Array<Number>;
        feil = t[5] as Array<Number>;
        hull = t[6] as Array<Number>;
        hjelp = t[7] as Array<Number>;
        if (t.size() > 8) { // de første utgavene hadde ikke denne
            vei = t[8] as Array<Number>;
        }
        if (t.size() > 9) {
            meter = t[9] as Boolean;
        }
        finnFra();
    }

    //! Da den siste posten ble tatt, eller starten
    private function finnFra() as Void {
        var s = start;
        _fra = s == null ? 0 : s;
        for (var i = 0; i < maate.size(); i++) {
            if (tatt(i) && tid[i] > _fra) {
                _fra = tid[i];
            }
        }
    }

    //! Er posten funnet, med GPS eller knapp?
    function tatt(i as Number) as Boolean {
        return maate[i] == TATT_GPS || maate[i] == TATT_KNAPP;
    }

    //! Én rad per post, og målet hvis løperen kom dit: [i, tiden på strekket, tiden fra start] i millisekunder, eller -1 når posten mangler.
    //! I løypas rekkefølge, eller i den rekkefølgen de ble tatt i et postplukk
    function resultat() as Array<Array<Number>> {
        var ut = [] as Array<Array<Number>>;
        var s = start;
        if (s == null) {
            return ut;
        }
        var forrige = s;
        var rad = [] as Array<Number>;
        var naar = [] as Array<Number>; // det de sorteres etter. De som ikke er tatt, kommer sist, i løypas rekkefølge
        for (var k = 0; k < maate.size(); k++) {
            if (_p.slag[k] == SLAG_START || (_p.slag[k] == SLAG_MAAL && !tatt(k))) {
                continue;
            }
            rad.add(k);
            naar.add(maate[k] == TATT_IKKE ? 2147483647 : tid[k]);
        }
        if (!_p.rekke) {
            var plass = Regning.sortert(naar);
            var ny = [] as Array<Number>;
            for (var n = 0; n < plass.size(); n++) {
                ny.add(rad[plass[n]]);
            }
            rad = ny;
        }
        for (var n = 0; n < rad.size(); n++) {
            var i = rad[n];
            if (tatt(i)) {
                ut.add([i, tid[i] - forrige, tid[i] - s]);
                forrige = tid[i];
            } else {
                ut.add([i, -1, -1]);
            }
        }
        return ut;
    }
}
