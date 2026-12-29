import Toybox.Application.Storage;
import Toybox.Communications;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.Position;
import Toybox.System;
import Toybox.Timer;
import Toybox.WatchUi;

// Hele appen uten skjermen: hvor løperen er i appen, hva knappene gjør, hentingen og løpet. Skjerm.mc tegner det som står her.
// Rekkefølgen og ordene er de samme som i prøveklokka på siden.

const STIUTGAVE = 1; // utgaven av stisøket. Øk den når søket får en rettelse som gjør at eldre klokker ikke bør få stier, se felles/pakke/format.md

//! Skjermene
enum {
    S_MENY = 1,
    S_VENTER = 2,
    S_TALL = 3,
    S_STOPP = 4, // noe gikk galt, og teksten sier hva løperen gjør nå
    S_FAATT = 5,
    S_HENTER = 6,
    S_SEDEG = 7,
    S_KLAR = 8,
    S_LOP = 9,
    S_VALG = 10,
    S_BEKREFT = 11,
    S_HVILKEN = 12,
    S_TATT = 13,
    S_FEILPOST = 14,
    S_HER = 15,
    S_RESULTAT = 16,
    S_LAGRE = 17,
    S_LAGRET = 18,
    S_VIDERE = 19, // appen har vært stoppet midt i et løp
    S_SE = 20, // «Se på kartet»
    S_HVOR = 21, // «Vis veien tilbake»: hvor?
    S_VEI = 22,
    S_FRAMME = 23,
    S_INNST = 24, // innstillinger
    S_PROV = 25, // «Prøv lydene»
    S_SPILLER = 26, // lydene eller ristingene etter hverandre
    S_SIDER = 27, // sidene løperen vil ha under løpet
    S_PROVRIST = 28, // «Prøv ristingen»
    S_KJENN = 29, // hvert varsel slik det er i løpet
    S_FINN = 30, // «Finn start eller mål»: hvilken av dem?
    S_VEIVALG = 31, // valgene mens klokka viser vei
    S_LETER = 32, // regner ut den korteste veien på stiene
    S_VEIER = 33 // hvilken vei?
}

//! Det løperen kan se på under løpet
enum {
    V_STREKK = 0,
    V_POST = 1,
    V_HELE = 2,
    V_TALL = 3,
    V_LOPET = 4,
    V_STREKKET = 5,
    V_KLOKKA = 6,
    VISNINGER = 7
}

//! Knappene
enum {
    K_START = 0,
    K_TILBAKE = 1,
    K_OPP = 2,
    K_NED = 3,
    K_LANG = 4 // Opp holdt inne
}

//! En linje i en liste
class Valg {
    var tekst as String;
    var under as String;
    var hva as Symbol;
    var nr as Number;

    function initialize(t as String, u as String, h as Symbol, n as Number) {
        tekst = t;
        under = u;
        hva = h;
        nr = n;
    }
}

class Klokke {
    var skjerm as Number = S_MENY;
    var bredde as Number;
    var amoled as Boolean;
    var nr as Number = 0; // linjen som er valgt
    var rull as Number = 0;
    var rullMaks as Number = 0; // settes når skjermen tegnes
    var valg as Array<Valg>? = null; // linjene når skjermen er en liste
    var fra as Number = 0; // da skjermen kom fram
    var til as Number = 0; // da den går bort av seg selv. 0 er aldri

    // henting
    var tall as String = "";
    var tallUt as Number = 0;
    var borte as Boolean = false; // får ikke kontakt akkurat nå
    var tekst as String = "";
    var kartStopp as String = ""; // hvorfor kartet ikke blir hentet
    var kartBorte as Boolean = false; // løypa ligger ikke hos O-kart lenger, så det hjelper ikke å prøve igjen
    private var _lapp as String = "";
    private var _spurt as Number = 0;
    private var _spor as Boolean = false;
    private var _nyTall as Boolean = true; // Start på feilskjermen: et nytt tall, eller tilbake

    // løypa
    var d as Dictionary? = null;
    var pakke as Pakke? = null;
    var har as Array<Array<Number>> = [] as Array<Array<Number>>;
    var antallRuter as Number = 0;
    var antallHentet as Number = 0;
    var kart as Kart;
    private var _billett as String = "";
    private var _henter as Array? = null; // [k, i, da vi spurte]
    private var _forsok as Number = 0;
    private var _igjen as Number = 0; // tidspunktet for neste forsøk
    private var _hele as Utsnitt? = null; // utsnittet av hele løypa. Det regnes ut én gang, for det spørres om tre ganger for hvert bilde
    private var _strekk as Number = 0; // strekket vi henter ruter til
    private var _oppstart as Boolean = true; // «Se deg for» kommer før start. Fra menyen er den bare til å lese

    // løpet
    var lop as Postlop? = null;
    var okt as Okt = new Okt();
    var sted as Array<Float>? = null; // [x, y, feil]
    var stedTid as Number = 0;
    var rader as Array<Array<Number>> = [] as Array<Array<Number>>; // tid per strekk
    var strekkene as Array<Array<Numeric>> = [] as Array<Array<Numeric>>; // det samme under løpet, se Tider.strekk
    var strekkMeter as Float = 0.0; // så langt var hun løpt da forrige post ble tatt
    private var _nyeste as Array<Array<Numeric>> = [] as Array<Array<Numeric>>; // [tid, meter] hvert femte sekund det siste halve minuttet, til farten nå
    private var _uten as Number = 0; // sidene løperen har tatt bort, én bit hver
    var gpsBorte as Boolean = false;
    var visning as Number = V_STREKK;
    var post as Number = 0; // den det gjelder på «Post tatt» og «Feil post»
    var strekktid as Number = 0;
    var her as Utsnitt? = null;
    var herErHele as Boolean = false; // hele løypa, ikke bare kartet rundt løperen
    var herUte as Boolean = false;
    var sporsmaal as String = "";

    // se på kartet
    var seMaate as Number = 0; // Opp og Ned: 0 zoomer, 1 flytter opp og ned, 2 flytter sidelengs
    var seKant as Boolean = false; // det går ikke lenger
    var seLoper as Boolean = false; // løperen er med på kartet, for hun kom hit fra «Her er jeg»
    var drar as Boolean = false; // fingeren er på skjermen
    private var _se as Utsnitt? = null;
    private var _draFra as Utsnitt? = null;
    private var _draX as Number = 0;
    private var _draY as Number = 0;

    // veien tilbake
    var fot as Fotspor? = null;
    var veiKart as Boolean = false; // kartet, og ikke pila, på veien tilbake. Klokka husker det løperen valgte sist
    var utenfor as Boolean = false; // løperen er et stykke fra stien klokka viser
    private var _rute as Rute? = null; // veien på stiene, når løperen følger den
    private var _funnet as Rute? = null; // og den klokka foreslår
    private var _leter as Sti? = null;
    private var _fritt as Boolean = true; // er det fritt bort til stien klokka foreslår, og fra den til målet?
    private var _stiHentes as Number = -1; // den av Lager.STIER som er på vei hit
    private var _stiForsok as Number = 0;
    private var _leterEtter as Number = MOT_START;
    var veiZoom as Number = 0; // 0 er hele veien, og hvert hakk er rundt løperen og større
    var retning as Float? = null; // dit løperen er på vei, eller dit klokka peker når hun står stille. Fra nord, i radianer
    var steder as Array<Array<Number>> = [] as Array<Array<Number>>;
    private var _nord as Float = 0.0; // nord på kartet er dit kompassnåla peker. Dette er hvor mye det er til siden for det GPS-en kaller nord
    private var _veikart as Utsnitt? = null;
    private var _varslet as Number = 0;
    private var _varsel as Number = -1; // varselet som går i biter, eller kan komme igjen
    private var _varselTid as Timer.Timer = new Timer.Timer(); // egen, for et sekund fra eller til ville gitt pauser i ristingen
    private var _varselBit as Number = 0;
    private var _varselRunde as Number = 0;
    private var _varselRist as Number = 0; // plassen i Varsel.POSTRIST
    private var _varselX as Float = 0.0;
    private var _varselY as Float = 0.0;
    private var _varselProve as Boolean = false; // løperen prøver det i innstillingene
    private var _varselLyd as Boolean = true;
    private var _fart as Fart = new Fart();
    var spiller as Number = 0; // den som prøves nå
    private var _forStrekk as Float = 0.0; // strekkMeter før den siste posten, til den angres
    var spillRist as Boolean = false; // ristingen, ikke lyden
    private var _sporTil as Number = 0; // sporet går litt til etter mål, for den som går seg bort på vei hjem
    private var _ja as Symbol = :ingenting;
    private var _jaNr as Number = 0;
    private var _sperre as Number = 0;
    private var _t0 as Number = 0;
    private var _startet as Number = 0; // sekunder siden 1970
    private var _sist as Number = 0; // den siste gode målingen, i ms fra start
    private var _lagret as Number = 0;
    private var _gps as Boolean = false;
    private var _gpsSagt as Number = 0; // da vi sist sa fra om at GPS-en var borte
    private var _gpsFra as Number = 0; // da løpet begynte, eller gikk videre

    const SPOR = 4000; // ms mellom hver gang klokka spør om løypa er kommet
    const VENT = 30000; // så lenge en liste står åpen under løpet, så ingen løper videre uten kart
    const VEI_ZOOM = 4; // så mange hakk nærmere enn hele veien
    const SE_VENT = 90000; // og kartet, når ingen rører det
    const ETTER = 600000; // så lenge er GPS-en på etter mål, mens resultatet vises
    const SPERRE = 700; // så lenge «Avslutt» og «Slett» er sperret, så et dobbelt trykk ikke avgjør noe

    function initialize(skjermbredde as Number, erAmoled as Boolean) {
        bredde = skjermbredde;
        amoled = erAmoled;
        kart = new Kart(self);
        Storage.deleteValue("eldre13"); // de første utgavene spurte om alder og husket svaret
        Lager.ryddSpor();
        var uten = Storage.getValue("uten2");
        _uten = uten instanceof Number ? uten : 0;
        if (!fortsett()) {
            meny();
        }
    }

