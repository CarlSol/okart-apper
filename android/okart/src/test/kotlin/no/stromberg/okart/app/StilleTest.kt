package no.stromberg.okart.app

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

class StilleTest {
    private fun svar(data: String): Any = try { stilleMs(JSONObject(data)) } catch (e: Nei) { e.feil }

    @Test
    fun `bare hele tall fra 0 til 15000`() {
        for (ms in listOf(0L, 1, 1250, 12_100, 15_000)) assertEquals(ms, svar("""{"ms":$ms}"""))
        for (ms in listOf("-1", "15001", "1.5", "\"12100\"", "true", "null", "[1]", "99999999999999999999", "1e99")) assertEquals(ms, "ugyldig", svar("""{"ms":$ms}"""))
        assertEquals("ugyldig", svar("{}"))
    }

    @Test
    fun `eksemplet i broen er lov`() {
        val kall = JSONObject(File("../../felles/trygg/bro.json").readText()).getJSONArray("kall")
        val e = (0 until kall.length()).map { kall.getJSONObject(it) }.first { it.getString("hva") == "trygg.stille" }
        assertEquals(12_100L, stilleMs(e.getJSONObject("send").getJSONObject("data")))
        assertTrue(e.getJSONObject("svar").isNull("data"))
        assertEquals(JSONArray(listOf("ugyldig")).toString(), e.getJSONArray("nei").toString())
    }
}
