import Foundation

// Run with: ios/SeasonApp/NativeSignInTests/run.sh
// Plain assertions (no XCTest target needed). Exits non-zero on the first failure.

var failures = 0
var passes = 0

func check(_ condition: Bool, _ message: String, file: String = #file, line: Int = #line) {
    if condition { passes += 1 } else {
        failures += 1
        print("FAIL \(file):\(line) \(message)")
    }
}

// RFC 7636 appendix B test vector.
let rfcVerifier = "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk"
let rfcChallenge = "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM"
check(NativeSignInCore.challenge(for: rfcVerifier) == rfcChallenge, "S256 matches RFC 7636 vector")

let pkce = NativeSignInCore.makePKCE()
check(pkce.verifier.count == 43, "verifier is 43 characters")
check(pkce.verifier.allSatisfy { $0.isLetter || $0.isNumber || "-._~".contains($0) }, "verifier uses unreserved characters only")
check(pkce.challenge == NativeSignInCore.challenge(for: pkce.verifier), "challenge derives from verifier")
check(NativeSignInCore.makePKCE().verifier != pkce.verifier, "each attempt gets a fresh verifier")
check(!pkce.challenge.contains("="), "no base64 padding in challenge")

let ticket = String(repeating: "A", count: 43)
let scheme = NativeSignInCore.callbackScheme
func url(_ fragment: String) -> URL { URL(string: "\(scheme)://native/callback#\(fragment)")! }

check(NativeSignInCore.outcome(for: url("ticket=\(ticket)")) == .ticket(ticket), "ticket fragment is read")
check(NativeSignInCore.outcome(for: url("error=cancelled")) == .cancelled, "cancelled is recognised")
check(NativeSignInCore.outcome(for: url("error=unconfirmed&screen=login")) == .failed(reason: "unconfirmed", screen: "login"), "unconfirmed on login")
check(NativeSignInCore.outcome(for: url("error=email_in_use&screen=registration")) == .failed(reason: "email_in_use", screen: "registration"), "email_in_use on sign up")
check(NativeSignInCore.outcome(for: url("error=<script>&screen=login")) == .failed(reason: "failed", screen: "login"), "unknown reason becomes generic failure")
check(NativeSignInCore.outcome(for: url("ticket=short")) == .unrecognised, "malformed ticket is refused")
check(NativeSignInCore.outcome(for: URL(string: "evil://native/callback#ticket=\(ticket)")!) == .unrecognised, "other schemes are refused")
check(NativeSignInCore.outcome(for: URL(string: "\(scheme)://other/callback#ticket=\(ticket)")!) == .unrecognised, "other paths are refused")
check(NativeSignInCore.outcome(for: URL(string: "\(scheme)://native/callback")!) == .unrecognised, "no fragment is refused")

let body = String(decoding: NativeSignInCore.handoffBody(ticket: ticket, verifier: "a+b/c=d"), as: UTF8.self)
check(body == "ticket=\(ticket)&verifier=a%2Bb%2Fc%3Dd", "handoff body percent-encodes the verifier: \(body)")
check(!body.contains("?"), "handoff body is not a query string")

let base = URL(string: "https://seasonv2.onrender.com")!
let signIn = NativeSignInCore.signInURL(base: base, provider: "apple", challenge: rfcChallenge, screen: "registration")!
check(signIn.path == "/native/sign_in/apple", "sign-in path uses the provider")
check(signIn.absoluteString.contains("code_challenge=\(rfcChallenge)"), "challenge is sent")
check(NativeSignInCore.providers == ["google_oauth2", "facebook", "apple"], "only the three providers are accepted")

print("passed \(passes), failed \(failures)")
exit(failures == 0 ? 0 : 1)
