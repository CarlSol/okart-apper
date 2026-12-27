import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;

// Skrift og mål. Alle mål er deler av skjermens bredde, så de samme skjermene passer på alle klokkene.
module Skrift {
    const TYKK = ["RobotoCondensedBold", "RobotoBold", "RobotoMedium", "RobotoBlack"] as Array<String>;
    const TYNN = ["RobotoCondensedRegular", "RobotoCondensed", "RobotoRegular"] as Array<String>;
    var _husk as Dictionary = {};
    var _faste as Boolean = false; // klokka har bare sine egne størrelser, som Forerunner 255

    //! Skrift der bokstavene er s punkter fra topp til bunn, omtrent som på nettsiden
    function font(s as Numeric, tykk as Boolean) as Graphics.FontType {
        var n = (s * 1.17 / 2.0 + 0.5).toNumber() * 2;
        var navn = tykk ? n : -n;
        var f = _husk[navn];
        if (f == null) {
            if (_husk.size() > 24) {
                _husk = {};
            }
            if (Graphics has :getVectorFont) {
                f = Graphics.getVectorFont({:face => tykk ? TYKK : TYNN, :size => n});
            }
            if (f == null) {
                _faste = true;
                f = innebygd(n);
            }
            _husk[navn] = f;
        }
        return f as Graphics.FontType;
    }

    //! Klokkas egne store tall, når teksten bare er tall og kolon. De vanlige bokstavene er for små til å leses i fart. null når de ikke trengs
    function storeTall(dc as Graphics.Dc, t as String, s as Numeric, plass as Numeric) as Graphics.FontType? {
        font(s, true);
        if (!_faste || t.length() == 0) {
            return null;
        }
        var tegn = t.toCharArray();
        for (var i = 0; i < tegn.size(); i++) {
            if ("0123456789:,-".find(tegn[i].toString()) == null) {
                return null;
            }
        }
        var alle = [Graphics.FONT_NUMBER_THAI_HOT, Graphics.FONT_NUMBER_HOT, Graphics.FONT_NUMBER_MEDIUM, Graphics.FONT_NUMBER_MILD] as Array<Graphics.FontDefinition>;
        for (var i = 0; i < alle.size(); i++) {
            if (Graphics.getFontAscent(alle[i]) - Graphics.getFontDescent(alle[i]) <= s * 1.05 && dc.getTextWidthInPixels(t, alle[i]) <= plass) {
                return alle[i];
            }
        }
        return null;
    }

    //! Den største av klokkas egne som får plass
    function innebygd(n as Number) as Graphics.FontType {
        var alle = [Graphics.FONT_LARGE, Graphics.FONT_MEDIUM, Graphics.FONT_SMALL, Graphics.FONT_TINY, Graphics.FONT_XTINY] as Array<Graphics.FontDefinition>;
        for (var i = 0; i < alle.size(); i++) {
            if (Graphics.getFontHeight(alle[i]) <= n * 1.15) {
                return alle[i];
            }
        }
        return Graphics.FONT_XTINY;
    }

    //! Så bred er skjermen i høyden y, med litt luft til kanten
    function bredde(b as Number, y as Numeric) as Float {
        var r = b / 2.0;
        var a = r * r - (y - r) * (y - r);
        return a <= 0.0 ? 0.0 : 2.0 * Math.sqrt(a).toFloat() - b * 0.05;
    }

    function smalest(b as Number, y0 as Numeric, y1 as Numeric) as Float {
        return Visning.minst(bredde(b, y0), bredde(b, y1));
    }

    //! Ringen er 30 meter ute i terrenget, men aldri så liten at den ikke synes
    function ring(b as Number, skala as Float) as Float {
        var r = 30.0 * skala;
        return r > b * 0.033 ? r : b * 0.033;
    }

    function nummer(b as Number, hele as Boolean) as Float {
        return b * (hele ? 0.062 : 0.082);
    }

    //! Teksten i linjer som får plass. ~ er et mellomrom som ikke deles
    function linjer(dc as Graphics.Dc, t as String, f as Graphics.FontType, bred as Numeric) as Array<String> {
        var ut = [] as Array<String>;
        var rest = t;
        while (rest.length() > 0) {
            var i = rest.find(" ");
            var o = rent(i == null ? rest : rest.substring(0, i) as String);
            rest = i == null ? "" : rest.substring(i + 1, rest.length()) as String;
            if (o.length() == 0) {
                continue;
            }
            var n = ut.size();
            if (n > 0 && dc.getTextWidthInPixels(ut[n - 1] + " " + o, f) <= bred) {
                ut[n - 1] = ut[n - 1] + " " + o;
            } else {
                ut.add(o);
            }
        }
        return ut;
    }

    function rent(t as String) as String {
        var i = t.find("~");
        return i == null ? t : t.substring(0, i) + " " + t.substring(i + 1, t.length());
    }
}
