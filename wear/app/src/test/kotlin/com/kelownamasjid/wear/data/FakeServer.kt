package com.kelownamasjid.wear.data

import java.net.InetAddress
import java.net.ServerSocket
import java.net.Socket
import java.net.SocketException
import java.util.concurrent.CopyOnWriteArrayList
import kotlin.concurrent.thread
import org.junit.rules.ExternalResource

/**
 * Answers with Fajr at 4:00 and 4:01 (tomorrow), or 5:00 and 5:01 for Hanbali, unless [answer] is replaced.
 * The other athans are always at the same times.
 * The JDK's own HTTP server can't be used, Android projects are compiled without it.
 */
class FakeServer : ExternalResource() {
    val requests = CopyOnWriteArrayList<String>()

    @Volatile
    var answer: (query: String) -> Pair<Int, String> = ::usualAnswer

    private val server = ServerSocket(0, 50, InetAddress.getLoopbackAddress())

    fun api(timeoutMillis: Int = 5_000) = PrayerApi("http://127.0.0.1:${server.localPort}", timeoutMillis)

    fun usualAnswer(query: String): Pair<Int, String> {
        val hour = if ("method=hanbali" in query) 5 else 4
        val minute = if ("day=tomorrow" in query) 1 else 0
        return 200 to athanTimes(fajr = "0$hour:0$minute AM")
    }

    /** A complete answer for one day. */
    fun athanTimes(fajr: String) =
        """[{"id":"fajr","start":"$fajr"},{"id":"duhr","start":"01:00 PM"},{"id":"asr","start":"05:00 PM"},
            {"id":"maghrib","start":"09:00 PM"},{"id":"isha","start":"11:00 PM"}]"""

    override fun before() {
        thread(isDaemon = true) {
            try {
                while (true) {
                    val client = server.accept()
                    thread(isDaemon = true) { runCatching { client.use(::respond) } }
                }
            } catch (_: SocketException) {
                // Closed after the test
            }
        }
    }

    override fun after() = server.close()

    private fun respond(client: Socket) {
        val lines = client.getInputStream().bufferedReader()
        val target = lines.readLine().split(" ")[1]
        while (lines.readLine().isNotEmpty()) Unit

        val query = target.substringAfter("?", "")
        requests += query
        val (status, text) = answer(query)
        val body = text.toByteArray()
        client.getOutputStream().apply {
            write("HTTP/1.1 $status Test\r\nContent-Length: ${body.size}\r\nConnection: close\r\n\r\n".toByteArray())
            write(body)
            flush()
        }
    }
}
