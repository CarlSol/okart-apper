package no.stromberg.okart.app

import org.json.JSONObject
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import kotlin.math.abs
import kotlin.math.log10

class VarslingTest {
    private val alle = Varsling.alle(JSONObject(File("../../felles/lyd/varsling.json").readText()))
    private val kraftig = alle.getValue("kraftig")
    private val rolig = alle.getValue("rolig")

    private fun db(lyd: ShortArray): Double = lyd.filter { it != 0.toShort() }.map { (it / 32768.0).let { v -> v * v } }.average().let { 10 * log10(it) }

    @Test
    fun `en post varsles i under tre sekunder, nesten uten opphold, og høyst én gang til`() {
        for (navn in listOf("post", "feil", "mål")) {
            val v = kraftig.getValue(navn)
            assertTrue(navn, v.monster.sum() <= v.runde && v.toner.sumOf { it.ms } <= v.runde)
            assertTrue(navn, v.rist.sumOf { it.ms } * v.runder * 2 > v.ms)
            assertTrue(navn, v.ms + (v.igjen ?: 0) < Signal.LENGST)
        }
        assertTrue(kraftig.getValue("post").ms in 2500..3000)
        assertArrayEquals(longArrayOf(0, 800, 100, 800, 100, 800), kraftig.getValue("post").monster)
        assertEquals(4500, kraftig.getValue("post").igjen)
        assertTrue(kraftig.getValue("feil").let { it.ms <= 3000 && it.igjen == 3600 })
        assertEquals("Målet kommer bare én gang", null, kraftig.getValue("mål").igjen)
    }

    @Test
    fun `lyden er så høy som den kan bli, og på et vanlig nivå i hodetelefoner`() {
        for (navn in Bro.LYDER) {
            val v = kraftig.getValue(navn)
            val lyd = v.bolge()
            assertTrue(navn, lyd.maxOf { abs(it.toInt()) } in 31_700..32_767)
            assertTrue("$navn: ${db(lyd)} dB", db(lyd) > -1.5)
            assertTrue("$navn i øret: ${db(v.bolge(Varsling.I_ORET))} dB", db(v.bolge(Varsling.I_ORET)) < -10)
            assertEquals(v.runde * Varsling.HZ / 1000, lyd.size)
        }
        assertEquals("Er volumet lavt, dempes det ikke mer", 1f, Varsling.demping(-40f, -15f), 0.001f)
        assertEquals("På fullt volum tas det ned til det vanlige", 0.178f, Varsling.demping(0f, -15f), 0.001f)
        assertEquals("En telefon som ikke vet det", 1f, Varsling.demping(Float.NEGATIVE_INFINITY, -15f), 0.001f)
    }

    @Test
    fun `rolig er tonene i broen, én gang`() {
        val lyder = JSONObject(File("../../felles/bro/bro.json").readText()).getJSONObject("lyder")
        assertEquals(Bro.LYDER.toSet(), lyder.keys().asSequence().toSet())
        for (navn in Bro.LYDER) {
            val v = rolig.getValue(navn)
            val b = lyder.getJSONObject(navn)
            assertEquals(1, v.runder)
            assertEquals(navn, b.getJSONArray("toner").let { t -> (0 until t.length()).map { t.getJSONArray(it).getDouble(0) } }, v.toner.filter { it.hz > 0 }.map { it.hz })
        }
    }
}
