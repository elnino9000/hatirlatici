package com.hatirlatici.hatirlatici

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.speech.RecognitionListener
import android.speech.RecognitionService
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** Ses tanımayı doğrudan seçilen motorla (önce Google uygulaması) yapar. */
class SesTanima(private val ctx: Context, messenger: BinaryMessenger) {
    private val kanal = MethodChannel(messenger, "hatirlatici/ses")
    private var sr: SpeechRecognizer? = null
    private var oturum = 0
    private var sonSeviye = 0L

    init {
        kanal.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "motorlar" -> result.success(motorlar())
                    "dinle" -> {
                        dinle(
                            call.argument<String>("motor") ?: "",
                            call.argument<List<String>>("ipucu") ?: emptyList(),
                            call.argument<Int>("no") ?: 0
                        )
                        result.success(true)
                    }
                    "dur" -> {
                        sr?.stopListening()
                        result.success(true)
                    }
                    "iptal" -> {
                        birak()
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("ses", e.message, null)
            }
        }
    }

    fun kapat() {
        birak()
        kanal.setMethodCallHandler(null)
    }

    private fun birak() {
        oturum = -1
        try {
            sr?.cancel()
            sr?.destroy()
        } catch (e: Exception) {
        }
        sr = null
    }

    private fun sira(paket: String): Int = when (paket) {
        "com.google.android.googlequicksearchbox" -> 0
        "com.google.android.tts" -> 1
        else -> 2
    }

    private fun motorlar(): List<Map<String, String>> {
        val pm = ctx.packageManager
        val liste = pm.queryIntentServices(Intent(RecognitionService.SERVICE_INTERFACE), 0)
            .mapNotNull { it.serviceInfo }
            .sortedBy { sira(it.packageName) }
            .distinctBy { it.packageName }
        return liste.map {
            val ad = when (it.packageName) {
                "com.google.android.googlequicksearchbox" -> "Google"
                "com.google.android.tts" -> "Google Konuşma Hizmetleri"
                else -> it.applicationInfo.loadLabel(pm).toString()
            }
            mapOf("id" to ComponentName(it.packageName, it.name).flattenToString(), "ad" to ad)
        }
    }

    private fun dinle(motor: String, ipucu: List<String>, no: Int) {
        birak()
        oturum = no
        val bilesen = if (motor.isEmpty()) null else ComponentName.unflattenFromString(motor)
        val r = if (bilesen == null) SpeechRecognizer.createSpeechRecognizer(ctx)
        else SpeechRecognizer.createSpeechRecognizer(ctx, bilesen)
        sr = r
        r.setRecognitionListener(Dinleyici(no))
        val i = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
            putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
            putExtra(RecognizerIntent.EXTRA_LANGUAGE, "tr-TR")
            putExtra(RecognizerIntent.EXTRA_LANGUAGE_PREFERENCE, "tr-TR")
            putExtra(RecognizerIntent.EXTRA_CALLING_PACKAGE, ctx.packageName)
            putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
            putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 10)
            putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_COMPLETE_SILENCE_LENGTH_MILLIS, 3000L)
            putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_POSSIBLY_COMPLETE_SILENCE_LENGTH_MILLIS, 3000L)
            if (Build.VERSION.SDK_INT >= 33) {
                putExtra(
                    RecognizerIntent.EXTRA_ENABLE_FORMATTING,
                    RecognizerIntent.FORMATTING_OPTIMIZE_QUALITY
                )
                if (ipucu.isNotEmpty()) {
                    putStringArrayListExtra(RecognizerIntent.EXTRA_BIASING_STRINGS, ArrayList(ipucu))
                }
            }
        }
        r.startListening(i)
    }

    private inner class Dinleyici(private val no: Int) : RecognitionListener {
        private fun yolla(ad: String, veri: Any?) {
            if (no == oturum) kanal.invokeMethod(ad, mapOf("no" to no, "veri" to veri))
        }

        override fun onReadyForSpeech(params: Bundle?) = yolla("basladi", null)
        override fun onBeginningOfSpeech() {}
        override fun onBufferReceived(buffer: ByteArray?) {}
        override fun onEndOfSpeech() {}
        override fun onEvent(eventType: Int, params: Bundle?) {}

        override fun onRmsChanged(rmsdB: Float) {
            val t = System.currentTimeMillis()
            if (t - sonSeviye < 80) return
            sonSeviye = t
            yolla("seviye", rmsdB.toDouble())
        }

        override fun onPartialResults(b: Bundle?) {
            val kesin = b?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull() ?: ""
            // Google, henüz oturmamış son sözcükleri ayrı verir
            val taze = b?.getStringArrayList("android.speech.extra.UNSTABLE_TEXT")?.firstOrNull() ?: ""
            val metin = (kesin.trim() + " " + taze.trim()).trim()
            if (metin.isNotEmpty()) yolla("taslak", listOf(metin))
        }

        override fun onResults(b: Bundle?) {
            yolla("kesin", ArrayList(b?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION) ?: arrayListOf()))
        }

        override fun onError(error: Int) {
            yolla(
                "hata", when (error) {
                    1, 2 -> "network"
                    6 -> "speech_timeout"
                    7 -> "no_match"
                    9 -> "permission"
                    12, 13 -> "language"
                    else -> "motor_$error"
                }
            )
        }
    }
}
