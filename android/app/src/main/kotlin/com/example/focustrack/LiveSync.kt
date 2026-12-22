package com.focustrack.app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.net.ConnectivityManager
import android.net.Network
import android.os.Build
import android.os.PowerManager
import android.util.Base64
import org.json.JSONObject
import java.io.BufferedReader
import java.io.IOException
import java.net.DatagramPacket
import java.net.DatagramSocket
import java.net.Inet4Address
import java.net.InetAddress
import java.net.InetSocketAddress
import java.net.NetworkInterface
import java.net.Socket
import java.net.SocketTimeoutException
import java.nio.ByteBuffer
import java.security.MessageDigest
import java.security.SecureRandom
import java.util.Calendar
import javax.crypto.Cipher
import javax.crypto.Mac
import javax.crypto.SecretKeyFactory
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.PBEKeySpec
import javax.crypto.spec.SecretKeySpec

/**
 * Keeps one connection to FocusTrack on the PC open, sends what the phone is
 * doing over it as it happens, takes the PC's own activity back in the answers,
 * and connects again by itself whenever it drops.
 *
 * Lines of JSON over TCP; phone_link.dart is the other end. Each side proves
 * it knows the pairing code before any usage is sent, the code itself is never
 * sent, and everything after that is encrypted.
 */
class LiveSync(private val context: Context) {
    companion object {
        private const val PORT = 8742
        private const val PREFS = "FlutterSharedPreferences"
        private const val CODE = "flutter.sync_code"
        private const val ADDRESS = "flutter.sync_server_address"
        private const val MANUAL = "flutter.sync_address_typed"
        private const val LAST = "flutter.sync_last_timestamp"

        private const val LIVE_MS = 3_000L
        private const val SCREEN_OFF_MS = 30_000L
        private const val DAY_MS = 12_000L
        private const val HEALTH_MS = 120_000L
        /** How often the PC's day is asked for while nobody looks. */
        private const val PC_DAY_OFF_MS = 300_000L
        /** As far back as Trends and Apps go. */
        private const val PC_DAYS = 27
        private const val ANSWER_MS = 10_000

        /** off, access, searching, connected or code. Read by the settings screen. */
        @Volatile var state = "off"
            private set
        @Volatile var pc = ""
            private set
        @Volatile private var running: LiveSync? = null

        /** Starts over with new settings. */
        fun restart() {
            running?.apply {
                restart = true
                closeSocket()
                wake()
            }
        }
    }

    private class WrongCode : IOException()

    private val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
    private val power = context.getSystemService(Context.POWER_SERVICE) as PowerManager
    private val usage = PhoneUsage(context)
    private val health = HealthReader(context)
    private val random = SecureRandom()

    @Volatile private var alive = false
    @Volatile private var restart = false
    @Volatile private var socket: Socket? = null
    private val lock = Object()
    private var woken = false

    private val screen = object : BroadcastReceiver() {
        override fun onReceive(c: Context, intent: Intent) = wake()
    }
    private val network = object : ConnectivityManager.NetworkCallback() {
        override fun onAvailable(network: Network) = wake()
        // Without this a lost Wi-Fi is only noticed when an answer is late.
        override fun onLost(network: Network) {
            closeSocket()
            wake()
        }
    }

    fun start() {
        if (alive) return
        alive = true
        running = this
        context.registerReceiver(screen, IntentFilter().apply {
            addAction(Intent.ACTION_SCREEN_ON)
            addAction(Intent.ACTION_SCREEN_OFF)
        })
        context.getSystemService(ConnectivityManager::class.java)
            .registerDefaultNetworkCallback(network)
        Thread(::run, "focustrack-sync").start()
    }

    fun stop() {
        if (!alive) return
        alive = false
        if (running === this) running = null
        state = "off"
        context.unregisterReceiver(screen)
        context.getSystemService(ConnectivityManager::class.java)
            .unregisterNetworkCallback(network)
        // Closing a socket counts as network use, so not on the main thread.
        Thread(::closeSocket).start()
        wake()
    }

    private fun closeSocket() {
        try {
            socket?.close()
        } catch (_: IOException) {
        }
    }

