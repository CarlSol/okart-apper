import Toybox.Lang;
import Toybox.Math;

// Der løperen har gått, og veien tilbake langs det. Ingen skjerm, GPS eller lagring her, så det kan prøves på en PC uten Garmins program.
//
// Sporet er en rad med steder, minst ti meter fra hverandre, og det siste er der løperen er. Mens klokka viser veien tilbake, blir raden kortere når løperen
// går tilbake langs den, og lengre når hun går feil. Da er resten av raden alltid en vei hun selv har gått. Klokka tar aldri en snarvei av seg selv: mellom to
// steder som ligger tett på kartet, kan det være et stup. Har løperen vært på samme sted to ganger, kan hun velge å hoppe over runden (runde), etter å ha sett
// på kartet. Det eneste stedet klokka peker rett fram, er der GPS-en har vært borte, og da sier den fra (gjetter).
//
// Steder og avstander er meter, og alltid Float. Tider er hele millisekunder.

const SPOR_DEL = 256; // sporet lagres i så store deler, og bare den som er endret, skrives på nytt
const SPOR_DELER = 16; // 4096 steder er minst fire mil. Blir det fullt, tas annethvert sted bort
const LETES = 60; // så mange steder ser klokka på i hvert søk for hver måling. Forerunner 255 stopper en app som regner for lenge om gangen
const TYNNES = 60;
const SPOR_STEG = 10.0;
const SPOR_NULL = 16384; // plassen er pakket i ett tall: hele meter øst og sør, fra 16 km den ene veien til 16 km den andre
const SPOR_BREDDE = 32768;
const VED_LOYPA = 25.0; // så nær streken er løperen «på løypa»
const FEIL_VEI = 20.0; // så mye lengre må veien tilbake bli før klokka sier fra, og så mye til som GPS-en kan bomme

//! Svaret fra Fotspor.folg
enum {
    VEI_OK = 0,
    VEI_FEIL = 1, // løperen går feil vei
    VEI_SNUDD = 2, // og nå går hun riktig igjen
    VEI_FRAMME = 3
}

//! Hvor veien går, i Fotspor.mot. Ellers er det nummeret på posten
enum {
    MOT_START = -1,
    MOT_LOYPA = -2
}

module Strek {
    //! Så langt på veien fra a til b er stedet nærmest (x, y): 0 er ved a, og 1 er ved b
    function del(x as Float, y as Float, ax as Float, ay as Float, bx as Float, by as Float) as Float {
        var dx = bx - ax;
        var dy = by - ay;
        var l = dx * dx + dy * dy;
        var t = l > 0.0 ? ((x - ax) * dx + (y - ay) * dy) / l : 0.0;
        return t < 0.0 ? 0.0 : (t > 1.0 ? 1.0 : t);
    }

    //! Skal «Samme vei tilbake» stå over «Stien på kartet»? Ja når den er kortest, og når den er høyst en femdel lengre, for der har løperen alt gått
    function sporetForst(spor as Float, sti as Float) as Boolean {
        return spor <= sti * 1.2;
    }

    //! Meter fra (x, y) til streken fra a til b
    function langt(x as Float, y as Float, ax as Float, ay as Float, bx as Float, by as Float) as Float {
        var t = del(x, y, ax, ay, bx, by);
        return Regning.avstand(x, y, ax + t * (bx - ax), ay + t * (by - ay));
    }

    //! Meter fra (px, py) til streken fram til sted i
    function fraStreken(p as Pakke, i as Number, px as Float, py as Float) as Float {
        var ax = p.x[i - 1];
        var ay = p.y[i - 1];
        var k = p.knekk[i];
        var n = k == null ? 0 : k.size();
        var best = 1000000.0;
        for (var j = 0; j <= n; j += 2) {
            var bx = j < n ? (k as Array<Float>)[j] : p.x[i];
            var by = j < n ? (k as Array<Float>)[j + 1] : p.y[i];
            var m = langt(px, py, ax, ay, bx, by);
            best = m < best ? m : best;
            ax = bx;
            ay = by;
        }
        return best;
    }

