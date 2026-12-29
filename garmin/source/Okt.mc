import Toybox.Activity;
import Toybox.ActivityRecording;
import Toybox.Lang;

// Turen slik klokka lagrer den: en vanlig løpeøkt med én runde per post. Går det galt her, skal løpet gå videre likevel.
class Okt {
    static var av as Boolean = false; // bare enhetsprøvene slår den av: klokka tåler ikke mange økter rett etter hverandre
    private var _s as ActivityRecording.Session?;

    function start() as Void {
        if (av) {
            return;
        }
        try {
            var s = ActivityRecording.createSession({:name => "O-kart", :sport => Activity.SPORT_RUNNING, :subSport => Activity.SUB_SPORT_GENERIC});
            if (s.start()) {
                _s = s;
            }
        } catch (e) {
            _s = null;
        }
    }

    function finnes() as Boolean {
        return _s != null;
    }

    function runde() as Void {
        var s = _s;
        if (s != null && s.isRecording()) {
            s.addLap();
        }
    }

    function stopp() as Void {
        var s = _s;
        if (s != null && s.isRecording()) {
            s.stop();
        }
    }

    function lagre() as Boolean {
        var s = _s;
        stopp();
        _s = null;
        return s != null && s.save();
    }

    function kast() as Void {
        var s = _s;
        stopp();
        _s = null;
        if (s != null) {
            s.discard();
        }
    }
}
