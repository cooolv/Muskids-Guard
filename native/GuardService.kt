package com.ahmed.kids_guard

import android.accessibilityservice.AccessibilityService
import android.content.*
import android.graphics.Color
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

    private fun show() {
        if (overlay != null) return
        val box = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setBackgroundColor(Color.parseColor("#5B4BDB"))
            isClickable = true
        }
        box.addView(TextView(this).apply {
            text = "🌙\n\nوقت الراحة يا بطل\nروح العب أو احضن بابا"
            textSize = 28f; gravity = Gravity.CENTER; setTextColor(Color.WHITE); setPadding(40, 40, 40, 80)
        })
        fun button(label: String, intent: Intent?) = box.addView(Button(this).apply {
            text = label; textSize = 18f
            setOnClickListener { intent?.let { startActivity(it.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) } }
        })
        button("📞 اتصال", Intent(Intent.ACTION_DIAL, Uri.parse("tel:")))
        button("🔑 ولي الأمر", packageManager.getLaunchIntentForPackage(packageName))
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

    private fun sync() {
        val refresh = str("refresh")
        if (running || refresh.isEmpty() || str("role") != "child") return
        running = true
        thread {
            try {
                val auth = http("https://securetoken.googleapis.com/v1/token?key=${str("key")}",
                    "grant_type=refresh_token&refresh_token=" + URLEncoder.encode(refresh, "UTF-8"), null)
                val f = http("https://firestore.googleapis.com/v1/projects/${str("project")}/databases/(default)/documents/users/${auth.getString("user_id")}",
                    null, auth.getString("id_token")).getJSONObject("fields")
                val edit = prefs.edit()
                f.optJSONObject("until")?.let { edit.putLong("flutter.until", it.getString("integerValue").toLong()) }
                for (k in listOf("mode", "apps")) f.optJSONObject(k)?.let { edit.putString("flutter.$k", it.getString("stringValue")) }
                edit.apply()
            } catch (x: Exception) {
            } finally { running = false }
        }
    }
}
