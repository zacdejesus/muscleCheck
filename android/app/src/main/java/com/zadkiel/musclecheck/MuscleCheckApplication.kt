package com.zadkiel.musclecheck

import android.app.Application
import androidx.hilt.work.HiltWorkerFactory
import androidx.lifecycle.DefaultLifecycleObserver
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.ProcessLifecycleOwner
import androidx.work.Configuration
import com.zadkiel.musclecheck.analytics.AppOpenClock
import com.zadkiel.musclecheck.data.coach.AppCheckSetup
import com.zadkiel.musclecheck.data.prefs.UserPreferencesRepository
import com.zadkiel.musclecheck.data.pro.ProAccessManager
import com.zadkiel.musclecheck.notifications.ReminderScheduler
import dagger.hilt.android.HiltAndroidApp
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import javax.inject.Inject

@HiltAndroidApp
class MuscleCheckApplication : Application(), Configuration.Provider {

    @Inject lateinit var workerFactory: HiltWorkerFactory
    @Inject lateinit var prefs: UserPreferencesRepository
    @Inject lateinit var reminderScheduler: ReminderScheduler
    @Inject lateinit var appOpenClock: AppOpenClock

    // Injected at launch so the store is configured and the entitlement known before any
    // gated screen opens (the iOS StoreManager.configure() call in the App init).
    @Inject lateinit var proAccess: ProAccessManager

    private val appScope = CoroutineScope(SupervisorJob() + Dispatchers.Default)

    override val workManagerConfiguration: Configuration
        get() = Configuration.Builder().setWorkerFactory(workerFactory).build()

    override fun onCreate() {
        super.onCreate()
        AppCheckSetup.install()
        // Mirror of the iOS scenePhase-.background hook: (re)schedule tomorrow's
        // inactivity summary every time the app leaves the foreground.
        ProcessLifecycleOwner.get().lifecycle.addObserver(object : DefaultLifecycleObserver {
            override fun onStart(owner: LifecycleOwner) {
                appOpenClock.markOpened()
            }

            override fun onStop(owner: LifecycleOwner) {
                appScope.launch {
                    if (prefs.notificationsEnabled.first()) {
                        reminderScheduler.scheduleInactivitySummary()
                    }
                }
            }
        })
    }
}