    //! Det strekket løperen er nærmest, og hvor langt unna det er: [nummeret på posten det går til, meter]. I postplukk den nærmeste posten
    function naermest(p as Pakke, x as Float, y as Float) as Array<Numeric> {
        var hvilken = 0;
        var bort = Regning.avstand(x, y, p.x[0], p.y[0]);
        for (var i = 1; i < p.x.size(); i++) {
            var d = p.rekke ? fraStreken(p, i, x, y) : Regning.avstand(x, y, p.x[i], p.y[i]);
            if (d < bort || i == 1 && p.rekke) {
                bort = d;
                hvilken = i;
            }
        }
        return [hvilken, bort] as Array<Numeric>;
    }
}

class Fotspor {
    var antall as Number = 0;
    var deler as Array<Array<Number>> = [] as Array<Array<Number>>;
    var skitten as Number = 0; // den første delen som er endret siden sist lagring
    var lengde as Float = 0.0; // meter langs hele sporet
    var poster as Array<Number> = [] as Array<Number>; // tre tall for hver post som er tatt: nummeret, plassen i sporet og meter fra start
    var loypa as Array<Number> = [] as Array<Number>; // sist løperen var ved streken: strekket, plassen i sporet og meter fra start. Tom når hun aldri har vært der
    var mot as Number = MOT_START;
    var maal as Number = -1; // plassen i sporet klokka viser veien til. -1 når den ikke viser vei
    var rett as Boolean = false; // løperen velger veien selv, og klokka viser bare retningen og luftlinja til stedet mot
    var rettX as Float = 0.0;
    var rettY as Float = 0.0;
    var feilVei as Boolean = false;
    var gjetter as Boolean = false; // mellom løperen og sporet er det et stykke klokka ikke så henne gå
    var runde as Number = 0; // så mange meter kortere blir veien om løperen hopper over runden hun står i begynnelsen av. 0 når det ikke er noen
    var lopt as Float = 0.0; // så langt løperen har løpt. Blir aldri kortere, heller ikke på veien tilbake
    var x as Float = 0.0; // den siste målingen vi trodde på
    var y as Float = 0.0;
    private var _telX as Float = 0.0; // hit er meterne talt
    private var _telY as Float = 0.0;
    private var _p as Pakke;
    private var _steg as Float = SPOR_STEG;
    private var _ved as Array<Float> = [] as Array<Float>; // meter fra start der hver del begynner
    private var _tid as Number = -1; // -1 når appen nettopp har startet
    private var _maalMeter as Number = 0;
    private var _naermest as Float = 0.0; // så nær det neste stedet har løperen vært
    private var _lavest as Number = 0; // så langt tilbake har hun kommet
    private var _minst as Float = 0.0; // meter igjen da det var minst
    private var _verst as Float = 0.0;
    private var _let as Number = 0;
    private var _rundeTil as Number = 0; // stedet lenger framme på veien som går forbi her
    private var _sok as Number = 0;
    private var _finner as Number = -1; // neste sted å se på når løperen skal finne inn på sporet igjen. -1 når hun ikke leter
    private var _funnet as Number = 0;
    private var _funnetD as Float = 0.0;
    private var _tynne as Array<Array<Number>> = [] as Array<Array<Number>>; // sporet med annethvert sted, mens det lages
    private var _tynnet as Number = 0;

    function initialize(pakke as Pakke) {
        _p = pakke;
    }

    // ---------- raden med steder ----------
    private function raa(k as Number) as Number {
        return deler[k / SPOR_DEL][k % SPOR_DEL];
    }

    function px(k as Number) as Float {
        var v = raa(k);
        return ((v < 0 ? -v - 1 : v) / SPOR_BREDDE - SPOR_NULL).toFloat();
    }

    function py(k as Number) as Float {
        var v = raa(k);
        return ((v < 0 ? -v - 1 : v) % SPOR_BREDDE - SPOR_NULL).toFloat();
    }

