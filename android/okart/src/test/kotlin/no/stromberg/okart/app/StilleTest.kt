package no.stromberg.okart.app

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Test

class StilleTest {
    private fun svar(data: String): Any = try { stilleMs(JSONObject(data)) } catch (e: Nei) { e.feil }

    @Test
    fun `bare hele tall fra 0 til 15000`() {
        for (ms in listOf(0L, 1, 1250, 12_100, 15_000)) assertEquals(ms, svar("""{"ms":$ms}"""))
        for (ms in listOf("-1", "15001", "1.5", "\"12100\"", "true", "null", "[1]", "99999999999999999999", "1e99")) assertEquals(ms, "ugyldig", svar("""{"ms":$ms}"""))
        assertEquals("ugyldig", svar("{}"))
    }
}
