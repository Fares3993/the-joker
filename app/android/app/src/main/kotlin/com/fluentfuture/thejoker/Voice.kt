package com.fluentfuture.thejoker

import android.content.Context
import android.media.AudioAttributes
import android.media.SoundPool
import android.os.Handler
import android.os.Looper
import android.speech.tts.TextToSpeech
import io.flutter.plugin.common.MethodChannel
import java.util.Locale

/** Says English words with the voice of the phone, and plays the small sounds of the app. */
object Voice {
    private var tts: TextToSpeech? = null
    private var ready = false
    private var waiting: Pair<String, MethodChannel.Result>? = null

    /** Gives false if the phone has no English voice. An empty text stops the voice. */
    fun say(context: Context, text: String, result: MethodChannel.Result) {
        waiting?.second?.success(true) // a newer word takes its place
        waiting = null
        if (text.isEmpty()) {
            tts?.stop()
            return result.success(true)
        }
        if (tts != null && ready) return result.success(speak(text))
        waiting = text to result
        if (tts != null) return
        val main = Handler(Looper.getMainLooper())
        tts = TextToSpeech(context.applicationContext) { status ->
            // May come before the constructor is done, and on another thread.
            main.post {
                val voice = tts
                ready = status == TextToSpeech.SUCCESS && voice != null &&
                    listOf(Locale.US, Locale.UK, Locale.ENGLISH).any { voice.setLanguage(it) >= TextToSpeech.LANG_AVAILABLE }
                val (word, answer) = waiting ?: ("" to null)
                waiting = null
                if (ready) {
                    voice?.setSpeechRate(.9f)
                    answer?.success(speak(word))
                } else {
                    // Tries again the next time: the person may have added a voice.
                    voice?.shutdown()
                    tts = null
                    answer?.success(false)
                }
            }
        }
    }

    private fun speak(text: String) = tts?.speak(text, TextToSpeech.QUEUE_FLUSH, null, "word") == TextToSpeech.SUCCESS

    private val files = mapOf(
        "flip" to R.raw.flip, "slide" to R.raw.slide, "deal" to R.raw.deal, "curtain" to R.raw.curtain,
        "yes" to R.raw.yes, "no" to R.raw.no, "win" to R.raw.win,
    )
    private var pool: SoundPool? = null
    private val loaded = mutableMapOf<String, Int>()
    private val usable = mutableSetOf<Int>()
    private var first: Int? = null

    /** Quiet when the phone is on silent, like its own sounds. */
    fun play(context: Context, name: String) {
        val now = pool ?: SoundPool.Builder().setMaxStreams(3).setAudioAttributes(
            AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION).setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build(),
        ).build().also { p ->
            pool = p
            p.setOnLoadCompleteListener { _, id, status ->
                if (status == 0) usable += id
                if (id == first) {
                    first = null
                    if (status == 0) p.play(id, 1f, 1f, 1, 0, 1f)
                }
            }
            for ((key, file) in files) loaded[key] = p.load(context.applicationContext, file, 1)
        }
        val id = loaded[name] ?: return
        // The first sound of all waits until it is read.
        if (id in usable) now.play(id, 1f, 1f, 1, 0, 1f) else first = id
    }

    private fun kept(context: Context) = context.getSharedPreferences("joker", Context.MODE_PRIVATE)
    fun on(context: Context) = kept(context).getBoolean("sounds", true)
    fun turn(context: Context, on: Boolean) = kept(context).edit().putBoolean("sounds", on).apply()
}
