package com.seasonapp.android.auth

import android.os.SystemClock

/**
 * The PKCE verifier of the one sign-in in progress. It lives only in memory, is used once,
 * and expires. It is not persisted, so a process restart discards the attempt (the user
 * simply starts again).
 */
object NativeSignInAttempt {
    private const val TTL_MS = 5 * 60 * 1000L
    private var verifier: String? = null
    private var startedAt = 0L

    @Synchronized
    fun begin(verifier: String) {
        this.verifier = verifier
        startedAt = SystemClock.elapsedRealtime()
    }

    /** Returns the verifier once, or null if there is no live attempt. */
    @Synchronized
    fun take(): String? {
        val current = verifier
        verifier = null
        if (current == null || SystemClock.elapsedRealtime() - startedAt > TTL_MS) return null
        return current
    }
}
