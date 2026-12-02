package com.desi.chanakya_niti

import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.WindowManager
import android.view.inputmethod.InputMethodManager
import android.webkit.CookieManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlin.math.sqrt

/**
 * App ka mool Android activity.
 *
 * Yeh activity "com.desi.chanakya_niti/system_guard" channel ke zariye Flutter
 * se judi rehti hai aur portal ke dauraan suraksha taur sambhalti hai:
 * secure flag, screen-on flag, turant audio cut, hardware key trigger aur
 * multi-touch trigger.
 *
 * Saare delayed kaam aur Flutter ko bheje jaane wale call ek hi [mainHandler]
 * par chalti hain, taaki [onDestroy] par sab saaf ho sakein.
 */
class MainActivity : FlutterActivity() {

    private companion object {
        const val CHANNEL_NAME = "com.desi.chanakya_niti/system_guard"

        const val VOLUME_DOUBLE_WINDOW_MS = 600L
        const val DIALOG_RESET_DELAY_MS = 500L
        const val TOUCH_THROTTLE_MS = 2000L
        const val AUDIO_CUT_DELAY_MS = 400L
        const val SWIPE_MIN_DP = 50f
        const val SWIPE_DOT_MIN = 0.7f
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private var systemGuardChannel: MethodChannel? = null

    // Portal halat
    private var isPortalActive = false
    private var isSystemDialogActive = false

    // Trigger switches
    private var twoFingerEnabled = true
    private var threeFingerEnabled = true
    private var volumeDoubleEnabled = true

    // Volume double-press tracking
    private var consumeNextVolDownUp = false
    private var lastVolumeDownAt = 0L

    // Touch tracking
    private var lastTouchEmitAt = 0L
    private var swipeEmitted = false
    private val swipeStartX = HashMap<Int, Float>()
    private val swipeStartY = HashMap<Int, Float>()

    private val swipeMinPx: Float
        get() = SWIPE_MIN_DP * resources.displayMetrics.density

    /** Ek hi reset runnable jo dialog halat ko wapas shaant karta hai. */
    private val resetDialogRunnable = Runnable {
        isSystemDialogActive = false
        emit("onSystemDialogChanged", false)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // DartExecutor khud message bhejne wale interface ko laagu karta hai,
        // isliye ise seedha channel ko diya ja sakta hai.
        systemGuardChannel = MethodChannel(
            flutterEngine.dartExecutor,
            CHANNEL_NAME
        )
        systemGuardChannel?.setMethodCallHandler { call: MethodCall, result: MethodChannel.Result ->
            when (call.method) {
                "setSecureFlag" -> {
                    applySecureFlag(call.arguments as? Boolean ?: false)
                    result.success(null)
                }
                "setPortalActive" -> {
                    isPortalActive = call.arguments as? Boolean ?: false
                    result.success(null)
                }
                "syncTriggerFlags" -> {
                    syncTriggerFlags(call.arguments)
                    result.success(null)
                }
                "markSystemDialogActive" -> {
                    handleSystemDialogActive(call.arguments as? Boolean ?: false)
                    result.success(null)
                }
                "flushCookies" -> {
                    flushCookies()
                    result.success(null)
                }
                "setKeepScreenOn" -> {
                    applyKeepScreenOn(call.arguments as? Boolean ?: false)
                    result.success(null)
                }
                "instantCleanup" -> {
                    runInstantCleanup()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onDestroy() {
        mainHandler.removeCallbacksAndMessages(null)
        systemGuardChannel?.setMethodCallHandler(null)
        super.onDestroy()
    }

    // ---------------------------------------------------------------------------
    // Channel method helpers
    // ---------------------------------------------------------------------------

    private fun syncTriggerFlags(arguments: Any?) {
        val map = arguments as? Map<*, *> ?: return
        twoFingerEnabled = readBool(map, "twoFingerEnabled", twoFingerEnabled)
        threeFingerEnabled = readBool(map, "threeFingerEnabled", threeFingerEnabled)
        volumeDoubleEnabled = readBool(map, "volumeDoubleEnabled", volumeDoubleEnabled)
    }

    private fun readBool(map: Map<*, *>, key: String, fallback: Boolean): Boolean {
        val value = map[key]
        return value as? Boolean ?: fallback
    }

    private fun handleSystemDialogActive(active: Boolean) {
        mainHandler.removeCallbacks(resetDialogRunnable)
        if (active) {
            isSystemDialogActive = true
            emit("onSystemDialogChanged", true)
        } else {
            mainHandler.postDelayed(resetDialogRunnable, DIALOG_RESET_DELAY_MS)
        }
    }

    private fun applySecureFlag(enabled: Boolean) {
        runOnUiThread {
            if (enabled) {
                window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
            } else {
                window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
            }
        }
    }

    private fun applyKeepScreenOn(enabled: Boolean) {
        runOnUiThread {
            if (enabled) {
                window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
            } else {
                window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
            }
        }
    }

    private fun flushCookies() {
        try {
            CookieManager.getInstance().flush()
        } catch (_: Exception) {
            // Cookies maujood na ho to chhod do.
        }
    }

    private fun runInstantCleanup() {
        cutAudioFocus()
        hideSoftKeyboard()
        clearClipboard()
        flushCookies()
    }

    /**
     * WebView ki awaaz turant kaat deta hai - device volume chhue bina.
     * Pehle transient focus lete hain, phir 400ms baad chhod dete hain.
     */
    private fun cutAudioFocus() {
        try {
            val audioManager = getSystemService(Context.AUDIO_SERVICE) as? AudioManager ?: return
            val request =
                AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT).build()
            audioManager.requestAudioFocus(request)
            mainHandler.postDelayed({
                try {
                    audioManager.abandonAudioFocusRequest(request)
                } catch (_: Exception) {
                    // Pehle hi chhoda ja chuka ho to chhod do.
                }
            }, AUDIO_CUT_DELAY_MS)
        } catch (_: Exception) {
            // Audio service na mile to chhod do.
        }
    }

    private fun hideSoftKeyboard() {
        try {
            val manager =
                getSystemService(Context.INPUT_METHOD_SERVICE) as? InputMethodManager ?: return
            manager.hideSoftInputFromWindow(window.decorView.windowToken, 0)
        } catch (_: Exception) {
            // Keyboard manager na mile to chhod do.
        }
    }

    private fun clearClipboard() {
        try {
            val clipboard =
                getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager ?: return
            clipboard.clearPrimaryClip()
        } catch (_: Exception) {
            // Clipboard khaali ho to chhod do.
        }
    }

    /** Flutter ko event bhejta hai - hamesha main thread par. */
    private fun emit(eventName: String, payload: Any? = null) {
        mainHandler.post {
            systemGuardChannel?.invokeMethod(eventName, payload)
        }
    }

    // ---------------------------------------------------------------------------
    // System dialog aur focus guard
    // ---------------------------------------------------------------------------

    @Suppress("DEPRECATION", "OVERRIDE_DEPRECATION")
    override fun startActivityForResult(intent: Intent?, requestCode: Int, options: Bundle?) {
        mainHandler.removeCallbacks(resetDialogRunnable)
        isSystemDialogActive = true
        emit("onSystemDialogChanged", true)
        super.startActivityForResult(intent, requestCode, options)
    }

    @Suppress("DEPRECATION", "OVERRIDE_DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        scheduleDialogReset()
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        scheduleDialogReset()
    }

    override fun onResume() {
        super.onResume()
        if (isSystemDialogActive) {
            scheduleDialogReset()
        }
    }

    private fun scheduleDialogReset() {
        mainHandler.removeCallbacks(resetDialogRunnable)
        mainHandler.postDelayed(resetDialogRunnable, DIALOG_RESET_DELAY_MS)
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (!hasFocus && isPortalActive && !isSystemDialogActive) {
            emit("focusLost")
        }
    }

    // ---------------------------------------------------------------------------
    // Hardware key trigger
    // ---------------------------------------------------------------------------

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        val isVolumeDown = event.keyCode == KeyEvent.KEYCODE_VOLUME_DOWN
        if (isVolumeDown && isPortalActive && volumeDoubleEnabled) {
            if (event.action == KeyEvent.ACTION_DOWN && event.repeatCount == 0) {
                val now = System.currentTimeMillis()
                if (lastVolumeDownAt != 0L && now - lastVolumeDownAt <= VOLUME_DOUBLE_WINDOW_MS) {
                    lastVolumeDownAt = 0L
                    consumeNextVolDownUp = true
                    emit("volumeDoublePress")
                    return true
                }
                lastVolumeDownAt = now
            } else if (event.action == KeyEvent.ACTION_UP && consumeNextVolDownUp) {
                consumeNextVolDownUp = false
                return true
            }
        }
        return super.dispatchKeyEvent(event)
    }

    // ---------------------------------------------------------------------------
    // Multi-touch trigger
    // ---------------------------------------------------------------------------

    override fun dispatchTouchEvent(ev: MotionEvent): Boolean {
        if (isPortalActive) {
            handleTouchGuards(ev)
        }
        return super.dispatchTouchEvent(ev)
    }

    private fun handleTouchGuards(ev: MotionEvent) {
        val now = System.currentTimeMillis()
        val action = ev.actionMasked

        if (action == MotionEvent.ACTION_DOWN || action == MotionEvent.ACTION_MOVE) {
            if (now - lastTouchEmitAt >= TOUCH_THROTTLE_MS) {
                lastTouchEmitAt = now
                emit("nativeTouchActivity")
            }
        }

        if (threeFingerEnabled &&
            action == MotionEvent.ACTION_POINTER_DOWN &&
            ev.pointerCount >= 3
        ) {
            emit("threeFingerTap")
        }

        if (twoFingerEnabled) {
            trackTwoFingerSwipe(ev)
        }
    }

    private fun trackTwoFingerSwipe(ev: MotionEvent) {
        when (ev.actionMasked) {
            MotionEvent.ACTION_DOWN, MotionEvent.ACTION_POINTER_DOWN -> {
                if (ev.pointerCount == 2) {
                    swipeStartX.clear()
                    swipeStartY.clear()
                    for (index in 0 until ev.pointerCount) {
                        val pointerId = ev.getPointerId(index)
                        swipeStartX[pointerId] = ev.getX(index)
                        swipeStartY[pointerId] = ev.getY(index)
                    }
                    swipeEmitted = false
                }
            }

            MotionEvent.ACTION_MOVE -> {
                if (ev.pointerCount == 2 && !swipeEmitted && swipeStartX.size == 2) {
                    val id0 = ev.getPointerId(0)
                    val id1 = ev.getPointerId(1)
                    val startX0 = swipeStartX[id0]
                    val startY0 = swipeStartY[id0]
                    val startX1 = swipeStartX[id1]
                    val startY1 = swipeStartY[id1]
                    if (startX0 != null && startY0 != null && startX1 != null && startY1 != null) {
                        val dx0 = ev.getX(0) - startX0
                        val dy0 = ev.getY(0) - startY0
                        val dx1 = ev.getX(1) - startX1
                        val dy1 = ev.getY(1) - startY1
                        val len0 = sqrt(dx0 * dx0 + dy0 * dy0)
                        val len1 = sqrt(dx1 * dx1 + dy1 * dy1)
                        val minPx = swipeMinPx
                        if (len0 >= minPx && len1 >= minPx && len0 > 0f && len1 > 0f) {
                            val cosAngle = (dx0 * dx1 + dy0 * dy1) / (len0 * len1)
                            if (cosAngle > SWIPE_DOT_MIN) {
                                swipeEmitted = true
                                emit("twoFingerSwipe")
                            }
                        }
                    }
                }
            }

            MotionEvent.ACTION_POINTER_UP,
            MotionEvent.ACTION_UP,
            MotionEvent.ACTION_CANCEL -> {
                swipeStartX.clear()
                swipeStartY.clear()
                swipeEmitted = false
            }
        }
    }
}
