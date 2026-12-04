package com.seasonapp.android.auth

import java.net.URI
import java.net.URLEncoder
import java.nio.charset.StandardCharsets
import java.security.MessageDigest
import java.security.SecureRandom
import java.util.Base64

// Pure sign-in logic (no Android classes), so it is unit-tested on the JVM.
// See docs/social-auth/ADR-001-native-authentication.md sections 20 and 22.
object NativeSignInCore {
    const val CALLBACK_SCHEME = "com.onrender.seasonv2.rubynative"
    const val CALLBACK_URL = "$CALLBACK_SCHEME://native/callback"

    val PROVIDERS = setOf("google_oauth2", "facebook", "apple")
    val SCREENS = setOf("login", "registration")
    val ALLOWED_REASONS = setOf("failed", "unconfirmed", "email_in_use")

    private val TICKET = Regex("^[A-Za-z0-9_-]{43}$")

    data class Pkce(val verifier: String, val challenge: String)

    sealed interface Outcome {
        data class Ticket(val ticket: String) : Outcome
        data class Failed(val reason: String, val screen: String) : Outcome
        data object Cancelled : Outcome
        data object Unrecognised : Outcome
    }

    /** RFC 7636: 32 random bytes encode to a 43-character verifier. */
    fun makePkce(random: SecureRandom = SecureRandom()): Pkce {
        val bytes = ByteArray(32).also { random.nextBytes(it) }
        val verifier = base64Url(bytes)
        return Pkce(verifier, challenge(verifier))
    }

    /** S256: BASE64URL(SHA256(ASCII(verifier))). */
    fun challenge(verifier: String): String =
        base64Url(MessageDigest.getInstance("SHA-256").digest(verifier.toByteArray(StandardCharsets.US_ASCII)))

    fun base64Url(bytes: ByteArray): String = Base64.getUrlEncoder().withoutPadding().encodeToString(bytes)

    /** Reads the callback URL the server returned in the fragment. */
    fun outcome(callback: String): Outcome {
        val uri = runCatching { URI(callback) }.getOrNull() ?: return Outcome.Unrecognised
        if (uri.scheme != CALLBACK_SCHEME || uri.host != "native" || uri.path != "/callback") return Outcome.Unrecognised

        val items = fragmentItems(uri.rawFragment)
        items["ticket"]?.let { return if (TICKET.matches(it)) Outcome.Ticket(it) else Outcome.Unrecognised }

        val reason = items["error"] ?: return Outcome.Unrecognised
        if (reason == "cancelled") return Outcome.Cancelled
        val screen = if (items["screen"] == "registration") "registration" else "login"
        return Outcome.Failed(if (reason in ALLOWED_REASONS) reason else "failed", screen)
    }

    fun fragmentItems(rawFragment: String?): Map<String, String> {
        if (rawFragment.isNullOrEmpty()) return emptyMap()
        return rawFragment.split("&").mapNotNull { pair ->
            val i = pair.indexOf('=')
            if (i <= 0) null else pair.substring(0, i) to pair.substring(i + 1)
        }.toMap()
    }

    /** Form body for POST /native/handoff. Values are percent-encoded. */
    fun handoffBody(ticket: String, verifier: String): ByteArray {
        fun enc(v: String) = URLEncoder.encode(v, StandardCharsets.UTF_8.name())
        return "ticket=${enc(ticket)}&verifier=${enc(verifier)}".toByteArray(StandardCharsets.UTF_8)
    }

    /** Sign-in page on the app's own host, or null if the provider or screen is not allowed. */
    fun signInUrl(baseUrl: String, provider: String, challenge: String, screen: String): String? {
        if (provider !in PROVIDERS || screen !in SCREENS) return null
        return "$baseUrl/native/sign_in/$provider?code_challenge=$challenge&screen=$screen"
    }
}
