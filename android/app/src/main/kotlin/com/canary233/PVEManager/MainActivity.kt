package com.canary233.PVEManager

import android.content.Intent
import android.content.res.Configuration
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import android.widget.Toast
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    private var activeToast: Toast? = null
    private var linksChannel: MethodChannel? = null
    private var initialLink: String? = null

    // Ask for the panel's top refresh rate at the current resolution (120 Hz
    // on the S23 Ultra) instead of the system's adaptive default.
    private fun requestHighRefreshRate() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return
        val display = display ?: return
        val current = display.mode
        val best = display.supportedModes
            .filter {
                it.physicalWidth == current.physicalWidth &&
                    it.physicalHeight == current.physicalHeight
            }
            .maxByOrNull { it.refreshRate } ?: return
        val attrs = window.attributes
        if (attrs.preferredDisplayModeId != best.modeId) {
            attrs.preferredDisplayModeId = best.modeId
            window.attributes = attrs
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        requestHighRefreshRate()
        // A recreated activity starts without the flag; ConsoleState still has
        // the last value Dart sent, so there is no unprotected first frame.
        if (ConsoleState.secure) {
            window.setFlags(
                WindowManager.LayoutParams.FLAG_SECURE,
                WindowManager.LayoutParams.FLAG_SECURE
            )
        }
    }

    override fun onResume() {
        super.onResume()
        requestHighRefreshRate()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // Shared text and https://host:8006 links add a server; also shares
        // text out (task logs).
        initialLink = linkFrom(intent)
        linksChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "pve_manager/links"
        ).also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "initial" -> {
                        result.success(initialLink)
                        initialLink = null
                    }
                    "share" -> {
                        val text = call.argument<String>("text")
                        if (text.isNullOrEmpty()) {
                            result.error("INVALID_ARGUMENT", "Text is required.", null)
                        } else {
                            // Keep the tail of long logs; binder limits intents to ~1 MB.
                            val shared = if (text.length > MAX_SHARE_CHARS) {
                                text.takeLast(MAX_SHARE_CHARS)
                            } else {
                                text
                            }
                            val send = Intent(Intent.ACTION_SEND).apply {
                                type = "text/plain"
                                putExtra(Intent.EXTRA_TEXT, shared)
                                call.argument<String>("subject")?.let {
                                    putExtra(Intent.EXTRA_SUBJECT, it)
                                }
                            }
                            try {
                                startActivity(Intent.createChooser(send, null))
                                result.success(null)
                            } catch (error: Exception) {
                                result.error("SHARE_FAILED", error.javaClass.simpleName, null)
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        }

        // "Hide content in recent apps": toggles FLAG_SECURE on this window
        // and is handed on to the console activity.
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "pve_manager/privacy"
        ).setMethodCallHandler { call, result ->
            if (call.method != "setSecure") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val secureWindow = call.argument<Boolean>("secure") == true
            ConsoleState.setSecure(applicationContext, secureWindow)
            if (secureWindow) {
                window.setFlags(
                    WindowManager.LayoutParams.FLAG_SECURE,
                    WindowManager.LayoutParams.FLAG_SECURE
                )
            } else {
                window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
            }
            result.success(null)
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "pve_manager/remote_console"
        ).setMethodCallHandler { call, result ->
            if (call.method != "open") {
                result.notImplemented()
                return@setMethodCallHandler
            }

            val url = call.argument<String>("url")
            val fallbackTitle = call.argument<String>("fallbackTitle") ?: "Console"
            val title = call.argument<String>("title") ?: fallbackTitle
            val cookieDomain = call.argument<String>("cookieDomain")
            val authCookie = call.argument<String>("authCookie")
            val ignoreCertificateErrors =
                call.argument<Boolean>("ignoreCertificateErrors") ?: false
            val invalidArgumentsMessage =
                call.argument<String>("invalidArgumentsMessage") ?: "Invalid console arguments."

            if (url.isNullOrBlank() || cookieDomain.isNullOrBlank() || authCookie.isNullOrBlank()) {
                result.error("INVALID_ARGUMENT", invalidArgumentsMessage, null)
                return@setMethodCallHandler
            }
            if (ConsoleState.isOpen) {
                result.error("CONSOLE_BUSY", "A console is already open.", null)
                return@setMethodCallHandler
            }

            val intent = Intent(this, RemoteConsoleActivity::class.java).apply {
                putExtra(RemoteConsoleActivity.EXTRA_TITLE, title)
                putExtra(RemoteConsoleActivity.EXTRA_SECURE, ConsoleState.secure)
                putExtra(RemoteConsoleActivity.EXTRA_URL, url)
                putExtra(RemoteConsoleActivity.EXTRA_COOKIE_DOMAIN, cookieDomain)
                putExtra(RemoteConsoleActivity.EXTRA_AUTH_COOKIE, authCookie)
                putExtra(
                    RemoteConsoleActivity.EXTRA_AUTH_COOKIE_NAME,
                    call.argument<String>("authCookieName") ?: "PVEAuthCookie"
                )
                putExtra(
                    RemoteConsoleActivity.EXTRA_TERMINAL_MODE,
                    call.argument<Boolean>("terminalMode") ?: false
                )
                putExtra(
                    RemoteConsoleActivity.EXTRA_LOAD_FAILED_TEMPLATE,
                    call.argument<String>("loadFailedTemplate")
                )
                putExtra(
                    RemoteConsoleActivity.EXTRA_UNKNOWN_ERROR_MESSAGE,
                    call.argument<String>("unknownErrorMessage")
                )
                putExtra(
                    RemoteConsoleActivity.EXTRA_CERTIFICATE_ERROR_MESSAGE,
                    call.argument<String>("certificateErrorMessage")
                )
                putExtra(RemoteConsoleActivity.EXTRA_ERROR_HINT, call.argument<String>("errorHint"))
                putExtra(
                    RemoteConsoleActivity.EXTRA_IGNORE_CERTIFICATE_ERRORS,
                    ignoreCertificateErrors
                )
                putExtra(
                    RemoteConsoleActivity.EXTRA_CERTIFICATE_PIN,
                    call.argument<String>("certificatePin")
                )
                putExtra(
                    RemoteConsoleActivity.EXTRA_CONSOLE_HOST,
                    call.argument<String>("consoleHost")
                )
            }
            // RemoteConsoleActivity completes this from its onDestroy, so the
            // result survives MainActivity being recreated meanwhile.
            ConsoleState.begin(result)
            try {
                startActivity(intent)
            } catch (error: Exception) {
                ConsoleState.fail("CONSOLE_OPEN_FAILED", error.message)
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "pve_manager/toast"
        ).setMethodCallHandler { call, result ->
            if (call.method != "show") {
                result.notImplemented()
                return@setMethodCallHandler
            }

            val message = call.argument<String>("message")
            if (message.isNullOrBlank()) {
                result.error("INVALID_ARGUMENT", "Toast message is required.", null)
                return@setMethodCallHandler
            }

            activeToast?.cancel()
            activeToast = Toast.makeText(
                applicationContext,
                message,
                Toast.LENGTH_SHORT
            ).also(Toast::show)
            result.success(null)
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "pve_manager/dynamic_color"
        ).setMethodCallHandler { call, result ->
            if (call.method != "getCorePalette") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            result.success(corePalette())
        }
    }

    private fun linkFrom(intent: Intent?): String? {
        return when (intent?.action) {
            Intent.ACTION_VIEW -> intent?.dataString
            Intent.ACTION_SEND -> intent?.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString()
            else -> null
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        linkFrom(intent)?.let { linksChannel?.invokeMethod("link", it) }
    }

    // Built once; a uiMode or wallpaper change arrives as a configuration
    // change (declared in the manifest) and drops it.
    private var cachedPalette: IntArray? = null
    private var paletteCached = false

    private fun corePalette(): IntArray? {
        if (!paletteCached) {
            cachedPalette = readSystemCorePalette()
            paletteCached = true
        }
        return cachedPalette
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        paletteCached = false
        cachedPalette = null
    }

    private fun readSystemCorePalette(): IntArray? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            return null
        }

        val palettes = listOf(
            "system_accent1",
            "system_accent2",
            "system_accent3",
            "system_neutral1",
            "system_neutral2"
        )
        val tones = listOf(1000, 900, 800, 700, 600, 500, 400, 300, 200, 100, 50, 10, 0)
        val colors = ArrayList<Int>(palettes.size * tones.size)
        for (palette in palettes) {
            for (tone in tones) {
                val resourceId = resources.getIdentifier(
                    "${palette}_$tone",
                    "color",
                    "android"
                )
                if (resourceId == 0) {
                    return null
                }
                colors.add(resources.getColor(resourceId, null))
            }
        }
        return colors.toIntArray()
    }

    override fun onDestroy() {
        activeToast?.cancel()
        activeToast = null
        super.onDestroy()
    }

    companion object {
        private const val MAX_SHARE_CHARS = 100_000
    }
}
