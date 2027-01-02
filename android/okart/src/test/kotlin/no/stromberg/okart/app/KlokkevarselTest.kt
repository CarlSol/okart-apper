package no.stromberg.okart.app

import no.stromberg.okart.regler.Maaling
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

class KlokkevarselTest {
    private val ord = Ord(File("../../felles/tekster/nb.json").readText())
    private val bro = JSONObject(File("../../felles/bro/bro.json").readText())
    private val startData: JSONObject
        get() {
            val kall = bro.getJSONArray("kall")
            val s = (0 until kall.length()).map { kall.getJSONObject(it) }.first { it.getString("hva") == "lop.start" }
            return JSONObject(s.getJSONObject("send").getJSONObject("data").toString())
        }

    private fun pkt(x: Double, y: Double, feil: Double = 5.0, tid: Long = 1000L) = Maaling(x, y, feil, tid)

    private fun iRetning(grader: Double, dist: Double = 100.0): Maaling {
        val rad = grader * PI / 180.0
        return pkt(sin(rad) * dist, -cos(rad) * dist)
    }

    @Test
    fun `alle åtte retningene og grensene mellom dem`() {
        val midt = pkt(0.0, 0.0)
        val senter = listOf(
            0.0 to "nord",
            45.0 to "nordøst",
            90.0 to "øst",
            135.0 to "sørøst",
            180.0 to "sør",
            225.0 to "sørvest",
            270.0 to "vest",
            315.0 to "nordvest",
        )
        for ((grader, skal) in senter) {
            val nokkel = checkNotNull(Klokkevarsel.retning(midt, iRetning(grader)))
            assertEquals("$grader grader", skal, ord.gi(nokkel))
        }
        val grenser = listOf(
            22.4 to "nord", 22.6 to "nordøst",
            67.4 to "nordøst", 67.6 to "øst",
            112.4 to "øst", 112.6 to "sørøst",
            157.4 to "sørøst", 157.6 to "sør",
            202.4 to "sør", 202.6 to "sørvest",
            247.4 to "sørvest", 247.6 to "vest",
            292.4 to "vest", 292.6 to "nordvest",
            337.4 to "nordvest", 337.6 to "nord",
            359.9 to "nord", 0.1 to "nord",
        )
        for ((grader, skal) in grenser) {
            val nokkel = checkNotNull(Klokkevarsel.retning(midt, iRetning(grader)))
            assertEquals("$grader grader", skal, ord.gi(nokkel))
        }
    }

    @Test
    fun `avrunding til 10 meter og 0 m`() {
        assertEquals(0, Klokkevarsel.rund(0.0))
        assertEquals(0, Klokkevarsel.rund(4.9))
        assertEquals(10, Klokkevarsel.rund(5.0))
        assertEquals(10, Klokkevarsel.rund(14.9))
        assertEquals(20, Klokkevarsel.rund(15.0))
        assertEquals(230, Klokkevarsel.rund(234.9))
        assertEquals(240, Klokkevarsel.rund(235.0))
        assertEquals(240, Klokkevarsel.rund(244.9))
        assertEquals(250, Klokkevarsel.rund(245.0))

        assertNull(Klokkevarsel.retning(pkt(10.0, 20.0), pkt(10.0, 20.0)))
        assertEquals("0 m", Klokkevarsel.avstandOgRetning(pkt(10.0, 20.0), pkt(10.0, 20.0), ord))
        assertEquals("0 m", Klokkevarsel.avstandOgRetning(pkt(10.0, 20.0), pkt(13.0, 20.0), ord))
        assertEquals("10 m øst", Klokkevarsel.avstandOgRetning(pkt(10.0, 20.0), pkt(15.0, 20.0), ord))

        val lop = checkNotNull(Lop.nytt(startData))
        lop.begynn(0)
        lop.knapp(1, 1000)
        // Løperen står allerede på post 2 (260, 200)
        assertEquals("Post 1 er tatt" to "Neste: post 2 (32), 0 m", Klokkevarsel.melding(lop, 1, 1000, ord, pkt(260.0, 200.0, 5.0, 1000)))
    }