    //! Var GPS-en borte rett før sted k? Da vet ikke klokka hvordan løperen kom dit
    function hull(k as Number) as Boolean {
        return raa(k) < 0;
    }

    private function til(k as Number, ax as Float, ay as Float) as Float {
        var v = deler[k / SPOR_DEL][k % SPOR_DEL]; // det samme som px() og py(), men dette gjøres hundrevis av ganger for hver måling
        v = v < 0 ? -v - 1 : v;
        var dx = v / SPOR_BREDDE - SPOR_NULL - ax;
        var dy = v % SPOR_BREDDE - SPOR_NULL - ay;
        return Math.sqrt(dx * dx + dy * dy).toFloat();
    }

    //! Meter langs sporet fra sted a til sted b
    private function langs(a as Number, b as Number) as Float {
        var m = 0.0;
        for (var i = a + 1; i <= b; i++) {
            m += til(i, px(i - 1), py(i - 1));
        }
        return m;
    }

    private function hel(v as Float) as Number {
        var n = (v + SPOR_NULL + 0.5).toNumber();
        return n < 0 ? 0 : (n >= SPOR_BREDDE ? SPOR_BREDDE - 1 : n);
    }

    private function legg(ax as Float, ay as Float, etterHull as Boolean) as Void {
        if (antall >= SPOR_DEL * SPOR_DELER - SPOR_DEL) {
            tynn();
        }
        if (antall > 0) {
            lengde += til(antall - 1, ax, ay);
        }
        var c = antall / SPOR_DEL;
        if (c == deler.size()) {
            deler.add(new [SPOR_DEL] as Array<Number>);
            _ved.add(0.0);
        }
        if (antall % SPOR_DEL == 0) {
            _ved[c] = lengde;
        }
        var v = hel(ax) * SPOR_BREDDE + hel(ay);
        deler[c][antall % SPOR_DEL] = etterHull ? -v - 1 : v;
        endret(c);
        antall++;
        vedLoypa();
    }

    private function endret(c as Number) as Void {
        if (c < skitten) {
            skitten = c;
        }
    }

    //! Tar bort annethvert sted, noen om gangen mens løperen går videre. Resten av løpet er det dobbelt så langt mellom dem
    private function tynn() as Void {
        var n = antall / 2;
        for (var t = 0; t < TYNNES && _tynnet < n; t++) {
            var i = _tynnet;
            var v = raa(2 * i);
            if (i > 0 && v >= 0 && raa(2 * i - 1) < 0) {
                v = -v - 1;
            }
            if (i % SPOR_DEL == 0) {
                _tynne.add(new [SPOR_DEL] as Array<Number>);
            }
            _tynne[i / SPOR_DEL][i % SPOR_DEL] = v;
            _tynnet++;
        }
        if (_tynnet < n) {
            return;
        }
        deler = _tynne;
        glemTynne();
        var ved = [] as Array<Float>;
        for (var c = 0; c < deler.size(); c++) {
            ved.add(_ved[2 * c]);
        }
        _ved = ved;
        if (_finner >= 0) { // letingen begynner på nytt i det nye sporet
            _finner = n - 1;
            _funnet = n - 1;
            _funnetD = 1000000.0;
        }
        antall = n;
        _steg = _steg * 2.0;
        skitten = 0;
        for (var i = 1; i < poster.size(); i += 3) {
            poster[i] = halv(poster[i]);
        }
        if (loypa.size() > 0) {
            loypa[1] = halv(loypa[1]);
        }
        if (maal > 0) {
            maal = halv(maal);
        }
        _lavest = halv(_lavest);
        runde = 0;
        _sok = 0;
    }

    private function glemTynne() as Void {
        _tynne = [] as Array<Array<Number>>;
        _tynnet = 0;
    }

    private function halv(k as Number) as Number {
        return k / 2 < antall ? k / 2 : antall - 1;
    }