    private fun wake() = synchronized(lock) {
        woken = true
        lock.notifyAll()
    }

    private fun rest(ms: Long) = synchronized(lock) {
        if (!woken) lock.wait(ms)
        woken = false
    }

    private fun setState(value: String) {
        if (alive) state = value
    }

    private fun run() {
        var failures = 0
        var key = ByteArray(0)
        var keyFor = ""
        while (alive) {
            if (restart) {
                restart = false
                failures = 0
                setState("searching")
            }
            val code = prefs.getString(CODE, null).orEmpty()
            if (code.isEmpty()) {
                setState("off")
                rest(3_600_000)
                continue
            }
            if (!usage.allowed()) {
                setState("access")
                rest(30_000)
                continue
            }
            if (code != keyFor) {
                key = derive(code)
                keyFor = code
                PcUsage.pairedWith(context, sign(key, "days", ""))
            }
            if (state != "code") setState("searching")
            try {
                connect(key).use { connected ->
                    socket = connected
                    failures = 0
                    talk(connected, key)
                }
            } catch (_: WrongCode) {
                setState("code")
                failures = maxOf(failures, 4)
            } catch (_: Exception) {
                // Not only IOException: a system service can fail too, and the
                // connection must come back whatever happened.
                if (state == "connected") setState("searching")
            } finally {
                closeSocket()
                socket = null
                PcUsage.show(null)
            }
            if (!alive || restart) continue
            // 1, 2, 4 and so on up to 30 seconds; Wi-Fi coming back or the
            // screen turning on ends the wait at once.
            rest(minOf(30_000L, 1000L shl minOf(failures, 5)))
            failures++
        }
    }

    // --- Finding the PC

    private fun connect(key: ByteArray): Socket {
        val typed = prefs.getString(MANUAL, null).orEmpty()
        val last = prefs.getString(ADDRESS, null).orEmpty()
        for (address in listOf(typed, last).filter { it.isNotEmpty() }.distinct()) {
            try {
                return open(address)
            } catch (_: IOException) {
            }
        }
        val found = find(key) ?: throw IOException("No PC found")
        prefs.edit().putString(ADDRESS, found).apply()
        return open(found)
    }

    private fun open(address: String): Socket {
        val host = address.substringBefore(':')
        val port = address.substringAfter(':', "").toIntOrNull() ?: PORT
        val s = Socket()
        try {
            s.connect(InetSocketAddress(host, port), 3_000)
            s.tcpNoDelay = true
            s.soTimeout = ANSWER_MS
            return s
        } catch (e: IOException) {
            s.close()
            throw e
        }
    }

    /**
     * Asks the whole network; only a PC with the same code answers rightly.
     *
     * Many routers and phone hotspots drop broadcasts, so from the second round
     * on every address nearby is asked by itself too.
     */
    private fun find(key: ByteArray): String? = DatagramSocket().use { s ->
        s.broadcast = true
        val nonce = nonce()
        val question = "focustrack-find $nonce".toByteArray()
        val networks = NetworkInterface.getNetworkInterfaces().toList()
            .filter { it.isUp && !it.isLoopback }
            .flatMap { it.interfaceAddresses }
            .filter { it.broadcast != null }
        val everyone = networks.map { it.broadcast }
            .plus(InetAddress.getByName("255.255.255.255"))
            .distinct()
        // A mobile network's link is smaller than /29 and has no PC on it.
        val nearby = networks.filter { it.networkPrefixLength <= 29 }
            .map { it.address }
            .filter { it is Inet4Address && it.isSiteLocalAddress }
            .flatMap(::neighbours)
        var otherCode = false
        val expected = "focustrack-here ${sign(key, "find", nonce)}"
        val buffer = ByteArray(256)
        repeat(3) { round ->
            for (target in if (round == 0) everyone else everyone + nearby) {
                try {
                    s.send(DatagramPacket(question, question.size, target, PORT))
                } catch (_: IOException) {
                    // This network can't broadcast; another may.
                }
            }
            val until = System.nanoTime() + 700_000_000
            while (true) {
                val left = ((until - System.nanoTime()) / 1_000_000).toInt()
                if (left <= 0) break
                s.soTimeout = left
                val answer = DatagramPacket(buffer, buffer.size)
                try {
                    s.receive(answer)
                } catch (_: SocketTimeoutException) {
                    break
                }
                val text = String(answer.data, 0, answer.length)
                if (text == expected) return@use answer.address.hostAddress
                if (text.startsWith("focustrack-here ")) otherCode = true
            }
        }
        if (otherCode) throw WrongCode()
        null
    }

