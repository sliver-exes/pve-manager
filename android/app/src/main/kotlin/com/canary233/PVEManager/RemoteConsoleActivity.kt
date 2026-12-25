package com.canary233.PVEManager

import android.annotation.SuppressLint
import android.app.Activity
import android.content.BroadcastReceiver
import android.content.Context
import android.content.IntentFilter
import android.content.Intent
import android.net.Uri
import android.net.http.SslCertificate
import android.net.http.SslError
import android.os.Bundle
import android.os.Build
import android.os.Message
import android.window.OnBackInvokedCallback
import android.window.OnBackInvokedDispatcher
import android.view.Gravity
import android.view.KeyEvent
import android.view.View
import android.view.ViewGroup
import android.view.Window
import android.view.WindowInsets
import android.view.WindowManager
import android.view.inputmethod.InputMethodManager
import android.webkit.CookieManager
import android.webkit.SslErrorHandler
import android.webkit.WebChromeClient
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.TextView
import java.security.MessageDigest

class RemoteConsoleActivity : Activity() {
    private val webViews = mutableListOf<WebView>()
    private lateinit var content: FrameLayout
    private lateinit var webView: WebView
    private lateinit var progressBar: ProgressBar
    private lateinit var errorText: TextView
    private lateinit var cookieDomain: String
    private var ignoreCertificateErrors = false
    private var certificatePin = ""
    private var consoleHost = ""
    private var consoleUrl = ""
    private var terminalMode = false
    private var ctrlLatch = false
    private var altLatch = false
    private var ctrlButton: TextView? = null
    private var altButton: TextView? = null
    private lateinit var loadFailedTemplate: String
    private lateinit var unknownErrorMessage: String
    private lateinit var certificateErrorMessage: String
    private lateinit var errorHint: String
    private var backCallback: OnBackInvokedCallback? = null
    private var cookieUrls: List<String> = emptyList()
    private var cookieName = "PVEAuthCookie"

