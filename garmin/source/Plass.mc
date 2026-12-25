import Toybox.Lang;
import Toybox.Position;

// Fra GPS til plass i utsnittet. Telefonen har alt regnet ut tolv tall for hver løype, så klokka slipper kartprojeksjoner:
//   g[0], g[1]    lengde- og breddegraden vi regner fra, ganger ti millioner
//   g[2] til g[6]   x i desimeter = g[2] + g[3]·o + g[4]·a + g[5]·o·a + g[6]·o·o, der o og a er tusendels grader øst og nord for det stedet
//   g[7] til g[11]  y på samme måte
module Plass {
    //! Meter fra hjørnet av utsnittet: [x, y]. grader er svaret fra Position.Location.toDegrees(): [bredde, lengde]
    function sted(g as Array, grader as Array<Double>) as Array<Float> {
        // Trekk fra med Double. Float har for få siffer: på 60 grader nord bommer den med opptil 20 cm
        var o = ((grader[1] * 10000000 - g[0]) / 10000).toFloat();
        var a = ((grader[0] * 10000000 - g[1]) / 10000).toFloat();
        return [regn(g, 2, o, a), regn(g, 7, o, a)];
    }

    function regn(g as Array, i as Number, o as Float, a as Float) as Float {
        var dm = g[i] + g[i + 1] * o + g[i + 2] * a + g[i + 3] * o * a + g[i + 4] * o * o;
        return dm.toFloat() / 10.0;
    }

    //! Feilen i meter. Klokka sier bare om GPS-en er god eller brukbar, og Garmin oppgir ikke hva det betyr. 8 og 18 er gjetninger til vi har målt i skogen.
    //! «Dårlig» er en måling med for få satellitter, og «sist kjent» er ingen måling. De får 30, og det er mer enn grensen i reglene, så de brukes aldri
    function feil(kvalitet as Position.Quality) as Float {
        if (kvalitet == Position.QUALITY_GOOD) {
            return 8.0;
        }
        return kvalitet == Position.QUALITY_USABLE ? 18.0 : 30.0;
    }
}