    function gaa(s as Number) as Void {
        skjerm = s;
        nr = 0;
        rull = 0;
        rullMaks = 0;
        til = 0;
        fra = Tid.ms();
        drar = false;
        valg = linjer(s);
        if (s == S_RESULTAT) {
            rader = (lop as Postlop).resultat();
        }
        gps(s == S_FAATT || s == S_HENTER || s == S_SEDEG || s == S_KLAR || s == S_HVOR || s == S_FINN || s == S_LETER || s == S_VEIER || s == S_FRAMME || iGang() || viserVei() || (s == S_RESULTAT || s == S_LAGRE) && fra - _sporTil < 0 || s == S_BEKREFT && _gps);
        kart.klargjor(); // tegner neste strekk mens «Post 3» står
        Prove.si("skjerm " + s);
        WatchUi.requestUpdate();
    }

    function meny() as Void {
        lop = null;
        if (fot != null) { // sporet ligger lagret til neste løp, så «Vis veien tilbake» virker også fra menyen
            (fot as Fotspor).slutt();
            lagre();
            fot = null;
        }
        gaa(S_MENY);
    }

    private function stopp(t as String, nyttTall as Boolean) as Void {
        tekst = t;
        _nyTall = nyttTall;
        gaa(S_STOPP);
    }

    function kanProveIgjen() as Boolean {
        return _nyTall;
    }

    // ---------- hente løypa ----------
    function hentTall() as Void {
        gaa(S_VENTER);
        Communications.makeWebRequest(TJENER + "/k/ny", {"slag" => "kart", "sti" => STIUTGAVE, "knekk" => 1}, {
            :method => Communications.HTTP_REQUEST_METHOD_POST,
            :headers => {"Content-Type" => Communications.REQUEST_CONTENT_TYPE_JSON},
            :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
        }, method(:fikkTall));
    }

    function fikkTall(svar as Number, data as Dictionary or String or Null) as Void {
        if (skjerm != S_VENTER) {
            return;
        }
        if (svar != 200 || !(data instanceof Dictionary) || !(data["kode"] instanceof String) || !(data["lapp"] instanceof String)) {
            stopp(hvorfor(svar, data, "Fikk ikke et tall. Prøv igjen."), true);
            return;
        }
        tall = data["kode"] as String;
        _lapp = data["lapp"] as String;
        tallUt = Tid.ms() + (data["sek"] instanceof Number ? data["sek"] as Number : 600) * 1000;
        _spurt = Tid.ms();
        _spor = false;
        borte = false;
        gaa(S_TALL);
    }

    private function seEtter() as Void {
        _spurt = Tid.ms();
        _spor = true;
        Communications.makeWebRequest(TJENER + "/k/v/" + _lapp, null, {
            :method => Communications.HTTP_REQUEST_METHOD_GET,
            :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
        }, method(:fikkLoype));
    }

    function fikkLoype(svar as Number, data as Dictionary or String or Null) as Void {
        _spor = false;
        if (skjerm != S_TALL) {
            return;
        }
        if (svar == -402 || svar == -403) {
            stopp("Løypa er for stor for klokka.", true);
            return;
        }
        if (svar < 400 && svar != 200 || svar >= 500) { // prøver igjen om fire sekunder
            borte = true;
            WatchUi.requestUpdate();
            return;
        }
        borte = false;
        if (svar != 200) {
            stopp(hvorfor(svar, data, "Tallet på klokka gjelder ikke lenger. Hent et nytt."), true);
            return;
        }
        if (data instanceof Dictionary && data["venter"] != null) {
            WatchUi.requestUpdate();
            return;
        }
        var s = Pakke.sjekk(data);
        if (s != PAKKE_OK || !kartetErHelt(data as Dictionary)) {
            stopp(s == PAKKE_NY ? "O-kart på klokka er for gammel. Oppdater appen." : "Løypa kom ikke helt fram. Send den på nytt.", s != PAKKE_NY);
            return;
        }
        var ny = data as Dictionary;
        _billett = ny["bill"] as String;
        ny.remove("bill");
        bruk(ny, Lager.tomt(ny));
        gaa(S_FAATT);
    }

    //! Pakke.sjekk ser etter det reglene trenger. Dette er det skjermene trenger i tillegg
    private function kartetErHelt(q as Dictionary) as Boolean {
        if (!(q["bill"] instanceof String) || !(q["navn"] instanceof String) || !(q["kart"] instanceof String) || !(q["b"] instanceof Array) || !(q["om"] instanceof Array) || !(q["pass"] instanceof String) || !(q["rute"] instanceof Number)) {
            return false;
        }
        var b = q["b"] as Array;
        for (var k = 0; k < b.size(); k++) {
            var c = b[k];
            if (!(c instanceof Dictionary) || !(c["p"] instanceof Number) || !(c["kol"] instanceof Number) || !(c["rad"] instanceof Number) || !(c["l"] instanceof Array) || (c["l"] as Array).size() != (c["kol"] as Number) * (c["rad"] as Number)) {
                return false;
            }
        }
        var p = q["p"] as Array<Array>;
        for (var i = 0; i < p.size(); i++) {
            if (p[i].size() < 5 || !(p[i][4] instanceof String)) {
                return false;
            }
        }
        return b.size() == 0 || (q["fe"] instanceof Array && (q["fe"] as Array).size() == 14 && q["f"] instanceof Array && (q["f"] as Array).size() == 14);
    }

    //! Det løperen skal gjøre når nettet svarer noe annet enn det vi ba om. Tjeneren sier det selv når den kan
    static function hvorfor(svar as Number, data as Object?, ellers as String) as String {
        if (data instanceof Dictionary && data["feil"] instanceof String) {
            return data["feil"] as String;
        }
        if (svar == -104 || svar == -1 || svar == -2) {
            return "Klokka når ikke telefonen. Ha telefonen i nærheten, og åpne Garmin Connect.";
        }
        if (svar == 429) {
            return "For mange har spurt herfra. Vent ti minutter.";
        }
        if (svar == 503) {
            return "Mange henter løyper akkurat nå. Vent litt, og prøv igjen.";
        }
        if (svar == 400) {
            return "O-kart på klokka er for gammel. Oppdater appen.";
        }
        if (svar >= 500) {
            return "Noe gikk galt hos O-kart. Prøv igjen om litt.";
        }
        if (svar <= 0 && svar > -400 || svar == -1004) {
            return "Telefonen får ikke kontakt med O-kart. Gå dit telefonen har nett.";
        }
        return ellers;
    }

    //! Gjør løypa klar. Alt som hørte til den forrige, slippes
    private function bruk(q as Dictionary, hentet as Array<Array<Number>>) as Void {
        Communications.cancelAllRequests();
        _stiHentes = -1;
        d = q;
        pakke = new Pakke(q);
        har = hentet;
        antallRuter = 0;
        antallHentet = 0;
        for (var k = 0; k < har.size(); k++) {
            var l = ((q["b"] as Array)[k] as Dictionary)["l"] as Array;
            for (var i = 0; i < l.size(); i++) {
                if (l[i] != 0) {
                    antallRuter++;
                    antallHentet += har[k][i];
                }
            }
        }
        _henter = null;
        _igjen = 0;
        _forsok = 0;
        _strekk = 0;
        kartStopp = "";
        kartBorte = false;
        sted = null;
        fot = null;
        _rute = null;
        var g = q["g"] as Array;
        _hele = null;
        _nord = Math.atan2(g[4], -g[9]).toFloat();
        kart.tom();
    }

    //! Begynner å hente kartet, eller fortsetter der det stoppet. Løperen kan gå videre og starte mens dette går
    function hentKart() as Void {
        kartStopp = "";
        _forsok = 0;
        _igjen = 0;
        if (_henter == null) {
            nesteRute();
        }
    }

    //! Oversikten først, så strekk for strekk. Da er det alltid kart der løperen skal først
    private function nesteRute() as Void {
        var q = d;
        if (q == null || antallHentet >= antallRuter) {
            if (skjerm == S_HENTER) {
                seDegFor();
            } else {
                hentStier();
            }
            return;
        }
        var b = q["b"] as Array;
        var n = (q["p"] as Array).size();
        if (!spor(0, null)) {
            for (var runder = 0; _strekk < 2 * n && runder < 6; runder++) { // først det som synes på strekket, så rundt posten. Bare noen få om gangen, for klokka stopper en app som regner for lenge. Mangler ingenting på dem, henter vi en annen rute imens
                var i = _strekk / 2 + 1;
                if (i < n && (pakke as Pakke).rekke) {
                    var v = _strekk % 2 == 0 ? Visning.strekk(q, i, bredde) : Visning.posten(q, i, bredde);
                    if (spor(v.bilde, Visning.synlige(q, v))) {
                        return;
                    }
                }
                _strekk++;
            }
            for (var k = 0; k < b.size(); k++) {
                if (spor(k, null)) {
                    return;
                }
            }
        }
    }

    //! Spør etter den første ruten som mangler i bilde k. bare er numrene som er aktuelle, eller null for alle
    private function spor(k as Number, bare as Array<Number>?) as Boolean {
        var q = ((d as Dictionary)["b"] as Array)[k] as Dictionary;
        var l = q["l"] as Array;
        var h = har[k];
        var n = bare == null ? l.size() : bare.size();
        for (var j = 0; j < n; j++) {
            var i = bare == null ? j : bare[j];
            if (l[i] != 0 && h[i] == 0) {
                var side = (d as Dictionary)["rute"] as Number;
                _henter = [k, i, Tid.ms()];
                if (Prove.hentRute(k, i)) {
                    return true;
                }
                Communications.makeImageRequest(TJENER + "/k/b/" + _billett + "/" + k + "/" + i + (amoled ? ".png?f=1" : ".png"), null, {
                    :maxWidth => side,
                    :maxHeight => side,
                    :palette => (d as Dictionary)[amoled ? "fe" : "f"] as Array<Number>,
                    :dithering => Communications.IMAGE_DITHERING_NONE // prikker ville blitt til steiner og myr
                }, method(:fikkRute));
                return true;
            }
        }
        return false;
    }

