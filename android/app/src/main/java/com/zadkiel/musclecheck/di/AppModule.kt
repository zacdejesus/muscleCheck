package com.zadkiel.musclecheck.di

import android.content.Context
import androidx.room.Room
import com.zadkiel.musclecheck.BuildConfig
import com.zadkiel.musclecheck.analytics.AnalyticsTracker
import com.zadkiel.musclecheck.analytics.FirebaseAnalyticsTracker
import com.zadkiel.musclecheck.analytics.LogcatAnalytics
import com.zadkiel.musclecheck.data.coach.GeminiRoutineSuggester
import com.zadkiel.musclecheck.data.coach.NanoRoutineSuggester
import com.zadkiel.musclecheck.data.coach.geminiFallbackReason
import com.zadkiel.musclecheck.data.local.AppDatabase
import com.zadkiel.musclecheck.data.local.CategoryDao
import com.zadkiel.musclecheck.data.local.MuscleDao
import com.zadkiel.musclecheck.data.local.ProgressPhotoDao
import com.zadkiel.musclecheck.data.pro.LocalProAccessManager
import com.zadkiel.musclecheck.data.pro.ProAccessManager
import com.zadkiel.musclecheck.data.pro.ProStore
import com.zadkiel.musclecheck.data.pro.RevenueCatProAccessManager
import com.zadkiel.musclecheck.domain.coach.CloudFirstRoutineSuggester
import com.zadkiel.musclecheck.domain.coach.RoutineSuggester
import dagger.Module
import dagger.Provides
import dagger.hilt.InstallIn
import dagger.hilt.android.qualifiers.ApplicationContext
import dagger.hilt.components.SingletonComponent
import javax.inject.Provider
import javax.inject.Singleton

@Module
@InstallIn(SingletonComponent::class)
object AppModule {

    @Provides
    @Singleton
    fun provideDatabase(@ApplicationContext context: Context): AppDatabase =
        Room.databaseBuilder(context, AppDatabase::class.java, "musclecheck.db")
            // v2 adds progress_photos; no released users, so a destructive migration
            // is fine (mirrors the iOS wipe-on-schema-change fallback).
            .fallbackToDestructiveMigration()
            .build()

    @Provides
    fun provideMuscleDao(db: AppDatabase): MuscleDao = db.muscleDao()

    @Provides
    fun provideCategoryDao(db: AppDatabase): CategoryDao = db.categoryDao()

    @Provides
    fun provideProgressPhotoDao(db: AppDatabase): ProgressPhotoDao = db.progressPhotoDao()

    /** RevenueCat when the build has its key; otherwise the local stub (see [ProStore]). */
    @Provides
    @Singleton
    fun provideProAccessManager(
        revenueCat: Provider<RevenueCatProAccessManager>,
        local: Provider<LocalProAccessManager>,
    ): ProAccessManager = if (ProStore.usesRevenueCat) revenueCat.get() else local.get()

    /** Gemini in the cloud first, Gemini Nano on the phone as the fallback (same as iOS). */
    @Provides
    fun provideRoutineSuggester(
        gemini: GeminiRoutineSuggester,
        nano: NanoRoutineSuggester,
    ): RoutineSuggester = CloudFirstRoutineSuggester(gemini, nano, ::geminiFallbackReason)

    /** Release: Firebase. Debug: Logcat only, plus Firebase when built with `-PanalyticsDebug`. */
    @Provides
    @Singleton
    fun provideAnalyticsTracker(@ApplicationContext context: Context): AnalyticsTracker = when {
        !BuildConfig.DEBUG -> FirebaseAnalyticsTracker(context)
        BuildConfig.ANALYTICS_DEBUG -> FirebaseAnalyticsTracker(context, echoToLogcat = true)
        else -> LogcatAnalytics
    }
}
