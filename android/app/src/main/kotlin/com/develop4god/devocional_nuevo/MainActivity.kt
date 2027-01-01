package com.develop4god.devocional_nuevo

import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.android.FlutterSurfaceView
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import android.app.ActivityManager
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.os.Bundle
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import androidx.core.view.WindowCompat
import java.lang.ref.WeakReference
import com.google.firebase.crashlytics.FirebaseCrashlytics // ¡Añade esta importación!

class MainActivity : AudioServiceActivity() {

    companion object {
        // A later activity in the same process is not a cold start.
        private var activityCreatedInProcess = false

        // The engine outlives activities while audio plays. These say which
        // activity owns its channel handlers, and whether its Dart side has
        // already asked for the initial link.
        private var channelOwner: MainActivity? = null
        private var linkReaderEngine: WeakReference<FlutterEngine>? = null
    }

    // Method channels
    private val CRASHLYTICS_CHANNEL = "com.develop4god.devocional_nuevo/crashlytics"
    private val GENERAL_CHANNEL = "com.devocional_nuevo.test_channel"
    private val DEEP_LINK_CHANNEL = "com.develop4god.devocional/deeplink"
    private val STALE_TASKS_TAG = "StaleTasks"
    private val RESUME_WATCHDOG_CHANNEL = "com.develop4god.devocional_nuevo/resume_watchdog"

    // Store initial deep link (cold-start, read via getInitialLink channel call)
    private var initialLink: String? = null

    // Deep link received during a warm start (onNewIntent) that must be
    // dispatched to Flutter only after the activity is fully resumed, so that
    // the Flutter engine is in "resumed" state when Navigator.push() fires.
    private var pendingWarmLink: String? = null

    // Store FlutterEngine reference for sending deep links while app is running
    private var deepLinkChannel: MethodChannel? = null

    // Reference to the engine's actual rendering surface, needed to apply the
    // resume nudge directly on it (see onResume). Set via the
    // onFlutterSurfaceViewCreated callback, which fires before onResume.
    private var flutterSurfaceView: FlutterSurfaceView? = null

    // ---- Black-screen-on-resume telemetry ----
    // Added 2026-07-22. Some Android OEM builds (observed: MIUI/Xiaomi, also
    // reported upstream on stock Android 14/15 — flutter/flutter#147849, #139630)
    // can leave the Flutter engine's raster/UI thread silently unresponsive after
    // a background->foreground resume, producing a black screen with no Dart-side
    // signal (confirmed: zero Dart log output, unresponsive to input, even the
    // Flutter debugger can't attach).
    //
    // Because the freeze is in the very thread that would need to detect and act on
    // it, there is no reliable way to auto-recover live. Instead, this records whether
    // a resume was ever confirmed as actually drawn; if the app is killed while stuck
    // (as users do today via force-close) and relaunched, the next cold start checks
    // ApplicationExitInfo (API 30+) to see if the previous exit actually looks like
    // this bug (ANR/crash/signal) rather than an ordinary OS-reaped background kill
    // or the user just closing the app normally, and reports it to Crashlytics as a
    // non-fatal event if so.
    //
    // This is deliberately a temporary diagnostic, not permanent instrumentation:
    // once there's enough production data to know whether this is worth an active
    // fix, remove this block (this comment, the prefs, onPause/onFlutterSurfaceView-
    // Created's watchdog wiring, reportStaleResumeMarkerIfAny, the resume_watchdog
    // channel, and the matching Dart side in main.dart's _confirmResumeDrawn). The
    // requestLayout() nudge in onResume() below is a separate, permanent mitigation
    // and should stay regardless of what this telemetry finds.
    private val watchdogPrefs: SharedPreferences by lazy {
        getSharedPreferences("resume_watchdog", MODE_PRIVATE)
    }
    private val prefKeyPending = "resume_pending"
    private val prefKeyPendingSince = "resume_pending_since_ms"

    // --- INICIO: Soporte para Edge-to-Edge ---
    override fun onCreate(savedInstanceState: Bundle?) {
        // Enable edge-to-edge display BEFORE calling super.onCreate()
        // This is required for Android 15+ (API 35) to avoid deprecated API warnings
        // and ensure proper edge-to-edge display behavior
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
            WindowCompat.setDecorFitsSystemWindows(window, false)
        }