    function fikkRute(svar as Number, bilde as WatchUi.BitmapResource or Graphics.BitmapReference or Null) as Void {
        var h = _henter;
        var q = d;
        _henter = null;
        if (h == null || q == null) {
            return;
        }
        var k = h[0] as Number;
        var i = h[1] as Number;
        if (svar == 200 && bilde != null) {
            _forsok = 0;
            if (!Lager.leggRute(q["id"] as String, k, i, bilde, har)) {
                kartStopp = "Klokka er full. Slett noen apper eller bilder på den.";
                WatchUi.requestUpdate();
                return;
            }
            antallHentet++;
            kart.nyRute(k, i);
            WatchUi.requestUpdate();
            nesteRute();
            return;
        }
        _forsok++;
        if (svar == 404) {
            kartBorte = true;
            kartStopp = "Resten av kartet er ikke her lenger. Hent løypa på nytt.";
        } else if (_forsok > 4) {
            kartStopp = hvorfor(svar, null, "Kartet kom ikke fram. Prøv igjen.");
        } else {
            _igjen = Tid.ms() + 2000 * _forsok;
        }
        WatchUi.requestUpdate();
    }

    //! Etter kartet: stiene til «Finn start eller mål», når løypa har dem (veier er 2). Kommer de ikke, sier klokka ingenting om det, for alt annet virker
    private function hentStier() as Void {
        var q = d;
        if (q == null || q["veier"] != 2 || mangler() > 0 || _stiHentes >= 0 || _stiForsok > 3 || iGang()) {
            return;
        }
        var i = Lager.manglerStier(q["id"] as String);
        if (i < 0) {
            return;
        }
        _stiHentes = i;
        _stiForsok++;
        Communications.makeWebRequest(TJENER + "/k/s/" + _billett + "/" + Lager.STIER[i], null, {:method => Communications.HTTP_REQUEST_METHOD_GET, :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON, :context => q["id"]}, method(:fikkStier));
    }

    function fikkStier(svar as Number, data as Dictionary or String or Null, id as Object) as Void {
        var i = _stiHentes;
        _stiHentes = -1;
        var q = d;
        if (i < 0 || q == null || !id.equals(q["id"]) || svar == 404 || svar == -402 || svar == -403) {
            return;
        }
        if (svar == 200 && data instanceof Dictionary && Lager.leggStier(id as String, i, data as Dictionary)) {
            _stiForsok = 0;
            Prove.si("stier " + Lager.STIER[i]);
        }
        hentStier();
    }

    function mangler() as Number {
        return antallRuter - antallHentet;
    }

    //! Er oversikten her? Da er det alltid noe å se
    function kanStarte() as Boolean {
        if (har.size() == 0) {
            return true;
        }
        var l = (((d as Dictionary)["b"] as Array)[0] as Dictionary)["l"] as Array;
        for (var i = 0; i < l.size(); i++) {
            if (l[i] != 0 && har[0][i] == 0) {
                return false;
            }
        }
        return true;
    }

    private function seDegFor() as Void {
        _stiForsok = 0;
        hentStier();
        _oppstart = true;
        gaa(S_SEDEG);
    }

    // ---------- knappene ----------
    function knapp(k as Number) as Void {
        Prove.si("knapp " + k);
        stans(); // løperen har merket varselet
        var s = skjerm;
        if (k == K_OPP || k == K_NED) {
            var ned = k == K_NED ? 1 : -1;
            var l = valg;
            if (l != null) {
                nr = (nr + ned + l.size()) % l.size();
                fra = Tid.ms();
            } else if (s == S_LOP) {
                blaMellom(ned);
                kart.klargjor();
            } else if (s == S_SE) {
                flyttKartet(ned);
            } else if (s == S_VEI) {
                if (veiKart) {
                    veiZoom -= ned;
                    veiZoom = veiZoom < 0 ? 0 : (veiZoom > VEI_ZOOM ? VEI_ZOOM : veiZoom);
                }
                _veikart = null;
                nyttVeikart();
            } else if (s == S_HER && her != null && (pakke as Pakke).seKart) { // «Her er jeg», og så se seg om
                var v = her as Utsnitt;
                var m = fersk();
                if (m != null) { // med løperen midt på, så hun ikke forsvinner ut når kartet blir større
                    var c = v.punkt(m[0] * 10.0, m[1] * 10.0);
                    v = Visning.flytt(d as Dictionary, v, (c[0] - bredde / 2).toNumber(), (c[1] - bredde / 2).toNumber());
                }
                seInn(v, true);
                flyttKartet(ned);
            } else {
                rull += ned;
                rull = rull < 0 ? 0 : (rull > rullMaks ? rullMaks : rull);
            }
            WatchUi.requestUpdate();
            return;
        }
        if (k == K_TILBAKE) {
            tilbake();
            return;
        }
        if (k == K_LANG) { // snarveien til «Se på kartet». Ellers gjør den ingenting
            if (s == S_LOP && (pakke as Pakke).seKart) {
                seInn(lopskart(visning), false);
            }
            return;
        }
        if (valg != null) {
            var v = (valg as Array<Valg>)[nr];
            gjor(v.hva, v.nr);
            return;
        }
        switch (s) {
            case S_STOPP:
                if (_nyTall) {
                    hentTall();
                } else {
                    meny();
                }
                break;
            case S_FAATT:
                taImot();
                break;
            case S_HENTER:
                if (kartBorte) {
                    hentTall();
                } else if (kartStopp.length() > 0) {
                    hentKart();
                    WatchUi.requestUpdate();
                } else if (kanStarte()) {
                    seDegFor();
                }
                break;
            case S_SEDEG:
                if (_oppstart) {
                    gaa(S_KLAR);
                } else {
                    meny();
                }
                break;
            case S_KLAR:
                begynn();
                break;
            case S_LOP:
                gaa(S_VALG);
                break;
            case S_TATT:
            case S_FEILPOST:
            case S_HER:
            case S_VIDERE:
            case S_FRAMME:
                videre();
                break;
            case S_SE:
                seMaate = (seMaate + 1) % 3;
                seKant = false;
                fra = Tid.ms();
                WatchUi.requestUpdate();
                break;
            case S_VEI:
                veiKart = !veiKart;
                Storage.setValue("veikart", veiKart);
                _veikart = null;
                nyttVeikart();
                WatchUi.requestUpdate();
                break;
            case S_BEKREFT:
                if (Tid.ms() - fra >= _sperre) {
                    gjor(_ja, _jaNr);
                }
                break;
            case S_RESULTAT:
                if (okt.finnes()) {
                    gaa(S_LAGRE);
                } else {
                    glem();
                    meny();
                }
                break;
            case S_LAGRET:
                meny();
                break;
        }
    }

    //! Aldri ut av løpet: ingen knapp avslutter uten å spørre
    private function tilbake() as Void {
        if (skjerm == S_MENY) {
            System.exit();
        }
        switch (skjerm) {
            case S_INNST:
                meny();
                break;
            case S_PROV:
            case S_PROVRIST:
            case S_KJENN:
            case S_SIDER:
                stans();
                gaa(S_INNST);
                break;
            case S_SPILLER:
                stans();
                gaa(spillRist ? S_PROVRIST : S_PROV);
                break;
            case S_VENTER:
            case S_TALL:
            case S_STOPP:
            case S_FAATT:
            case S_HENTER:
            case S_SEDEG:
            case S_KLAR:
                meny();
                break;
            case S_VALG:
            case S_HVILKEN:
            case S_TATT:
            case S_FEILPOST:
            case S_HER:
            case S_VIDERE:
            case S_SE:
            case S_FRAMME:
                videre();
                break;
            case S_VEI:
                gaa(S_VEIVALG);
                break;
            case S_VEIVALG:
            case S_LETER:
            case S_VEIER:
            case S_FINN:
            case S_HVOR:
            case S_BEKREFT:
                if (iGang() || viserVei()) {
                    videre();
                } else if (lop != null) {
                    gaa(S_LAGRE);
                } else {
                    meny();
                }
                break;
            case S_LOP:
                visning = foersteVisning();
                kart.klargjor();
                WatchUi.requestUpdate();
                break;
            case S_LAGRE:
                gaa(S_RESULTAT);
                break;
        }
    }

