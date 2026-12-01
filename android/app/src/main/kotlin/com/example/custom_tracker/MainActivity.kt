package com.example.custom_tracker

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    private var workoutActive = false

    override fun onCreate(savedInstanceState: Bundle?) {
        allowOverLockScreen(isAlert(intent))
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "custom_tracker/lockscreen")
            .setMethodCallHandler { call, result ->
                if (call.method == "setShowWhenLocked") {
                    workoutActive = call.arguments as? Boolean ?: false
                    if (workoutActive) allowOverLockScreen(true)
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "custom_tracker/app")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "version" -> result.success(
                        packageManager.getPackageInfo(packageName, 0).versionName
                    )
                    "openUrl" -> {
                        val url = call.arguments as? String
                        try {
                            startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
                            result.success(true)
                        } catch (e: ActivityNotFoundException) {
                            result.success(false)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onNewIntent(intent: Intent) {
        allowOverLockScreen(isAlert(intent) || workoutActive)
        super.onNewIntent(intent)
    }

    override fun onStop() {
        super.onStop()
        if (!isChangingConfigurations) allowOverLockScreen(workoutActive)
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
