package com.seasonapp.android.auth

import android.webkit.WebView
import com.seasonapp.android.config.AppConfig

/** Loads a sign-in screen, with an optional localised reason, in the WebView. */
object NativeSignInNavigation {
    fun show(webView: WebView, screen: String, reason: String?) {
        val path = if (screen == "registration") "registration/new" else "session/new"
        val suffix = if (reason != null && reason in NativeSignInCore.ALLOWED_REASONS) "?native_error=$reason" else ""
        webView.loadUrl("${AppConfig.baseUrl}/$path$suffix")
    }

    /** POST handover: the WebView itself makes the request, so the session cookie is stored there. */
    fun handoff(webView: WebView, ticket: String, verifier: String) {
        webView.postUrl("${AppConfig.baseUrl}/native/handoff", NativeSignInCore.handoffBody(ticket, verifier))
    }
}