    private function linjer(s as Number) as Array<Valg>? {
        var ut = [] as Array<Valg>;
        if (s == S_MENY) {
            ut.add(new Valg("Hent løype", "", :hent, 0));
            if (Lager.sporId() != null) {
                ut.add(new Valg("Vis veien tilbake", "dit du gikk sist", :vei, 0));
            }
            var l = Lager.loyper();
            for (var i = 0; i < l.size(); i++) {
                ut.add(new Valg(l[i][1], l[i][2], :apne_loype, i));
            }
            if (d != null) {
                ut.add(new Valg("Om kartet", "", :om, 0));
            }
            ut.add(new Valg("Innstillinger", "", :innst, 0));
            return ut;
        }
        if (s == S_INNST) {
            ut.add(new Valg("Sider under løpet", "velg hva du vil bla i", :sider, 0));
            ut.add(new Valg("Varsler", Varsel.rolig() ? "rolige" : "kraftige", :rolig, 0));
            ut.add(new Valg("Prøv lydene", "velg den du hører best", :prov, 0));
            ut.add(new Valg("Prøv ristingen", "velg den sterkeste", :provrist, 0));
            ut.add(new Valg("Kjenn varslene", "slik de er i løpet", :kjenn, 0));
            return ut;
        }
        if (s == S_SIDER) {
            var navn = ["", "Kart: posten", "Kart: hele løypa", "Neste post", "Løp", "Strekk", "Klokke"] as Array<String>;
            for (var v = 1; v < VISNINGER; v++) {
                ut.add(new Valg(navn[v], (_uten & (1 << v)) == 0 ? "er med" : "er tatt bort", :side, v));
            }
            return ut;
        }
        if (s == S_PROV) {
            ut.add(new Valg("Spill de seks lydene", "Hvilken er høyest?", :spill, 0));
            for (var i = 0; i < Varsel.TONER.size(); i++) {
                ut.add(new Valg("Lyd " + (i + 1), Varsel.TONER[i] + " hertz" + (i == Varsel.tone() ? ", brukes nå" : ""), :tone, i));
            }
            return ut;
        }
        if (s == S_PROVRIST) {
            ut.add(new Valg("Kjenn alle fire", "Hvilken er sterkest?", :spillrist, 0));
            for (var i = 0; i < Varsel.POSTRIST.size(); i++) {
                ut.add(new Valg("Risting " + (i + 1), Varsel.POSTNAVN[i] + (i == Varsel.postrist() ? ", brukes nå" : ""), :ristingen, i));
            }
            return ut;
        }
        if (s == S_KJENN) {
            var navn = ["Riktig post", "Feil post", "I mål", "GPS-en er borte", "Feil vei"] as Array<String>;
            var hva = [Varsel.POST, Varsel.FEIL, Varsel.MAAL, Varsel.GPS, Varsel.FEIL_VEI] as Array<Number>;
            for (var i = 0; i < navn.size(); i++) {
                ut.add(new Valg(navn[i], "slik er varselet", :hor_varsel, hva[i]));
            }
            return ut;
        }
        if (s == S_VALG) {
            var n = (lop as Postlop).neste();
            var slag = n == INGEN_POST ? -1 : (pakke as Pakke).slag[n];
            ut.add(new Valg(slag == SLAG_MAAL ? "Jeg er i mål" : (slag == -1 ? "Jeg er ved en post" : "Jeg er ved posten"), "", :ved, 0));
            var angre = (lop as Postlop).kanAngre();
            if (angre != INGEN_POST) {
                ut.add(new Valg("Angre " + postnavn(angre), "tatt med knappen", :spor_angre, angre));
            }
            if ((pakke as Pakke).seKart) {
                ut.add(new Valg("Se på kartet", "", :se, 0));
            }
            if ((pakke as Pakke).seMeg) {
                ut.add(new Valg("Her er jeg", "", :spor_her, 0));
            }
            ut.add(new Valg("Vis veien tilbake", "i sporet ditt", :vei, 0)); // nødhjelp. Kan aldri slås av
            ut.add(new Valg("Finn start eller mål", "luftlinje på kartet", :finn, 0));
            if (slag == SLAG_POST) {
                ut.add(new Valg("Hopp over posten", "", :spor_hopp, n));
            }
            ut.add(new Valg("Avslutt", "", :spor_slutt, 0));
            return ut;
        }
        if (s == S_HVILKEN) {
            var p = pakke as Pakke;
            for (var i = 0; i < p.slag.size(); i++) {
                if ((lop as Postlop).igjen(i)) {
                    var plass = 0;
                    while (plass < ut.size() && p.kode[ut[plass].nr] <= p.kode[i]) {
                        plass++;
                    }
                    var v = new Valg(p.kode[i].toString(), beskrivelse(i), :spor_ved, i);
                    ut.add(v);
                    for (var k = ut.size() - 1; k > plass; k--) {
                        ut[k] = ut[k - 1];
                    }
                    ut[plass] = v;
                }
            }
            return ut;
        }
        if (s == S_FINN) {
            var p = pakke as Pakke;
            var her = fersk();
            for (var i = 0; i < p.slag.size(); i++) {
                if (p.slag[i] != SLAG_POST) {
                    ut.add(new Valg(p.slag[i] == SLAG_START ? "Til start" : "Til mål", her == null ? "" : langt(Regning.avstand(her[0], her[1], p.x[i], p.y[i])) + " luftlinje", :spor_finn, i == 0 ? MOT_START : i));
                }
            }
            return ut;
        }
        if (s == S_VEIER) {
            var f = fot as Fotspor;
            var igjen = (_funnet as Rute).igjen;
            var sti = new Valg("Stien på kartet", langt(igjen), :spor_sti, _leterEtter);
            ut.add(sti);
            if (_leterEtter == MOT_START) { // sporet går bare til start
                steder = f.steder();
                ut.add(new Valg("Samme vei tilbake", langt(f.lengde) + " i sporet", :spor_vei, steder.size() - 1));
                if (Strek.sporetForst(f.lengde, igjen)) {
                    ut.remove(sti);
                    ut.add(sti);
                }
            }
            var her = fersk();
            var p = pakke as Pakke;
            var i = _leterEtter == MOT_START ? 0 : _leterEtter;
            ut.add(new Valg("Bare luftlinja", (her == null ? "" : langt(Regning.avstand(her[0], her[1], p.x[i], p.y[i])) + ", ") + "velg vei selv", :spor_luft, _leterEtter)); // alltid sist
            return ut;
        }
        if (s == S_VEIVALG) {
            var f = fot as Fotspor;
            if (_rute != null && f.rett) {
                ut.add(new Valg("Finn ny vei", "herfra", :spor_finn, f.mot));
            }
            if (f.runde > 0) {
                ut.add(new Valg("Kortere vei", "hopp over " + langt(f.runde.toFloat()), :spor_runde, 0));
            }
            ut.add(new Valg("Flytt kartet", "", :flytt_vei, 0));
            ut.add(new Valg("Slutt å vise veien", "", :spor_slutt_vei, 0));
            if (iGang()) {
                ut.add(new Valg("Løpet", "poster, og avslutt", :lopsvalg, 0));
            }
            return ut;
        }
        if (s == S_HVOR) {
            var f = fot as Fotspor;
            steder = f.steder();
            for (var i = 0; i < steder.size(); i++) {
                var mot = steder[i][0];
                ut.add(new Valg("Til " + stedsnavn(mot), langt(f.lengde - steder[i][2]) + (mot == MOT_LOYPA ? ", " + vedStrekk(f.loypa[0]) : ""), :spor_vei, i));
            }
            return ut;
        }
        if (s == S_LAGRE) {
            ut.add(new Valg("Lagre turen", "i Garmin Connect", :lagre, 0));
            ut.add(new Valg("Ikke lagre", "", :spor_slett, 0));
            if (fot != null && (fot as Fotspor).antall > 0) {
                ut.add(new Valg("Vis veien tilbake", "i sporet ditt", :vei, 0));
                ut.add(new Valg("Finn start eller mål", "luftlinje på kartet", :finn, 0));
            }
            return ut;
        }
        return null;
    }

    private function gjor(hva as Symbol, n as Number) as Void {
        var l = lop;
        if (hva == :hent) {
            hentTall();
        } else if (hva == :apne_loype) {
            apne(n);
        } else if (hva == :om) {
            _oppstart = false;
            gaa(S_SEDEG);
        } else if (hva == :innst) {
            gaa(S_INNST);
        } else if (hva == :sider) {
            gaa(S_SIDER);
        } else if (hva == :side) {
            _uten = _uten ^ (1 << n);
            Storage.setValue("uten2", _uten);
            valg = linjer(S_SIDER);
        } else if (hva == :rolig) {
            Varsel.settRolig(!Varsel.rolig());
            provVarsel(Varsel.POST);
            valg = linjer(S_INNST);
        } else if (hva == :prov) {
            gaa(S_PROV);
        } else if (hva == :provrist) {
            gaa(S_PROVRIST);
        } else if (hva == :kjenn) {
            gaa(S_KJENN);
        } else if (hva == :spillrist) {
            spiller = 0;
            spillRist = true;
            gaa(S_SPILLER);
            provRist(0);
        } else if (hva == :ristingen) {
            Varsel.settPostrist(n);
            provRist(n);
            valg = linjer(S_PROVRIST);
        } else if (hva == :spill) {
            spiller = 0;
            spillRist = false;
            gaa(S_SPILLER);
            Varsel.prov(0);
        } else if (hva == :tone) {
            Varsel.settTone(n);
            Varsel.prov(n);
            valg = linjer(S_PROV);
        } else if (hva == :hor_varsel) {
            provVarsel(n);
        } else if (hva == :ved) {
            vedPost();
        } else if (hva == :spor_ved) {
            sporVed(n);
        } else if (hva == :se) {
            seInn(lopskart(visning), false);
        } else if (hva == :vei) {
            velgVei();
        } else if (hva == :spor_vei) {
            sporOm("Vise veien til " + stedsnavn(steder[n][0]) + "?", "Gå bare der du gikk før. Se opp for stup, vann og private tomter." + (iGang() ? " Resultatet viser at du fikk hjelp." : ""), :vis_vei, n, 0);
        } else if (hva == :vis_vei) {
            visVei(n);
        } else if (hva == :finn) {
            gaa(S_FINN);
        } else if (hva == :spor_finn) {
            finnVei(n);
        } else if (hva == :spor_sti) {
            sporOm("Følge stien?", (_fritt ? "Veien er etter kartet, og kartet kan ta feil. Se opp for stup, vann og private tomter." : "Det kan være gjerde, vei eller vann imellom. Velg vei selv.") + (iGang() ? " Resultatet viser at du fikk hjelp." : ""), :finn_sti, n, 0);
        } else if (hva == :finn_sti) {
            if (fot != null) {
                (fot as Fotspor).finn(n);
                begynnVei(_funnet);
            }
        } else if (hva == :spor_luft) {
            sporOm("Finne " + stedsnavn(n) + "?", "Du får se retningen og luftlinja. Klokka kjenner ikke stup og vann. Velg vei selv." + (iGang() ? " Resultatet viser at du fikk hjelp." : ""), :finn_sted, n, 0);
        } else if (hva == :finn_sted) {
            if (fot != null) {
                (fot as Fotspor).finn(n);
                begynnVei(null);
            }
        } else if (hva == :spor_runde) {
            sporOm("Hoppe over en runde?", "Du har vært her før. Da blir det " + langt((fot as Fotspor).runde.toFloat()) + " kortere. Se på kartet først: er det stup eller vann imellom, sier du nei.", :hopp_runde, 0, 0);
        } else if (hva == :spor_slutt_vei) {
            sporSlutt();
        } else if (hva == :lopsvalg) {
            gaa(S_VALG);
        } else if (hva == :flytt_vei) {
            var v = _veikart;
            seInn(v == null ? Visning.rundtAlt(d as Dictionary, veiBoks(), bredde) : v, true);
        } else if (hva == :hopp_runde) {
            (fot as Fotspor).hopp();
            _veikart = null;
            nyttVeikart();
            videre();
        } else if (hva == :slutt_vei) {
            (fot as Fotspor).slutt();
            videre();
        } else if (hva == :spor_her) {
            sporOm("Vise hvor du er?", "Resultatet viser at du så det.", :her, 0, 0);
        } else if (hva == :spor_hopp) {
            sporOm("Hoppe over " + postnavn(n) + "?", "Resultatet viser at du mangler posten.", :hopp, n, 0);
        } else if (hva == :spor_angre) {
            sporOm("Angre " + postnavn(n) + "?", "Da er posten ikke tatt, og du må dit igjen.", :angre, n, 0);
        } else if (hva == :spor_slutt) {
            sporOm("Avslutte løpet?", "Du har tatt " + tatte() + " av " + poster(antallPoster()) + ".", :slutt, 0, SPERRE);
        } else if (hva == :spor_slett) {
            sporOm("Slette turen?", "Tidene kan ikke hentes tilbake.", :slett, 0, SPERRE);
        } else if (hva == :lagre) {
            var ok = okt.lagre();
            glem();
            lop = null;
            if (ok) {
                gaa(S_LAGRET);
            } else {
                stopp("Klokka klarte ikke å lagre turen.", false);
            }
        } else if (hva == :slett) {
            okt.kast();
            glem();
            meny();
        } else if (l != null && hva == :knapp) {
            skjedde(l.knapp(n, naa(), fersk()));
        } else if (l != null && hva == :her) {
            l.hjelp.add(naa());
            lagre();
            visMeg();
        } else if (l != null && hva == :angre) {
            if (l.kanAngre() == n) { // GPS-en kan ha tatt en ny post mens spørsmålet sto der
                l.angre(n);
                if (fot != null) {
                    (fot as Fotspor).angre(n);
                }
                strekkMeter = _forStrekk;
                nyeStrekk();
                lagre();
                visning = foersteVisning();
            }
            videre();
        } else if (l != null && hva == :hopp) {
            l.hoppOver(n, naa());
            lagre();
            visning = foersteVisning();
            videre();
        } else if (l != null && hva == :slutt) {
            l.avslutt(naa());
            okt.merk(false);
            ferdig();
            if (viserVei()) { // den som gir seg, skal fortsatt få vist veien
                gaa(S_VEI);
            }
        }
    }

