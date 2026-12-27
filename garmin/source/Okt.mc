import Toybox.Activity;
import Toybox.ActivityRecording;
import Toybox.FitContributor;
import Toybox.Lang;

// Turen slik klokka lagrer den: en vanlig løpeøkt med én runde per post. Går det galt her, skal løpet gå videre likevel.
class Okt {
    static var av as Boolean = false; // bare enhetsprøvene slår den av: klokka tåler ikke mange økter rett etter hverandre
    private var _s as ActivityRecording.Session?;
    private var _medKnapp as FitContributor.Field? = null; // 1 på runden når løperen sa selv at hun var ved posten

    function start() as Void {
        if (av) {
            return;
        }
        try {
            var s = ActivityRecording.createSession({:name => "O-kart", :sport => Activity.SPORT_RUNNING, :subSport => Activity.SUB_SPORT_GENERIC});
            felt(s);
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

    //! Uten feltet er turen like god ellers, så en feil her skal ikke stoppe den
    private function felt(s as ActivityRecording.Session) as Void {
        _medKnapp = null;
        try {
            var f = s.createField("med_knapp", 0, FitContributor.DATA_TYPE_UINT8, {:mesgType => FitContributor.MESG_TYPE_LAP, :units => "1=ja"});
            f.setData(0);
            _medKnapp = f;
        } catch (e) {
        }
    }

    //! Ble posten på slutten av denne runden tatt med knappen?
    function merk(knapp as Boolean) as Void {
        var f = _medKnapp;
        if (f != null) {
            f.setData(knapp ? 1 : 0);
        }
    }

    //! Ikke i mål: der slutter runden av seg selv når økten stopper, og en til ville blitt tom
    function runde(knapp as Boolean) as Void {
        merk(knapp);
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
