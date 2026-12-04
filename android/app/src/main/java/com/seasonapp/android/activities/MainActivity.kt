package com.seasonapp.android.activities

import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.view.View
import androidx.core.view.WindowCompat
import com.google.android.material.bottomnavigation.BottomNavigationView
import com.seasonapp.android.R
import com.seasonapp.android.auth.NativeSignInAttempt
import com.seasonapp.android.auth.NativeSignInBridgeComponent
import com.seasonapp.android.auth.NativeSignInCore
import com.seasonapp.android.auth.NativeSignInNavigation
import com.seasonapp.android.auth.findWebView
import com.seasonapp.android.config.AppConfig
import com.seasonapp.android.fragments.AuthGate
import com.seasonapp.android.fragments.SeasonWebFragment
import com.seasonapp.android.models.mainTabs
import dev.hotwire.core.config.Hotwire
import dev.hotwire.core.turbo.config.PathConfiguration
import dev.hotwire.navigation.activities.HotwireActivity
import dev.hotwire.navigation.config.defaultFragmentDestination
import dev.hotwire.navigation.config.registerBridgeComponents
import dev.hotwire.navigation.config.registerFragmentDestinations
import dev.hotwire.navigation.navigator.NavigatorConfiguration
import dev.hotwire.navigation.tabs.HotwireBottomNavigationController
import dev.hotwire.navigation.tabs.navigatorConfigurations
import dev.hotwire.navigation.util.applyDefaultImeWindowInsets

private val mainNavigator = NavigatorConfiguration(
    name = "main",
    navigatorHostId = R.id.main_nav_host,
    startLocation = AppConfig.baseUrl
)

class MainActivity : HotwireActivity(), AuthGate {
    private lateinit var bottomNavigationController: HotwireBottomNavigationController
    private var tabsLoaded = false

    override fun onCreate(savedInstanceState: Bundle?) {
        Hotwire.config.applicationUserAgentPrefix = "Season Native"
        // Bridge components must be registered before the first WebView is created (super.onCreate).
        Hotwire.registerBridgeComponents(NativeSignInBridgeComponent.factory)
        Hotwire.defaultFragmentDestination = SeasonWebFragment::class
        Hotwire.registerFragmentDestinations(SeasonWebFragment::class)
        WindowCompat.setDecorFitsSystemWindows(window, true)
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_main)
        findViewById<View>(R.id.main).applyDefaultImeWindowInsets()

        Hotwire.loadPathConfiguration(
            context = this,
            location = PathConfiguration.Location(
                remoteFileUrl = "${AppConfig.baseUrl}/configurations/android_v1.json"
            )
        )

        delegate.setCurrentNavigator(mainNavigator)
        routeAppLink(intent)
        routeNativeCallback(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        routeAppLink(intent)
        routeNativeCallback(intent)
    }

    /** Completes a native sign-in when the system browser returns the ticket (or a reason). */
    private fun routeNativeCallback(intent: Intent?) {
        val data = intent?.data ?: return
        if (data.scheme != NativeSignInCore.CALLBACK_SCHEME) return
        val webView = findWebView(findViewById(android.R.id.content)) ?: return
        val verifier = NativeSignInAttempt.take()

        when (val outcome = NativeSignInCore.outcome(data.toString())) {
            is NativeSignInCore.Outcome.Ticket -> {
                if (verifier == null) {
                    NativeSignInNavigation.show(webView, "login", "failed")
                } else {
                    NativeSignInNavigation.handoff(webView, outcome.ticket, verifier)
                }
            }
            is NativeSignInCore.Outcome.Failed -> NativeSignInNavigation.show(webView, outcome.screen, outcome.reason)
            NativeSignInCore.Outcome.Cancelled -> NativeSignInNavigation.show(webView, "login", null)
            NativeSignInCore.Outcome.Unrecognised -> Unit
        }
    }

    // Tab configurations stay registered so the tab NavigatorHosts in the layout have
    // a configuration, but tabs are never switched to, so the bottom bar stays hidden.
    // Navigation is web-side (burger menu), matching iOS.
    override fun navigatorConfigurations() =
        listOf(mainNavigator) + mainTabs.navigatorConfigurations

    override fun onPageCompleted(location: String) {
        // Intentionally empty: tabs are disabled. See navigatorConfigurations().
    }

    private fun switchToTabs() {
        tabsLoaded = true

        val bottomNav = findViewById<BottomNavigationView>(R.id.bottom_nav)
        bottomNav.visibility = View.VISIBLE
        findViewById<View>(R.id.main_nav_host).visibility = View.GONE

        bottomNavigationController = HotwireBottomNavigationController(
            activity = this,
            view = bottomNav,
            lazyLoadTabs = true
        )
        bottomNavigationController.load(mainTabs, 0)
    }

    private fun routeAppLink(intent: Intent?) {
        val uri = intent?.data ?: return
        val baseHost = Uri.parse(AppConfig.baseUrl).host ?: return
        val path = uri.path ?: return
        if (uri.host != baseHost) return
        if (!isAppLinkPath(path)) return
        delegate.currentNavigator?.route(uri.toString())
    }

    private fun isAppLinkPath(path: String): Boolean {
        return path.startsWith("/users/password") ||
            path.startsWith("/password") ||
            path.startsWith("/settings/google_calendar_callback")
    }

    private fun isAuthenticatedPath(path: String): Boolean {
        return path.startsWith("/calendar") ||
            path.startsWith("/tracking") ||
            path.startsWith("/daily") ||
            path.startsWith("/symptoms") ||
            path.startsWith("/superpowers") ||
            path.startsWith("/settings") ||
            path.startsWith("/account") ||
            path.startsWith("/informations")
    }
}