    // ---------- se på kartet ----------
    private function seInn(v as Utsnitt, medLoper as Boolean) as Void {
        _se = v;
        seMaate = 0;
        seKant = false;
        seLoper = medLoper;
        gaa(S_SE);
    }

    //! Et trykk på Opp eller Ned. Løpet går som før imens
    private function flyttKartet(ned as Number) as Void {
        var v = _se as Utsnitt;
        var q = d as Dictionary;
        var s = (bredde * SKRITT).toNumber() * ned;
        var ny = seMaate == 0 ? Visning.zoom(q, v, ned < 0) : (seMaate == 1 ? Visning.flytt(q, v, 0, s) : Visning.flytt(q, v, s, 0));
        seKant = ny.likt(v);
        _se = ny;
        fra = Tid.ms();
        kart.klargjor();
    }

    //! Fingeren på skjermen: 0 når den kommer, 1 mens den flyttes og 2 når den slipper
    function dra(slag as Number, x as Number, y as Number) as Void {
        if (skjerm == S_VEI && veiKart && slag == 0 && _veikart != null) { // fingeren kan også flytte på kartet når klokka viser vei
            seInn(_veikart as Utsnitt, true);
        }
        if (skjerm != S_SE) {
            return;
        }
        if (slag == 0) {
            _draFra = _se;
            _draX = x;
            _draY = y;
            drar = true;
        } else if (drar) {
            _se = Visning.flytt(d as Dictionary, _draFra as Utsnitt, _draX - x, _draY - y);
            seKant = false;
            drar = slag != 2;
            if (!drar) { // mens fingeren drar, er det nok å flytte det som alt er tegnet
                kart.klargjor();
            }
        }
        fra = Tid.ms();
        WatchUi.requestUpdate();
    }

    //! Skal skjermen overse fingeren? Bare når løperen ser på kartet, gjør den noe under løpet
    function fingerAv() as Boolean {
        return iGang() || viserVei() || skjerm == S_SE;
    }

    // ---------- veien tilbake ----------
    function viserVei() as Boolean {
        var f = fot;
        return f != null && f.viser();
    }

    //! Virker under løpet, etterpå, og når appen er åpnet på nytt
    private function velgVei() as Void {
        if (lop == null) {
            var id = Lager.sporId();
            var q = id == null ? null : Lager.loype(id);
            if (id == null || q == null) {
                Lager.slettSpor();
                stopp("Klokka har ikke noe spor å følge.", false);
                return;
            }
            if (d == null || !id.equals((d as Dictionary)["id"])) {
                _billett = billetten(id);
                bruk(q, Lager.hentet(id, q));
            }
            fot = Lager.hentSpor(pakke as Pakke);
        }
        var f = fot;
        if (f == null || f.antall == 0) {
            her = null;
            if (iGang()) {
                gaa(S_HER);
                til = fra + 8000;
            } else {
                stopp("Klokka har ikke noe spor å følge.", false);
            }
            return;
        }
        gaa(S_HVOR);
    }

    private function visVei(n as Number) as Void {
        (fot as Fotspor).vis(steder[n]);
        begynnVei(null);
    }

    //! Har løypa stier, leter klokka etter den korteste veien. Ellers er det bare luftlinja
    private function finnVei(n as Number) as Void {
        var s = Lager.stier((pakke as Pakke).id);
        var her = fersk();
        _leterEtter = n;
        _funnet = null;
        if (s == null || her == null || fot == null) {
            gjor(:spor_luft, n);
            return;
        }
        var i = n == MOT_START ? 0 : n;
        _leter = new Sti(s, her[0], her[1], (pakke as Pakke).x[i], (pakke as Pakke).y[i]);
        gaa(S_LETER);
    }

    //! Kalles hver gang skjermen er tegnet, og tegner den på nytt til søket er ferdig. Slik får ingen enkelt runde bruke for lang tid
    function letVidere() as Void {
        var l = _leter;
        if (l == null) {
            return;
        }
        l.steg();
        if (!l.ferdig) {
            WatchUi.requestUpdate();
            return;
        }
        _leter = null;
        Prove.si("vei " + l.lengde.format("%.0f") + " m");
        if (l.lengde < 0.0) {
            gjor(:spor_luft, _leterEtter);
            return;
        }
        _funnet = new Rute(l.vei());
        _fritt = l.fritt();
        gaa(S_VEIER);
    }

    //! Stien løperen følger nå, eller null
    function rute() as Rute? {
        var f = fot;
        return f != null && f.rett ? _rute : null;
    }

    private function begynnVei(ny as Rute?) as Void {
        _rute = ny;
        _funnet = null;
        utenfor = false;
        var l = lop;
        if (l != null && iGang()) {
            l.vei.add(naa());
        }
        lagre();
        veiKart = true.equals(Storage.getValue("veikart"));
        veiZoom = 0;
        _veikart = null;
        nyttVeikart();
        gaa(S_VEI);
    }

    private function sporSlutt() as Void {
        sporOm("Slutte å vise veien?", "Du kan slå den på igjen når du vil.", :slutt_vei, 0, 0);
    }

    //! Der løperen har gått, og på veien tilbake: går hun riktig?
    private function gaar(x as Float, y as Float, feil as Float, t as Number) as Void {
        var f = fot;
        if (f == null) {
            return;
        }
        if (!f.viser()) {
            f.gaatt(x, y, t);
            return;
        }
        var svar = f.folg(x, y, feil, t);
        if (svar == VEI_FRAMME) {
            Varsel.gi(Varsel.FRAMME);
            lagre();
            gaa(S_FRAMME);
            til = fra + 10000;
            return;
        }
        var r = rute();
        if (r != null) {
            r.naa(x, y);
            if (!utenfor && r.borte > 25.0 + feil) {
                utenfor = true;
                Varsel.gi(Varsel.FEIL_VEI);
            } else if (utenfor && r.borte < 15.0) {
                utenfor = false;
                Varsel.gi(Varsel.RETT_VEI);
            }
        }
        if (svar == VEI_FEIL || f.feilVei && t - _varslet > 15000) {
            _varslet = t;
            Varsel.gi(Varsel.FEIL_VEI);
        } else if (svar == VEI_SNUDD) {
            Varsel.gi(Varsel.RETT_VEI);
        }
        nyttVeikart();
    }

    //! Firkanten rundt veien videre, i desimeter
    private function veiBoks() as Array<Float> {
        var q = (fot as Fotspor).boks();
        var r = rute();
        for (var i = 0; r != null && i < r.punkter.size(); i += 2) {
            var x = r.punkter[i] * 10.0;
            var y = r.punkter[i + 1] * 10.0;
            q[0] = x < q[0] ? x : q[0];
            q[1] = y < q[1] ? y : q[1];
            q[2] = x > q[2] ? x : q[2];
            q[3] = y > q[3] ? y : q[3];
        }
        return q;
    }

