package com.seasonapp.android.auth

import com.seasonapp.android.auth.NativeSignInCore.Outcome
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class NativeSignInCoreTest {
    private val ticket = "A".repeat(43)
    private fun callback(fragment: String) = "${NativeSignInCore.CALLBACK_SCHEME}://native/callback#$fragment"

    // RFC 7636 appendix B test vector.
    @Test fun s256MatchesRfc7636Vector() {
        assertEquals(
            "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM",
            NativeSignInCore.challenge("dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk")
        )
    }

    @Test fun pkceVerifierIsRfcLengthAndUnreservedAndFresh() {
        val a = NativeSignInCore.makePkce()
        assertEquals(43, a.verifier.length)
        assertTrue(a.verifier.all { it.isLetterOrDigit() || it in "-._~" })
        assertEquals(NativeSignInCore.challenge(a.verifier), a.challenge)
        assertFalse(a.challenge.contains("="))
        assertFalse(NativeSignInCore.makePkce().verifier == a.verifier)
    }

    @Test fun ticketFragmentIsRead() {
        assertEquals(Outcome.Ticket(ticket), NativeSignInCore.outcome(callback("ticket=$ticket")))
    }

    @Test fun cancelIsRecognised() {
        assertEquals(Outcome.Cancelled, NativeSignInCore.outcome(callback("error=cancelled")))
    }

    @Test fun reasonAndScreenAreRead() {
        assertEquals(
            Outcome.Failed("unconfirmed", "login"),
            NativeSignInCore.outcome(callback("error=unconfirmed&screen=login"))
        )
        assertEquals(
            Outcome.Failed("email_in_use", "registration"),
            NativeSignInCore.outcome(callback("error=email_in_use&screen=registration"))
        )
    }

    @Test fun unknownReasonBecomesGenericFailure() {
        assertEquals(Outcome.Failed("failed", "login"), NativeSignInCore.outcome(callback("error=%3Cx%3E&screen=login")))
    }

    @Test fun malformedTicketIsRefused() {
        assertEquals(Outcome.Unrecognised, NativeSignInCore.outcome(callback("ticket=short")))
    }

    @Test fun otherSchemesHostsAndPathsAreRefused() {
        assertEquals(Outcome.Unrecognised, NativeSignInCore.outcome("evil://native/callback#ticket=$ticket"))
        assertEquals(Outcome.Unrecognised, NativeSignInCore.outcome("${NativeSignInCore.CALLBACK_SCHEME}://other/callback#ticket=$ticket"))
        assertEquals(Outcome.Unrecognised, NativeSignInCore.outcome("${NativeSignInCore.CALLBACK_SCHEME}://native/other#ticket=$ticket"))
        assertEquals(Outcome.Unrecognised, NativeSignInCore.outcome("${NativeSignInCore.CALLBACK_SCHEME}://native/callback"))
        assertEquals(Outcome.Unrecognised, NativeSignInCore.outcome("not a uri %%%"))
    }

    @Test fun handoffBodyEncodesTheVerifier() {
        val body = String(NativeSignInCore.handoffBody(ticket, "a+b/c=d"), Charsets.UTF_8)
        assertEquals("ticket=$ticket&verifier=a%2Bb%2Fc%3Dd", body)
    }

    @Test fun signInUrlOnlyForAllowedProvidersAndScreens() {
        assertEquals(
            "https://seasonv2.onrender.com/native/sign_in/apple?code_challenge=C&screen=login",
            NativeSignInCore.signInUrl("https://seasonv2.onrender.com", "apple", "C", "login")
        )
        assertNull(NativeSignInCore.signInUrl("https://x", "myspace", "C", "login"))
        assertNull(NativeSignInCore.signInUrl("https://x", "apple", "C", "admin"))
    }
}
