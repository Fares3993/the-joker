package com.fluentfuture.thejoker

import android.app.Activity
import android.graphics.Bitmap
import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMetadataRetriever
import android.media.MediaMuxer
import android.net.Uri
import androidx.annotation.OptIn
import androidx.media3.common.Effect
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.UnstableApi
import androidx.media3.effect.Presentation
import androidx.media3.transformer.AudioEncoderSettings
import androidx.media3.transformer.Composition
import androidx.media3.transformer.DefaultEncoderFactory
import androidx.media3.transformer.EditedMediaItem
import androidx.media3.transformer.Effects
import androidx.media3.transformer.ExportException
import androidx.media3.transformer.ExportResult
import androidx.media3.transformer.Transformer
import androidx.media3.transformer.VideoEncoderSettings
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.OutputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.concurrent.thread

/** Prepares a video an admin adds. */
object Videos {
    private var running: Transformer? = null

    private fun inBackground(activity: Activity, result: MethodChannel.Result, work: () -> Any?) {
        thread {
            try {
                val value = work()
                // Flutter cannot take Unit: sending it closes the app.
                activity.runOnUiThread { result.success(if (value == Unit) null else value) }
            } catch (e: Throwable) {
                activity.runOnUiThread { result.error("native", e.message, null) }
            }
        }
    }

