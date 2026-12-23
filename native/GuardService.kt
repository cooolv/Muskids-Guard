package com.ahmed.kids_guard

import android.accessibilityservice.AccessibilityService
import android.content.*
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.net.Uri
import android.os.*
import android.telecom.TelecomManager
import android.view.*
import android.view.accessibility.AccessibilityEvent
import android.widget.*
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder
import kotlin.concurrent.thread

class GuardService : AccessibilityService() {
    private val handler = Handler(Looper.getMainLooper())
    private var overlay: View? = null
    private var current = ""
    private var ticks = 0
    @Volatile private var running = false
    private val prefs by lazy { getSharedPreferences("FlutterSharedPreferences", MODE_PRIVATE) }
    private fun str(k: String) = prefs.getString("flutter.$k", "") ?: ""
    private fun num(k: String) = prefs.getLong("flutter.$k", 0L)

    private val loop = object : Runnable {
        override fun run() {
            prefs.edit().putLong("flutter.beat", System.currentTimeMillis()).apply()
            if (ticks++ % 10 == 0) sync()
            check()
            handler.postDelayed(this, 1000)
        }
    }

    override fun onServiceConnected() { handler.post(loop) }
    override fun onInterrupt() {}
    override fun onDestroy() { handler.removeCallbacks(loop); hide(); super.onDestroy() }

    override fun onAccessibilityEvent(e: AccessibilityEvent) {
        val p = e.packageName?.toString() ?: return
        val c = e.className?.toString() ?: return
        // real screens only (ignores overlays, keyboards, dialogs)
        try { packageManager.getActivityInfo(ComponentName(p, c), 0) } catch (x: Exception) { return }
        current = p
        check()
    }

    private fun check() {
        if (str("role") != "child" || num("pause") > System.currentTimeMillis()) { hide(); return }
        val dialer = getSystemService(TelecomManager::class.java).defaultDialerPackage ?: ""
        val locked = System.currentTimeMillis() >= num("until")
        if (current == packageName || (current == dialer && locked)) { hide(); return }
        if (locked) { show(); return }
        hide()
        val list = str("apps").split(",")
        val launchable = packageManager.getLaunchIntentForPackage(current) != null
        val danger = current == "com.android.settings" || current.endsWith("packageinstaller")
        val blocked = danger || (launchable && current != dialer &&
            if (str("mode") == "allow") current !in list else current in list)
        if (blocked) {
            current = ""
            performGlobalAction(GLOBAL_ACTION_HOME)
            Toast.makeText(this, "التطبيق ده مقفول يا بطل 🙂", Toast.LENGTH_SHORT).show()
        }
    }

    private fun btn(label: String, onClick: (Button) -> Unit) = Button(this).apply {
        text = label; textSize = 18f; isAllCaps = false
        setTextColor(Color.parseColor("#4B3BB8"))
        background = GradientDrawable().apply { cornerRadius = 90f; setColor(Color.WHITE) }
        setPadding(60, 30, 60, 30)
        layoutParams = LinearLayout.LayoutParams(-2, -2).apply { topMargin = 24 }
        setOnClickListener { onClick(this) }
    }

