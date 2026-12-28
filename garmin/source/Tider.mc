import Toybox.Lang;

// Tallene på tidssidene. Navnene og reglene står i felles/tider/les-meg.md, og alle appene prøves mot de samme eksemplene.
// Ingen skjerm eller klokkeslett her. Tider er hele millisekunder fra start, og avstander er meter.
const TID_FOERST = 2; // så mange poster må være tatt før vi gjetter på tiden i mål
const TID_NOK = 100.0; // så mange meter må løperen ha løpt før det blir en snittid
const TID_TREGT = 30000; // så mye mer enn vanlig må et strekk ta før det regnes som forsinket, og minst en firedel

module Tider {
    //! Posten som ble tatt sist, eller INGEN_POST
    function sist(l as Postlop) as Number {
        var svar = INGEN_POST;
        for (var i = 0; i < l.tid.size(); i++) {
            if (l.tatt(i) && (svar == INGEN_POST || l.tid[i] >= l.tid[svar])) {
                svar = i;
            }
        }
        return svar;
    }

    //! Tiden siden forrige post, eller siden start
    function strekktid(l as Postlop, naa as Number) as Number {
        var s = sist(l);
        return s == INGEN_POST ? naa : naa - l.tid[s];
    }

    function tatte(p as Pakke, l as Postlop) as Number {
        var n = 0;
        for (var i = 0; i < p.slag.size(); i++) {
            n += p.slag[i] == SLAG_POST && l.tatt(i) ? 1 : 0;
        }
        return n;
    }

    function igjen(p as Pakke, l as Postlop) as Number {
        var n = 0;
        for (var i = 0; i < p.slag.size(); i++) {
            n += l.igjen(i) ? 1 : 0;
        }
        return n;
    }

    //! Luftlinje langs strekkene fra sted a til sted b, og gjennom passeringsstedet der streken går dit
    function luft(p as Pakke, a as Number, b as Number) as Float {
        var m = 0.0;
        for (var i = a + 1; i <= b; i++) {
            m += p.langt(i);
        }
        return m;
    }

    //! Luftlinje som er igjen, regnet fra forrige post. Den står stille på strekket, så den ikke røper hvor langt løperen er kommet. -1 i postplukk
    function luftIgjen(p as Pakke, l as Postlop) as Float {
        if (!p.rekke) {
            return -1.0;
        }
        var s = sist(l);
        return luft(p, s == INGEN_POST ? 0 : s, p.slag.size() - 1);
    }

    //! Tid per post så langt, eller -1
    function perPost(p as Pakke, l as Postlop) as Number {
        var n = tatte(p, l);
        var s = sist(l);
        return n == 0 || s == INGEN_POST ? -1 : l.tid[s] / n;
    }

    //! Millisekunder per kilometer, eller -1 når det er for kort å regne på
    function snitt(ms as Number, meter as Float) as Number {
        return meter < TID_NOK ? -1 : (ms / meter * 1000.0).toNumber();
    }

    //! Antatt tid i mål, eller -1 når vi ikke vet nok
    function antatt(p as Pakke, l as Postlop, naa as Number) as Number {
        var s = sist(l);
        var tatt = tatte(p, l);
        if (tatt < TID_FOERST || s == INGEN_POST) {
            return -1;
        }
        var tid = l.tid[s];
        var fort = 0.0; // resten av løypa i samme fart fra forrige post
        var sent = 0.0; // det samme når løperen alt har brukt lenger tid på strekket enn hun pleier: alt etter dette strekket gjenstår
        if (p.rekke) {
            var lengde = luft(p, 0, s);
            if (lengde < 1.0) {
                return -1;
            }
            var fart = tid / lengde;
            var n = l.neste();
            var slutt = p.slag.size() - 1;
            fort = tid + fart * luft(p, s, slutt);
            sent = naa + fart * luft(p, n == INGEN_POST ? slutt : n, slutt);
        } else {
            var fart = tid.toFloat() / tatt;
            var rest = igjen(p, l) + (p.slag[p.slag.size() - 1] == SLAG_MAAL ? 1 : 0);
            fort = tid + fart * rest;
            sent = naa + fart * (rest > 0 ? rest - 1 : 0);
        }
        return (fort > sent ? fort : sent).toNumber();
    }

    //! Pulssonen løperen er i, 0 til 4, og hvor langt inne i den, 0 til 1. soner er seks grenser. null når klokka ikke har dem
    function sone(slag as Number, soner as Array<Number>?) as Array<Numeric>? {
        if (soner == null || soner.size() < 6) {
            return null;
        }
        for (var i = 0; i < 5; i++) {
            if (slag <= soner[i + 1] || i == 4) {
                var bredde = soner[i + 1] - soner[i];
                var del = bredde <= 0 ? 0.0 : (slag - soner[i]) / bredde.toFloat();
                return [i, del < 0.0 ? 0.0 : (del > 1.0 ? 1.0 : del)] as Array<Numeric>;
            }
        }
        return null;
    }

    function minutter(ms as Number) as Number {
        return (ms + 30000) / 60000;
    }

    //! Strekkene løperen har løpt, i den rekkefølgen hun tok postene: [posten, tiden på strekket, luftlinjen dit fra forrige post]
    function strekk(p as Pakke, l as Postlop) as Array<Array<Numeric>> {
        var ut = [] as Array<Array<Numeric>>;
        var r = l.resultat();
        var forrige = 0;
        for (var n = 0; n < r.size(); n++) {
            var i = r[n][0];
            if (r[n][1] >= 0) {
                ut.add([i, r[n][1], p.rekke ? luft(p, forrige, i) : Regning.avstand(p.x[forrige], p.y[forrige], p.x[i], p.y[i])] as Array<Numeric>);
                forrige = i;
            }
        }
        return ut;
    }

    //! Så mye lenger tid enn hun pleier, brukte løperen på det siste strekket. 0 når det var omtrent som vanlig, eller når vi ikke vet hva vanlig er
    function forsinket(s as Array<Array<Numeric>>) as Number {
        var n = s.size() - 1; // det siste sammenlignes med den midterste farten på de andre
        if (n < 2 || s[n][2] < 1.0) {
            return 0;
        }
        var fart = [] as Array<Float>;
        for (var i = 0; i < n; i++) {
            if (s[i][2] >= 1.0) {
                fart.add((s[i][1] / s[i][2]).toFloat());
                for (var k = fart.size() - 1; k > 0 && fart[k] < fart[k - 1]; k--) {
                    var f = fart[k];
                    fart[k] = fart[k - 1];
                    fart[k - 1] = f;
                }
            }
        }
        if (fart.size() < 2) {
            return 0;
        }
        var m = fart.size() / 2;
        var vanlig = (fart.size() % 2 == 1 ? fart[m] : (fart[m - 1] + fart[m]) / 2.0) * s[n][2];
        var mer = s[n][1] - vanlig;
        return mer > TID_TREGT && mer > vanlig / 4.0 ? mer.toNumber() : 0;
    }
}
