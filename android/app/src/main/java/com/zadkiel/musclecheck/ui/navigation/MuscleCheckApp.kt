package com.zadkiel.musclecheck.ui.navigation

import androidx.compose.runtime.Composable
import androidx.navigation.NavBackStackEntry
import androidx.navigation.NavController
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.compose.rememberNavController
import com.zadkiel.musclecheck.ui.history.HistoryScreen
import com.zadkiel.musclecheck.ui.home.HomeScreen
import com.zadkiel.musclecheck.ui.onboarding.OnboardingScreen
import com.zadkiel.musclecheck.ui.pro.PaywallScreen
import com.zadkiel.musclecheck.ui.progress.ProgressPhotosScreen
import com.zadkiel.musclecheck.ui.settings.ManageCategoriesScreen
import com.zadkiel.musclecheck.ui.settings.SettingsScreen
import com.zadkiel.musclecheck.ui.stats.StatsScreen

object Routes {
    const val HOME = "home"
    const val HISTORY = "history"
    const val STATS = "stats"
    const val SETTINGS = "settings"
    const val CATEGORIES = "categories"
    const val PROGRESS = "progress"
    const val PAYWALL = "paywall"
}

@Composable
fun MuscleCheckApp(hasCompletedOnboarding: Boolean) {
    if (!hasCompletedOnboarding) {
        OnboardingScreen()
        return
    }

    val navController = rememberNavController()
    NavHost(navController = navController, startDestination = Routes.HOME) {
        composable(Routes.HOME) {
            HomeScreen(
                onOpenHistory = { navController.navigate(Routes.HISTORY) },
                onOpenStats = { navController.navigate(Routes.STATS) },
                onOpenSettings = { navController.navigate(Routes.SETTINGS) },
                onOpenProgress = { navController.navigate(Routes.PROGRESS) },
            )
        }
        composable(Routes.PROGRESS) { entry ->
            ProgressPhotosScreen(
                onBack = { navController.popFrom(entry) },
                onUpgrade = { navController.navigate(Routes.PAYWALL) },
            )
        }
        composable(Routes.PAYWALL) { entry ->
            PaywallScreen(onClose = { navController.popFrom(entry) })
        }
        composable(Routes.HISTORY) { entry ->
            HistoryScreen(onBack = { navController.popFrom(entry) })
        }
        composable(Routes.STATS) { entry ->
            StatsScreen(onBack = { navController.popFrom(entry) })
        }
        composable(Routes.SETTINGS) { entry ->
            SettingsScreen(
                onBack = { navController.popFrom(entry) },
                onOpenCategories = { navController.navigate(Routes.CATEGORIES) },
                onOpenPaywall = { navController.navigate(Routes.PAYWALL) },
            )
        }
        composable(Routes.CATEGORIES) { entry ->
            ManageCategoriesScreen(onBack = { navController.popFrom(entry) })
        }
    }
}

/** Goes back from [entry], ignoring repeated calls once that screen is already closing. */
private fun NavController.popFrom(entry: NavBackStackEntry) {
    popIfCurrent(entry.id, currentBackStackEntry?.id) { popBackStack() }
}

/**
 * Runs [pop] only while [entryId] is on top of the back stack.
 *
 * A screen stays tappable during its exit animation, so a quick second tap on Back would also pop
 * Home and leave the app blank. This compares entries instead of checking for a RESUMED lifecycle
 * because the paywall closes itself while Google's purchase sheet still has the activity paused.
 */
internal fun popIfCurrent(entryId: String, currentEntryId: String?, pop: () -> Unit) {
    if (entryId == currentEntryId) pop()
}