    //! Kartet følger løperen, men tegnes bare på nytt når hun er kommet et stykke, eller veien svinger
    private function nyttVeikart() as Void {
        var f = fot;
        if (f == null || !f.viser() || !veiKart) {
            return;
        }
        var v = _veikart;
        var q = d as Dictionary;
        var fx = f.x * 10.0;
        var fy = f.y * 10.0;
        var rundt = null as Utsnitt?; // firkanten rundt et langt spor er mye å regne ut, så den regnes ut høyst én gang
        if (v != null && Regning.avstand(fx, fy, v.x, v.y) / 10.0 < v.radius() * (veiZoom == 0 ? 0.76 : 0.45)) {
            var ny = v;
            if (veiZoom == 0) {
                ny = Visning.rundtAlt(q, veiBoks(), bredde);
                rundt = ny;
            }
            if (ny.skala < v.skala * 1.35) {
                return;
            }
        }
        var u = rundt != null ? rundt : Visning.rundtAlt(q, veiBoks(), bredde);
        if (veiZoom > 0) { // rundt løperen, så hun kan se seg om
            u = new Utsnitt(fx, fy, 0.0, u.skala, u.bilde, bredde);
            for (var i = 0; i < veiZoom; i++) {
                u = Visning.zoom(q, u, true);
            }
        }
        _veikart = u;
        if (skjerm == S_VEI) {
            kart.klargjor();
        }
    }

    //! Dit løperen er på vei, på kartet med nord opp. null når klokka ikke vet det
    function kurs() as Float? {
        var r = retning;
        return r == null || !brukbar() ? null : r + _nord;
    }

    //! Dit pila skal peke, fra rett opp på skjermen og med klokka. null når klokka ikke vet hvilken vei løperen er vendt
    function pil() as Float? {
        var f = fot as Fotspor;
        var r = retning;
        if (r == null || !brukbar()) {
            return null;
        }
        var vei = rute();
        var s = vei == null ? f.sikte(25.0) : vei.sikte(25.0);
        return (Math.atan2(s[0] - f.x, f.y - s[1]) - r - _nord).toFloat();
    }

    function stedsnavn(mot as Number) as String {
        return mot == MOT_START ? "start" : (mot == MOT_LOYPA ? "løypa" : ((pakke as Pakke).slag[mot] == SLAG_MAAL ? "mål" : (pakke as Pakke).rekke ? "post~" + mot : "post~" + (pakke as Pakke).kode[mot]));
    }

    //! «mellom 3 og 4», eller «ved 42» i postplukk
    function vedStrekk(i as Number) as String {
        var p = pakke as Pakke;
        if (!p.rekke) {
            return "ved " + (p.slag[i] == SLAG_POST ? p.kode[i].toString() : (p.slag[i] == SLAG_START ? "start" : "mål"));
        }
        return "mellom " + (i == 1 ? "start" : (i - 1).toString()) + " og " + (p.slag[i] == SLAG_MAAL ? "mål" : i.toString());
    }

    //! «180 m» eller «1,2 km»
    static function langt(m as Float) as String {
        var n = ((m + 5.0) / 10.0).toNumber(); // hele ti meter
        if (n < 100) {
            return n * 10 + " m";
        }
        n = (n + 5) / 10;
        return n / 10 + "," + n % 10 + " km";
    }

    //! Det løypeleggeren har slått av. Løperen må få vite det før start
    function sperret() as String {
        var p = pakke as Pakke;
        if (p.seKart && p.seMeg) {
            return "";
        }
        return (p.seKart ? "«Her er jeg»" : (p.seMeg ? "«Se på kartet»" : "«Se på kartet» og «Her er jeg»")) + " er slått av i denne løypa. «Vis veien tilbake» virker alltid.";
    }

    private function billetten(id as String) as String {
        var l = Lager.loyper();
        for (var i = 0; i < l.size(); i++) {
            if (id.equals(l[i][0])) {
                return l[i][3];
            }
        }
        return "";
    }

    private function taImot() as Void {
        if (!Lager.legg(d as Dictionary, _billett)) {
            stopp("Klokka er full. Slett noen apper eller bilder på den.", false);
            return;
        }
        if (mangler() > 0) {
            gaa(S_HENTER);
            hentKart();
        } else {
            seDegFor();
        }
    }

    //! En løype som ligger på klokka fra før. Mangler det kart, hentes resten
    private function apne(i as Number) as Void {
        var l = Lager.loyper()[i];
        if (d == null || !(l[0]).equals(d["id"])) {
            var q = Lager.loype(l[0]);
            if (q == null) {
                stopp("Løypa er borte. Hent den på nytt.", true);
                return;
            }
            _billett = l[3];
            bruk(q, Lager.hentet(l[0], q));
        }
        if (mangler() > 0) {
            hentKart();
        }
        seDegFor();
    }

    // ---------- posisjonen og tiden ----------
    private function gps(paa as Boolean) as Void {
        if (paa == _gps) {
            return;
        }
        _gps = paa;
        if (!paa) {
            Position.enableLocationEvents(Position.LOCATION_DISABLE, method(:nyttSted));
            sted = null;
            return;
        }
        var valgene = {:acquisitionType => Position.LOCATION_CONTINUOUS};
        if (Position has :hasConfigurationSupport) { // så nøyaktig som klokka kan. Et løp varer sjelden så lenge at batteriet er noe problem
            var best = [Position.CONFIGURATION_GPS_GLONASS_GALILEO_BEIDOU_L1_L5, Position.CONFIGURATION_GPS_GLONASS_GALILEO_BEIDOU_L1, Position.CONFIGURATION_GPS_GALILEO] as Array<Position.Configuration>;
            for (var i = 0; i < best.size(); i++) {
                if (Position.hasConfigurationSupport(best[i])) {
                    valgene[:configuration] = best[i];
                    break;
                }
            }
        }
        Position.enableLocationEvents(valgene, method(:nyttSted));
    }

    function nyttSted(info as Position.Info) as Void {
        var p = info.position;
        if (p != null && !Prove.lopSelv()) {
            retning = info.heading;
            maaling(p.toDegrees(), Plass.feil(info.accuracy));
        }
    }

    //! grader er [bredde, lengde]
    function maaling(grader as Array<Double>, feil as Float) as Void {
        var p = pakke;
        var t = Tid.ms();
        if (p == null || sted != null && t - stedTid < 500) { // reglene tar høyst én måling i sekundet
            return;
        }
        var xy = Plass.sted(p.gps, grader);
        sted = [xy[0], xy[1], feil] as Array<Float>;
        stedTid = t;
        if (feil <= p.regler.grov) {
            gaar(xy[0], xy[1], feil, t);
        }
        _fart.legg(xy[0], xy[1], t);
        if (_varsel >= 0 && !_varselProve && varselBorte() > VARSEL_METER) {
            stans();
        }
        var l = lop;
        if (l != null && iGang()) {
            if (feil <= p.regler.grov) {
                _sist = naa();
            }
            var hendt = l.maaling(xy[0], xy[1], feil, naa());
            for (var i = 0; i < hendt.size(); i++) {
                skjedde(hendt[i]);
            }
        }
        if (!iGang() || skjerm == S_HER || skjerm == S_VEI || skjerm == S_SE && seLoper) {
            WatchUi.requestUpdate();
        }
    }

    //! Er posisjonen ny nok og god nok til at en post kan tas?
    function brukbar() as Boolean {
        var s = sted;
        var p = pakke;
        return s != null && p != null && s[2] <= p.regler.grov && Tid.ms() - stedTid <= p.regler.hullMs;
    }

    function fersk() as Array<Float>? {
        return brukbar() ? sted : null;
    }

    //! Et varsel under løpet. Riktig post og feil post slutter når løperen er på vei videre, eller trykker på en knapp
    private function varsle(hva as Number) as Void {
        stans();
        var s = sted;
        _varselX = s == null ? 0.0 : s[0];
        _varselY = s == null ? 0.0 : s[1];
        _varselProve = false;
        if (Varsel.rolig()) {
            Varsel.gi(hva);
        } else if (hva == Varsel.POST) {
            spillPost(Varsel.postrist(), true);
        } else {
            Varsel.gi(hva);
            if (hva == Varsel.FEIL) {
                _varsel = hva;
                _varselTid.start(method(:varselVidere), Varsel.FEIL_HVER, false);
            }
        }
    }

    //! Varselet for riktig post, én bit om gangen
    private function spillPost(rist as Number, lyd as Boolean) as Void {
        _varselRist = rist;
        _varsel = Varsel.POST;
        _varselBit = 0;
        _varselRunde = 0;
        _varselLyd = lyd;
        varselVidere();
    }

    //! Slik det er i løpet, men uten å se på hvor løperen er
    private function provVarsel(hva as Number) as Void {
        stans();
        _varselProve = true;
        if (hva == Varsel.POST && !Varsel.rolig()) {
            spillPost(Varsel.postrist(), true);
        } else {
            Varsel.gi(hva);
        }
    }

    //! Bare ristingen, uten lyd
    private function provRist(nr as Number) as Void {
        stans();
        _varselProve = true;
        spillPost(nr, false);
    }

    private function varselBorte() as Float {
        var s = sted;
        return s == null ? 0.0 : Regning.avstand(s[0], s[1], _varselX, _varselY);
    }

    //! Neste bit, eller varselet én gang til
    function varselVidere() as Void {
        if (_varsel < 0 || !_varselProve && !iGang()) {
            _varsel = -1;
            return;
        }
        var fart = _fart.naa();
        var borte = varselBorte();
        var siden = sted == null ? 0 : Tid.ms() - stedTid;
        if (_varsel == Varsel.FEIL) {
            _varsel = -1;
            if (Postvarsel.videre(borte, fart, siden, 1000)) {
                Varsel.gi(Varsel.FEIL);
            }
            return;
        }
        var bit = Varsel.POSTRIST[_varselRist];
        var ms = Varsel.lengde(bit);
        var antall = Varsel.POSTBITER[_varselRist];
        var forste = _varselBit == 0 && _varselRunde == 0;
        if (!forste && !_varselProve && !(_varselBit == 0 ? Postvarsel.staar(borte, fart) : Postvarsel.videre(borte, fart, siden, ms))) {
            Prove.si("varsel slutt " + borte.format("%.0f") + " m " + fart.format("%.1f") + " m/s");
            _varsel = -1;
            return;
        }
        Prove.si((_varselBit == 0 ? "varsel " + Varsel.POST : "bit " + (_varselBit + 1)) + " " + borte.format("%.0f") + " m");
        Varsel.rist(bit);
        if (_varselLyd && _varselBit < Varsel.POSTPIP) {
            Varsel.pip(Varsel.PIP[Varsel.POST], Varsel.TONER[Varsel.tone()]);
        }
        if (_varselBit == 0) {
            Varsel.lys();
        }
        _varselBit++;
        if (_varselBit == antall) {
            _varselBit = 0;
            _varselRunde++;
            ms = Varsel.POSTIGJEN - ms * (antall - 1);
            if (_varselRunde == 2 || _varselProve) {
                _varsel = -1;
                return;
            }
        }
        _varselTid.start(method(:varselVidere), ms, false);
    }