    @Test
    fun `høy breddegrad på 59 og 71 grader nord`() {
        // 59 grader nord (Oslo): én lengdegrad er nesten halvparten så lang som ved ekvator
        val meterPerGrad = 111_320.0
        val bredde59 = meterPerGrad * cos(59.0 * PI / 180.0) / 100.0
        val d59 = startData.apply {
            val pakke = getJSONObject("pakke")
            pakke.put("g", JSONArray(listOf(107_500_000, 590_000_000, 20_000.0, bredde59, 0.0, 0.0, 0.0, 20_000.0, 0.0, -meterPerGrad / 100.0, 0.0, 0.0)))
            pakke.put(
                "p",
                JSONArray().apply {
                    for (q in listOf(
                        listOf(0, 0, 20_000, 20_000, "", ""),
                        listOf(1, 31, 20_000, 20_000, "", ""),
                        listOf(1, 32, 22_400, 20_000, "", ""),
                        listOf(1, 33, 24_100, 18_300, "", ""),
                        listOf(2, 0, 20_000, 20_000, "", ""),
                    )) put(JSONArray(q))
                },
            )
        }
        val lop59 = checkNotNull(Lop.nytt(d59))
        lop59.begynn(0)
        lop59.maaling(10.75, 59.0, 5.0, 1000)
        lop59.knapp(1, 1000)
        assertEquals("Post 1 er tatt" to "Neste: post 2 (32), 240 m øst", Klokkevarsel.melding(lop59, 1, 1000, ord))
        val lon100Ost = 10.75 + 100.0 / (meterPerGrad * cos(59.0 * PI / 180.0))
        lop59.maaling(lon100Ost, 59.0, 5.0, 2000)
        assertEquals("Post 1 er tatt" to "Neste: post 2 (32), 140 m øst", Klokkevarsel.melding(lop59, 1, 2000, ord))
        val lon240Ost = 10.75 + 240.0 / (meterPerGrad * cos(59.0 * PI / 180.0))
        lop59.maaling(lon240Ost, 59.0, 5.0, 3000)
        lop59.knapp(2, 3000)
        assertEquals("Post 2 er tatt" to "Neste: post 3 (33), 240 m nordøst", Klokkevarsel.melding(lop59, 2, 3000, ord))

        // 71 grader nord, ved kanten av sonen (fra felles/plass/plass.json)
        val plass = JSONObject(File("../../felles/plass/plass.json").readText()).getJSONArray("steder").getJSONObject(2)
        val punkter = plass.getJSONArray("punkter")
        val p0 = punkter.getJSONArray(0) // (-5.8889376, 70.8818878) -> (2824.19, 3888.32)
        val p1 = punkter.getJSONArray(1) // (-5.8668127, 70.8818878) -> (3614.54, 3716.27): 808.9 m øst
        val p5 = punkter.getJSONArray(5) // (-5.8889376, 70.8891327) -> (2652.45, 3098.66): 808.1 m nord
        val p6 = punkter.getJSONArray(6) // (-5.8668127, 70.8891327) -> (3442.51, 2926.68): 1143.3 m nordøst
        val d71 = startData.apply {
            val pakke = getJSONObject("pakke")
            pakke.put("g", plass.getJSONArray("g"))
            pakke.put(
                "p",
                JSONArray().apply {
                    for (q in listOf(
                        listOf(0, 0, p0.getDouble(2) * 10, p0.getDouble(3) * 10, "", ""),
                        listOf(1, 31, p0.getDouble(2) * 10, p0.getDouble(3) * 10, "", ""),
                        listOf(1, 32, p1.getDouble(2) * 10, p1.getDouble(3) * 10, "", ""),
                        listOf(1, 33, p6.getDouble(2) * 10, p6.getDouble(3) * 10, "", ""),
                        listOf(2, 0, p5.getDouble(2) * 10, p5.getDouble(3) * 10, "", ""),
                    )) put(JSONArray(q))
                },
            )
        }
        val lop71 = checkNotNull(Lop.nytt(d71))
        lop71.begynn(0)
        lop71.maaling(p0.getDouble(0), p0.getDouble(1), 5.0, 1000)
        lop71.knapp(1, 1000)
        assertEquals("Post 1 er tatt" to "Neste: post 2 (32), 810 m øst", Klokkevarsel.melding(lop71, 1, 1000, ord))
        lop71.knapp(2, 2000)
        assertEquals("Post 2 er tatt" to "Neste: post 3 (33), 1140 m nordøst", Klokkevarsel.melding(lop71, 2, 2000, ord))
        lop71.knapp(3, 3000)
        assertEquals("Post 3 er tatt" to "Løp til mål, 810 m nord", Klokkevarsel.melding(lop71, 3, 3000, ord))
    }

    @Test
    fun `manglende, gammel og unøyaktig posisjon gir ingen avstand eller retning`() {
        val lop = checkNotNull(Lop.nytt(startData))
        lop.begynn(0)
        lop.knapp(1, 20_000)
        assertEquals("Post 1 er tatt" to "Neste: post 2 (32)", Klokkevarsel.melding(lop, 1, 20_000, ord, null))
        assertEquals("Post 1 er tatt" to "Neste: post 2 (32), 70 m sørøst", Klokkevarsel.melding(lop, 1, 20_000, ord, pkt(210.0, 150.0, 30.0, 10_000)))
        assertEquals("Post 1 er tatt" to "Neste: post 2 (32)", Klokkevarsel.melding(lop, 1, 20_000, ord, pkt(210.0, 150.0, 5.0, 9_999)))
        assertEquals("Post 1 er tatt" to "Neste: post 2 (32)", Klokkevarsel.melding(lop, 1, 20_000, ord, pkt(210.0, 150.0, 30.1, 20_000)))
        assertEquals("Post 1 er tatt" to "Neste: post 2 (32)", Klokkevarsel.melding(lop, 1, 20_000, ord, pkt(210.0, 150.0, Double.NaN, 20_000)))
        assertEquals("Post 1 er tatt" to "Neste: post 2 (32)", Klokkevarsel.melding(lop, 1, 20_000, ord, pkt(210.0, 150.0, -1.0, 20_000)))
    }

