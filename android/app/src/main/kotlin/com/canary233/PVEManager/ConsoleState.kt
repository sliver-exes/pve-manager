package com.canary233.PVEManager

import android.content.Context
import android.content.Intent
import io.flutter.plugin.common.MethodChannel

// Process-wide state shared by MainActivity and RemoteConsoleActivity. It
// outlives MainActivity, which the system may recreate while a console is open.
object ConsoleState {
    const val ACTION_SECURE_CHANGED = "com.canary233.PVEManager.SECURE_CHANGED"

    // "Hide content in recent apps"; the latest value Dart sent.
    @Volatile
    var secure = false
        private set

    private var pendingResult: MethodChannel.Result? = null

    val isOpen: Boolean
        get() = pendingResult != null

    fun begin(result: MethodChannel.Result) {
        pendingResult = result
    }

    // Completes the open() call of whichever MainActivity is current. A
    // result whose engine is gone is dropped; Dart then no longer waits.
    fun finish() {
        val result = pendingResult ?: return
        pendingResult = null
        try {
            result.success(null)
        } catch (ignored: Exception) {
        }
    }

    fun fail(code: String, message: String?) {
        val result = pendingResult ?: return
        pendingResult = null
        try {
            result.error(code, message, null)
        } catch (ignored: Exception) {
        }
    }

    // Applies to a console that is already open, not only the next one.
    fun setSecure(context: Context, value: Boolean) {
        secure = value
        context.sendBroadcast(
            Intent(ACTION_SECURE_CHANGED).setPackage(context.packageName)
        )
    }
}
