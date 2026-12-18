package com.atlasoon.anacan

import android.content.Context
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMuxer
import android.os.Handler
import android.os.HandlerThread
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder

/**
 * Anacan Recap MP4 export: H.264 video from RGBA frames rendered in Dart (recap_video.dart NativeRecapVideoEncoder)
 * plus the recap music as AAC, muxed with MediaMuxer into an MP4 in the cache folder.
 *
 * Channel "anacan/recap_video":
 *   begin {width, height, fps, audioPath?, fadeStart, duration} -> null
 *   frame {index, rgba} -> null (replies once the frame is in the encoder: Dart's back pressure)
 *   finish -> String (the MP4 path; Dart reads and deletes it)
 *   cancel -> null
 * Errors: code "RECORDER" (or "EMPTY" when finish has no frames).
 *
 * Every call runs on one background HandlerThread (the codecs are only touched there) and replies on the main thread.
 *
 * Audio: the whole track is prepared in [begin] (MediaExtractor + decoder to 16-bit PCM, a linear fade from
 * fadeStart to duration, cut at duration, then the AAC encoder) and kept as encoded samples; they are written to
 * the muxer interleaved with the video as the video samples come out. If any audio step fails the MP4 has no sound.
 *
 * Video: MediaCodec AVC encoder with COLOR_FormatYUV420Flexible input, filled through getInputImage (BT.709, limited
 * range, chroma averaged over 2x2). The muxer starts when the encoder reports its output format.
 */
class RecapVideoPlugin private constructor(private val context: Context, messenger: BinaryMessenger) : MethodChannel.MethodCallHandler {

    private val channel = MethodChannel(messenger, CHANNEL)
    private val main = Handler(Looper.getMainLooper())
    private val thread = HandlerThread("AnacanRecapVideo").also { it.start() }
    private val worker = Handler(thread.looper)

    /** Only touched on [worker]. */
    private var session: RecapVideoSession? = null

    init {
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "begin", "frame", "finish", "cancel" -> worker.post { handle(call, result) }
            else -> result.notImplemented()
        }
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        try {
            val reply: Any? = when (call.method) {
                "begin" -> {
                    session?.cancel()
                    session = null
                    val width = call.argument<Number>("width")?.toInt() ?: 720
                    val height = call.argument<Number>("height")?.toInt() ?: 1280
                    val fps = call.argument<Number>("fps")?.toInt() ?: 30
                    val duration = call.argument<Number>("duration")?.toDouble() ?: 0.0
                    val fadeStart = call.argument<Number>("fadeStart")?.toDouble() ?: duration
                    val audioPath = call.argument<String>("audioPath")
                    session = RecapVideoSession(context.cacheDir, width, height, fps, audioPath, fadeStart, duration)
                    null
                }
                "frame" -> {
                    val current = session ?: throw IllegalStateException("no recording")
                    val rgba = call.argument<ByteArray>("rgba") ?: throw IllegalArgumentException("rgba")
                    current.encodeFrame(rgba)
                    null
                }
                "finish" -> {
                    val current = session ?: throw IllegalStateException("no recording")
                    session = null
                    try {
                        current.finish()
                    } catch (t: Throwable) {
                        current.cancel()
                        throw t
                    }
                }
                else -> {
                    session?.cancel()
                    session = null
                    null
                }
            }
            main.post { result.success(reply) }
        } catch (t: Throwable) {
            if (call.method == "begin" || call.method == "frame") {
                session?.cancel()
                session = null
            }
            val code = if (t is EmptyRecordingException) "EMPTY" else "RECORDER"
            val message = t.message ?: t.javaClass.simpleName
            main.post { result.error(code, message, null) }
        }
    }

    fun detach() {
        channel.setMethodCallHandler(null)
        worker.post {
            session?.cancel()
            session = null
            thread.quitSafely()
        }
    }

    companion object {
        const val CHANNEL = "anacan/recap_video"

        fun register(context: Context, messenger: BinaryMessenger): RecapVideoPlugin =
            RecapVideoPlugin(context.applicationContext, messenger)
    }
}

private class EmptyRecordingException : Exception("no frames")

private class EncodedSample(val data: ByteArray, val presentationTimeUs: Long)

private class EncodedAudio(val format: MediaFormat, val samples: List<EncodedSample>)

