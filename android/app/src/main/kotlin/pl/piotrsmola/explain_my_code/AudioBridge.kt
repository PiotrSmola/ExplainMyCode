package pl.piotrsmola.explain_my_code

import android.Manifest
import android.app.Activity
import android.content.pm.PackageManager
import android.media.MediaPlayer
import android.media.MediaRecorder
import android.os.Build
import android.os.StatFs
import android.os.SystemClock
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * Records spoken answers with the platform MediaRecorder and plays them back.
 * Files stay in the app's private storage; nothing is uploaded or transcribed.
 */
class AudioBridge(private val activity: Activity, messenger: BinaryMessenger) :
    MethodChannel.MethodCallHandler {

    private val channel = MethodChannel(messenger, "explain_my_code/audio")
    private var recorder: MediaRecorder? = null
    private var player: MediaPlayer? = null
    private var startedAt = 0L
    private var maxMs = MAX_MS
    private var pendingPermission: MethodChannel.Result? = null

    init {
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "hasPermission" -> result.success(granted())
            "requestPermission" -> requestPermission(result)
            "start" -> start(call.argument<String>("path"), call.argument<Int>("maxMs"), result)
            "stop" -> result.success(stop())
            "cancel" -> {
                cancel()
                result.success(null)
            }
            "play" -> play(call.argument<String>("path"), result)
            "stopPlayback" -> {
                stopPlayback()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun granted() =
        activity.checkSelfPermission(Manifest.permission.RECORD_AUDIO) ==
            PackageManager.PERMISSION_GRANTED

    private fun requestPermission(result: MethodChannel.Result) {
        if (granted()) {
            result.success(true)
            return
        }
        if (pendingPermission != null) {
            result.error("busy", "A permission request is already open", null)
            return
        }
        pendingPermission = result
        activity.requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), REQUEST_CODE)
    }

    /** Called from the activity. Returns true when the request was ours. */
    fun onPermissionResult(requestCode: Int, grantResults: IntArray): Boolean {
        if (requestCode != REQUEST_CODE) return false
        pendingPermission?.success(
            grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED,
        )
        pendingPermission = null
        return true
    }

    private fun insideAppStorage(path: String): Boolean {
        val base = File(activity.applicationInfo.dataDir).canonicalPath
        return File(path).canonicalPath.startsWith("$base/")
    }

    private fun start(path: String?, requestedMax: Int?, result: MethodChannel.Result) {
        if (path == null || !insideAppStorage(path)) {
            result.error("badPath", "Recordings must stay in app storage", null)
            return
        }
        if (!granted()) {
            result.error("permission", "Microphone permission is missing", null)
            return
        }
        val file = File(path)
        file.parentFile?.mkdirs()
        if (StatFs(file.parentFile!!.path).availableBytes < MIN_FREE_BYTES) {
            result.error("noSpace", "Not enough free space", null)
            return
        }
        stopPlayback()
        cancel()
        maxMs = (requestedMax ?: MAX_MS).coerceIn(1000, MAX_MS)
        val r = if (Build.VERSION.SDK_INT >= 31) MediaRecorder(activity) else legacyRecorder()
        try {
            r.setAudioSource(MediaRecorder.AudioSource.MIC)
            r.setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
            r.setAudioEncoder(MediaRecorder.AudioEncoder.AAC)
            r.setAudioChannels(1)
            r.setAudioSamplingRate(44100)
            r.setAudioEncodingBitRate(64000)
            r.setMaxDuration(maxMs)
            r.setOutputFile(file.path)
            r.setOnInfoListener { _, what, _ ->
                if (what == MediaRecorder.MEDIA_RECORDER_INFO_MAX_DURATION_REACHED) {
                    finishAtLimit()
                }
            }
            r.prepare()
            r.start()
        } catch (e: Exception) {
            r.release()
            file.delete()
            result.error("failed", "The microphone could not start", null)
            return
        }
        recorder = r
        startedAt = SystemClock.elapsedRealtime()
        result.success(null)
    }

    @Suppress("DEPRECATION")
    private fun legacyRecorder() = MediaRecorder()

    /** Stops recording. Returns the duration, or null for an empty result. */
    private fun stop(): Int? {
        val r = recorder ?: return null
        recorder = null
        val duration = (SystemClock.elapsedRealtime() - startedAt).toInt()
        return try {
            r.stop()
            duration
        } catch (e: RuntimeException) {
            // Thrown when nothing usable was recorded.
            null
        } finally {
            r.release()
        }
    }

    private fun finishAtLimit() {
        val r = recorder ?: return
        recorder = null
        try {
            r.stop()
        } catch (_: RuntimeException) {
            // The recorder may already have stopped itself at the limit.
        }
        r.release()
        channel.invokeMethod("maxDurationReached", maxMs)
    }

    private fun cancel() {
        val r = recorder ?: return
        recorder = null
        try {
            r.stop()
        } catch (_: RuntimeException) {
        }
        r.release()
    }

    private fun play(path: String?, result: MethodChannel.Result) {
        if (path == null || !insideAppStorage(path) || !File(path).exists()) {
            result.error("badPath", "Recording not found", null)
            return
        }
        stopPlayback()
        val p = MediaPlayer()
        try {
            p.setDataSource(path)
            p.setOnCompletionListener {
                stopPlayback()
                channel.invokeMethod("playbackComplete", null)
            }
            p.prepare()
            p.start()
        } catch (e: Exception) {
            p.release()
            result.error("failed", "The recording could not be played", null)
            return
        }
        player = p
        result.success(null)
    }

    private fun stopPlayback() {
        player?.let {
            try {
                it.stop()
            } catch (_: IllegalStateException) {
            }
            it.release()
        }
        player = null
    }

    /** Recording happens only while the app is visible. */
    fun onPause() {
        stopPlayback()
        if (recorder != null) {
            val duration = stop()
            channel.invokeMethod("interrupted", duration)
        }
    }

    companion object {
        private const val REQUEST_CODE = 4107
        private const val MAX_MS = 90_000
        private const val MIN_FREE_BYTES = 5L * 1024 * 1024
    }
}