    private fun show() {
        if (overlay != null) return
        val tips = listOf("اشرب مية 💧", "العب برا شوية ⚽", "ارسم حاجة حلوة 🎨", "اقرا قصة 📖", "ساعد ماما 🧹", "اعمل شوية تمارين 🤸")
        val box = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            isClickable = true
            layoutDirection = View.LAYOUT_DIRECTION_RTL
            background = GradientDrawable(GradientDrawable.Orientation.TOP_BOTTOM, intArrayOf(Color.parseColor("#6C5CE7"), Color.parseColor("#1B998B")))
            setPadding(48, 48, 48, 48)
        }
        fun label(t: String, size: Float, bold: Boolean = false) = box.addView(TextView(this).apply {
            text = t; textSize = size; gravity = Gravity.CENTER; setTextColor(Color.WHITE); setPadding(0, 12, 0, 12)
            if (bold) typeface = Typeface.DEFAULT_BOLD
        })
        label("🌙", 90f)
        label("وقت الراحة يا بطل", 30f, true)
        label("الموبايل نايم دلوقتي، وهيصحى لما بابا يفتحه", 17f)
        label("💡 " + tips[(System.currentTimeMillis() / 60000 % tips.size).toInt()], 20f)
        box.addView(btn("🙏 عايز وقت زيادة") { b -> b.text = "اتبعت لبابا ✅"; b.isEnabled = false; push(mapOf("ask" to System.currentTimeMillis())) })
        box.addView(btn("📞 اتصال") { startActivity(Intent(Intent.ACTION_DIAL, Uri.parse("tel:")).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) })
        box.addView(btn("🔑 ولي الأمر") { packageManager.getLaunchIntentForPackage(packageName)?.let { startActivity(it.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) } })
        val params = WindowManager.LayoutParams(-1, -1,
            WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
            WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
            -3)
        getSystemService(WindowManager::class.java).addView(box, params)
        overlay = box
    }

    private fun hide() {
        overlay?.let { getSystemService(WindowManager::class.java).removeView(it) }
        overlay = null
    }

    private fun http(url: String, form: String?, token: String?): JSONObject {
        val c = URL(url).openConnection() as HttpURLConnection
        c.connectTimeout = 8000; c.readTimeout = 8000
        token?.let { c.setRequestProperty("Authorization", "Bearer $it") }
        if (form != null) { c.doOutput = true; c.outputStream.use { it.write(form.toByteArray()) } }
        return JSONObject(c.inputStream.bufferedReader().readText())
    }

    private var n = 0

    private fun login(): Pair<String, String> {
        val a = http("https://securetoken.googleapis.com/v1/token?key=${str("key")}",
            "grant_type=refresh_token&refresh_token=" + URLEncoder.encode(str("refresh"), "UTF-8"), null)
        return Pair(a.getString("user_id"), a.getString("id_token"))
    }

    private fun docUrl(uid: String) = "https://firestore.googleapis.com/v1/projects/${str("project")}/databases/(default)/documents/users/$uid"

    private fun push(vals: Map<String, Long>) {
        if (str("refresh").isEmpty()) return
        thread {
            try {
                val (uid, tok) = login()
                val mask = vals.keys.joinToString("&") { "updateMask.fieldPaths=$it" }
                val f = JSONObject()
                for ((k, v) in vals) f.put(k, JSONObject().put("integerValue", v.toString()))
                val c = URL("${docUrl(uid)}?$mask").openConnection() as HttpURLConnection
                c.requestMethod = "POST"
                c.setRequestProperty("X-HTTP-Method-Override", "PATCH")
                c.setRequestProperty("Authorization", "Bearer $tok")
                c.setRequestProperty("Content-Type", "application/json")
                c.connectTimeout = 8000; c.readTimeout = 8000; c.doOutput = true
                c.outputStream.use { it.write(JSONObject().put("fields", f).toString().toByteArray()) }
                c.inputStream.close()
            } catch (x: Exception) {
            }
        }
    }

    private fun sync() {
        if (running || str("refresh").isEmpty() || str("role") != "child") return
        running = true
        thread {
            try {
                val (uid, tok) = login()
                val f = http(docUrl(uid), null, tok).getJSONObject("fields")
                val edit = prefs.edit()
                f.optJSONObject("until")?.let { edit.putLong("flutter.until", it.getString("integerValue").toLong()) }
                for (k in listOf("mode", "apps")) f.optJSONObject(k)?.let { edit.putString("flutter.$k", it.getString("stringValue")) }
                edit.apply()
            } catch (x: Exception) {
            } finally { running = false }
        }
        if (n++ % 6 == 0) {
            val pm = getSystemService(PowerManager::class.java)
            push(mapOf("beat" to System.currentTimeMillis(), "bat" to (if (pm.isIgnoringBatteryOptimizations(packageName)) 1L else 0L), "pausedUntil" to num("pause")))
        }
    }
}