    /** The other addresses that share the first three numbers with [own]. */
    private fun neighbours(own: InetAddress): List<InetAddress> {
        val bytes = own.address
        return (1..254).filter { it != (bytes[3].toInt() and 0xff) }
            .map { InetAddress.getByAddress(bytes.copyOf().also { b -> b[3] = it.toByte() }) }
    }

    // --- Talking to it

    private fun talk(s: Socket, key: ByteArray) {
        val input = s.getInputStream().bufferedReader()
        val output = s.getOutputStream()
        fun write(line: String) {
            output.write("$line\n".toByteArray())
            output.flush()
        }

        val hello = read(input)
        if (hello.optString("app") != "focustrack") throw IOException("Not FocusTrack")
        val nonce = nonce()
        val pcNonce = hello.getString("nonce")
        write(
            JSONObject()
                .put("proof", sign(key, "phone", pcNonce))
                .put("nonce", nonce)
                .put("device", deviceName())
                .toString()
        )
        val welcome = read(input)
        // A PC that can't prove it knows the code gets no usage.
        val proof = welcome.optString("proof").toByteArray()
        if (!MessageDigest.isEqual(proof, sign(key, "pc", nonce).toByteArray())) throw WrongCode()
        val seal = LinkCipher(mac(key, "key:phone:$pcNonce:$nonce"))
        val unseal = LinkCipher(mac(key, "key:pc:$pcNonce:$nonce"))
        val icons = AppIcons(context)
        var iconsForPc: JSONObject? = null
        fun send(message: JSONObject): JSONObject {
            iconsForPc?.let { message.put("icons", it) }
            iconsForPc = null
            icons.next()?.let { message.put("wantIcons", it) }
            write(seal.seal(message.toString()))
            val answer = JSONObject(unseal.open(input.readLine() ?: throw IOException("Closed")))
            PcUsage.show(answer.optJSONObject("now"))
            PcUsage.now?.let { icons.want(it.optString("app")) }
            answer.optJSONObject("icons")?.let(icons::keep)
            answer.optJSONArray("wantIcons")?.let { iconsForPc = icons.pack(it) }
            return answer
        }
        /** Sends [message] and gets the PC's own day from [from] to [to] for it. */
        fun swap(message: JSONObject, from: Long, to: Long) {
            val asked = System.currentTimeMillis()
            message.put("want", JSONObject().put("from", from).put("to", to))
            // An older FocusTrack on the PC doesn't know the question.
            val day = send(message).optJSONObject("day") ?: return
            if (day.optLong("from") != from || day.optLong("to") != to) return
            PcUsage.save(context, day, minOf(asked, to))
            icons.seen(day)
        }

        pc = welcome.optString("pc")
        setState("connected")

        // Days that ended while the two were apart.
        val today = dayStart(0)
        val last = prefs.getLong(LAST, 0)
        for (ago in 6 downTo 1) {
            val from = dayStart(ago)
            val to = dayStart(ago - 1)
            if (last >= to) continue
            val day = usage.day(from, to)
            // Android forgets old events; never replace a day with nothing.
            if (day.getJSONArray("sessions").length() == 0) continue
            send(now().put("day", day))
        }

        // Health records arrive late, often hours after a watch took them.
        for (ago in 6 downTo 1) {
            health.day(dayStart(ago), dayStart(ago - 1))?.let { send(now().put("health", it)) }
        }

        val had = PcUsage.until(context)
        for (ago in PC_DAYS downTo 1) {
            val to = dayStart(ago - 1)
            if (had < to) swap(now(), dayStart(ago), to)
        }

        var sentHealth = 0L
        var sentDay = 0L
        var askedPc = 0L
        var sentApp: String? = null
        var wasOn = true
        var date = today
        while (alive && !restart) {
            val on = power.isInteractive
            val message = now()
            val app = message.optString("app")
            val time = System.currentTimeMillis()
            val midnight = dayStart(0)
            if (midnight != date) {
                // Finish yesterday before starting on today.
                swap(now().put("day", usage.day(date, midnight)), date, midnight)
                date = midnight
            }
            val changed = app != sentApp || on != wasOn
            val sendDay = changed || sentDay == 0L || (on && time - sentDay >= DAY_MS)
            if (sendDay) message.put("day", usage.day(date, dayStart(-1)))
            if (on && time - sentHealth >= HEALTH_MS) {
                health.day(date, dayStart(-1))?.let { message.put("health", it) }
                sentHealth = time
            }
            if (time - askedPc >= if (on) DAY_MS else PC_DAY_OFF_MS) {
                swap(message, date, dayStart(-1))
                askedPc = time
            } else {
                send(message)
            }
            if (sendDay) {
                sentDay = time
                prefs.edit().putLong(LAST, time).apply()
            }
            sentApp = app
            wasOn = on
            rest(if (on) LIVE_MS else SCREEN_OFF_MS)
        }
    }