        // Importante: inicializa Flutter después de configurar edge-to-edge
        super.onCreate(savedInstanceState)

        Log.d(
            STALE_TASKS_TAG,
            "created taskId=$taskId isTaskRoot=$isTaskRoot savedState=${savedInstanceState != null}"
        )

        // Only on a cold start: otherwise the last process exit says nothing
        // about this launch.
        if (!activityCreatedInProcess) reportStaleResumeMarkerIfAny()
        activityCreatedInProcess = true

        // Check if app was launched with a deep link
        handleIntent(intent)

        // An engine that already asked for the link will not ask again: send it
        // from onResume, as for a warm start.
        val engine = flutterEngine
        if (engine != null && linkReaderEngine?.get() === engine) {
            if (savedInstanceState == null) pendingWarmLink = initialLink
            initialLink = null
        }
    }
    // --- FIN: Soporte para Edge-to-Edge ---

    private fun handleIntent(intent: Intent?) {
        val action = intent?.action
        val data = intent?.data

        if ((action == Intent.ACTION_VIEW || action == Intent.ACTION_MAIN) && data != null) {
            initialLink = data.toString()
            println("Deep link received: $initialLink")
        }
    }

    override fun onFlutterSurfaceViewCreated(surfaceView: FlutterSurfaceView) {
        super.onFlutterSurfaceViewCreated(surfaceView)
        flutterSurfaceView = surfaceView
    }

    // If a resume was left unconfirmed (app was killed while stuck, per the
    // black-screen-on-resume issue), report it once via Crashlytics on this
    // fresh cold start, then clear the marker so it isn't reported again.
    //
    // An unconfirmed marker alone isn't enough signal: onPause() sets it on
    // EVERY backgrounding, including ones that end in a completely ordinary
    // OS-reaped low-memory kill or the user just closing the app normally —
    // neither of which is the bug being measured here. ApplicationExitInfo
    // (API 30+) lets us check the actual reason the previous process exited
    // and only report the cases that plausibly match a genuine freeze.
    private fun reportStaleResumeMarkerIfAny() {
        if (!watchdogPrefs.getBoolean(prefKeyPending, false)) return

        val pendingSinceMs = watchdogPrefs.getLong(prefKeyPendingSince, 0L)
        // Time since the app was last backgrounded (onPause), not the duration
        // of any freeze — a stuck app force-closed quickly and a healthy app
        // left backgrounded for days both flow through this same field, so it
        // cannot by itself distinguish a genuine black-screen freeze from an
        // ordinary background gap. Named for what it measures to avoid the
        // previous misleading "staleForMs" label.
        val backgroundedForMs = if (pendingSinceMs > 0) System.currentTimeMillis() - pendingSinceMs else -1L
        watchdogPrefs.edit().clear().apply()

        val exitReasonLabel = blackScreenExitReasonLabel()
        if (exitReasonLabel == null) return

        FirebaseCrashlytics.getInstance().log(
            "resume_watchdog: unconfirmed resume detected on cold start, " +
                "backgroundedForMs=$backgroundedForMs, exitReason=$exitReasonLabel"
        )
        // Exception message intentionally changed from the original
        // "Resume never confirmed drawn before app restart (possible
        // black-screen-on-resume)" — Crashlytics groups issues by exception
        // type + message + stack trace, so changing the message here starts a
        // fresh issue. This isolates events carrying the new exitReason/
        // backgroundedForMs diagnostics from the ~823 legacy events already
        // filed under the old message, which lack that data and were mostly
        // noise (background-gap duration, not freeze duration). Query the new
        // issue going forward; the old one can stay as historical reference.
        FirebaseCrashlytics.getInstance().recordException(
            Exception("Resume never confirmed drawn before app restart v2 (exitReason=$exitReasonLabel)")
        )
    }

    // Returns a label identifying the most recent process exit reason if it
    // plausibly matches a genuine freeze (ANR, crash, or the process being
    // killed by a signal — e.g. Force Stop / SIGKILL, which is what a stuck
    // user's manual force-close produces), or null if it doesn't (ordinary
    // OS-reaped background kill, or the user just closing the app normally).
    // Returns "FAIL_OPEN_<reason>" if reporting defaults to on because the
    // reason can't be determined (API < 30, missing ActivityManager, read
    // failure, or an exit reason this code doesn't explicitly recognize) —
    // so the signal defaults to reporting rather than silently under-counting,
    // while still making that distinct case visible in Crashlytics instead of
    // indistinguishable from a confirmed ANR/CRASH/SIGNALED match.
    //
    // getHistoricalProcessExitReasons() is a documented AOSP API but reads
    // OEM-maintained process-death bookkeeping, which several other checks
    // in this investigation found to be inconsistently implemented (e.g.
    // MIUI's own ANR-suppression layer) — wrapped defensively so a failure
    // here can never crash onCreate() or block app startup.
    private fun blackScreenExitReasonLabel(): String? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return "FAIL_OPEN_API_BELOW_30"

        return try {
            val activityManager = getSystemService(ACTIVITY_SERVICE) as? android.app.ActivityManager
                ?: return "FAIL_OPEN_NO_ACTIVITY_MANAGER"
            val reasons = activityManager.getHistoricalProcessExitReasons(packageName, 0, 1)
            val lastReason = reasons.firstOrNull()?.reason ?: return "FAIL_OPEN_NO_EXIT_INFO"

            when (lastReason) {
                android.app.ApplicationExitInfo.REASON_ANR -> "ANR"
                android.app.ApplicationExitInfo.REASON_CRASH -> "CRASH"
                android.app.ApplicationExitInfo.REASON_CRASH_NATIVE -> "CRASH_NATIVE"
                android.app.ApplicationExitInfo.REASON_SIGNALED -> "SIGNALED"
                android.app.ApplicationExitInfo.REASON_LOW_MEMORY,
                android.app.ApplicationExitInfo.REASON_USER_REQUESTED,
                // REASON_OTHER (13): confirmed via v2 diagnostic data (Sep 2026)
                // to always pair with multi-hour+ backgroundedForMs — the OS
                // reclaiming a long-idle process, not a freeze.
                android.app.ApplicationExitInfo.REASON_OTHER,
                // REASON_PACKAGE_UPDATED (16): confirmed via v2 diagnostic data
                // to always pair with a short backgroundedForMs — the process
                // killed to apply an app update, then promptly relaunched.
                android.app.ApplicationExitInfo.REASON_PACKAGE_UPDATED -> null
                else -> {
                    // Not one of the reasons we explicitly recognize either
                    // way (e.g. REASON_UNKNOWN, or a new constant added in a
                    // future Android version). Fail open and carry the raw
                    // code so an unexpected pattern is visible if it starts
                    // showing up in Crashlytics.
                    "FAIL_OPEN_UNRECOGNIZED_$lastReason"
                }
            }
        } catch (e: Exception) {
            // Never let a telemetry read failure affect startup; fail open
            // so the underlying signal still gets reported rather than lost.
            // Keep the actual exception message, not just its class name, so
            // the specific OEM read failure is visible in Crashlytics.
            FirebaseCrashlytics.getInstance().log(
                "resume_watchdog: error reading exit reason: ${e.message}"
            )
            "FAIL_OPEN_ERROR_${e.javaClass.simpleName}"
        }
    }

    /**
     * Finishes and removes every app task except this activity's own, clearing
     * the stale recents card left behind after a Play in-app update restart.
     * Returns the number of tasks removed; 0 on old APIs or any failure.
     */
    private fun removeStaleAppTasks(): Int {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return 0
        return try {
            val manager = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
            var removed = 0
            for (task in manager.appTasks) {
                try {
                    val id = task.taskInfo.taskId
                    val isCurrent = id == taskId
                    Log.d(STALE_TASKS_TAG, "task id=$id current=$isCurrent")
                    if (!isCurrent) {
                        task.finishAndRemoveTask()
                        removed++
                        Log.d(STALE_TASKS_TAG, "removed task id=$id")
                    }
                } catch (e: Exception) {
                    Log.w(STALE_TASKS_TAG, "failed to remove a task", e)
                }
            }
            Log.d(STALE_TASKS_TAG, "removed $removed stale task(s)")
            removed
        } catch (e: Exception) {
            Log.w(STALE_TASKS_TAG, "removeStaleAppTasks failed", e)
            0
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channelOwner = this

        // Tu MethodChannel existente
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, GENERAL_CHANNEL).setMethodCallHandler { call, result ->
            if (call.method == "getInitialIntentAction") {
                val action = intent.action
                result.success(action)
            } else if (call.method == "removeStaleAppTasks") {
                result.success(removeStaleAppTasks())
            } else {
                result.notImplemented()
            }
        }

        // ¡NUEVO MethodChannel para Crashlytics!
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CRASHLYTICS_CHANNEL).setMethodCallHandler {
                call, result ->
            if (call.method == "forceCrash") {
                // Opcional: Puedes registrar un mensaje que aparecerá en el informe de Crashlytics
                FirebaseCrashlytics.getInstance().log("Fallo forzado desde Flutter a través del canal de métodos.")
                throw RuntimeException("¡Este es un fallo de prueba forzado de Crashlytics desde Flutter!")
                // Nota: La línea de abajo (result.success) no se alcanzará debido al throw.
                // Sin embargo, se mantiene por si decides cambiar la lógica y no lanzar una excepción.
                // result.success(true)
            } else {
                result.notImplemented()
            }
        }

        // Deep link channel
        deepLinkChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, DEEP_LINK_CHANNEL)
        deepLinkChannel?.setMethodCallHandler {
                call, result ->
            if (call.method == "getInitialLink") {
                linkReaderEngine = WeakReference(flutterEngine)
                result.success(initialLink)
                initialLink = null // Clear after reading
            } else {
                result.notImplemented()
            }
        }

        // Resume watchdog channel — Dart calls confirmResumeDrawn() once a frame has
        // actually rendered after resume, clearing the pending marker set in onPause().
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, RESUME_WATCHDOG_CHANNEL).setMethodCallHandler {
                call, result ->
            if (call.method == "confirmResumeDrawn") {
                watchdogPrefs.edit().clear().apply()
                result.success(null)
            } else {
                result.notImplemented()
            }
        }
    }

    // Handlers must not keep a destroyed activity. A newer activity may already
    // have replaced them, and then they are left alone.
    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        if (channelOwner === this) {
            listOf(
                GENERAL_CHANNEL,
                CRASHLYTICS_CHANNEL,
                DEEP_LINK_CHANNEL,
                RESUME_WATCHDOG_CHANNEL
            ).forEach {
                MethodChannel(flutterEngine.dartExecutor.binaryMessenger, it)
                    .setMethodCallHandler(null)
            }
            channelOwner = null
        }
        deepLinkChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleIntent(intent)

        // Save the warm-start link as pending instead of dispatching immediately.
        // When onNewIntent fires the activity (and Flutter engine) are still in
        // "paused" state — e.g. the FIAM overlay is in the process of closing.
        // Dispatching here means Navigator.push() runs while Flutter cannot
        // render frames, which causes the pushed page to be invisible until the
        // next full rebuild overwrites it.
        // Dispatch in onResume() instead, where Flutter is guaranteed to be in
        // "resumed" state and frames are active.
        if (initialLink != null) {
            pendingWarmLink = initialLink
            initialLink = null
        }
    }

    override fun onDestroy() {
        Log.d(STALE_TASKS_TAG, "destroyed taskId=$taskId isFinishing=$isFinishing")
        super.onDestroy()
    }

    override fun onPause() {
        super.onPause()
        // Mark this resume cycle as unconfirmed. Cleared either by Dart calling
        // confirmResumeDrawn() after the next resume actually renders a frame, or
        // by reportStaleResumeMarkerIfAny() on the next cold start if it wasn't.
        watchdogPrefs.edit()
            .putBoolean(prefKeyPending, true)
            .putLong(prefKeyPendingSince, System.currentTimeMillis())
            .apply()
    }

    override fun onResume() {
        super.onResume()

        // Nudge the rendering surface on resume. Some OEM Android builds (and
        // stock Android 14/15 per flutter/flutter#139630, #147849) can leave
        // the Flutter engine's surface desynced after a background->foreground
        // resume, producing a black screen. Forcing a layout pass directly on
        // the surface view is a known, low-cost mitigation from the Flutter
        // engine team — see the linked issue for the source of this approach.
        // Safe to call unconditionally: it's a no-op cost when the engine is
        // already rendering correctly.
        Handler(Looper.getMainLooper()).postDelayed({
            flutterSurfaceView?.requestLayout()
        }, 1)

        // Dispatch any warm-start deep link now that the Flutter engine is in
        // "resumed" state and Navigator transitions will render correctly.
        val link = pendingWarmLink ?: return
        pendingWarmLink = null
        deepLinkChannel?.invokeMethod("onDeepLinkReceived", link)
    }
}