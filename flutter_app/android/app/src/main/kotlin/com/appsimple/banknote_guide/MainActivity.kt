package com.appsimple.banknote_guide

import android.app.Activity
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.view.WindowManager
import com.appsimple.billrecognition.BillScanActivity
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private var pendingScan: MethodChannel.Result? = null
    private var lightRequested = false
    private var originalBrightness: Float? = null
    private var originalKeepScreenOn = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "banknote_guide/platform")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "scan" -> {
                        if (pendingScan != null) {
                            result.success(mapOf("status" to "busy", "text" to ""))
                        } else {
                            pendingScan = result
                            try {
                                startActivityForResult(Intent(this, BillScanActivity::class.java).apply {
                                    putExtra(BillScanActivity.EXTRA_LOCALE, call.argument<String>("locale") ?: "en")
                                }, SCAN_REQUEST)
                            } catch (_: Exception) {
                                pendingScan = null
                                result.success(mapOf("status" to "unavailable", "text" to ""))
                            }
                        }
                    }
                    "setLightMode" -> {
                        lightRequested = call.argument<Boolean>("enabled") == true
                        if (lightRequested) applyLight() else restoreLight()
                        result.success(null)
                    }
                    "readLegacyState" -> result.success(readLegacyState())
                    "readTesterAccessCode" -> {
                        val debug = applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0
                        val token = if (debug) runCatching {
                            val path = File(noBackupFilesDir, "ai-tester-access")
                            if (path.length() in 20..128) path.readText().trim() else null
                        }.getOrNull() else null
                        result.success(token?.takeIf { it.matches(Regex("[A-Za-z0-9_-]{20,128}")) })
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun applyLight() {
        if (originalBrightness == null) {
            originalBrightness = window.attributes.screenBrightness
            originalKeepScreenOn = (window.attributes.flags and WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON) != 0
        }
        window.attributes = window.attributes.apply { screenBrightness = 1.0f }
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    }

    private fun restoreLight() {
        originalBrightness?.let { brightness ->
            window.attributes = window.attributes.apply { screenBrightness = brightness }
            if (!originalKeepScreenOn) window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        }
        originalBrightness = null
    }

    override fun onPause() {
        restoreLight()
        super.onPause()
    }

    override fun onResume() {
        super.onResume()
        if (lightRequested) applyLight()
    }

    @Deprecated("Activity result retained to bridge the existing camera activity")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != SCAN_REQUEST) return
        pendingScan?.success(mapOf(
            "status" to if (resultCode == Activity.RESULT_OK) {
                data?.getStringExtra(BillScanActivity.EXTRA_STATUS) ?: "camera_error"
            } else "cancelled",
            "text" to (data?.getStringExtra(BillScanActivity.EXTRA_TEXT) ?: "")
        ))
        pendingScan = null
    }

    /** Read only explicitly known Godot user files. Never alter the previous
     * app's data; a successful Dart import records its own migration marker. */
    private fun readLegacyState(): Map<String, String> {
        val names = setOf("settings.cfg", "purchase_state.cfg", "review_state.cfg",
            "guided_review_history.cfg", "analytics_consent.cfg")
        val roots = listOf(filesDir, File(filesDir, "app_userdata"), File(filesDir, "Godot"))
        val result = mutableMapOf<String, String>()
        for (root in roots) {
            if (!root.isDirectory) continue
            for (candidate in root.walkTopDown().maxDepth(3)) {
                if (candidate.isFile && candidate.name in names &&
                    candidate.length() <= 2_000_000 && !result.containsKey(candidate.name)) {
                    try { result[candidate.name] = candidate.readText(Charsets.UTF_8) }
                    catch (_: Exception) { /* A partial file can be retried next launch. */ }
                }
            }
        }
        return result
    }

    override fun onDestroy() {
        restoreLight()
        pendingScan?.success(mapOf("status" to "cancelled", "text" to ""))
        pendingScan = null
        super.onDestroy()
    }

    companion object { private const val SCAN_REQUEST = 4102 }
}