    //! Slutter med en gang. Rører ikke varsler som bare kommer én gang
    function stans() as Void {
        if (_varsel >= 0) {
            _varsel = -1;
            _varselTid.stop();
            Varsel.stans();
        }
    }

    //! Kalles hvert sekund
    function tikk() as Void {
        var t = Tid.ms();
        if (iGang() && fot != null && (_nyeste.size() == 0 || naa() - _nyeste[_nyeste.size() - 1][0] >= 5000)) {
            _nyeste.add([naa(), (fot as Fotspor).lopt] as Array<Numeric>);
            if (_nyeste.size() > 7) {
                _nyeste = _nyeste.slice(1, null) as Array<Array<Numeric>>;
            }
        }
        if (skjerm == S_LOP && visning == V_LOPET && serMeter() && !(lop as Postlop).meter) { // resultatet sier fra om hjelpen, som for «Her er jeg»
            (lop as Postlop).meter = true;
            lagre();
        }
        if (skjerm == S_SPILLER && t - fra >= (spillRist ? 4500 : 2000)) {
            spiller++;
            if (spiller >= (spillRist ? Varsel.POSTRIST.size() : Varsel.TONER.size())) {
                gaa(spillRist ? S_PROVRIST : S_PROV);
            } else {
                fra = t;
                if (spillRist) {
                    provRist(spiller);
                } else {
                    Varsel.prov(spiller);
                }
            }
        }
        if (skjerm == S_TALL) {
            if (t - tallUt >= 0) {
                stopp("Tallet gjelder ikke lenger.", true);
            } else if (t - _spurt >= SPOR && (!_spor || t - _spurt > 30000)) {
                seEtter();
            }
        }
        if (_igjen != 0 && t - _igjen >= 0) {
            _igjen = 0;
            nesteRute();
        } else if (_henter != null && t - (_henter[2] as Number) > 120000) { // svaret kom aldri
            _henter = null;
            Communications.cancelAllRequests();
            nesteRute();
        }
        if (til != 0 && t - til >= 0) {
            videre();
        }
        if ((skjerm == S_RESULTAT || skjerm == S_LAGRE) && !viserVei() && _gps && t - _sporTil >= 0) {
            gps(false);
        }
        if (viserVei() && !iGang()) {
            gpsBorte = !brukbar();
            if (t - _lagret > 30000) {
                lagre();
            }
        }
        if (iGang() || viserVei()) {
            if ((skjerm == S_VALG || skjerm == S_BEKREFT || skjerm == S_HVILKEN || skjerm == S_HVOR || skjerm == S_FINN || skjerm == S_VEIER || skjerm == S_VEIVALG) && t - fra > VENT || skjerm == S_SE && !drar && t - fra > SE_VENT) {
                videre();
            }
        }
        if (iGang()) {
            var uten = !brukbar();
            if (uten && !gpsBorte && t - _gpsFra > 15000) { // rett etter start og omstart må GPS-en få litt tid
                if (_gpsSagt == 0 || t - _gpsSagt > 60000) { // under trær kommer og går den. Da er én gang i minuttet nok
                    _gpsSagt = t;
                    Varsel.gi(Varsel.GPS);
                }
            }
            gpsBorte = uten && t - _gpsFra > 15000;
            if (t - _lagret > 30000) {
                lagre();
            }
        }
        WatchUi.requestUpdate();
    }

    // ---------- løpet ----------
    function iGang() as Boolean {
        var l = lop;
        return l != null && l.iGang();
    }

    //! Millisekunder fra start
    function naa() as Number {
        return Tid.ms() - _t0;
    }

    function begynn() as Void {
        if (!brukbar()) {
            return;
        }
        _t0 = Tid.ms();
        _startet = Tid.epoke();
        _sist = 0;
        var l = new Postlop(pakke as Pakke);
        l.begynn(0);
        lop = l;
        _gpsSagt = 0;
        Lager.slettSpor();
        var f = new Fotspor(pakke as Pakke);
        f.gaatt((sted as Array<Float>)[0], (sted as Array<Float>)[1], _t0);
        fot = f;
        strekkMeter = 0.0;
        nyeStrekk();
        gpsBorte = false;
        _gpsFra = _t0;
        okt.start();
        lagre();
        Varsel.gi(Varsel.START);
        visning = foersteVisning();
        gaa(S_LOP);
    }

    function fri() as Boolean {
        return !(pakke as Pakke).rekke;
    }

    //! Vil løperen ha denne siden? Det første kartet er alltid med
    function harSide(v as Number) as Boolean {
        return v == foersteVisning() || (_uten & (1 << v)) == 0;
    }

    private function foersteVisning() as Number {
        return fri() ? V_HELE : V_STREKK;
    }

    private function blaMellom(ned as Number) as Void {
        do {
            visning = (visning + ned + VISNINGER) % VISNINGER;
        } while (fri() && visning < V_HELE || visning == V_POST && har.size() == 0 || !harSide(visning));
    }

    function videre() as Void {
        if (viserVei()) {
            gaa(S_VEI);
        } else if (iGang()) {
            gaa(S_LOP);
        } else if (lop != null) {
            gaa(S_RESULTAT);
        } else {
            meny();
        }
    }

    //! Viser siden «Løp» hvor langt det er til posten nå?
    function serMeter() as Boolean {
        return iGang() && (pakke as Pakke).seMeg && (lop as Postlop).neste() != INGEN_POST && brukbar();
    }

    //! Hjelpen løperen fikk, til resultatet. "" når hun ikke fikk noen
    function hjelpen() as String {
        var l = lop as Postlop;
        var a = [] as Array<String>;
        if (l.hjelp.size() > 0) {
            a.add("så hvor du var");
        }
        if (l.meter) {
            a.add("så meter til posten");
        }
        if (l.vei.size() > 0) {
            a.add("fikk vist veien");
        }
        var t = "";
        for (var i = 0; i < a.size(); i++) {
            t += (i == 0 ? "Du " : (i == a.size() - 1 ? " og " : ", ")) + a[i];
        }
        return t;
    }

    //! Hvordan posten ble tatt, med de samme ordene som på nettsiden. "" når GPS-en så løperen der
    function merke(i as Number) as String {
        var l = lop as Postlop;
        if (l.maate[i] != TATT_KNAPP) {
            return "";
        }
        var m = l.avstand[i];
        return "med knappen" + (m < 0 ? ", ukjent sted" : (m > 60 ? ", " + langt(((m + 5) / 10 * 10).toFloat()) + " unna" : ""));
    }

    //! Regnes ut når en post er tatt, og ikke hvert sekund
    private function nyeStrekk() as Void {
        strekkene = Tider.strekk(pakke as Pakke, lop as Postlop);
        _nyeste = [] as Array<Array<Numeric>>;
    }

    //! Millisekunder per kilometer akkurat nå, eller -1
    function snittNaa() as Number {
        if (!brukbar() || _fart.naa() < 0.6) { // står løperen stille, finnes det ingen fart
            return -1;
        }
        var n = _nyeste.size();
        if (n < 4) {
            return -1;
        }
        var m = (_nyeste[n - 1][1] - _nyeste[0][1]).toFloat();
        return m < 25.0 ? -1 : ((_nyeste[n - 1][0] - _nyeste[0][0]) / m * 1000.0).toNumber();
    }

    private function skjedde(h as Array<Number>) as Void {
        var hva = h[0];
        if (hva == HENDT_HULL) {
            return;
        }
        var i = h[1];
        var l = lop as Postlop;
        post = i;
        Prove.si("hendt " + hva + " " + i + " " + naa());
        if (hva == HENDT_ANNEN) {
            varsle(Varsel.FEIL);
            gaa(S_FEILPOST);
            til = fra + 8000;
            return;
        }
        var forrige = 0;
        for (var k = 0; k < l.tid.size(); k++) {
            if (k != i && l.tatt(k) && l.tid[k] > forrige) {
                forrige = l.tid[k];
            }
        }
        strekktid = l.tid[i] - forrige;
        _forStrekk = strekkMeter;
        strekkMeter = fot == null ? 0.0 : (fot as Fotspor).lopt;
        nyeStrekk();
        if (hva == HENDT_POST) {
            okt.runde(l.maate[i] == TATT_KNAPP);
        } else {
            okt.merk(l.maate[i] == TATT_KNAPP);
        }
        if (fot != null && hva == HENDT_POST) {
            (fot as Fotspor).tatt(i);
        }
        if (hva == HENDT_MAAL) {
            if (fot != null) {
                (fot as Fotspor).slutt();
            }
            ferdig();
            return;
        }
        lagre();
        varsle(Varsel.POST);
        visning = foersteVisning();
        gaa(S_TATT);
        til = fra + 3000;
    }

    //! I mål, eller avsluttet
    private function ferdig() as Void {
        okt.stopp();
        lagre();
        _sporTil = Tid.ms() + ETTER;
        stans();
        Varsel.gi(Varsel.MAAL);
        gaa(S_RESULTAT);
    }

