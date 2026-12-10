package dev.local.tts

import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaFormat
import android.media.MediaMuxer
import java.io.File

/** Encodes raw little-endian mono PCM16 to AAC-LC in an MP4 (.m4a) container. */
object M4aEncoder {
    private const val BIT_RATE = 64_000
    private const val TIMEOUT_US = 10_000L

    /** Writes to a temporary file and renames it, so a partial file never looks cached. */
    fun encodePcm16Mono(pcm: File, sampleRate: Int, out: File) {
        val tmp = File(out.path + ".tmp")
        val format = MediaFormat.createAudioFormat(MediaFormat.MIMETYPE_AUDIO_AAC, sampleRate, 1).apply {
            setInteger(MediaFormat.KEY_AAC_PROFILE, MediaCodecInfo.CodecProfileLevel.AACObjectLC)
            setInteger(MediaFormat.KEY_BIT_RATE, BIT_RATE)
            setInteger(MediaFormat.KEY_MAX_INPUT_SIZE, 16 * 1024)
        }
        val codec = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_AUDIO_AAC)
        val muxer = MediaMuxer(tmp.path, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
        try {
            codec.configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            codec.start()
            drain(codec, muxer, pcm, sampleRate)
            muxer.stop()
        } finally {
            runCatching { codec.stop() }
            codec.release()
            runCatching { muxer.release() }
        }
        if (!tmp.renameTo(out)) {
            tmp.delete()
            error("Could not move encoded audio to ${out.path}")
        }
    }

    private fun drain(codec: MediaCodec, muxer: MediaMuxer, pcm: File, sampleRate: Int) {
        val info = MediaCodec.BufferInfo()
        val bytesPerSecond = sampleRate * 2L
        val chunk = ByteArray(8 * 1024)
        var track = -1
        var bytesQueued = 0L
        var inputDone = false
        pcm.inputStream().buffered().use { input ->
            while (true) {
                if (!inputDone) {
                    val inIndex = codec.dequeueInputBuffer(TIMEOUT_US)
                    if (inIndex >= 0) {
                        val buffer = codec.getInputBuffer(inIndex)!!
                        buffer.clear()
                        val read = input.read(chunk, 0, minOf(chunk.size, buffer.remaining()) and 1.inv())
                        val ptsUs = bytesQueued * 1_000_000L / bytesPerSecond
                        if (read <= 0) {
                            codec.queueInputBuffer(inIndex, 0, 0, ptsUs, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                            inputDone = true
                        } else {
                            buffer.put(chunk, 0, read)
                            codec.queueInputBuffer(inIndex, 0, read, ptsUs, 0)
                            bytesQueued += read
                        }
                    }
                }
                val outIndex = codec.dequeueOutputBuffer(info, TIMEOUT_US)
                when {
                    outIndex == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> {
                        track = muxer.addTrack(codec.outputFormat)
                        muxer.start()
                    }
                    outIndex >= 0 -> {
                        val encoded = codec.getOutputBuffer(outIndex)!!
                        val isConfig = info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG != 0
                        if (!isConfig && info.size > 0 && track >= 0) {
                            encoded.position(info.offset)
                            encoded.limit(info.offset + info.size)
                            muxer.writeSampleData(track, encoded, info)
                        }
                        codec.releaseOutputBuffer(outIndex, false)
                        if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) return
                    }
                }
            }
        }
    }
}