    //! Sted k blir det siste. Resten er gått tilbake
    private function kort(k as Number) as Void {
        if (k < antall - 1) {
            lengde = lengdeTil(k);
            antall = k + 1;
            glemTynne();
        }
        var n = 0;
        while (n < poster.size() && poster[n + 1] <= k + 2) { // poster løperen har gått forbi på veien tilbake, er ikke «siste post» lenger
            n += 3;
        }
        if (n < poster.size()) {
            var nye = [] as Array<Number>;
            for (var i = 0; i < n; i++) {
                nye.add(i % 3 == 1 && poster[i] > k ? k : poster[i]);
            }
            poster = nye;
        }
        if (loypa.size() > 0 && loypa[1] > k) {
            loypa = [] as Array<Number>;
        }
        vedLoypa();
    }

    //! Er det siste stedet ved streken, eller ved en post i postplukk?
    private function vedLoypa() as Void {
        var k = antall - 1;
        var q = Strek.naermest(_p, px(k), py(k));
        if (q[1] <= VED_LOYPA) {
            loypa = [q[0].toNumber(), k, lengde.toNumber()] as Array<Number>;
        }
    }

    // ---------- mens løperen går ----------
    //! 0: ikke tro på den. 1: brukt. 2: brukt, men klokka vet ikke hvordan løperen kom dit
    private function tror(ax as Float, ay as Float, tid as Number) as Number {
        var svar = 1;
        if (antall > 0) {
            var d = Regning.avstand(ax, ay, x, y);
            var ms = tid - _tid;
            if (_tid < 0) {
                svar = d > 30.0 ? 2 : 1;
            } else if (ms <= 0 || d > 15.0 + 7.0 * (ms / 1000.0)) { // fortere enn dette går ingen. Blir løperen der, rekker tiden det igjen
                return 0;
            } else if (ms > 15000 && d > 30.0) {
                svar = 2;
            }
        }
        x = ax;
        y = ay;
        _tid = tid;
        if (antall == 0) {
            _telX = ax;
            _telY = ay;
        }
        var bit = Regning.avstand(ax, ay, _telX, _telY);
        if (bit >= 8.0) { // kortere enn dette kan være GPS-en som skjelver
            lopt += bit;
            _telX = ax;
            _telY = ay;
        }
        return svar;
    }

    //! En måling mens klokka ikke viser vei
    function gaatt(ax as Float, ay as Float, tid as Number) as Void {
        var t = tror(ax, ay, tid);
        if (t > 0 && (antall == 0 || til(antall - 1, ax, ay) >= _steg)) {
            legg(ax, ay, antall > 0 && (t == 2 || gjetter));
            gjetter = false;
        }
    }

    //! Løperen har tatt post i
    function tatt(i as Number) as Void {
        if (antall > 0) {
            poster.add(i);
            poster.add(antall - 1);
            poster.add(lengde.toNumber());
        }
    }

    //! Løperen angret den siste posten
    function angre(i as Number) as Void {
        var n = poster.size() - 3;
        if (n >= 0 && poster[n] == i) {
            poster = poster.slice(0, n) as Array<Number>;
        }
    }

    // ---------- veien tilbake ----------
    //! Stedene det går an å gå tilbake til: [mot, plassen i sporet, meter fra start], det nærmeste først. Steder løperen alt er ved, er ikke med, bare starten
    function steder() as Array<Array<Number>> {
        var ut = [] as Array<Array<Number>>;
        if (antall == 0) {
            return ut;
        }
        for (var i = poster.size() - 3; i >= 0; i -= 3) {
            if (lengde - poster[i + 2] > VED_LOYPA) {
                ut.add([poster[i], poster[i + 1], poster[i + 2]] as Array<Number>);
                break;
            }
        }
        if (loypa.size() > 0 && lengde - loypa[2] > VED_LOYPA) {
            var l = [MOT_LOYPA, loypa[1], loypa[2]] as Array<Number>;
            ut.add(l);
            if (ut.size() == 2 && ut[0][2] < l[2]) {
                ut[1] = ut[0];
                ut[0] = l;
            }
        }
        ut.add([MOT_START, 0, 0] as Array<Number>);
        return ut;
    }

