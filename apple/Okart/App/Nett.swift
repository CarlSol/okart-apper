import Foundation

/// Det eneste stedet i appen som sender noe selv, og bare til vår egen tjener.
final class Nett: NSObject, URLSessionTaskDelegate {
    private static let STORST = 100_000 // svarene er under 1 kB
    private let rot: String
    private var okt: URLSession?
    private var ute = 0 // kall uten svar

    init(_ rot: String) { self.rot = rot }

    /// Kalles fra ko, og svar kommer der. Det får status og tekst, eller nil når det ikke kom noe. Billetten står i hodet, aldri i adressen.
    func send(_ sti: String, _ billett: String?, _ tekst: String, _ ko: DispatchQueue, _ svar: @escaping (Int?, String?) -> Void) {
        guard let url = URL(string: "\(rot)/t/\(sti)") else { return svar(nil, nil) }
        // Henger et kall, henger gjerne hele linja til tjeneren. Et rop om hjelp skal ikke stå i den, så da lages en ny
        if ute > 0 { nyLinje() }
        let o = okt ?? lag()
        okt = o
        ute += 1
        var be = URLRequest(url: url)
        be.httpMethod = "POST"
        be.httpBody = Data(tekst.utf8)
        be.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let billett { be.setValue("Bearer \(billett)", forHTTPHeaderField: "Authorization") }
        // Hva som gikk galt, skrives ikke i loggen
        o.dataTask(with: be) { [weak self] d, r, _ in
            ko.async {
                guard let self else { return }
                let status = (r as? HTTPURLResponse)?.statusCode
                if self.okt === o {
                    self.ute -= 1
                    if status == nil { self.nyLinje() }
                }
                svar(status, status == nil ? nil : d.flatMap { $0.count <= Nett.STORST ? String(decoding: $0, as: UTF8.self) : nil })
            }
        }.resume()
    }

    /// De gamle kallene får gå ferdig for seg selv. Når ett av dem fram likevel, teller tjeneren det bare én gang.
    private func nyLinje() {
        okt?.finishTasksAndInvalidate()
        okt = nil
        ute = 0
    }

    private func lag() -> URLSession {
        let c = URLSessionConfiguration.ephemeral // ingenting lagres på telefonen
        c.timeoutIntervalForRequest = Double(Trygg.VENT_SVAR) / 1000
        c.timeoutIntervalForResource = Double(Trygg.VENT_SVAR) / 1000
        c.waitsForConnectivity = false
        c.httpCookieStorage = nil
        c.httpShouldSetCookies = false
        c.urlCredentialStorage = nil
        c.urlCache = nil
        return URLSession(configuration: c, delegate: self, delegateQueue: nil)
    }

    /// Et hotellnett sender oss til sin egen side. Dit skal ikke billetten.
    func urlSession(_ s: URLSession, task: URLSessionTask, willPerformHTTPRedirection r: HTTPURLResponse, newRequest: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
}