    private function sporOm(sporsmaalet as String, forklaring as String, ja as Symbol, n as Number, sperre as Number) as Void {
        sporsmaal = sporsmaalet;
        tekst = forklaring;
        _ja = ja;
        _jaNr = n;
        _sperre = sperre;
        gaa(S_BEKREFT);
    }

    //! I postplukk vet ikke klokka hvilken post løperen mener. Står det bare én i nærheten, er det den
    private function vedPost() as Void {
        var l = lop as Postlop;
        var n = l.neste();
        if (n != INGEN_POST) {
            sporVed(n);
            return;
        }
        var p = pakke as Pakke;
        var s = fersk();
        if (s != null) {
            var naer = INGEN_POST;
            var a = 1000000.0;
            var b = 1000000.0; // den nest nærmeste
            for (var i = 0; i < p.slag.size(); i++) {
                if (l.igjen(i)) {
                    var m = Regning.avstand(s[0], s[1], p.x[i], p.y[i]);
                    if (m < a) {
                        b = a;
                        a = m;
                        naer = i;
                    } else if (m < b) {
                        b = m;
                    }
                }
            }
            if (naer != INGEN_POST && l.tviler(naer, s) == TVIL_NEI && b > a + 1.6 * s[2]) {
                sporVed(naer);
                return;
            }
        }
        gaa(S_HVILKEN);
    }

    private function sporVed(i as Number) as Void {
        var tvil = (lop as Postlop).tviler(i, fersk());
        var maal = (pakke as Pakke).slag[i] == SLAG_MAAL;
        sporOm(maal ? "Er du i mål?" : "Er du ved " + postnavn(i) + "?", (tvil == TVIL_UTEN ? "Klokka vet ikke hvor du er nå. " : (tvil == TVIL_LANGT ? "Klokka tror du er et annet sted. " : "")) + "Resultatet viser at du brukte knappen.", :knapp, i, 0);
    }

    //! Kartet med løperen på. Nær løypa ser hun det fine kartet rundt seg. Ellers, og i postplukk, ser hun hele løypa med seg selv på
    private function visMeg() as Void {
        var s = fersk();
        her = null;
        if (s != null) {
            var q = d as Dictionary;
            var p = pakke as Pakke;
            var n = (lop as Postlop).neste();
            var bort = 1000000.0;
            for (var i = 1; i < p.x.size() && p.rekke; i++) {
                bort = Visning.minst(bort, Strek.fraStreken(p, i, s[0], s[1]));
            }
            herUte = false;
            herErHele = bort > 75.0;
            if (!herErHele) {
                her = Visning.rundt(q, Visning.strekk(q, n == INGEN_POST ? p.x.size() - 1 : n, bredde), s[0] * 10.0, s[1] * 10.0);
            } else {
                var v = helt(q);
                her = v;
                herUte = Regning.avstand(s[0], s[1], v.x / 10.0, v.y / 10.0) > v.radius();
            }
        }
        gaa(S_HER);
        til = fra + 15000;
    }

    //! Det skjermen skal vise av kartet nå, eller null når den viser noe annet
    function utsnitt() as Utsnitt? {
        if (d == null) {
            return null;
        }
        if (skjerm == S_SE) {
            return _se;
        }
        if (skjerm == S_HER) {
            return her;
        }
        if (viserVei()) {
            return veiKart ? _veikart : null;
        }
        if (lop == null || skjerm == S_RESULTAT || skjerm == S_LAGRE || visning >= V_TALL) {
            return null;
        }
        return lopskart(visning);
    }

    //! Kartet under løpet
    private function lopskart(v as Number) as Utsnitt {
        var q = d as Dictionary;
        if (v >= V_TALL) {
            v = foersteVisning();
        }
        if (v == V_HELE) {
            return helt(q);
        }
        var i = nesteEllerSist();
        return v == V_POST ? Visning.posten(q, i, bredde) : Visning.strekk(q, i, bredde);
    }

    //! Vises hele løypa, eller bare strekket?
    function alt() as Boolean {
        return fri() || skjerm == S_SE || skjerm == S_VEI || visning == V_HELE || skjerm == S_HER && herErHele;
    }

    private function helt(q as Dictionary) as Utsnitt {
        var v = _hele;
        if (v == null || v.skjerm != bredde) {
            v = Visning.hele(q, bredde);
            _hele = v;
        }
        return v;
    }

    //! Skal numrene være små?
    function smaatt(v as Utsnitt) as Boolean {
        return skjerm == S_SE || skjerm == S_VEI ? v.skala < 0.6 : alt();
    }

    //! Skal post i ha nummer i dette utsnittet?
    function visesNummer(i as Number, v as Utsnitt) as Boolean {
        var p = pakke as Pakke;
        if (p.slag[i] != SLAG_POST || !erMed(i)) {
            return false;
        }
        return skjerm != S_SE && skjerm != S_VEI || Regning.avstand(p.x[i], p.y[i], v.x / 10.0, v.y / 10.0) < v.radius();
    }

    //! Skal sted i tegnes? På strekket bare der det begynner og slutter, og posten etter
    function erMed(i as Number) as Boolean {
        if (alt()) {
            return true;
        }
        var n = nesteEllerSist();
        return i >= n - 1 && i <= n + 1;
    }

    function nesteEllerSist() as Number {
        var n = (lop as Postlop).neste();
        return n == INGEN_POST ? (pakke as Pakke).slag.size() - 1 : n;
    }

    // ---------- ord ----------
    //! «3 (42)», eller bare koden i postplukk. Mellomrommet deles ikke
    function postnavn(i as Number) as String {
        var p = pakke as Pakke;
        return p.slag[i] == SLAG_MAAL ? "mål" : (p.rekke ? i + "~(" + p.kode[i] + ")" : p.kode[i].toString());
    }

    function beskrivelse(i as Number) as String {
        var p = pakke as Pakke;
        var po = p.poeng;
        return (p.knekk[i] != null ? "Streken knekker. Følg streken på kartet. " : (po != null && po[i] > 0 ? po[i].toString() + " poeng. " : "")) + (((d as Dictionary)["p"] as Array<Array>)[i][4] as String);
    }

    //! Det som står ved posten på kartet: nummeret, eller koden og poengene i postplukk
    function merket(i as Number) as String {
        var p = pakke as Pakke;
        var po = p.poeng;
        return p.rekke ? i.toString() : (po != null && po[i] > 0 ? p.kode[i] + " · " + po[i] + " p" : p.kode[i].toString());
    }

    //! Knekker streken til neste post? Svaret er det samme hele strekket. Skiftet det underveis, ville klokka røpet hvor løperen er
    function knekker() as Boolean {
        var n = lop == null ? INGEN_POST : (lop as Postlop).neste();
        return n != INGEN_POST && n > 0 && (pakke as Pakke).knekk[n] != null;
    }

    function antallPoster() as Number {
        var s = (pakke as Pakke).slag;
        var n = 0;
        for (var i = 0; i < s.size(); i++) {
            n += s[i] == SLAG_POST ? 1 : 0;
        }
        return n;
    }

    function tatte() as Number {
        var l = lop as Postlop;
        var s = (pakke as Pakke).slag;
        var n = 0;
        for (var i = 0; i < s.size(); i++) {
            n += s[i] == SLAG_POST && l.tatt(i) ? 1 : 0;
        }
        return n;
    }

    static function poster(n as Number) as String {
        return n + (n == 1 ? "~post" : "~poster"); // ~ er et mellomrom som ikke deles
    }

    // ---------- når appen stopper midt i ----------
    function lagre() as Void {
        var l = lop;
        if (l != null) {
            _lagret = Tid.ms();
            var alt = [] as Array<Storage.ValueType>;
            alt.add((pakke as Pakke).id);
            alt.add(_startet);
            alt.add(_sist);
            alt.add(l.tilstand() as Storage.ValueType);
            alt.add(l.slutt != null);
            alt.add(strekkMeter);
            Lager.sett("lop", alt, (pakke as Pakke).id);
        }
        var f = fot;
        if (f != null && f.antall > 0) {
            _lagret = Tid.ms();
            Lager.leggSpor((pakke as Pakke).id, f);
        }
    }

    private function glem() as Void {
        Storage.deleteValue("lop");
    }

    //! Klokka lukker appen. Turen lagres, så ingenting blir borte
    function avslutt() as Void {
        lagre();
        if (lop != null && okt.finnes()) {
            okt.lagre();
        }
        gps(false);
    }

    //! Fortsetter løpet som gikk da appen stoppet
    private function fortsett() as Boolean {
        var t = Storage.getValue("lop");
        if (!(t instanceof Array) || t.size() < 5) {
            return false;
        }
        var q = Lager.loype(t[0] as String);
        if (q == null || Pakke.sjekk(q) != PAKKE_OK) {
            glem();
            return false;
        }
        _billett = billetten(t[0] as String);
        bruk(q, Lager.hentet(t[0] as String, q));
        var f = Lager.hentSpor(pakke as Pakke);
        fot = f == null ? new Fotspor(pakke as Pakke) : f;
        var p = new Postlop(pakke as Pakke);
        p.fortsett(t[3] as Array);
        lop = p;
        _startet = t[1] as Number;
        _sist = t[2] as Number;
        strekkMeter = t.size() > 5 ? t[5] as Float : 0.0;
        nyeStrekk();
        if (t[4] as Boolean) {
            (fot as Fotspor).slutt();
            gaa(S_RESULTAT);
            return true;
        }
        var sek = Tid.epoke() - _startet;
        if (sek * 1000.0 < _sist || sek > 6 * 3600) { // klokka er stilt, eller løpet er glemt
            p.avslutt(_sist);
            (fot as Fotspor).slutt();
            lagre();
            gaa(S_RESULTAT);
            return true;
        }
        _t0 = Tid.ms() - sek * 1000;
        _gpsFra = Tid.ms();
        p.hull.add(_sist);
        p.hull.add(naa());
        okt.start();
        visning = foersteVisning();
        if (mangler() > 0) {
            hentKart();
        }
        Varsel.gi(Varsel.START);
        gaa(S_VIDERE);
        til = fra + 5000;
        return true;
    }
}