    //! Begynner å vise veien til et av stedene
    function vis(sted as Array<Number>) as Void {
        rett = false;
        mot = sted[0];
        maal = sted[1];
        _finner = -1;
        _maalMeter = sted[2];
        feilVei = false;
        _lavest = antall - 1;
        _let = 0;
        _sok = 0;
        runde = 0;
        _naermest = til(antall - 1, x, y);
        _minst = igjen();
    }

    //! Bare retningen og luftlinja til et sted på løypa. Sporet går videre som før
    function finn(sted as Number) as Void {
        slutt();
        var i = sted == MOT_START ? 0 : sted;
        mot = sted;
        rett = true;
        rettX = _p.x[i];
        rettY = _p.y[i];
    }

    //! Viser klokka vei, langs sporet eller rett mot et sted?
    function viser() as Boolean {
        return maal >= 0 || rett;
    }

    //! Der løperen skal
    function dit() as Array<Float> {
        if (rett) {
            return [rettX, rettY] as Array<Float>;
        }
        return [px(maal), py(maal)] as Array<Float>;
    }

    //! Luftlinja dit. Mellom løperen og stedet kan det være stup eller vann
    function luftlinje() as Float {
        var q = dit();
        return Regning.avstand(x, y, q[0], q[1]);
    }

    function slutt() as Void {
        maal = -1;
        _finner = -1;
        rett = false;
        feilVei = false;
        runde = 0;
    }

    //! Meter igjen langs sporet
    function igjen() as Float {
        var m = til(antall - 1, x, y) + lengde - _maalMeter;
        var luft = til(maal < 0 ? 0 : maal, x, y);
        return m > luft ? m : luft;
    }

    //! En måling mens klokka viser vei. feil er meter GPS-en kan bomme. Svarer med en av VEI-ene
    function folg(ax as Float, ay as Float, feil as Float, tid as Number) as Number {
        if (maal < 0) { // framme, eller aldri begynt
            gaatt(ax, ay, tid);
            if (rett && luftlinje() <= 15.0) {
                slutt();
                return VEI_FRAMME;
            }
            return VEI_OK;
        }
        var t = tror(ax, ay, tid);
        if (t == 0) {
            return VEI_OK;
        }
        if (t == 2) { // GPS-en eller appen har vært borte. Den korteste veien til sporet er den klokka vet minst galt om
            _finner = antall - 1;
            _funnet = _finner;
            _funnetD = 1000000.0;
            runde = 0;
            feilVei = false;
        }
        if (_finner >= 0) {
            if (naermest()) {
                _finner = -1;
                kort(_funnet);
                nySjanse();
            } else if (til(maal, x, y) > 12.0) { // langt spor: resten tas med de neste målingene
                return VEI_OK;
            }
        } else {
            langsSporet(feil);
        }
        if (til(maal, x, y) <= 12.0 || antall - 1 <= maal && til(antall - 1, x, y) <= 15.0) {
            slutt();
            return VEI_FRAMME;
        }
        letRunde();
        var m = igjen();
        if (m < _minst) {
            _minst = m;
        }
        if (!feilVei) {
            if (m <= _minst + feil + (gjetter ? 3.0 * FEIL_VEI : FEIL_VEI)) { // der det ikke er noe spor, må hun få gå rundt et vann
                return VEI_OK;
            }
            feilVei = true;
            _verst = m;
            return VEI_FEIL;
        }
        if (m > _verst) {
            _verst = m;
        }
        if (m > _verst - 10.0) {
            return VEI_OK;
        }
        feilVei = false;
        _minst = m;
        return VEI_SNUDD;
    }

