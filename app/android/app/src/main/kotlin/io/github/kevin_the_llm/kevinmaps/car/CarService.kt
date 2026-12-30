package io.github.kevin_the_llm.kevinmaps.car

import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.res.Configuration
import androidx.car.app.CarAppService
import androidx.car.app.Screen
import androidx.car.app.Session
import androidx.car.app.SessionInfo
import androidx.car.app.validation.HostValidator
import androidx.lifecycle.DefaultLifecycleObserver
import androidx.lifecycle.LifecycleOwner
import io.github.kevin_the_llm.kevinmaps.MapsEngine

/** Android Auto starts this when the driver opens Kevin Maps on the car's screen. */
class CarService : CarAppService() {
    override fun createHostValidator(): HostValidator {
        val isDebugApp = applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0
        if (isDebugApp) return HostValidator.ALLOW_ALL_HOSTS_VALIDATOR
        // The trip says where the person is, so only Google's own car apps may show it.
        return HostValidator.Builder(applicationContext)
            .addAllowedHosts(androidx.car.app.R.array.hosts_allowlist_sample)
            .build()
    }

    override fun onCreateSession(sessionInfo: SessionInfo): Session = CarSession()
}

private class CarSession : Session() {
    private var screen: TripCarScreen? = null

    override fun onCreateScreen(intent: Intent): Screen {
        val engine = MapsEngine.get(carContext)
        engine.screenOpened(this)
        lifecycle.addObserver(object : DefaultLifecycleObserver {
            override fun onDestroy(owner: LifecycleOwner) {
                engine.screenClosed(this@CarSession)
            }
        })
        return TripCarScreen(carContext, engine.tripGuide, engine.carLine).also { screen = it }
    }

    /** Comes when the car changes between day and night. */
    override fun onCarConfigurationChanged(newConfiguration: Configuration) {
        screen?.colorsChanged()
    }
}