    /** A copy small enough to keep in the database: 360 lines at most, under 3 MB a minute. It is shown on a third of a phone's screen. */
    @OptIn(UnstableApi::class)
    fun shrink(activity: Activity, from: String, to: String, result: MethodChannel.Result) {
        val (width, height) = MediaMetadataRetriever().run {
            try {
                setDataSource(from)
                val w = extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH)?.toInt() ?: 0
                val h = extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT)?.toInt() ?: 0
                val turned = (extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION)?.toInt() ?: 0) % 180 != 0
                if (turned) h to w else w to h
            } finally {
                release()
            }
        }
        val effects = mutableListOf<Effect>()
        if (minOf(width, height) > 360) {
            // Even numbers: many encoders refuse odd ones.
            val lines = if (height <= width) 360 else (360L * height / width / 2 * 2).toInt()
            effects.add(Presentation.createForHeight(lines))
        }
        val item = EditedMediaItem.Builder(MediaItem.fromUri(Uri.fromFile(File(from)))).setEffects(Effects(emptyList(), effects)).build()
        running = Transformer.Builder(activity)
            .setVideoMimeType(MimeTypes.VIDEO_H264)
            .setAudioMimeType(MimeTypes.AUDIO_AAC)
            .setEncoderFactory(
                DefaultEncoderFactory.Builder(activity)
                    .setRequestedVideoEncoderSettings(VideoEncoderSettings.Builder().setBitrate(300_000).build())
                    .setRequestedAudioEncoderSettings(AudioEncoderSettings.Builder().setBitrate(64_000).build())
                    .build(),
            )
            .addListener(object : Transformer.Listener {
                override fun onCompleted(composition: Composition, exportResult: ExportResult) {
                    running = null
                    result.success(null)
                }

                override fun onError(composition: Composition, exportResult: ExportResult, exportException: ExportException) {
                    running = null
                    result.error("native", exportException.message, null)
                }
            })
            .build()
            .also { it.start(item, to) }
    }

    /** Writes the sound as 16 bit, one channel. Gives its rate, or null if the video has none. */
    fun readSound(activity: Activity, from: String, to: String, result: MethodChannel.Result) =
        inBackground(activity, result) { decode(from, to) }

    private fun decode(from: String, to: String): Int? {
        val source = MediaExtractor()
        var codec: MediaCodec? = null
        try {
            source.setDataSource(from)
            val track = (0 until source.trackCount).firstOrNull {
                source.getTrackFormat(it).getString(MediaFormat.KEY_MIME)?.startsWith("audio/") == true
            } ?: return null
            source.selectTrack(track)
            val format = source.getTrackFormat(track)
            var rate = format.getInteger(MediaFormat.KEY_SAMPLE_RATE)
            var channels = format.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
            var floats = false
            codec = MediaCodec.createDecoderByType(format.getString(MediaFormat.KEY_MIME)!!).apply {
                configure(format, null, null, 0)
                start()
            }
            val info = MediaCodec.BufferInfo()
            var fed = false
            var first = true
            File(to).outputStream().buffered().use { out ->
                while (true) {
                    if (!fed) {
                        val i = codec.dequeueInputBuffer(10_000)
                        if (i >= 0) {
                            val size = source.readSampleData(codec.getInputBuffer(i)!!, 0)
                            if (size < 0) {
                                codec.queueInputBuffer(i, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                                fed = true
                            } else {
                                codec.queueInputBuffer(i, 0, size, source.sampleTime, 0)
                                source.advance()
                            }
                        }
                    }
                    val o = codec.dequeueOutputBuffer(info, 10_000)
                    if (o == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                        val now = codec.outputFormat
                        rate = now.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                        channels = now.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                        floats = now.containsKey(MediaFormat.KEY_PCM_ENCODING) &&
                            now.getInteger(MediaFormat.KEY_PCM_ENCODING) == AudioFormat.ENCODING_PCM_FLOAT
                    } else if (o >= 0) {
                        if (info.size > 0) {
                            // Sound that starts after the picture: keep the words in step with it.
                            if (first && info.presentationTimeUs > 0) {
                                out.write(ByteArray((info.presentationTimeUs * rate / 1_000_000).toInt() * 2))
                            }
                            first = false
                            val b = codec.getOutputBuffer(o)!!
                            b.position(info.offset)
                            b.limit(info.offset + info.size)
                            mix(b.slice().order(ByteOrder.LITTLE_ENDIAN), channels, floats, out)
                        }
                        codec.releaseOutputBuffer(o, false)
                        if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) break
                    }
                }
            }
            return rate
        } finally {
            codec?.release()
            source.release()
        }
    }

    private fun mix(b: ByteBuffer, channels: Int, floats: Boolean, out: OutputStream) {
        val frames = b.remaining() / (if (floats) 4 else 2) / channels
        val bytes = ByteArray(frames * 2)
        for (f in 0 until frames) {
            var sum = 0f
            repeat(channels) { sum += if (floats) b.getFloat() * 32767 else b.getShort().toFloat() }
            val v = (sum / channels).toInt().coerceIn(-32768, 32767)
            bytes[f * 2] = v.toByte()
            bytes[f * 2 + 1] = (v shr 8).toByte()
        }
        out.write(bytes)
    }

    /** Makes an AAC file from 16 bit sound with one channel. */
    fun writeSound(activity: Activity, from: String, rate: Int, to: String, result: MethodChannel.Result) =
        inBackground(activity, result) { encode(from, rate, to) }

    private fun encode(from: String, rate: Int, to: String) {
        val format = MediaFormat.createAudioFormat(MediaFormat.MIMETYPE_AUDIO_AAC, rate, 1).apply {
            setInteger(MediaFormat.KEY_AAC_PROFILE, MediaCodecInfo.CodecProfileLevel.AACObjectLC)
            setInteger(MediaFormat.KEY_BIT_RATE, 80_000)
            setInteger(MediaFormat.KEY_MAX_INPUT_SIZE, 16_384)
        }
        val codec = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_AUDIO_AAC)
        val file = MediaMuxer(to, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
        try {
            codec.configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            codec.start()
            val info = MediaCodec.BufferInfo()
            var track = -1
            var fed = false
            var sent = 0L
            File(from).inputStream().buffered(1 shl 16).use { source ->
                while (true) {
                    if (!fed) {
                        val i = codec.dequeueInputBuffer(10_000)
                        if (i >= 0) {
                            val b = codec.getInputBuffer(i)!!
                            val bytes = ByteArray(minOf(b.remaining(), 8192))
                            // A short read must not split a sample in two.
                            var n = 0
                            while (n < bytes.size) {
                                val got = source.read(bytes, n, bytes.size - n)
                                if (got < 0) break
                                n += got
                            }
                            val at = sent * 1_000_000 / rate / 2
                            b.put(bytes, 0, n)
                            sent += n
                            fed = n == 0
                            codec.queueInputBuffer(i, 0, n, at, if (fed) MediaCodec.BUFFER_FLAG_END_OF_STREAM else 0)
                        }
                    }
                    val o = codec.dequeueOutputBuffer(info, 10_000)
                    if (o == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                        track = file.addTrack(codec.outputFormat)
                        file.start()
                    } else if (o >= 0) {
                        if (info.size > 0 && info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG == 0) {
                            file.writeSampleData(track, codec.getOutputBuffer(o)!!, info)
                        }
                        codec.releaseOutputBuffer(o, false)
                        if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) break
                    }
                }
            }
            file.stop()
        } finally {
            codec.release()
            file.release()
        }
    }

    /** Length, and a small picture from the video (JPEG). */
    fun poster(activity: Activity, path: String, result: MethodChannel.Result) = inBackground(activity, result) {
        MediaMetadataRetriever().run {
            try {
                setDataSource(path)
                val length = extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toInt() ?: 0
                val frame = getFrameAtTime(length * 1000L / 3)
                val picture = frame?.let {
                    val w = 360
                    val h = maxOf(1, w * it.height / it.width)
                    ByteArrayOutputStream().also { s -> Bitmap.createScaledBitmap(it, w, h, true).compress(Bitmap.CompressFormat.JPEG, 65, s) }.toByteArray()
                }
                mapOf("length" to length, "picture" to picture)
            } finally {
                release()
            }
        }
    }
}
