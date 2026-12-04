package com.seasonapp.android.auth

import android.net.Uri
import android.os.Handler
import android.os.Looper
import androidx.fragment.app.Fragment
import android.view.View
import android.webkit.WebView
import androidx.browser.customtabs.CustomTabsIntent
import com.seasonapp.android.config.AppConfig
import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeComponentFactory
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.navigation.destinations.HotwireDestination
import org.json.JSONException
import org.json.JSONObject

/**
 * Receives "start" from a social sign-in button and opens the sign-in in a Custom Tab.
 *
 * Order: (1) the page starts a transaction with the PKCE challenge, storing a marker in the
 * shared cookie store; (2) the Custom Tab signs in with the provider; (3) the callback
 * returns to the app with a single-use ticket (MainActivity completes the POST handover).
 */
class NativeSignInBridgeComponent(
    name: String,
    private val host: BridgeDelegate<HotwireDestination>
) : BridgeComponent<HotwireDestination>(name, host) {

    override fun onReceive(message: Message) {
        if (message.event != "start") return
        val json = try {
            JSONObject(message.jsonData)
        } catch (e: JSONException) {
            return
        }
        val provider = json.optString("provider")
        val screen = json.optString("screen", "login")
        val fragment = host.destination as? Fragment ?: return
        val webView = findWebView(fragment.view) ?: return
        val pkce = NativeSignInCore.makePkce()

        startTransaction(webView, pkce.challenge) { ok ->
            if (!ok) {
                NativeSignInNavigation.show(webView, screen, "failed")
                return@startTransaction
            }
            val url = NativeSignInCore.signInUrl(AppConfig.baseUrl, provider, pkce.challenge, screen)
            if (url == null) {
                NativeSignInNavigation.show(webView, screen, "failed")
                return@startTransaction
            }
            NativeSignInAttempt.begin(pkce.verifier)
            CustomTabsIntent.Builder().setShowTitle(true).build()
                .launchUrl(fragment.requireContext(), Uri.parse(url))
        }
    }

    /**
     * Stores the transaction marker through a same-origin request from the page, so it lands in
     * the cookie store the WebView uses. Polls for the result, because evaluateJavascript does
     * not wait for promises.
     */
    private fun startTransaction(webView: WebView, challenge: String, done: (Boolean) -> Unit) {
        val url = "${AppConfig.baseUrl}/native/transaction?code_challenge=$challenge"
        webView.evaluateJavascript(
            "window.__seasonTx=null;fetch('$url',{credentials:'same-origin',cache:'no-store'})" +
                ".then(function(r){window.__seasonTx=String(r.status)});null",
            null
        )
        val handler = Handler(Looper.getMainLooper())
        val deadline = System.currentTimeMillis() + 4000
        fun poll() {
            webView.evaluateJavascript("window.__seasonTx") { raw ->
                val value = raw?.trim('"')
                when {
                    value == "204" -> done(true)
                    value != null && value != "null" -> done(false)
                    System.currentTimeMillis() > deadline -> done(false)
                    else -> handler.postDelayed({ poll() }, 120)
                }
            }
        }
        poll()
    }

    companion object {
        val factory = BridgeComponentFactory<HotwireDestination, NativeSignInBridgeComponent>(
            "native-sign-in", ::NativeSignInBridgeComponent
        )
    }
}

/** Finds a WebView in a view tree (Hotwire does not expose its WebView publicly). */
fun findWebView(view: View?): WebView? {
    if (view is WebView) return view
    if (view is android.view.ViewGroup) {
        for (i in 0 until view.childCount) {
            findWebView(view.getChildAt(i))?.let { return it }
        }
    }
    return null
}
