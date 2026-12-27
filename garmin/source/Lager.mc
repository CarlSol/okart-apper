import Toybox.Application.Storage;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

// Det som ligger på klokka når appen er lukket:
//   loyper       [[id, navn, kart, billett], …], den nyeste først
//   l:<id>       løypa slik den kom, uten billetten
//   sti:<id>     stiene i løypa, og fare:<id> stedene det ikke er trygt å gå. For seg, så de bare er i minnet når klokka leter etter en vei
//   h:<id>       hvilke ruter som er hentet: [[0, 1, …], …], én liste per bilde
//   r:<id>:k:i   kartrute i i bilde k
//   spor         der løperen har gått: [løypa, når det sist ble lagret, Fotspor.tilstand()]. Ligger til neste løp, og aldri mer enn et døgn
//   spor:<c>     del c av sporet
//   lop          løpet som går, eller som ikke er lagret ennå: [id, da det startet, siste måling, tilstanden, avsluttet]
module Lager {
    const MANGE = 5; // så mange løyper ligger på klokka

    function loyper() as Array<Array<String>> {
        var a = Storage.getValue("loyper");
        return (a instanceof Array ? a : []) as Array<Array<String>>;
    }

    function loype(id as String) as Dictionary? {
        var d = Storage.getValue("l:" + id);
        return d instanceof Dictionary ? d as Dictionary : null;
    }

    const STIER = ["sti", "fare"] as Array<String>; // de hentes hver for seg, for klokka tar ikke imot mer enn rundt 16 kB om gangen

    //! Nummeret i STIER på det som mangler, eller -1 når alt er her
    function manglerStier(id as String) as Number {
        for (var i = 0; i < STIER.size(); i++) {
            if (Storage.getValue(STIER[i] + ":" + id) == null) {
                return i;
            }
        }
        return -1;
    }

    function leggStier(id as String, i as Number, verdi as Dictionary) as Boolean {
        try {
            return sett(STIER[i] + ":" + id, verdi as Storage.ValueType, id);
        } catch (e) { // for stort til å lagres. Løypa er like god, men klokka viser bare luftlinja
            return false;
        }
    }

    //! Stiene og de farlige stedene i løypa, eller null når de ikke er her, eller ikke er hele
    function stier(id as String) as Dictionary? {
        if (manglerStier(id) >= 0) {
            return null;
        }
        var d = {} as Dictionary;
        for (var i = 0; i < STIER.size(); i++) {
            d.put(STIER[i], Storage.getValue(STIER[i] + ":" + id) as Object);
        }
        return Sti.finnes(d) ? d : null;
    }

    //! Ingen ruter hentet
    function tomt(d as Dictionary) as Array<Array<Number>> {
        var b = d["b"] as Array;
        var ut = [] as Array<Array<Number>>;
        for (var k = 0; k < b.size(); k++) {
            var n = ((b[k] as Dictionary)["l"] as Array).size();
            var h = new [n] as Array<Number>;
            for (var i = 0; i < n; i++) {
                h[i] = 0;
            }
            ut.add(h);
        }
        return ut;
    }

    function hentet(id as String, d as Dictionary) as Array<Array<Number>> {
        var h = Storage.getValue("h:" + id);
        return h instanceof Array ? h as Array<Array<Number>> : tomt(d);
    }

    //! Legger løypa øverst. Den samme løypa sendt på nytt tar plassen til den gamle. Svarer false når klokka er full
    function legg(d as Dictionary, billett as String) as Boolean {
        var id = d["id"] as String;
        slett(id);
        var alle = loyper();
        while (alle.size() >= MANGE) {
            slett(alle[alle.size() - 1][0]);
            alle = loyper();
        }
        if (!sett("l:" + id, d as Storage.ValueType, id)) {
            return false;
        }
        var ny = [[id, d["navn"] as String, d["kart"] as String, billett]] as Array<Array<String>>;
        ny.addAll(loyper());
        return sett("loyper", ny as Storage.ValueType, id);
    }

