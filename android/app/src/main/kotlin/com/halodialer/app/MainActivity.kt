package com.halodialer.app

import android.content.Intent
import android.net.Uri
import android.os.Bundle
import com.halodialer.app.bridge.HaloBridge
import com.halodialer.app.telecom.HaloInCallService
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

/**
 * Flutter host activity. Also handles ACTION_DIAL (both forms, spec 5.1):
 * the number is handed to Flutter for editing — a call is never auto-placed.
 * Native call UI runs in dedicated activities, fully independent of Flutter.
 */
class MainActivity : FlutterActivity() {

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        HaloInCallService.appContext = applicationContext
        captureDialNumber(intent)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        HaloBridge.attach(this, flutterEngine)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        captureDialNumber(intent)
    }

    private fun captureDialNumber(intent: Intent?) {
        if (intent?.action == Intent.ACTION_DIAL) {
            val number = intent.data?.schemeSpecificPart
                ?: intent.getStringExtra(Intent.EXTRA_PHONE_NUMBER)
            if (!number.isNullOrBlank()) HaloBridge.pendingDialNumber = number
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        HaloBridge.onActivityResult(requestCode, resultCode, data)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == HaloBridge.REQ_PERMISSIONS) {
            val granted = permissions.indices.associateWith { i ->
                grantResults.getOrNull(i) == android.content.pm.PackageManager.PERMISSION_GRANTED
            }.entries.associate { permissions[it.key] to it.value }
            HaloBridge.onRequestPermissionsResult(granted)
        }
    }

    override fun onDestroy() {
        HaloBridge.detach()
        super.onDestroy()
    }
}
