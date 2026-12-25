import Toybox.Application.Storage;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

// Det som ligger på klokka når appen er lukket:
//   eldre13      løperen har sagt at hun har fylt 13
//   loyper       [[id, navn, kart, billett], …], den nyeste først
//   l:<id>       løypa slik den kom, uten billetten
//   h:<id>       hvilke ruter som er hentet: [[0, 1, …], …], én liste per bilde
//   r:<id>:k:i   kartrute i i bilde k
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
