package pl.piotrsmola.explain_my_code

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.DocumentsContract
import android.provider.OpenableColumns
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * Writes a text file to a location the user picks with the system file
 * picker. No storage permission is needed and nothing else is read.
 *
 * While the picker is open the text is also kept in a private cache file.
 * Android may end the app process in the meantime: the recreated activity
 * then receives the picked location, finishes the write from that file and
 * keeps the outcome until Dart asks for it with [takeInterrupted].
 */
class DocumentSaver(private val activity: Activity) {
    private var pending: Pending? = null
    private val main = Handler(Looper.getMainLooper())

    /** A save from before the activity was recreated waits for its result. */
    private var restored = false

    /** Such a save is being written. */
    private var finishing = false

    /** Outcome of such a save that Dart has not asked for yet. */
    private var outcome: String? = null
    private val outcomeWaiters = mutableListOf<MethodChannel.Result>()

    private class Pending(val text: String, val result: MethodChannel.Result)

    private val pendingFile: File
        get() = File(activity.cacheDir, PENDING_FILE)

    fun save(name: String?, mime: String?, text: String?, result: MethodChannel.Result) {
        if (name.isNullOrBlank() || mime.isNullOrBlank() || text == null) {
            result.error("bad_args", "name, mime and text are required", null)
            return
        }
        if (pending != null || restored || finishing) {
            result.error("busy", "another file is being saved", null)
            return
        }
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType(mime)
            .putExtra(Intent.EXTRA_TITLE, name)
        val request = Pending(text, result)
        pending = request
        Thread {
            try {
                pendingFile.writeText(text, Charsets.UTF_8)
            } catch (_: Exception) {
                // The save still works unless the process ends meanwhile.
            }
            main.post { launch(intent, request) }
        }.start()
    }

    private fun launch(intent: Intent, request: Pending) {
        if (pending !== request) return
        try {
            activity.startActivityForResult(intent, REQUEST_CODE)
        } catch (_: ActivityNotFoundException) {
            pending = null
            discardPendingFile()
            request.result.error("no_picker", "no file picker available", null)
        }
    }

    /** Called from onCreate: notes a save left open by the previous activity. */
    fun restore(savedInstanceState: Bundle?) {
        if (savedInstanceState?.getBoolean(STATE_PENDING) == true) {
            restored = true
        } else if (savedInstanceState == null) {
            // A fresh start: a copy left by an earlier process is not needed.
            discardPendingFile()
        }
    }

    fun onSaveInstanceState(outState: Bundle) {
        if (pending != null || restored) outState.putBoolean(STATE_PENDING, true)
    }

    /** Results arrive before onResume, so a restored save without one ended. */
    fun onResume() {
        if (!restored) return
        restored = false
        discardPendingFile()
        resolve(null)
    }

    /** Returns true when the result belonged to this saver. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST_CODE) return false
        val uri: Uri? = if (resultCode == Activity.RESULT_OK) data?.data else null
        val p = pending
        if (p != null) {
            pending = null
            discardPendingFile()
            if (uri == null) {
                p.result.success(false)
            } else {
                write(uri, { p.text }) { failure ->
                    if (failure == null) {
                        p.result.success(true)
                    } else {
                        p.result.error("write_failed", failure.javaClass.simpleName, null)
                    }
                }
            }
            return true
        }
        // The activity was recreated while the picker was open, so nobody in
        // Dart waits for this result: the text comes from the cache file and
        // the outcome is kept for takeInterrupted.
        restored = false
        if (uri == null) {
            discardPendingFile()
            resolve(null)
            return true
        }
        finishing = true
        write(uri, { pendingFile.readText(Charsets.UTF_8) }) { failure ->
            discardPendingFile()
            finishing = false
            resolve(if (failure == null) "saved" else "failed")
        }
        return true
    }

    /**
     * Answers "saved" or "failed" once for a save finished after the activity
     * was recreated, otherwise null. Waits while such a save is written.
     */
    fun takeInterrupted(result: MethodChannel.Result) {
        if (restored || finishing) {
            outcomeWaiters.add(result)
            return
        }
        result.success(outcome)
        outcome = null
    }

    private fun resolve(value: String?) {
        if (outcomeWaiters.isEmpty()) {
            outcome = value
            return
        }
        outcomeWaiters.forEach { it.success(value) }
        outcomeWaiters.clear()
        outcome = null
    }

    /**
     * Writes the text from [text] to [uri] on a background thread, then calls
     * [done] on the main thread with null or the failure. A document that a
     * failed write left empty is removed.
     */
    private fun write(uri: Uri, text: () -> String, done: (Exception?) -> Unit) {
        Thread {
            val failure = try {
                val content = text()
                val stream = activity.contentResolver.openOutputStream(uri, "wt")
                    ?: throw IllegalStateException("cannot open file")
                stream.use { it.write(content.toByteArray(Charsets.UTF_8)) }
                null
            } catch (e: Exception) {
                deleteIfEmpty(uri)
                e
            }
            main.post { done(failure) }
        }.start()
    }

    private fun deleteIfEmpty(uri: Uri) {
        try {
            val size = activity.contentResolver
                .query(uri, arrayOf(OpenableColumns.SIZE), null, null, null)
                ?.use { c -> if (c.moveToFirst() && !c.isNull(0)) c.getLong(0) else null }
            if (size == 0L) DocumentsContract.deleteDocument(activity.contentResolver, uri)
        } catch (_: Exception) {
            // Not every provider allows this; the empty file then stays.
        }
    }

    private fun discardPendingFile() {
        pendingFile.delete()
    }

    companion object {
        private const val REQUEST_CODE = 4108
        private const val STATE_PENDING = "explain_my_code.document_pending"
        private const val PENDING_FILE = "pending_document.txt"
    }
}
