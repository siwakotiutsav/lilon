package com.spanishlingo.spanish_lingo_offline

import android.content.Intent
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.Locale
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap

class MainActivity : FlutterActivity() {
    companion object {
        private const val TTS_CHANNEL = "com.lilon.speech/android_tts"
        private const val GOOGLE_TTS_PACKAGE = "com.google.android.tts"
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private var tts: TextToSpeech? = null
    private var activeEnginePackage: String? = null
    private var isInitialized: Boolean = false
    private val pendingSpeakResults = ConcurrentHashMap<String, MethodChannel.Result>()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            TTS_CHANNEL
        ).setMethodCallHandler { call, result ->
            handleTtsMethodCall(call, result)
        }
    }

    private fun handleTtsMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "initEngine" -> {
                val preferGoogle = call.argument<Boolean>("preferGoogle") ?: true
                val explicitEngine = call.argument<String>("enginePackage")
                initializeTtsEngine(preferGoogle, explicitEngine, result)
            }
            "getEngines" -> {
                val engineList = collectEngines()
                result.success(engineList)
            }
            "getVoices" -> {
                result.success(collectVoices())
            }
            "checkLanguageAvailability" -> {
                val localeTag = call.argument<String>("locale") ?: ""
                result.success(checkLanguageAvailability(localeTag))
            }
            "speak" -> {
                val text = call.argument<String>("text") ?: ""
                val localeTag = call.argument<String>("locale") ?: ""
                val voiceName = call.argument<String>("voiceName")
                val speechRate = (call.argument<Double>("speechRate") ?: 1.0).toFloat()
                speakText(text, localeTag, voiceName, speechRate, result)
            }
            "stop" -> {
                stopSpeaking()
                result.success(true)
            }
            "openInstallVoiceData" -> {
                result.success(openAndroidVoiceDataInstaller())
            }
            "dispose" -> {
                releaseTts()
                result.success(true)
            }
            else -> result.notImplemented()
        }
    }

    private fun initializeTtsEngine(
        preferGoogle: Boolean,
        explicitEngine: String?,
        result: MethodChannel.Result
    ) {
        // Probe installed engines first so we prefer Google Speech Services when available
        var chosenEngine: String? = explicitEngine
        if (chosenEngine.isNullOrBlank() && preferGoogle) {
            val probe = tts
            if (probe != null) {
                val hasGoogle = probe.engines.any { it.name == GOOGLE_TTS_PACKAGE }
                if (hasGoogle) chosenEngine = GOOGLE_TTS_PACKAGE
            } else {
                // Check installed package safely via PackageManager
                val pm = applicationContext.packageManager
                val intent = Intent(TextToSpeech.Engine.INTENT_ACTION_TTS_SERVICE)
                val resolved = pm.queryIntentServices(intent, 0)
                val hasGoogle = resolved.any { it.serviceInfo?.packageName == GOOGLE_TTS_PACKAGE }
                if (hasGoogle) chosenEngine = GOOGLE_TTS_PACKAGE
            }
        }

        if (isInitialized && tts != null && (chosenEngine == null || chosenEngine == activeEnginePackage)) {
            result.success(
                mapOf(
                    "initialized" to true,
                    "engine" to (activeEnginePackage ?: ""),
                    "isGoogleEngine" to (activeEnginePackage == GOOGLE_TTS_PACKAGE)
                )
            )
            return
        }

        releaseTts()
        var replied = false
        val listener = TextToSpeech.OnInitListener { status ->
            mainHandler.post {
                if (replied) return@post
                replied = true
                if (status == TextToSpeech.SUCCESS) {
                    isInitialized = true
                    activeEnginePackage = chosenEngine ?: tts?.defaultEngine ?: ""
                    attachUtteranceListener()
                    result.success(
                        mapOf(
                            "initialized" to true,
                            "engine" to (activeEnginePackage ?: ""),
                            "isGoogleEngine" to (activeEnginePackage == GOOGLE_TTS_PACKAGE)
                        )
                    )
                } else if (chosenEngine != null) {
                    // Fallback to system default engine if preferred engine failed to bind
                    replied = false
                    chosenEngine = null
                    tts = TextToSpeech(applicationContext) { fallbackStatus ->
                        mainHandler.post {
                            if (replied) return@post
                            replied = true
                            isInitialized = (fallbackStatus == TextToSpeech.SUCCESS)
                            activeEnginePackage = if (isInitialized) (tts?.defaultEngine ?: "") else ""
                            if (isInitialized) attachUtteranceListener()
                            result.success(
                                mapOf(
                                    "initialized" to isInitialized,
                                    "engine" to (activeEnginePackage ?: ""),
                                    "isGoogleEngine" to (activeEnginePackage == GOOGLE_TTS_PACKAGE)
                                )
                            )
                        }
                    }
                } else {
                    isInitialized = false
                    result.success(
                        mapOf(
                            "initialized" to false,
                            "engine" to "",
                            "isGoogleEngine" to false
                        )
                    )
                }
            }
        }

        tts = if (!chosenEngine.isNullOrBlank()) {
            TextToSpeech(applicationContext, listener, chosenEngine)
        } else {
            TextToSpeech(applicationContext, listener)
        }
    }

    private fun attachUtteranceListener() {
        tts?.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
            override fun onStart(utteranceId: String?) {}

            override fun onDone(utteranceId: String?) {
                if (utteranceId == null) return
                val cb = pendingSpeakResults.remove(utteranceId) ?: return
                mainHandler.post {
                    cb.success(mapOf("played" to true, "status" to "done"))
                }
            }

            @Deprecated("Deprecated in Android API")
            override fun onError(utteranceId: String?) {
                if (utteranceId == null) return
                val cb = pendingSpeakResults.remove(utteranceId) ?: return
                mainHandler.post {
                    cb.success(mapOf("played" to false, "status" to "error"))
                }
            }

            override fun onError(utteranceId: String?, errorCode: Int) {
                if (utteranceId == null) return
                val cb = pendingSpeakResults.remove(utteranceId) ?: return
                mainHandler.post {
                    cb.success(
                        mapOf(
                            "played" to false,
                            "status" to "error",
                            "errorCode" to errorCode
                        )
                    )
                }
            }

            override fun onStop(utteranceId: String?, interrupted: Boolean) {
                if (utteranceId == null) return
                val cb = pendingSpeakResults.remove(utteranceId) ?: return
                mainHandler.post {
                    cb.success(mapOf("played" to true, "status" to "stopped"))
                }
            }
        })
    }

    private fun collectEngines(): List<Map<String, Any>> {
        val current = tts ?: return emptyList()
        val defaultPkg = current.defaultEngine ?: ""
        return try {
            current.engines.map { engine ->
                mapOf(
                    "name" to (engine.name ?: ""),
                    "label" to (engine.label ?: engine.name ?: ""),
                    "isDefault" to (engine.name == defaultPkg),
                    "isGoogle" to (engine.name == GOOGLE_TTS_PACKAGE),
                    "isActive" to (engine.name == activeEnginePackage)
                )
            }
        } catch (_: Exception) {
            emptyList()
        }
    }

    private fun collectVoices(): List<Map<String, Any>> {
        val current = tts ?: return emptyList()
        if (!isInitialized) return emptyList()
        val enginePkg = activeEnginePackage ?: current.defaultEngine ?: ""
        return try {
            val voices = current.voices ?: return emptyList()
            voices.map { v ->
                val featuresList = (v.features ?: emptySet()).toList()
                mapOf(
                    "name" to (v.name ?: ""),
                    "locale" to (v.locale?.toLanguageTag() ?: ""),
                    "language" to (v.locale?.language ?: ""),
                    "country" to (v.locale?.country ?: ""),
                    "quality" to v.quality,
                    "latency" to v.latency,
                    "networkRequired" to v.isNetworkConnectionRequired,
                    "notInstalled" to featuresList.contains("notInstalled"),
                    "features" to featuresList,
                    "engine" to enginePkg
                )
            }
        } catch (_: Exception) {
            emptyList()
        }
    }

    private fun checkLanguageAvailability(localeTag: String): Map<String, Any> {
        val current = tts
        if (current == null || !isInitialized || localeTag.isBlank()) {
            return mapOf(
                "locale" to localeTag,
                "available" to false,
                "status" to "not_initialized"
            )
        }
        val locale = Locale.forLanguageTag(localeTag)
        val code = try {
            current.isLanguageAvailable(locale)
        } catch (_: Exception) {
            TextToSpeech.LANG_NOT_SUPPORTED
        }
        val statusName = when (code) {
            TextToSpeech.LANG_COUNTRY_VAR_AVAILABLE -> "country_var_available"
            TextToSpeech.LANG_COUNTRY_AVAILABLE -> "country_available"
            TextToSpeech.LANG_AVAILABLE -> "available"
            TextToSpeech.LANG_MISSING_DATA -> "missing_data"
            else -> "not_supported"
        }
        return mapOf(
            "locale" to localeTag,
            "code" to code,
            "available" to (code >= TextToSpeech.LANG_AVAILABLE),
            "missingData" to (code == TextToSpeech.LANG_MISSING_DATA),
            "status" to statusName
        )
    }

    private fun speakText(
        text: String,
        localeTag: String,
        voiceName: String?,
        speechRate: Float,
        result: MethodChannel.Result
    ) {
        val current = tts
        if (current == null || !isInitialized) {
            result.success(mapOf("played" to false, "status" to "not_initialized"))
            return
        }
        if (text.isBlank() || localeTag.isBlank()) {
            result.success(mapOf("played" to false, "status" to "invalid_input"))
            return
        }

        val targetLocale = Locale.forLanguageTag(localeTag)
        val availability = current.isLanguageAvailable(targetLocale)
        if (availability < TextToSpeech.LANG_AVAILABLE) {
            result.success(
                mapOf(
                    "played" to false,
                    "status" to if (availability == TextToSpeech.LANG_MISSING_DATA) "missing_data" else "not_supported"
                )
            )
            return
        }

        // Apply exact selected voice if provided and matching target language base
        var appliedVoiceName = ""
        if (!voiceName.isNullOrBlank()) {
            val matched = try {
                current.voices?.firstOrNull { v ->
                    v.name == voiceName &&
                        v.locale?.language.equals(targetLocale.language, ignoreCase = true)
                }
            } catch (_: Exception) {
                null
            }
            if (matched != null) {
                current.voice = matched
                appliedVoiceName = matched.name
            } else {
                current.language = targetLocale
            }
        } else {
            current.language = targetLocale
        }

        val clampedRate = speechRate.coerceIn(0.5f, 1.5f)
        current.setSpeechRate(clampedRate)
        current.setPitch(1.0f)

        // Cancel previous pending results cleanly before flushing queue
        stopSpeaking()

        val utteranceId = UUID.randomUUID().toString()
        pendingSpeakResults[utteranceId] = result
        val params = Bundle().apply {
            putFloat(TextToSpeech.Engine.KEY_PARAM_VOLUME, 1.0f)
        }
        val status = current.speak(text, TextToSpeech.QUEUE_FLUSH, params, utteranceId)
        if (status != TextToSpeech.SUCCESS) {
            pendingSpeakResults.remove(utteranceId)
            result.success(
                mapOf(
                    "played" to false,
                    "status" to "speak_failed",
                    "voice" to appliedVoiceName
                )
            )
        }
    }

    private fun stopSpeaking() {
        tts?.stop()
        val entries = pendingSpeakResults.entries.toList()
        pendingSpeakResults.clear()
        for ((_, cb) in entries) {
            mainHandler.post {
                try {
                    cb.success(mapOf("played" to true, "status" to "stopped"))
                } catch (_: Exception) {
                }
            }
        }
    }

    private fun openAndroidVoiceDataInstaller(): Boolean {
        return try {
            val installIntent = Intent(TextToSpeech.Engine.ACTION_INSTALL_TTS_DATA).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(installIntent)
            true
        } catch (_: Exception) {
            try {
                val settingsIntent = Intent("com.android.settings.TTS_SETTINGS").apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                startActivity(settingsIntent)
                true
            } catch (_: Exception) {
                false
            }
        }
    }

    private fun releaseTts() {
        stopSpeaking()
        try {
            tts?.shutdown()
        } catch (_: Exception) {
        }
        tts = null
        isInitialized = false
        activeEnginePackage = null
    }

    override fun onDestroy() {
        releaseTts()
        super.onDestroy()
    }
}