private class RecapVideoSession(
    cacheDir: File,
    private val width: Int,
    private val height: Int,
    private val fps: Int,
    audioPath: String?,
    fadeStart: Double,
    duration: Double,
) {
    val output = File(cacheDir, "anacan-recap-${System.currentTimeMillis()}.mp4")
    private val muxer: MediaMuxer
    private val encoder: MediaCodec
    private val audio: EncodedAudio?
    private val info = MediaCodec.BufferInfo()
    private val audioInfo = MediaCodec.BufferInfo()
    private var videoTrack = -1
    private var audioTrack = -1
    private var audioCursor = 0
    private var muxerStarted = false
    private var framesQueued = 0L
    private var released = false

    // Reused per frame: one row of luma, one row of each chroma plane.
    private val yRow = ByteArray(width)

    init {
        require(width > 0 && height > 0 && width % 2 == 0 && height % 2 == 0) { "size ${width}x$height" }
        require(fps > 0) { "fps $fps" }
        audio = if (audioPath != null && duration > 0) {
            try {
                encodeAudio(audioPath, fadeStart, duration)
            } catch (t: Throwable) {
                null // video without sound
            }
        } else {
            null
        }
        muxer = MediaMuxer(output.path, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
        val format = MediaFormat.createVideoFormat(MediaFormat.MIMETYPE_VIDEO_AVC, width, height).apply {
            setInteger(MediaFormat.KEY_COLOR_FORMAT, MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420Flexible)
            setInteger(MediaFormat.KEY_BIT_RATE, VIDEO_BIT_RATE)
            setInteger(MediaFormat.KEY_FRAME_RATE, fps)
            setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 1)
            setInteger(MediaFormat.KEY_COLOR_STANDARD, MediaFormat.COLOR_STANDARD_BT709)
            setInteger(MediaFormat.KEY_COLOR_RANGE, MediaFormat.COLOR_RANGE_LIMITED)
            setInteger(MediaFormat.KEY_COLOR_TRANSFER, MediaFormat.COLOR_TRANSFER_SDR_VIDEO)
        }
        val codec = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_VIDEO_AVC)
        try {
            codec.configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            codec.start()
        } catch (t: Throwable) {
            codec.release()
            try {
                muxer.release()
            } catch (ignored: Throwable) {
            }
            output.delete()
            throw t
        }
        encoder = codec
    }

    fun encodeFrame(rgba: ByteArray) {
        check(!released) { "released" }
        require(rgba.size >= width * height * 4) { "frame is ${rgba.size} bytes" }
        val index = dequeueInput()
        val capacity = encoder.getInputBuffer(index)?.capacity() ?: 0
        val image = encoder.getInputImage(index)
        if (image != null) {
            writeImage(image, rgba)
        } else {
            // No flexible Image for this codec: semi-planar NV12, the common layout behind YUV420Flexible.
            val buffer = encoder.getInputBuffer(index) ?: throw IllegalStateException("no input buffer")
            writeNv12(buffer, rgba)
        }
        val yuvSize = width * height * 3 / 2
        val size = if (capacity > 0) minOf(capacity, yuvSize) else yuvSize
        encoder.queueInputBuffer(index, 0, size, framesQueued * 1_000_000L / fps, 0)
        framesQueued++
        drain(false)
    }

    /** Returns the MP4 path. */
    fun finish(): String {
        check(!released) { "released" }
        if (framesQueued == 0L) throw EmptyRecordingException()
        val index = dequeueInput()
        encoder.queueInputBuffer(index, 0, 0, framesQueued * 1_000_000L / fps, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
        drain(true)
        if (!muxerStarted) throw EmptyRecordingException()
        writeAudioUpTo(Long.MAX_VALUE)
        releaseCodec()
        muxer.stop()
        muxer.release()
        released = true
        return output.path
    }

    fun cancel() {
        if (!released) {
            released = true
            releaseCodec()
            try {
                if (muxerStarted) muxer.stop()
            } catch (ignored: Throwable) {
            }
            try {
                muxer.release()
            } catch (ignored: Throwable) {
            }
        }
        output.delete()
    }

    private var codecReleased = false

    private fun releaseCodec() {
        if (codecReleased) return
        codecReleased = true
        try {
            encoder.stop()
        } catch (ignored: Throwable) {
        }
        try {
            encoder.release()
        } catch (ignored: Throwable) {
        }
    }

    private fun dequeueInput(): Int {
        repeat(500) { // about 5 s
            val index = encoder.dequeueInputBuffer(TIMEOUT_US)
            if (index >= 0) return index
            drain(false)
        }
        throw IllegalStateException("encoder input timeout")
    }

    private fun drain(endOfStream: Boolean) {
        var idle = 0
        while (true) {
            val index = encoder.dequeueOutputBuffer(info, if (endOfStream) TIMEOUT_US else 0L)
            if (index == MediaCodec.INFO_TRY_AGAIN_LATER) {
                if (!endOfStream) return
                if (++idle > 1000) throw IllegalStateException("encoder drain timeout") // about 10 s
            } else if (index == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                check(!muxerStarted) { "format changed twice" }
                videoTrack = muxer.addTrack(encoder.outputFormat)
                audio?.let { audioTrack = muxer.addTrack(it.format) }
                muxer.start()
                muxerStarted = true
            } else if (index >= 0) {
                idle = 0
                val buffer = encoder.getOutputBuffer(index)
                val isConfig = info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG != 0
                if (!isConfig && info.size > 0 && buffer != null) {
                    check(muxerStarted) { "muxer not started" }
                    buffer.position(info.offset)
                    buffer.limit(info.offset + info.size)
                    val pts = info.presentationTimeUs
                    muxer.writeSampleData(videoTrack, buffer, info)
                    writeAudioUpTo(pts)
                }
                val eos = info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0
                encoder.releaseOutputBuffer(index, false)
                if (eos) return
            }
            // Other negative values (the deprecated INFO_OUTPUT_BUFFERS_CHANGED): poll again.
        }
    }

    private fun writeAudioUpTo(ptsUs: Long) {
        val track = audio ?: return
        if (audioTrack < 0 || !muxerStarted) return
        while (audioCursor < track.samples.size && track.samples[audioCursor].presentationTimeUs <= ptsUs) {
            val sample = track.samples[audioCursor++]
            audioInfo.set(0, sample.data.size, sample.presentationTimeUs, MediaCodec.BUFFER_FLAG_KEY_FRAME)
            muxer.writeSampleData(audioTrack, ByteBuffer.wrap(sample.data), audioInfo)
        }
    }

    // RGBA (straight, opaque) to BT.709 limited-range YUV.
    private fun luma(r: Int, g: Int, b: Int): Byte = (((47 * r + 157 * g + 16 * b + 128) shr 8) + 16).toByte()
    private fun cb(r: Int, g: Int, b: Int): Byte = (((-26 * r - 87 * g + 112 * b + 128) shr 8) + 128).coerceIn(0, 255).toByte()
    private fun cr(r: Int, g: Int, b: Int): Byte = (((112 * r - 102 * g - 10 * b + 128) shr 8) + 128).coerceIn(0, 255).toByte()

    private fun writeImage(image: android.media.Image, rgba: ByteArray) {
        val planes = image.planes
        val yPlane = planes[0]
        val uPlane = planes[1]
        val vPlane = planes[2]
        val yBuf = yPlane.buffer
        val yRowStride = yPlane.rowStride
        val yPixelStride = yPlane.pixelStride
        for (y in 0 until height) {
            val src = y * width * 4
            val rowStart = y * yRowStride
            if (yPixelStride == 1) {
                for (x in 0 until width) {
                    val i = src + x * 4
                    yRow[x] = luma(rgba[i].toInt() and 0xFF, rgba[i + 1].toInt() and 0xFF, rgba[i + 2].toInt() and 0xFF)
                }
                yBuf.position(rowStart)
                yBuf.put(yRow, 0, width)
            } else {
                for (x in 0 until width) {
                    val i = src + x * 4
                    yBuf.put(rowStart + x * yPixelStride, luma(rgba[i].toInt() and 0xFF, rgba[i + 1].toInt() and 0xFF, rgba[i + 2].toInt() and 0xFF))
                }
            }
        }
        val uBuf = uPlane.buffer
        val vBuf = vPlane.buffer
        val uRowStride = uPlane.rowStride
        val vRowStride = vPlane.rowStride
        val uPixelStride = uPlane.pixelStride
        val vPixelStride = vPlane.pixelStride
        for (cy in 0 until height / 2) {
            for (cx in 0 until width / 2) {
                val (r, g, b) = average(rgba, cx * 2, cy * 2)
                uBuf.put(cy * uRowStride + cx * uPixelStride, cb(r, g, b))
                vBuf.put(cy * vRowStride + cx * vPixelStride, cr(r, g, b))
            }
        }
    }

    private fun writeNv12(buffer: ByteBuffer, rgba: ByteArray) {
        buffer.clear()
        val ySize = width * height
        require(buffer.capacity() >= ySize * 3 / 2) { "input buffer ${buffer.capacity()}" }
        for (y in 0 until height) {
            for (x in 0 until width) {
                val i = (y * width + x) * 4
                buffer.put(y * width + x, luma(rgba[i].toInt() and 0xFF, rgba[i + 1].toInt() and 0xFF, rgba[i + 2].toInt() and 0xFF))
            }
        }
        for (cy in 0 until height / 2) {
            for (cx in 0 until width / 2) {
                val (r, g, b) = average(rgba, cx * 2, cy * 2)
                val at = ySize + cy * width + cx * 2
                buffer.put(at, cb(r, g, b))
                buffer.put(at + 1, cr(r, g, b))
            }
        }
    }

    /** Mean RGB of the 2x2 block whose top-left pixel is (x, y). */
    private fun average(rgba: ByteArray, x: Int, y: Int): Triple<Int, Int, Int> {
        val a = (y * width + x) * 4
        val b = a + 4
        val c = a + width * 4
        val d = c + 4
        val r = ((rgba[a].toInt() and 0xFF) + (rgba[b].toInt() and 0xFF) + (rgba[c].toInt() and 0xFF) + (rgba[d].toInt() and 0xFF) + 2) shr 2
        val g = ((rgba[a + 1].toInt() and 0xFF) + (rgba[b + 1].toInt() and 0xFF) + (rgba[c + 1].toInt() and 0xFF) + (rgba[d + 1].toInt() and 0xFF) + 2) shr 2
        val bl = ((rgba[a + 2].toInt() and 0xFF) + (rgba[b + 2].toInt() and 0xFF) + (rgba[c + 2].toInt() and 0xFF) + (rgba[d + 2].toInt() and 0xFF) + 2) shr 2
        return Triple(r, g, bl)
    }

    private companion object {
        const val TIMEOUT_US = 10_000L
        const val VIDEO_BIT_RATE = 5_000_000
        const val AUDIO_BIT_RATE = 128_000

        /** mp3 (or any extractor-readable audio) -> 16-bit PCM -> fade + cut -> AAC LC samples. */
        fun encodeAudio(path: String, fadeStart: Double, duration: Double): EncodedAudio? {
            val decoded = decodePcm(path, duration) ?: return null
            val (pcm, sampleRate, channels) = decoded
            val frameBytes = 2 * channels
            val totalFrames = minOf(pcm.size / frameBytes, (duration * sampleRate).toInt())
            if (totalFrames <= 0) return null
            applyFade(pcm, totalFrames, channels, sampleRate, fadeStart, duration)
            return encodeAac(pcm, totalFrames * frameBytes, sampleRate, channels)
        }

        private fun decodePcm(path: String, duration: Double): Triple<ByteArray, Int, Int>? {
            val extractor = MediaExtractor()
            var decoder: MediaCodec? = null
            try {
                extractor.setDataSource(path)
                var trackIndex = -1
                for (i in 0 until extractor.trackCount) {
                    val mime = extractor.getTrackFormat(i).getString(MediaFormat.KEY_MIME) ?: continue
                    if (mime.startsWith("audio/")) {
                        trackIndex = i
                        break
                    }
                }
                if (trackIndex < 0) return null
                extractor.selectTrack(trackIndex)
                val inputFormat = extractor.getTrackFormat(trackIndex)
                val mime = inputFormat.getString(MediaFormat.KEY_MIME) ?: return null
                var sampleRate = inputFormat.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                var channels = inputFormat.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                val codec = MediaCodec.createDecoderByType(mime)
                decoder = codec
                codec.configure(inputFormat, null, null, 0)
                codec.start()
                val stopAtUs = ((duration + 0.5) * 1_000_000).toLong()
                val out = ByteArrayOutputStream()
                val info = MediaCodec.BufferInfo()
                var inputDone = false
                var idle = 0
                while (true) {
                    if (!inputDone) {
                        val inIndex = codec.dequeueInputBuffer(TIMEOUT_US)
                        if (inIndex >= 0) {
                            val buffer = codec.getInputBuffer(inIndex) ?: throw IllegalStateException("decoder input")
                            val size = extractor.readSampleData(buffer, 0)
                            val time = extractor.sampleTime
                            if (size < 0 || time > stopAtUs) {
                                codec.queueInputBuffer(inIndex, 0, 0, 0L, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                                inputDone = true
                            } else {
                                codec.queueInputBuffer(inIndex, 0, size, time, 0)
                                extractor.advance()
                            }
                        }
                    }
                    val outIndex = codec.dequeueOutputBuffer(info, TIMEOUT_US)
                    if (outIndex == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                        val format = codec.outputFormat
                        sampleRate = format.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                        channels = format.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                        if (format.containsKey(MediaFormat.KEY_PCM_ENCODING) &&
                            format.getInteger(MediaFormat.KEY_PCM_ENCODING) != android.media.AudioFormat.ENCODING_PCM_16BIT
                        ) {
                            return null
                        }
                    } else if (outIndex >= 0) {
                        idle = 0
                        val buffer = codec.getOutputBuffer(outIndex)
                        if (buffer != null && info.size > 0) {
                            val chunk = ByteArray(info.size)
                            buffer.position(info.offset)
                            buffer.get(chunk, 0, info.size)
                            out.write(chunk)
                        }
                        val eos = info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0
                        codec.releaseOutputBuffer(outIndex, false)
                        if (eos) break
                    } else if (++idle > 1000) {
                        throw IllegalStateException("decoder timeout")
                    }
                }
                if (channels !in 1..2 || sampleRate <= 0) return null
                return Triple(out.toByteArray(), sampleRate, channels)
            } finally {
                try {
                    decoder?.stop()
                } catch (ignored: Throwable) {
                }
                try {
                    decoder?.release()
                } catch (ignored: Throwable) {
                }
                extractor.release()
            }
        }

        /** Linear gain 1 -> 0 from [fadeStart] to [duration] (seconds), on interleaved 16-bit little-endian PCM. */
        private fun applyFade(pcm: ByteArray, frames: Int, channels: Int, sampleRate: Int, fadeStart: Double, duration: Double) {
            val shorts = ByteBuffer.wrap(pcm).order(ByteOrder.LITTLE_ENDIAN).asShortBuffer()
            val span = duration - fadeStart
            val first = maxOf(0, (fadeStart * sampleRate).toInt())
            for (frame in first until frames) {
                val t = frame.toDouble() / sampleRate
                val gain = if (span <= 0) 0.0 else (1.0 - (t - fadeStart) / span).coerceIn(0.0, 1.0)
                for (ch in 0 until channels) {
                    val at = frame * channels + ch
                    shorts.put(at, (shorts.get(at) * gain).toInt().toShort())
                }
            }
        }

        private fun encodeAac(pcm: ByteArray, length: Int, sampleRate: Int, channels: Int): EncodedAudio? {
            val format = MediaFormat.createAudioFormat(MediaFormat.MIMETYPE_AUDIO_AAC, sampleRate, channels).apply {
                setInteger(MediaFormat.KEY_AAC_PROFILE, MediaCodecInfo.CodecProfileLevel.AACObjectLC)
                setInteger(MediaFormat.KEY_BIT_RATE, AUDIO_BIT_RATE)
                setInteger(MediaFormat.KEY_MAX_INPUT_SIZE, 16 * 1024)
            }
            val codec = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_AUDIO_AAC)
            try {
                codec.configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
                codec.start()
                val frameBytes = 2 * channels
                val samples = ArrayList<EncodedSample>()
                var outputFormat: MediaFormat? = null
                val info = MediaCodec.BufferInfo()
                var offset = 0
                var inputDone = false
                var idle = 0
                while (true) {
                    if (!inputDone) {
                        val inIndex = codec.dequeueInputBuffer(TIMEOUT_US)
                        if (inIndex >= 0) {
                            val buffer = codec.getInputBuffer(inIndex) ?: throw IllegalStateException("encoder input")
                            buffer.clear()
                            val pts = (offset / frameBytes).toLong() * 1_000_000L / sampleRate
                            val count = minOf(buffer.remaining(), length - offset) / frameBytes * frameBytes
                            if (count <= 0) {
                                codec.queueInputBuffer(inIndex, 0, 0, pts, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                                inputDone = true
                            } else {
                                buffer.put(pcm, offset, count)
                                codec.queueInputBuffer(inIndex, 0, count, pts, 0)
                                offset += count
                            }
                        }
                    }
                    val outIndex = codec.dequeueOutputBuffer(info, TIMEOUT_US)
                    if (outIndex == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                        outputFormat = codec.outputFormat
                    } else if (outIndex >= 0) {
                        idle = 0
                        val buffer = codec.getOutputBuffer(outIndex)
                        val isConfig = info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG != 0
                        if (!isConfig && buffer != null && info.size > 0) {
                            val data = ByteArray(info.size)
                            buffer.position(info.offset)
                            buffer.get(data, 0, info.size)
                            samples.add(EncodedSample(data, info.presentationTimeUs))
                        }
                        val eos = info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0
                        codec.releaseOutputBuffer(outIndex, false)
                        if (eos) break
                    } else if (++idle > 1000) {
                        throw IllegalStateException("aac timeout")
                    }
                }
                val format2 = outputFormat ?: return null
                if (samples.isEmpty()) return null
                return EncodedAudio(format2, samples)
            } finally {
                try {
                    codec.stop()
                } catch (ignored: Throwable) {
                }
                codec.release()
            }
        }
    }
}