    private val secureReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            applySecure(ConsoleState.secure)
        }
    }

    private fun applySecure(secure: Boolean) {
        if (secure) {
            window.setFlags(
                WindowManager.LayoutParams.FLAG_SECURE,
                WindowManager.LayoutParams.FLAG_SECURE
            )
        } else {
            window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
        }
    }

    @SuppressLint("SetJavaScriptEnabled")
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        requestWindowFeature(Window.FEATURE_NO_TITLE)
        applySecure(intent.getBooleanExtra(EXTRA_SECURE, false) || ConsoleState.secure)
        val secureFilter = IntentFilter(ConsoleState.ACTION_SECURE_CHANGED)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(secureReceiver, secureFilter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            registerReceiver(secureReceiver, secureFilter)
        }

        val title = intent.getStringExtra(EXTRA_TITLE) ?: "Console"
        val url = intent.getStringExtra(EXTRA_URL) ?: ""
        consoleUrl = url
        val authCookie = intent.getStringExtra(EXTRA_AUTH_COOKIE) ?: ""
        val authCookieName = intent.getStringExtra(EXTRA_AUTH_COOKIE_NAME) ?: "PVEAuthCookie"
        cookieDomain = intent.getStringExtra(EXTRA_COOKIE_DOMAIN) ?: ""
        terminalMode = intent.getBooleanExtra(EXTRA_TERMINAL_MODE, false)
        loadFailedTemplate =
            intent.getStringExtra(EXTRA_LOAD_FAILED_TEMPLATE)
                ?: "Console failed to load: {description}"
        unknownErrorMessage =
            intent.getStringExtra(EXTRA_UNKNOWN_ERROR_MESSAGE) ?: "Unknown error"
        certificateErrorMessage =
            intent.getStringExtra(EXTRA_CERTIFICATE_ERROR_MESSAGE)
                ?: "Console certificate verification failed."
        errorHint =
            intent.getStringExtra(EXTRA_ERROR_HINT)
                ?: "Tap the title bar to return, or use the system back button."
        ignoreCertificateErrors =
            intent.getBooleanExtra(EXTRA_IGNORE_CERTIFICATE_ERRORS, false)
        certificatePin = intent.getStringExtra(EXTRA_CERTIFICATE_PIN) ?: ""
        consoleHost = intent.getStringExtra(EXTRA_CONSOLE_HOST) ?: ""

        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(if (terminalMode) TERMINAL_BACKGROUND else 0xff000000.toInt())
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                setOnApplyWindowInsetsListener { view, insets ->
                    val bars = insets.getInsets(
                        WindowInsets.Type.systemBars() or
                            WindowInsets.Type.displayCutout() or
                            WindowInsets.Type.ime()
                    )
                    view.setPadding(bars.left, bars.top, bars.right, bars.bottom)
                    insets
                }
            } else {
                fitsSystemWindows = true
            }
        }
        val toolbar = TextView(this).apply {
            text = title
            setTextColor(0xffffffff.toInt())
            textSize = 18f
            gravity = Gravity.CENTER_VERTICAL
            setPadding(36, 0, 36, 0)
            setBackgroundColor(0xff202124.toInt())
            setOnClickListener { finish() }
        }
        progressBar = ProgressBar(
            this,
            null,
            android.R.attr.progressBarStyleHorizontal
        ).apply {
            max = 100
            visibility = View.VISIBLE
        }
        content = FrameLayout(this)
        webView = createConsoleWebView()
        webViews.add(webView)
        errorText = TextView(this).apply {
            visibility = View.GONE
            gravity = Gravity.CENTER
            textSize = 15f
            setTextColor(0xffffffff.toInt())
            setPadding(48, 48, 48, 48)
            setBackgroundColor(0xff202124.toInt())
        }

        content.addView(
            webView,
            FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT
            )
        )
        content.addView(
            errorText,
            FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT
            )
        )

        if (!terminalMode) {
            root.addView(
                toolbar,
                LinearLayout.LayoutParams(
                    ViewGroup.LayoutParams.MATCH_PARENT,
                    dp(56)
                )
            )
        }
        root.addView(
            progressBar,
            LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                if (terminalMode) dp(2) else dp(3)
            )
        )
        root.addView(
            content,
            LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                0,
                1f
            )
        )
        if (terminalMode) {
            root.addView(
                createTerminalShortcutBar(),
                LinearLayout.LayoutParams(
                    ViewGroup.LayoutParams.MATCH_PARENT,
                    ViewGroup.LayoutParams.WRAP_CONTENT
                )
            )
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            window.setDecorFitsSystemWindows(false)
        }
        setContentView(root)
        registerBackCallback()

        val unsafeCookie = Regex("[;,\\s\\u0000-\\u001f\\u007f]")
        if (authCookie.isEmpty() || unsafeCookie.containsMatchIn(authCookie) ||
            authCookieName.isEmpty() || unsafeCookie.containsMatchIn(authCookieName)
        ) {
            showError(unknownErrorMessage)
            return
        }
        cookieName = authCookieName

        CookieManager.getInstance().apply {
            setAcceptCookie(true)
            setAcceptThirdPartyCookies(webView, true)
            val secureAttribute = if (url.startsWith("https://", ignoreCase = true)) {
                "; Secure"
            } else {
                ""
            }
            val cookie = "$authCookieName=$authCookie; Path=/; HttpOnly; SameSite=Strict$secureAttribute"
            val originUrl = consoleOrigin(url)
            val domainUrl = consoleDomainUrl(url, cookieDomain)
            cookieUrls = listOf(originUrl, domainUrl).distinct()
            // Drop any ticket left by a killed process before setting the new one.
            for (cookieUrl in cookieUrls) {
                setCookie(cookieUrl, "$authCookieName=; Path=/; Max-Age=0; Expires=Thu, 01 Jan 1970 00:00:00 GMT")
            }
            val loadConsole = { accepted: Boolean ->
                flush()
                runOnUiThread {
                    if (isFinishing || isDestroyed) {
                        return@runOnUiThread
                    }
                    if (accepted) {
                        webView.loadUrl(url)
                    } else {
                        showError(unknownErrorMessage)
                    }
                }
            }
            if (domainUrl == originUrl) {
                setCookie(originUrl, cookie) { ok ->
                    loadConsole(ok)
                }
            } else {
                setCookie(domainUrl, cookie) { domainOk ->
                    setCookie(originUrl, cookie) { originOk ->
                        loadConsole(domainOk && originOk)
                    }
                }
            }
        }
    }

    @SuppressLint("SetJavaScriptEnabled")
    private fun createConsoleWebView(): WebView {
        return WebView(this).apply {
            setBackgroundColor(if (terminalMode) TERMINAL_BACKGROUND else 0xff000000.toInt())
            settings.apply {
                javaScriptEnabled = true
                javaScriptCanOpenWindowsAutomatically = true
                setSupportMultipleWindows(true)
                domStorageEnabled = true
                databaseEnabled = false
                allowFileAccess = false
                allowContentAccess = false
                @Suppress("DEPRECATION")
                allowFileAccessFromFileURLs = false
                @Suppress("DEPRECATION")
                allowUniversalAccessFromFileURLs = false
                loadsImagesAutomatically = true
                useWideViewPort = true
                loadWithOverviewMode = true
                builtInZoomControls = true
                displayZoomControls = false
                cacheMode = WebSettings.LOAD_DEFAULT
                mixedContentMode = WebSettings.MIXED_CONTENT_NEVER_ALLOW
                textZoom = 100
            }
            isFocusable = true
            isFocusableInTouchMode = true
            requestFocus()
            webChromeClient = consoleChromeClient()
            webViewClient = consoleWebViewClient()
        }
    }

    private fun consoleChromeClient(): WebChromeClient {
        return object : WebChromeClient() {
            override fun onProgressChanged(view: WebView?, newProgress: Int) {
                progressBar.progress = newProgress
                progressBar.visibility = if (newProgress in 1..99) {
                    View.VISIBLE
                } else {
                    View.GONE
                }
            }

            override fun onCreateWindow(
                view: WebView?,
                isDialog: Boolean,
                isUserGesture: Boolean,
                resultMsg: Message?
            ): Boolean {
                if (isFinishing || isDestroyed) {
                    return false
                }
                if (!isUserGesture || webViews.size > MAX_POPUPS) {
                    return false
                }
                val transport = resultMsg?.obj as? WebView.WebViewTransport
                    ?: return false
                val popup = createConsoleWebView()
                CookieManager.getInstance().setAcceptThirdPartyCookies(popup, true)
                attachWebView(popup)
                transport.webView = popup
                resultMsg.sendToTarget()
                return true
            }

            override fun onCloseWindow(window: WebView?) {
                if (window != null) {
                    detachWebView(window)
                }
            }
        }
    }

    private fun consoleWebViewClient(): WebViewClient {
        return object : WebViewClient() {
            override fun onPageStarted(view: WebView?, url: String?, favicon: android.graphics.Bitmap?) {
                errorText.visibility = View.GONE
                progressBar.visibility = View.VISIBLE
                if (terminalMode) {
                    view?.setBackgroundColor(TERMINAL_BACKGROUND)
                }
            }

            override fun shouldOverrideUrlLoading(
                view: WebView?,
                request: WebResourceRequest?
            ): Boolean {
                val target = request?.url ?: return true
                if (sameOrigin(target)) {
                    return false
                }
                if (target.scheme.equals("http", true) || target.scheme.equals("https", true)) {
                    try {
                        startActivity(
                            Intent(Intent.ACTION_VIEW, target)
                                .addCategory(Intent.CATEGORY_BROWSABLE)
                        )
                    } catch (ignored: Exception) {
                        // No browser to hand the link to; drop it.
                    }
                }
                return true
            }

            override fun onReceivedError(
                view: WebView?,
                request: WebResourceRequest?,
                error: WebResourceError?
            ) {
                if (request?.isForMainFrame != true) {
                    return
                }
                val description = error?.description?.toString() ?: unknownErrorMessage
                showError(loadFailedTemplate.replace("{description}", description))
            }

            override fun onReceivedSslError(
                view: WebView?,
                handler: SslErrorHandler?,
                error: SslError?
            ) {
                if (trustedCertificate(error)) {
                    handler?.proceed()
                    return
                }

                handler?.cancel()
                showError(certificateErrorMessage)
            }
        }
    }

    // A certificate error is accepted only for the console host and only when
    // the certificate is the one the user pinned. Anything else (another host
    // reached by redirect or popup, or a swapped certificate) is cancelled.
    private fun trustedCertificate(error: SslError?): Boolean {
        if (!ignoreCertificateErrors || error == null) {
            return false
        }
        if (certificatePin.isEmpty() || consoleHost.isEmpty()) {
            return false
        }
        val host = Uri.parse(error.url ?: return false).host ?: return false
        if (!host.equals(consoleHost, ignoreCase = true)) {
            return false
        }
        val digest = certificateDigest(error.certificate) ?: return false
        return digest.equals(certificatePin, ignoreCase = true)
    }

    private fun certificateDigest(certificate: SslCertificate?): String? {
        if (certificate == null) {
            return null
        }
        val der: ByteArray? = try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                certificate.x509Certificate?.encoded
            } else {
                SslCertificate.saveState(certificate).getByteArray("x509-certificate")
            }
        } catch (ignored: Exception) {
            null
        }
        if (der == null) {
            return null
        }
        return MessageDigest.getInstance("SHA-256").digest(der)
            .joinToString(":") { "%02X".format(it) }
    }

    private fun createTerminalShortcutBar(): LinearLayout {
        return LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(TERMINAL_SHORTCUT_BACKGROUND)
            addView(
                createShortcutRow(
                    listOf(
                        ShortcutSpec("ESC") { sendKey(KeyEvent.KEYCODE_ESCAPE) },
                        ShortcutSpec("/") { sendKey(KeyEvent.KEYCODE_SLASH) },
                        ShortcutSpec("|") { sendKey(KeyEvent.KEYCODE_BACKSLASH, KeyEvent.META_SHIFT_ON) },
                        ShortcutSpec("-") { sendKey(KeyEvent.KEYCODE_MINUS) },
                        ShortcutSpec("HOME") { sendKey(KeyEvent.KEYCODE_MOVE_HOME) },
                        ShortcutSpec("↑") { sendKey(KeyEvent.KEYCODE_DPAD_UP) },
                        ShortcutSpec("END") { sendKey(KeyEvent.KEYCODE_MOVE_END) },
                        ShortcutSpec("PGUP") { sendKey(KeyEvent.KEYCODE_PAGE_UP) },
                        ShortcutSpec("FN") { focusKeyboard() },
                    )
                )
            )
            addView(
                createShortcutRow(
                    listOf(
                        ShortcutSpec("TAB") { sendKey(KeyEvent.KEYCODE_TAB) },
                        ShortcutSpec("CTRL", isToggle = true) { toggleCtrl(it) },
                        ShortcutSpec("ALT", isToggle = true) { toggleAlt(it) },
                        ShortcutSpec("←") { sendKey(KeyEvent.KEYCODE_DPAD_LEFT) },
                        ShortcutSpec("↓") { sendKey(KeyEvent.KEYCODE_DPAD_DOWN) },
                        ShortcutSpec("→") { sendKey(KeyEvent.KEYCODE_DPAD_RIGHT) },
                        ShortcutSpec("PGDN") { sendKey(KeyEvent.KEYCODE_PAGE_DOWN) },
                        ShortcutSpec("⌨") { focusKeyboard() },
                    )
                )
            )
        }
    }

    private fun createShortcutRow(items: List<ShortcutSpec>): LinearLayout {
        return LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
            setPadding(dp(4), dp(3), dp(4), dp(3))
            for (item in items) {
                val button = TextView(this@RemoteConsoleActivity).apply {
                        text = item.label
                        gravity = Gravity.CENTER
                        textSize = 16f
                        typeface = android.graphics.Typeface.DEFAULT_BOLD
                        setTextColor(0xfff3f0e2.toInt())
                        setBackgroundColor(TERMINAL_SHORTCUT_BACKGROUND)
                        setPadding(dp(4), 0, dp(4), 0)
                        setOnClickListener {
                            item.action(this)
                        }
                    }
                if (item.label == "CTRL") {
                    ctrlButton = button
                } else if (item.label == "ALT") {
                    altButton = button
                }
                addView(
                    button,
                    LinearLayout.LayoutParams(0, dp(42), 1f)
                )
            }
        }
    }

    private fun toggleCtrl(view: TextView) {
        ctrlLatch = !ctrlLatch
        updateModifierButtons()
    }

    private fun toggleAlt(view: TextView) {
        altLatch = !altLatch
        updateModifierButtons()
    }

    private fun sendKey(keyCode: Int, extraMetaState: Int = 0) {
        webView.requestFocus()
        val metaState = currentMetaState() or extraMetaState
        webView.dispatchKeyEvent(KeyEvent(0, 0, KeyEvent.ACTION_DOWN, keyCode, 0, metaState))
        webView.dispatchKeyEvent(KeyEvent(0, 0, KeyEvent.ACTION_UP, keyCode, 0, metaState))
        clearOneShotModifiers()
    }

    private fun currentMetaState(): Int {
        var metaState = 0
        if (ctrlLatch) {
            metaState = metaState or KeyEvent.META_CTRL_ON
        }
        if (altLatch) {
            metaState = metaState or KeyEvent.META_ALT_ON
        }
        return metaState
    }

    private fun clearOneShotModifiers() {
        ctrlLatch = false
        altLatch = false
        updateModifierButtons()
    }

    private fun updateModifierButtons() {
        ctrlButton?.setTextColor(if (ctrlLatch) 0xff64d2ff.toInt() else 0xfff3f0e2.toInt())
        altButton?.setTextColor(if (altLatch) 0xff64d2ff.toInt() else 0xfff3f0e2.toInt())
    }

    private fun focusKeyboard() {
        webView.requestFocus()
        val inputMethodManager =
            getSystemService(Context.INPUT_METHOD_SERVICE) as InputMethodManager
        inputMethodManager.showSoftInput(webView, InputMethodManager.SHOW_IMPLICIT)
    }

    private fun attachWebView(next: WebView) {
        webViews.lastOrNull()?.visibility = View.GONE
        webViews.add(next)
        webView = next
        val errorIndex = content.indexOfChild(errorText).takeIf { it >= 0 } ?: content.childCount
        content.addView(
            next,
            errorIndex,
            FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT
            )
        )
        next.visibility = View.VISIBLE
        next.requestFocus()
    }

    // Stop pending loads and drop the clients first so no callback reaches a
    // destroyed view.
    private fun releaseWebView(view: WebView) {
        view.stopLoading()
        view.webChromeClient = null
        view.webViewClient = WebViewClient()
        view.loadUrl("about:blank")
        view.destroy()
    }

    private fun detachWebView(target: WebView) {
        if (!webViews.remove(target)) {
            return
        }
        content.removeView(target)
        releaseWebView(target)
        val previous = webViews.lastOrNull()
        if (previous != null) {
            webView = previous
            previous.visibility = View.VISIBLE
            previous.requestFocus()
        }
    }

    // Android 16 stops calling onBackPressed for apps targeting it, so the same
    // logic is also registered as an OnBackInvokedCallback on API 33+.
    private fun handleBack(): Boolean {
        if (this::webView.isInitialized && webView.canGoBack()) {
            webView.goBack()
            return true
        }
        if (webViews.size > 1) {
            detachWebView(webView)
            return true
        }
        return false
    }

    private fun registerBackCallback() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            return
        }
        val callback = OnBackInvokedCallback {
            if (!handleBack()) {
                finish()
            }
        }
        onBackInvokedDispatcher.registerOnBackInvokedCallback(
            OnBackInvokedDispatcher.PRIORITY_DEFAULT,
            callback
        )
        backCallback = callback
    }

    @Deprecated("Used below API 33 and when predictive back is off")
    override fun onBackPressed() {
        if (!handleBack()) {
            super.onBackPressed()
        }
    }

    override fun onPause() {
        for (view in webViews) {
            view.onPause()
        }
        if (webViews.isNotEmpty()) {
            webViews.first().pauseTimers()
        }
        super.onPause()
    }

    override fun onResume() {
        super.onResume()
        if (webViews.isNotEmpty()) {
            webViews.first().resumeTimers()
        }
        for (view in webViews) {
            view.onResume()
        }
    }

    override fun onDestroy() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            backCallback?.let { onBackInvokedDispatcher.unregisterOnBackInvokedCallback(it) }
        }
        backCallback = null
        unregisterReceiver(secureReceiver)
        for (view in webViews.toList()) {
            content.removeView(view)
            releaseWebView(view)
        }
        webViews.clear()
        // Do not leave the login ticket in the shared WebView cookie store.
        CookieManager.getInstance().apply {
            for (cookieUrl in cookieUrls) {
                setCookie(cookieUrl, "$cookieName=; Path=/; Max-Age=0; Expires=Thu, 01 Jan 1970 00:00:00 GMT")
            }
            flush()
        }
        super.onDestroy()
        ConsoleState.finish()
    }

    private fun showError(message: String) {
        errorText.text = "$message\n\n$errorHint"
        errorText.visibility = View.VISIBLE
        progressBar.visibility = View.GONE
    }

    private fun dp(value: Int): Int {
        return (value * resources.displayMetrics.density).toInt()
    }

    private fun sameOrigin(target: Uri): Boolean {
        val console = Uri.parse(consoleUrl)
        return target.scheme.equals(console.scheme, true) &&
            target.host.equals(console.host, true) &&
            effectivePort(target) == effectivePort(console)
    }

    private fun effectivePort(uri: Uri): Int {
        if (uri.port != -1) {
            return uri.port
        }
        return if (uri.scheme.equals("https", true)) 443 else 80
    }

    private fun consoleOrigin(url: String): String {
        val uri = Uri.parse(url)
        if (uri.scheme.isNullOrBlank() || uri.authority.isNullOrBlank()) {
            return url
        }
        val builder = Uri.Builder().scheme(uri.scheme).authority(uri.authority).path("/")
        return builder.build().toString()
    }

    private fun consoleDomainUrl(url: String, domain: String): String {
        if (domain.isBlank()) {
            return consoleOrigin(url)
        }
        val uri = Uri.parse(url)
        if (uri.scheme.isNullOrBlank()) {
            return consoleOrigin(url)
        }
        return Uri.Builder().scheme(uri.scheme).authority(domain).path("/").build().toString()
    }

    companion object {
        const val EXTRA_TITLE = "title"
        const val EXTRA_URL = "url"
        const val EXTRA_COOKIE_DOMAIN = "cookieDomain"
        const val EXTRA_AUTH_COOKIE = "authCookie"
        const val EXTRA_AUTH_COOKIE_NAME = "authCookieName"
        const val EXTRA_TERMINAL_MODE = "terminalMode"
        const val EXTRA_SECURE = "secure"
        const val EXTRA_IGNORE_CERTIFICATE_ERRORS = "ignoreCertificateErrors"
        const val EXTRA_CERTIFICATE_PIN = "certificatePin"
        const val EXTRA_CONSOLE_HOST = "consoleHost"
        const val EXTRA_LOAD_FAILED_TEMPLATE = "loadFailedTemplate"
        const val EXTRA_UNKNOWN_ERROR_MESSAGE = "unknownErrorMessage"
        const val EXTRA_CERTIFICATE_ERROR_MESSAGE = "certificateErrorMessage"
        const val EXTRA_ERROR_HINT = "errorHint"
        // Popups allowed on top of the console view.
        private const val MAX_POPUPS = 3
        private val TERMINAL_BACKGROUND = 0xff063f49.toInt()
        private val TERMINAL_SHORTCUT_BACKGROUND = 0xff174f59.toInt()
    }

    private data class ShortcutSpec(
        val label: String,
        val isToggle: Boolean = false,
        val action: (TextView) -> Unit,
    )
}