    private fun read(input: BufferedReader): JSONObject {
        val answer = JSONObject(input.readLine() ?: throw IOException("Closed"))
        if (answer.optString("error") == "code") throw WrongCode()
        return answer
    }

    private fun now(): JSONObject {
        val on = power.isInteractive
        val message = JSONObject().put("screenOn", on)
        val front = if (on) usage.current() else null
        if (front != null) {
            message.put("app", usage.label(front.first))
            message.put("openMs", maxOf(0, System.currentTimeMillis() - front.second))
        }
        return message
    }

    /** Midnight [ago] days back; -1 is the coming one. */
    private fun dayStart(ago: Int): Long = Calendar.getInstance().apply {
        set(Calendar.HOUR_OF_DAY, 0)
        set(Calendar.MINUTE, 0)
        set(Calendar.SECOND, 0)
        set(Calendar.MILLISECOND, 0)
        add(Calendar.DAY_OF_YEAR, -ago)
    }.timeInMillis

    private fun deviceName(): String {
        val given = android.provider.Settings.Global.getString(
            context.contentResolver, android.provider.Settings.Global.DEVICE_NAME
        )
        return if (given.isNullOrBlank()) Build.MODEL else given
    }

    // --- The pairing code; must match link_code.dart

    private fun derive(code: String): ByteArray =
        SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256").generateSecret(
            PBEKeySpec(code.toCharArray(), "focustrack-link1".toByteArray(), 60_000, 256)
        ).encoded

    private fun mac(key: ByteArray, text: String): ByteArray =
        Mac.getInstance("HmacSHA256").run {
            init(SecretKeySpec(key, "HmacSHA256"))
            doFinal(text.toByteArray())
        }

    private fun sign(key: ByteArray, role: String, nonce: String) = hex(mac(key, "$role:$nonce"))

    private fun nonce() = hex(ByteArray(16).also(random::nextBytes))

    private fun hex(bytes: ByteArray) = bytes.joinToString("") { "%02x".format(it) }
}

/** AES-GCM with a counter for the nonce, so no line can be replayed or reordered. */
private class LinkCipher(key: ByteArray) {
    private val key = SecretKeySpec(key, "AES")
    private var count = 0L

    private fun cipher(mode: Int): Cipher = Cipher.getInstance("AES/GCM/NoPadding").apply {
        val nonce = ByteBuffer.allocate(12).putInt(0).putLong(count++).array()
        init(mode, key, GCMParameterSpec(128, nonce))
    }

    fun seal(text: String): String =
        Base64.encodeToString(cipher(Cipher.ENCRYPT_MODE).doFinal(text.toByteArray()), Base64.NO_WRAP)

    fun open(line: String): String =
        String(cipher(Cipher.DECRYPT_MODE).doFinal(Base64.decode(line, Base64.NO_WRAP)))
}
