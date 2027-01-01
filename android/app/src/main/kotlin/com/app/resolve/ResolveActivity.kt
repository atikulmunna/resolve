package com.app.resolve

import android.app.Activity
import android.app.KeyguardManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.hardware.biometrics.BiometricManager.Authenticators
import android.hardware.biometrics.BiometricPrompt
import android.media.AudioAttributes
import android.os.Build
import android.os.Bundle
import android.os.CancellationSignal
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.view.View
import android.view.WindowManager
import androidx.annotation.RequiresApi
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/// The whole app. The launcher reaches it through one of two aliases in the
/// manifest, see [useEntry].
class ResolveActivity : FlutterActivity() {
    private val keyguard by lazy {
        getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
    }

    /// The launcher entry to change to, if the user asked for another one.
    private var discreetNext: Boolean? = null

    /// Another app is in front to answer something, such as which file to open.
    private var awaitsResult = false

    /// Whoever waits for Android's question to be answered.
    private var unlocking: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // With a physical keyboard, Android outlines the focused view in green.
        // That view is the whole app, which shows focus by itself.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            findViewById<View>(FLUTTER_VIEW_ID)?.defaultFocusHighlightEnabled = false
        }
    }

    // The widget's links are handled in main.dart. Flutter's own handling would
    // also open a second Home on top of whatever is open.
    override fun shouldHandleDeeplinking() = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // See lib/core/phone.dart.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "resolve/phone")
            .setMethodCallHandler { call, result ->
                val on = call.arguments == true
                when (call.method) {
                    "keepAwake" -> {
                        flag(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON, on)
                        result.success(null)
                    }
                    "tap" -> {
                        tap(twice = on)
                        result.success(null)
                    }
                    "hasScreenLock" -> result.success(keyguard.isDeviceSecure)
                    "unlock" -> unlock(result)
                    "hideInRecents" -> {
                        hideInRecents(on)
                        result.success(null)
                    }
                    "isDiscreet" -> result.success(discreetNext ?: isDiscreet())
                    "setDiscreet" -> {
                        discreetNext = on
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun flag(flag: Int, on: Boolean) =
        if (on) window.addFlags(flag) else window.clearFlags(flag)

    /// Something to breathe by with closed eyes. It doesn't answer a touch, so it
    /// counts as media: Android's switch for touch vibration leaves it alone, the
    /// one for all vibration doesn't.
    private fun tap(twice: Boolean) {
        @Suppress("DEPRECATION") // its successor needs Android 12
        val vibrator = getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            vibrator.vibrate(
                VibrationEffect.createPredefined(
                    if (twice) VibrationEffect.EFFECT_DOUBLE_CLICK
                    else VibrationEffect.EFFECT_CLICK
                ),
                VibrationAttributes.createForUsage(VibrationAttributes.USAGE_MEDIA)
            )
        } else {
            @Suppress("DEPRECATION")
            vibrator.vibrate(
                if (twice) longArrayOf(0, 30, 130, 30) else longArrayOf(0, 30),
                -1,
                AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA).build()
            )
        }
    }

    /// Older versions can only hide the preview together with screenshots.
    private fun hideInRecents(on: Boolean) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            setRecentsScreenshotEnabled(!on)
        } else {
            flag(WindowManager.LayoutParams.FLAG_SECURE, on)
        }
    }

    /// Ask for the phone's own fingerprint, face, PIN, pattern or password. A
    /// phone without a screen lock has nothing to ask for, so that counts as yes.
    private fun unlock(result: MethodChannel.Result) {
        if (unlocking != null) return result.success(false)
        if (!keyguard.isDeviceSecure) return result.success(true)
        unlocking = result
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) return askWithPrompt()
        @Suppress("DEPRECATION") // the only way before Android 11
        val question = keyguard.createConfirmDeviceCredentialIntent(
            getString(R.string.unlock_title), null
        )
        if (question == null) return answer(true)
        @Suppress("DEPRECATION")
        startActivityForResult(question, UNLOCK)
    }

    @RequiresApi(Build.VERSION_CODES.R)
    private fun askWithPrompt() = BiometricPrompt.Builder(this)
        .setTitle(getString(R.string.unlock_title))
        .setAllowedAuthenticators(
            Authenticators.BIOMETRIC_WEAK or Authenticators.DEVICE_CREDENTIAL
        )
        .build()
        .authenticate(
            CancellationSignal(), mainExecutor,
            object : BiometricPrompt.AuthenticationCallback() {
                override fun onAuthenticationSucceeded(
                    result: BiometricPrompt.AuthenticationResult
                ) = answer(true)

                override fun onAuthenticationError(code: Int, message: CharSequence) =
                    answer(false)
            }
        )

    @Suppress("DEPRECATION")
    @Deprecated("The plugins still use it, and so does Android 10's own question")
    override fun startActivityForResult(intent: Intent, requestCode: Int, options: Bundle?) {
        if (requestCode >= 0) awaitsResult = true
        super.startActivityForResult(intent, requestCode, options)
    }

    @Deprecated("The plugins still use it, and so does Android 10's own question")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        awaitsResult = false
        if (requestCode == UNLOCK) return answer(resultCode == Activity.RESULT_OK)
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
    }

    private fun answer(unlocked: Boolean) {
        unlocking?.success(unlocked)
        unlocking = null
    }

    private fun entry(name: String) = ComponentName(packageName, "com.app.resolve.$name")

    private fun isDiscreet() =
        packageManager.getComponentEnabledSetting(entry(DISCREET)) ==
            PackageManager.COMPONENT_ENABLED_STATE_ENABLED

    /// Android closes an app whose launcher entry goes away, which would look like
    /// a crash. So that waits until the user has left. Closing it here as well
    /// keeps Android from doing so a moment later, when it may be open again.
    override fun onStop() {
        super.onStop()
        val next = discreetNext ?: return
        if (awaitsResult) return
        discreetNext = null
        if (next == isDiscreet()) return
        useEntry(next)
        finishAndRemoveTask()
    }

    /// Swap the name and the icon in the launcher. The new entry comes first, so
    /// that there is never a moment without one.
    private fun useEntry(discreet: Boolean) {
        val (shown, hidden) =
            if (discreet) DISCREET to STANDARD else STANDARD to DISCREET
        for ((name, state) in listOf(
            shown to PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
            hidden to PackageManager.COMPONENT_ENABLED_STATE_DISABLED
        )) {
            packageManager.setComponentEnabledSetting(
                entry(name), state, PackageManager.DONT_KILL_APP
            )
        }
    }

    private companion object {
        const val UNLOCK = 4217
        const val STANDARD = "MainActivity"
        const val DISCREET = "DiscreetActivity"
    }
}
