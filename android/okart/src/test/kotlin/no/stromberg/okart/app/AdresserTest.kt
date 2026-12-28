package no.stromberg.okart.app

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class AdresserTest {
    @Test
    fun `bare vår egen adresse vises i appen`() {
        for (sti in listOf("", "/", "/vis?k=12&l=3#samle", "/inn", "/inn#kode", "/inn.html", "/konto", "/vilkar?til=%2F", "/personvern", "/manual", "/manual/bilder/1.webp", "/forside", "/ruter?k=12&l=3#lop=3f0c8a52", "/ruter", "/endringer", "/endringer/bilder/1.webp", "/melding?side=%2Fvis&k=12", "/slett", "/slett.html", "/konto#slett", "/hjelp")) assertEquals(sti, Vei.HER, vei(VAAR + sti))
        for (sti in listOf("/trygg/barn", "/trygg/barn#135790", "/trygg/barn.html")) assertEquals(sti, if (BuildConfig.TRYGG) Vei.HER else Vei.UT, vei(VAAR + sti))
        val fremmede = listOf(
            "https://omap.stromberg.no.eksempel.no/", VAAR + "@" + "eksempel.no/", "https://omap.stromberg.no:8443/", "https://eksempel.no/https://omap.stromberg.no/", "https://o-kart.stromberg.no/",
            "https://OMAP.stromberg.no.eksempel.no/vis", "http://omap.stromberg.no/", "https://accounts.google.com/o/oauth2/v2/auth", "https://noe.cloudflareaccess.com/", VAAR + "\\@" + "eksempel.no/", "https://omap.stromberg.nok/",
        )
        for (url in fremmede) {
            assertFalse(url, erVaar(url))
            assertEquals(url, Vei.UT, vei(url, prove = true))
        }
    }

    @Test
    fun `det som ikke er en nettadresse, åpnes ikke`() {
        for (url in listOf("javascript:alert(1)", "file:///data/data/x", "content://noe", "intent://noe#Intent;end", "data:text/html,x", "about:blank", "")) assertEquals(url, Vei.STOPP, vei(url))
        assertEquals(Vei.STOPP, vei("$VAAR/vis/../rediger"))
    }

    @Test
    fun `bare et nummer kan ringes`() {
        for (url in listOf("tel:+4700000", "tel:112", "tel:+47 000 00")) assertEquals(url, Vei.RING, vei(url))
        for (url in listOf("tel:", "tel:*21*112#", "tel:%2A21%2A", "tel:12;ext=3", "sms:112")) assertEquals(url, Vei.STOPP, vei(url))
    }

    @Test
    fun `alle sidene våre vises i appen, og innloggingen hos andre gjør det ikke`() {
        for (sti in listOf("/rediger?k=1#meldt", "/loyper?k=1&skriv=1", "/skriv-ut?k=1", "/nytt", "/styring", "/klubbkart?k=1", "/resultater", "/noe-nytt")) assertEquals(sti, Vei.HER, vei(VAAR + sti))
        for (sti in listOf("/trygg/trener", "/trygg/")) assertEquals(sti, if (BuildConfig.TRYGG) Vei.HER else Vei.UT, vei(VAAR + sti))
        for (sti in listOf("/api/kart", "/bro/prove/")) assertEquals("$sti er ikke en side", Vei.STOPP, vei(VAAR + sti))
        for (sti in listOf("/inn/google?til=%2F", "/inn/microsoft", "/inn/google/svar?code=x", "/logginn?til=%2F")) assertEquals(sti, Vei.INNLOGGING, vei(VAAR + sti))
        assertEquals(Vei.HER, vei("$VAAR/bro/prove/", prove = true))
    }

    @Test
    fun `navnet på en nedlasting kan alltid lagres`() {
        assertEquals("Løype 2 1-10000.pdf", lagbartNavn("Løype 2 1:10000.pdf"))
        assertEquals("-..-x", lagbartNavn("/../x"))
        assertEquals("O-kart", lagbartNavn(" ... "))
        assertTrue(lagbartNavn("x".repeat(300) + ".omap").let { it.length == 120 && it.endsWith(".omap") })
    }

    @Test
    fun `det siden sender, blir ikke til en annen fil eller et annet sted`() {
        assertTrue(erSti("/vis?k=12&l=8b1d6f0e"))
        for (s in listOf("//eksempel.no/", "/vis", "/vis?", "/visk=1", "https://eksempel.no", "/vis?k=1#x", "/vis?k=1\n")) assertFalse(s, erSti(s))
        for (s in listOf("../x", "", "3F0C8A52-7d1e-4b6f-9a55-2c1d0e8b7a64", "3f0c8a52-7d1e-4b6f-9a55-2c1d0e8b7a64/..")) assertFalse(s, erUuid(s))
        assertEquals("Prøveløypa 2025-12-25.gpx", filnavn("Prøveløypa 2025-12-25.gpx"))
        for (s in listOf("../x.gpx", "a/b", ".skjult", "", "a\\b", "x".repeat(200))) assertNull(s, filnavn(s))
    }
}