    @Test
    fun `vanlig løype og siste strekk til mål`() {
        val lop = checkNotNull(Lop.nytt(startData))
        lop.begynn(0)
        lop.knapp(1, 1000)
        assertEquals("Post 1 er tatt" to "Neste: post 2 (32), 70 m sørøst", Klokkevarsel.melding(lop, 1, 1000, ord, pkt(210.0, 150.0, 5.0, 1000)))
        lop.knapp(2, 2000)
        assertEquals("Post 2 er tatt" to "Neste: post 3 (33), 70 m sørvest", Klokkevarsel.melding(lop, 2, 2000, ord, pkt(260.0, 200.0, 5.0, 2000)))
        lop.knapp(3, 3000)
        assertEquals("Post 3 er tatt" to "Løp til mål, 60 m nordvest", Klokkevarsel.melding(lop, 3, 3000, ord, pkt(200.0, 240.0, 5.0, 3000)))
        assertEquals("Post 3 er tatt" to "Løp til mål", Klokkevarsel.melding(lop, 3, 3000, ord, null))
    }

    @Test
    fun `postplukk viser hvor mange som er igjen uten retning`() {
        val plukk = checkNotNull(Lop.nytt(startData.apply { getJSONObject("pakke").put("rekke", 0) }))
        plukk.begynn(0)
        plukk.knapp(2, 1000)
        assertEquals("Post 32 er tatt" to "2 igjen", Klokkevarsel.melding(plukk, 2, 1000, ord, pkt(260.0, 200.0, 5.0, 1000)))
        plukk.knapp(3, 2000)
        assertEquals("Post 33 er tatt" to "1 igjen", Klokkevarsel.melding(plukk, 3, 2000, ord, pkt(200.0, 240.0, 5.0, 2000)))
        plukk.knapp(1, 3000)
        assertEquals("Post 31 er tatt" to "Løp til mål, 70 m sørvest", Klokkevarsel.melding(plukk, 1, 3000, ord, pkt(210.0, 150.0, 5.0, 3000)))

        val utenMaal = checkNotNull(
            Lop.nytt(
                startData.apply {
                    val pakke = getJSONObject("pakke")
                    pakke.put("rekke", 0)
                    val p = pakke.getJSONArray("p")
                    val kort = JSONArray()
                    for (i in 0 until p.length() - 1) kort.put(p.get(i))
                    pakke.put("p", kort)
                },
            ),
        )
        utenMaal.begynn(0)
        utenMaal.knapp(1, 1000)
        assertEquals("Post 31 er tatt" to "2 igjen", Klokkevarsel.melding(utenMaal, 1, 1000, ord, pkt(210.0, 150.0, 5.0, 1000)))
        utenMaal.knapp(2, 2000)
        utenMaal.knapp(3, 3000)
        assertEquals("Post 33 er tatt" to "0 igjen", Klokkevarsel.melding(utenMaal, 3, 3000, ord, pkt(200.0, 240.0, 5.0, 3000)))
    }

    @Test
    fun `skjult løype sender bare tittelen`() {
        val utenKart = checkNotNull(Lop.nytt(startData.apply { getJSONObject("pakke").put("se", 0) }))
        assertTrue(utenKart.skjult)
        utenKart.begynn(0)
        utenKart.knapp(1, 1000)
        assertEquals("Post 1 er tatt" to null, Klokkevarsel.melding(utenKart, 1, 1000, ord, pkt(210.0, 150.0, 5.0, 1000)))

        val utenHer = checkNotNull(Lop.nytt(startData.apply { getJSONObject("pakke").put("her", 0) }))
        assertTrue(utenHer.skjult)
        utenHer.begynn(0)
        utenHer.knapp(1, 1000)
        assertEquals("Post 1 er tatt" to null, Klokkevarsel.melding(utenHer, 1, 1000, ord, pkt(210.0, 150.0, 5.0, 1000)))

        val synlig = checkNotNull(Lop.nytt(startData.apply { getJSONObject("pakke").put("se", 1).put("her", 1) }))
        assertFalse(synlig.skjult)
        synlig.begynn(0)
        synlig.knapp(1, 1000)
        assertEquals("Post 1 er tatt" to "Neste: post 2 (32), 70 m sørøst", Klokkevarsel.melding(synlig, 1, 1000, ord, pkt(210.0, 150.0, 5.0, 1000)))

        val plukkSkjult = checkNotNull(Lop.nytt(startData.apply { getJSONObject("pakke").put("rekke", 0).put("se", 0) }))
        plukkSkjult.begynn(0)
        plukkSkjult.knapp(2, 1000)
        assertEquals("Post 32 er tatt" to null, Klokkevarsel.melding(plukkSkjult, 2, 1000, ord, pkt(260.0, 200.0, 5.0, 1000)))
    }
}
