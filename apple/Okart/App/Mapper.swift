import Foundation

/// En mappe med steder eller løp. Den skal bli på telefonen, og ikke til iCloud eller en sikkerhetskopi.
func egenMappe(_ navn: String) -> URL { URL.applicationSupportDirectory.appendingPathComponent(navn, isDirectory: true) }

/// Mappen må finnes først. Loggen sier hva telefonen svarer etterpå, så prøven i simulator ser om det virket.
func utenKopi(_ mappe: URL) {
    var m = mappe, v = URLResourceValues()
    v.isExcludedFromBackup = true
    try? m.setResourceValues(v)
    #if KROK
    let ja = (try? URL(fileURLWithPath: mappe.path).resourceValues(forKeys: [.isExcludedFromBackupKey]))?.isExcludedFromBackup == true
    Krok.logg("uten kopi \(mappe.lastPathComponent) \(ja ? 1 : 0)")
    #endif
}
