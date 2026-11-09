package com.example.custom_tracker

import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        allowOverLockScreen(isAlert(intent))
        super.onCreate(savedInstanceState)
    }

    override fun onNewIntent(intent: Intent) {
        allowOverLockScreen(isAlert(intent))
        super.onNewIntent(intent)
    }

    override fun onStop() {
        super.onStop()
        if (!isChangingConfigurations) allowOverLockScreen(false)
    }

    private fun isAlert(intent: Intent?) = intent?.action == "SELECT_NOTIFICATION"

    private fun allowOverLockScreen(allowed: Boolean) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(allowed)
            setTurnScreenOn(allowed)
            return
        }
        val flags = WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
            WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON
        if (allowed) window.addFlags(flags) else window.clearFlags(flags)
    }
}