    //! Etter et hopp: vi vet ikke om løperen gikk riktig eller feil dit
    private function nySjanse() as Void {
        gjetter = til(antall - 1, x, y) > 20.0;
        _naermest = til(antall - 1, x, y);
        _lavest = antall - 1;
        _minst = igjen();
        feilVei = false;
    }

    //! Kortere når løperen har gått et stykke tilbake, og lengre når hun går bort fra sporet
    private function langsSporet(feil as Float) as Void {
        var topp = antall - 1;
        var best = til(topp, x, y);
        var ny = topp;
        for (var k = topp; k > maal && k > topp - 3; k--) { // bare det som ligger rett foran henne. Et sted lenger fram i sporet kan være på toppen av stupet
            var ax = px(k);
            var ay = py(k);
            var bx = px(k - 1);
            var by = py(k - 1);
            var del = Strek.del(x, y, ax, ay, bx, by);
            if (del > 0.0) {
                var d = Regning.avstand(x, y, ax + del * (bx - ax), ay + del * (by - ay));
                if (d < best) {
                    best = d;
                    ny = k - 1;
                }
            }
        }
        if (ny < topp) {
            var ukjent = hull(ny + 1);
            kort(ny);
            _naermest = til(ny, x, y);
            gjetter = ukjent && _naermest > 20.0;
        } else {
            var d = til(topp, x, y);
            if (d < _naermest) {
                _naermest = d;
            }
            if (gjetter) {
                gjetter = d > 20.0;
            } else if (d > _naermest + _steg) {
                legg(x, y, false);
                _naermest = 0.0;
            }
        }
        if (antall - 1 < _lavest) {
            _lavest = antall - 1;
        }
        if (gjetter || antall - 1 > _lavest) {
            letFram(6.0 + feil / 2.0);
        }
    }

    //! Løperen har gått sin egen vei. Er hun kommet inn på sporet igjen lenger framme, går det videre derfra. Noen steder om gangen, så klokka ikke bruker for lang tid
    private function letFram(naer as Float) as Void {
        if (_let > _lavest - 4 || _let < maal) {
            _let = _lavest - 4;
        }
        for (var n = 0; n < LETES && _let >= maal && _let >= 0; n++) {
            if (til(_let, x, y) <= naer) {
                kort(_let);
                nySjanse();
                return;
            }
            _let--;
        }
    }

    //! Går resten av veien forbi her en gang til? Det skjer når løperen har gått inn i en blindvei og ut igjen, eller i ring. Leter fra målet, så den lengste runden finnes først
    private function letRunde() as Void {
        var topp = antall - 1;
        if (gjetter) {
            runde = 0;
            return;
        }
        if (runde > 0) {
            if (_rundeTil < topp && til(_rundeTil, x, y) <= 15.0) {
                return;
            }
            runde = 0;
            _sok = maal;
        }
        if (_sok < maal || _sok > topp - 6) {
            _sok = maal;
        }
        for (var n = 0; n < LETES && _sok <= topp - 6; n++) {
            if (til(_sok, x, y) <= 10.0) {
                var m = lengde - lengdeTil(_sok);
                if (m > 60.0) {
                    _rundeTil = _sok;
                    runde = m.toNumber();
                    return;
                }
                _sok = topp; // nå er det bare det nærmeste som er igjen
            }
            _sok++;
        }
    }

    //! Løperen har sett på kartet, og vil hoppe over runden
    function hopp() as Void {
        if (runde > 0) {
            kort(_rundeTil);
            runde = 0;
            nySjanse();
        }
    }

    //! Meter fra start til sted k. Regnes fra det nærmeste stedet klokka vet det for, så det aldri er mer enn en halv del å gå gjennom
    private function lengdeTil(k as Number) as Float {
        var c = k / SPOR_DEL;
        var a = c * SPOR_DEL;
        var b = a + SPOR_DEL;
        if (b > antall - 1) {
            b = antall - 1;
        }
        if (k - a <= b - k) {
            return _ved[c] + langs(a, k);
        }
        return (b == antall - 1 ? lengde : _ved[c + 1]) - langs(k, b);
    }