    function slett(id as String) as Void {
        var d = loype(id);
        if (d != null) {
            var h = hentet(id, d);
            for (var k = 0; k < h.size(); k++) {
                for (var i = 0; i < h[k].size(); i++) {
                    if (h[k][i] == 1) {
                        Storage.deleteValue(rute(id, k, i));
                    }
                }
            }
        }
        Storage.deleteValue("h:" + id);
        Storage.deleteValue("l:" + id);
        for (var i = 0; i < STIER.size(); i++) {
            Storage.deleteValue(STIER[i] + ":" + id);
        }
        if (id.equals(sporId())) {
            slettSpor();
        }
        var alle = loyper();
        for (var i = alle.size() - 1; i >= 0; i--) {
            if (id.equals(alle[i][0])) {
                alle.remove(alle[i]);
                Storage.setValue("loyper", alle as Storage.ValueType);
            }
        }
    }

    function rute(id as String, k as Number, i as Number) as String {
        return "r:" + id + ":" + k + ":" + i;
    }

    function leggRute(id as String, k as Number, i as Number, bilde as WatchUi.BitmapResource or Graphics.BitmapReference, h as Array<Array<Number>>) as Boolean {
        if (!sett(rute(id, k, i), bilde, id)) {
            return false;
        }
        h[k][i] = 1;
        return sett("h:" + id, h as Storage.ValueType, id);
    }

    function hentRute(id as String, k as Number, i as Number) as Graphics.BitmapType? {
        return Storage.getValue(rute(id, k, i)) as Graphics.BitmapType?;
    }

    // ---------- sporet ----------
    //! Løypa det lagrede sporet hører til, eller null når det ikke er noe
    function sporId() as String? {
        var t = Storage.getValue("spor");
        return t instanceof Array && t.size() == 3 && t[0] instanceof String ? t[0] as String : null;
    }

    //! Skriver bare de delene som er endret siden sist
    function leggSpor(id as String, s as Fotspor) as Void {
        var siste = (s.antall - 1) / SPOR_DEL;
        for (var c = s.skitten; c <= siste && s.antall > 0; c++) {
            if (!sett("spor:" + c, s.deler[c] as Storage.ValueType, id)) {
                return;
            }
        }
        s.skitten = s.deler.size();
        var alt = [] as Array<Storage.ValueType>;
        alt.add(id);
        alt.add(Tid.epoke());
        alt.add(s.tilstand() as Storage.ValueType);
        sett("spor", alt as Storage.ValueType, id);
    }

    function hentSpor(p as Pakke) as Fotspor? {
        var t = Storage.getValue("spor");
        if (!p.id.equals(sporId())) {
            return null;
        }
        var q = (t as Array)[2] as Array;
        var deler = [] as Array<Array<Number>>;
        for (var c = 0; c * SPOR_DEL < q[0]; c++) {
            var a = Storage.getValue("spor:" + c);
            if (!(a instanceof Array)) {
                return null;
            }
            deler.add(a as Array<Number>);
        }
        var s = new Fotspor(p);
        s.fortsett(q, deler);
        return s;
    }

    //! Et spor er til for å komme hjem igjen. Etter et døgn er det borte
    function ryddSpor() as Void {
        var t = Storage.getValue("spor");
        if (t instanceof Array) {
            var sek = Tid.epoke() - (t[1] as Number);
            if (sek < 0 || sek > 86400) {
                slettSpor();
            }
        }
    }

    function slettSpor() as Void {
        Storage.deleteValue("spor");
        for (var c = 0; c < SPOR_DELER; c++) {
            Storage.deleteValue("spor:" + c);
        }
    }

    //! Lagrer. Er klokka full, slettes den eldste løypa som ikke er den vi holder på med
    function sett(navn as String, verdi as Storage.ValueType, behold as String) as Boolean {
        for (var forsok = 0; forsok <= MANGE; forsok++) {
            try {
                Storage.setValue(navn, verdi);
                return true;
            } catch (e instanceof Lang.StorageFullException) {
                var alle = loyper();
                var i = alle.size() - 1;
                if (i >= 0 && behold.equals(alle[i][0])) {
                    i--;
                }
                if (i < 0) {
                    return false;
                }
                slett(alle[i][0]);
            }
        }
        return false;
    }
}
