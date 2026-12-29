import Combine
import CoreLocation
import Foundation
import KlokkeKjerne
import UserNotifications
import WatchKit

/// Sier fra til skjermene når noe er endret. Uten dette tegner SwiftUI dem ikke på nytt, for det er den samme klokka som sist.
extension Klokke: @retroactive ObservableObject {
    nonisolated static let endring = ObservableObjectPublisher()
    public nonisolated var objectWillChange: ObservableObjectPublisher { return Klokke.endring }
}

/// Det ekte klokka gir appen: nettet, GPS-en, ristingen og treningsøkten. Hva som skjer med det, står i Klokke.
@MainActor
final class Motor: ObservableObject, Verden {
    static let tjener = "https://omap.stromberg.no"

    private(set) var klokke: Klokke!
    private let posisjon = Posisjon()
    private let okt = Okt()
    private let signal = Signal()
    private var sekund: Timer?
    private var framme = true
    private let nett: URLSession
    #if DEBUG
    let prove = Prove()
    #endif

    init() {
        let oppsett = URLSessionConfiguration.ephemeral // ingen informasjonskapsler, og ingenting blir liggende
        oppsett.timeoutIntervalForRequest = 20
        oppsett.waitsForConnectivity = false
        nett = URLSession(configuration: oppsett)

        var mappe = URL.applicationSupportDirectory.appendingPathComponent("okart", isDirectory: true)
        let lager = Lager(mappe)
        var ikkeKopi = URLResourceValues()
        ikkeKopi.isExcludedFromBackup = true // sporet blir på klokka, også når den sikkerhetskopieres
        try? mappe.setResourceValues(ikkeKopi)
        #if DEBUG
        prove.forStart(mappe)
        #endif

        let d = WKInterfaceDevice.current()
        klokke = Klokke(self, lager, bredde: d.screenBounds.width * d.screenScale, hoyde: d.screenBounds.height * d.screenScale)
        klokke.endret = { [weak self] in
            guard let self else { return }
            self.posisjon.kompass(self.klokke.skjerm == .tilbake && self.framme)
            self.objectWillChange.send()
            Klokke.endring.send()
            if self.framme, let p = self.klokke.pakke, let k = self.klokke.kartfil, let q = self.klokke.kartinnhold { Kartbilder.delt.vis(p, k, q) }
        }
        posisjon.nytt = { [weak self] p in
            #if DEBUG
            self?.prove.si("gps feil \(Int(p.horizontalAccuracy)) alder \(Int(-p.timestamp.timeIntervalSinceNow * 1000))") // aldri stedet
            #endif
            self?.klokke.maaling(lon: p.coordinate.longitude, lat: p.coordinate.latitude, feil: p.horizontalAccuracy, tid: Int64(p.timestamp.timeIntervalSince1970 * 1000))
        }
        #if DEBUG
        posisjon.feilet = { [weak self] e in self?.prove.si("gps feilet \(e)") }
        #endif
        #if DEBUG
        okt.sier = { [weak self] t in self?.prove.si(t) }
        #endif
        posisjon.retning = { [weak self] r in
            self?.klokke.kompass = r
            Klokke.endring.send()
        }
        #if DEBUG
        if CommandLine.arguments.contains("-tell") { // prov.sh teller turene til slutt
            Task {
                for _ in 0..<20 {
                    if let n = await okt.alle() { return prove.si("til slutt: \(n.0) turer, \(n.1) ulike") }
                    prove.si("Helse svarer ikke på tellingen")
                }
            }
        }
        if prove.vis(self) { return }
        #endif
        if okt.henger { Task { await signal.spoer() } } // løpet går uten økt, og da kommer varslene som meldinger når armen er nede
        sekund = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.klokke.tikk() }
        }
        sekund?.tolerance = 0.1
    }

    /// Løperen ser på klokka.
    func synes() {
        framme = true
        if klokke.iGang && !okt.gaar { startOkt(klokke.turId, klokke.lop?.tilstand.start ?? naa, videre: true) } // en annen treningsapp tok over, eller Helse ble slått på
        klokke.tikk()
    }

    func bort() {
        framme = false
        posisjon.kompass(false)
        klokke.lagreLopet()
    }

    // ---------- Verden ----------
    var naa: Int64 {
        let t = Int64(Date().timeIntervalSince1970 * 1000)
        #if DEBUG
        return t + prove.framover
        #else
        return t
        #endif
    }

    func vent(_ ms: Int64) async { try? await Task.sleep(for: .milliseconds(ms)) }

    func hent(_ sti: String, _ innhold: Data?) async -> Nettsvar? {
        #if DEBUG
        guard let adresse = prove.tjener else { return nil } // prøveutgaven spør aldri den ekte O-kart
        #else
        let adresse = Motor.tjener
        #endif
        guard let u = URL(string: adresse + sti) else { return nil }
        var q = URLRequest(url: u)
        if let innhold {
            q.httpMethod = "POST"
            q.httpBody = innhold
            q.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        guard let (d, s) = try? await nett.data(for: q), let status = (s as? HTTPURLResponse)?.statusCode, d.count < 3_000_000 else { return nil }
        return Nettsvar(status: status, data: d)
    }

    func varsle(_ v: Varsel, kraftig: Bool, igjen: Bool, fortsett: @escaping @MainActor () -> Bool) {
        #if DEBUG
        prove.si("varsel \(v.rawValue)\(igjen ? " igjen" : "")")
        if prove.stille { return }
        #endif
        signal.gi(Varselplan.av(v, kraftig: kraftig), fortsett: fortsett)
        if !igjen && !okt.gaar && !framme { signal.melding(v) } // uten treningsøkt får ikke appen riste når armen er nede
    }

    func stille() { signal.stille() }

    func gps(_ paa: Bool) {
        posisjon.paa(paa)
    }

    var maaSpoerre: Bool {
        #if DEBUG
        if prove.stille { return false }
        #endif
        return posisjon.maaSpoerre || okt.maaSpoerre
    }

    func spoer() async {
        await posisjon.spoer()
        await okt.spoer()
        if okt.nei { await signal.spoer() }
    }

    var hinder: Hinder? {
        #if DEBUG
        if prove.stille { return nil }
        #endif
        if posisjon.nei { return .posisjonNei }
        if posisjon.upresis { return .upresis }
        return okt.nei ? .helseNei : (okt.henger ? .helseHenger : nil)
    }

    func startOkt(_ tur: String, _ fra: Int64, videre: Bool) {
        #if DEBUG
        if prove.stille { return }
        #endif
        Task {
            let ok = await okt.start(tur, fra, videre: videre)
            posisjon.bakgrunn(!ok)
            #if DEBUG
            prove.si("økt \(ok ? "går" : "nei")")
            #endif
        }
    }

    func stoppOkt() {
        okt.kast() // aldri bare avsluttet, for da kan klokka lagre den uten at løperen har sagt ja
        posisjon.bakgrunn(false)
    }

    func finnes(_ tur: String) async -> Bool? {
        let n = await okt.antall(tur)
        #if DEBUG
        prove.si("fra før i Trening: \(n.map { "\($0)" } ?? "vet ikke")")
        #endif
        return n.map { $0 > 0 }
    }

    func skriv(_ tur: Tur) async -> Lagresvar {
        #if DEBUG
        if prove.stille {
            if prove.hva == "lagrer" { await vent(3_600_000) }
            return prove.hva == "ikkeLagret" ? .feil : .lagret
        }
        #endif
        #if DEBUG
        let tur = prove.medLangtSpor(tur)
        let fra = ContinuousClock.now
        #endif
        let svar = await okt.skriv(tur)
        #if DEBUG
        if tur.spor.count > 5000 { prove.si("langt spor: \(tur.spor.count) steder på \((ContinuousClock.now - fra).components.seconds) s, \(okt.siste)") }
        #endif
        if okt.henger { Task { await signal.spoer() } } // neste løp går uten økt, og da kommer varslene som meldinger når armen er nede
        #if DEBUG
        prove.si("lagret \(svar == .lagret) \(okt.siste)")
        if prove.dobbelt, svar == .lagret { // to forsøk som begge kommer fram, uten at noen ser etter først
            let igjen = await okt.skriv(tur)
            prove.si("skrevet én gang til: \(igjen == .lagret) \(okt.siste)")
        }
        let id = tur.id
        if svar == .lagret { Task { // teller når alt har fått tid til å komme fram
            await vent(3000)
            let n = await okt.antall(id)
            let alle = await okt.alle()
            prove.si("like turer i Trening: \(n.map { "\($0)" } ?? "vet ikke, \(okt.siste)"), alle: \(alle?.0 ?? -1)")
        } }
        #endif
        return svar
    }

    var puls: Int? {
        #if DEBUG
        if prove.stille { return 151 }
        #endif
        return okt.puls
    }

    func spoerPuls() async {
        #if DEBUG
        if prove.stille { return }
        #endif
        await okt.spoerPuls()
    }

    func kastOkt() {
        okt.kast()
        posisjon.bakgrunn(false)
        #if DEBUG
        Task {
            await vent(5000)
            prove.si("kastet, alle: \(await okt.alle()?.0 ?? -1)")
        }
        #endif
    }
}
