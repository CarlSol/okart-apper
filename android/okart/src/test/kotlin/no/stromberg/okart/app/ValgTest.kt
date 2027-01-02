package no.stromberg.okart.app

import org.json.JSONObject
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File

class ValgTest {
    @get:Rule
    val mappe = TemporaryFolder()
    private val data = JSONObject(File("../../felles/lyd/varsling.json").readText())
    private val alle = Valgene(data)
    private fun lager() = Valglager(mappe.root, alle)
    private fun valgt() = lager().les().let { "${it.lyd.navn} ${it.risting.navn}" }

    @Test
    fun `høyest og kraftig er det vanlige, og valget huskes`() {
        assertEquals("hoyest kraftig", valgt())
        lager().velg(lyd = "middels")
        assertEquals("middels kraftig", valgt())
        lager().velg(risting = "av")
        assertEquals("middels av", valgt())
        File(mappe.root, "varselvalg").writeText("{\"lyd\":\"finnes ikke\"}")
        assertEquals("hoyest kraftig", valgt())
        File(mappe.root, "varselvalg").writeText("{")
        assertEquals("hoyest kraftig", valgt())
    }

    @Test
    fun `rolige varsler fra før blir lav og rolig`() {
        File(mappe.root, "rolige-varsler").createNewFile()
        assertEquals("lav rolig", valgt())
        lager().velg(lyd = "hoy")
        assertEquals("hoy rolig", valgt())
        assertFalse(File(mappe.root, "rolige-varsler").exists())
    }

    @Test
    fun `hvert trinn er tydelig lavere enn det forrige, og aldri over vanlig i øret`() {
        assertEquals(listOf("hoyest", "hoy", "middels", "lav"), alle.lydstyrker.map { it.navn })
        assertEquals(1f, alle.lydstyrker[0].demping(false), 0f)
        for ((a, b) in alle.lydstyrker.zipWithNext()) {
            assertTrue("${b.navn}", a.db - b.db >= 6 && a.oret - b.oret >= 3 && a.volum > b.volum)
            assertTrue(b.demping(false) < a.demping(false) && b.demping(true) < a.demping(true))
        }
        assertTrue(alle.lydstyrker.all { it.volum in 1..100 && it.demping(true) in 0.1f..1f && it.demping(false) >= 0.04f })
    }

    @Test
    fun `ristingen har tre valg, og siden sier fra når alt er stille`() {
        assertArrayEquals(arrayOf("kraftig", "rolig", "av"), alle.ristinger.map { it.navn }.toTypedArray())
        assertEquals(255, alle.ristinger[0].kraft)
        val lett = alle.lydstyrker.flatMap { l -> alle.ristinger.map { Valg(l, it) } }.filter(alle::lettAaMiste)
        assertEquals(listOf("lav av"), lett.map { "${it.lyd.navn} ${it.risting.navn}" })
        val ord = JSONObject(File("../../felles/tekster/nb.json").readText())
        for (l in alle.lydstyrker) assertTrue(ord.has("varsler_styrke_${l.navn}"))
        for (r in alle.ristinger) assertTrue(ord.has("varsler_rist_${r.navn}"))
        for (n in listOf("varsler_klokke", "varsler_klokke_av", "varsler_klokke_paa", "varsler_klokke_om", "varsler_klokke_nei")) assertTrue(n, ord.has(n))
    }

    @Test
    fun `varsel til klokka er av fra før, huskes og tåler gamle filer`() {
        assertFalse(lager().les().klokke)
        File(mappe.root, "varselvalg").writeText("{\"lyd\":\"middels\",\"risting\":\"rolig\"}")
        lager().les().let {
            assertEquals("middels", it.lyd.navn)
            assertEquals("rolig", it.risting.navn)
            assertFalse(it.klokke)
        }
        lager().velg(klokke = true)
        lager().les().let {
            assertEquals("middels", it.lyd.navn)
            assertEquals("rolig", it.risting.navn)
            assertTrue(it.klokke)
        }
        lager().velg(lyd = "hoy")
        assertTrue(lager().les().klokke)
        lager().velg(klokke = false)
        assertFalse(lager().les().klokke)
    }
}