    //! Leter etter det stedet på resten av sporet som er nærmest løperen, noen steder for hver måling. Svarer true når det er funnet
    private function naermest() as Boolean {
        for (var n = 0; n < LETES && _finner >= maal; n++) {
            var d = til(_finner, x, y);
            if (d < _funnetD) {
                _funnetD = d;
                _funnet = _finner;
            }
            _finner--;
        }
        return _finner < maal;
    }

    //! Leter klokka etter det nærmeste stedet i sporet? Da vet den ikke veien ennå, og viser bare retningen til det nærmeste den har funnet
    function leter() as Boolean {
        return _finner >= 0;
    }

    //! Luftlinja til det nærmeste stedet i sporet klokka har funnet til nå
    function tilSporet() as Float {
        return til(_funnet, x, y);
    }

    //! Firkanten rundt resten av veien og løperen, i desimeter: [x0, y0, x1, y1]
    function boks() as Array<Float> {
        var x0 = x;
        var y0 = y;
        var x1 = x;
        var y1 = y;
        if (rett) { // sporet kan gå langt bort, og her er det bare veien videre som teller
            return [(x < rettX ? x : rettX) * 10.0, (y < rettY ? y : rettY) * 10.0, (x > rettX ? x : rettX) * 10.0, (y > rettY ? y : rettY) * 10.0] as Array<Float>;
        }
        var hopp = 1 + (antall - maal) / 200;
        for (var k = antall - 1; k >= maal && k >= 0; k -= hopp) {
            var v = deler[k / SPOR_DEL][k % SPOR_DEL];
            v = v < 0 ? -v - 1 : v;
            var a = (v / SPOR_BREDDE - SPOR_NULL).toFloat();
            var b = (v % SPOR_BREDDE - SPOR_NULL).toFloat();
            x0 = a < x0 ? a : x0;
            x1 = a > x1 ? a : x1;
            y0 = b < y0 ? b : y0;
            y1 = b > y1 ? b : y1;
        }
        return [x0 * 10.0, y0 * 10.0, x1 * 10.0, y1 * 10.0] as Array<Float>;
    }

    //! Stedet så mange meter fram på veien tilbake. Dit peker pila. Aldri forbi et stykke klokka ikke så løperen gå
    function sikte(meter as Float) as Array<Float> {
        if (rett) {
            return dit();
        }
        if (_finner >= 0) {
            return [px(_funnet), py(_funnet)] as Array<Float>;
        }
        var k = antall - 1;
        var d = til(k, x, y);
        while (d < meter && k > maal && k > 0 && !(hull(k) && d > 12.0)) {
            d += til(k, px(k - 1), py(k - 1));
            k--;
        }
        return [px(k), py(k)] as Array<Float>;
    }

    // ---------- når appen stopper midt i ----------
    //! Det som må lagres i tillegg til delene
    function tilstand() as Array {
        return [antall, lengde, poster, loypa, mot, maal, _maalMeter, _steg, _ved, x, y, gjetter, lopt, _telX, _telY, rett ? 1 : 0];
    }

    function fortsett(t as Array, stedene as Array<Array<Number>>) as Void {
        antall = t[0] as Number;
        lengde = t[1] as Float;
        poster = t[2] as Array<Number>;
        loypa = t[3] as Array<Number>;
        mot = t[4] as Number;
        maal = t[5] as Number;
        _maalMeter = t[6] as Number;
        _steg = t[7] as Float;
        _ved = t[8] as Array<Float>;
        x = t[9] as Float;
        y = t[10] as Float;
        gjetter = t[11] as Boolean;
        lopt = t[12] as Float;
        _telX = t[13] as Float;
        _telY = t[14] as Float;
        if (t.size() > 15 && t[15] == 1) { // de første utgavene hadde ikke denne
            finn(mot);
        }
        deler = stedene;
        skitten = deler.size();
        _lavest = antall - 1;
        if (maal >= 0) {
            nySjanse();
        }
    }
}
