package pl.piotrsmola.explain_my_code

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.MethodChannel

/**
 * Writes a text file to a location the user picks with the system file
 * picker. No storage permission is needed and nothing else is read.
 */
class DocumentSaver(private val activity: Activity) {
    private var pending: Pending? = null
    private val main = Handler(Looper.getMainLooper())

    private class Pending(val text: String, val result: MethodChannel.Result)

    fun save(name: String?, mime: String?, text: String?, result: MethodChannel.Result) {
        if (name.isNullOrBlank() || mime.isNullOrBlank() || text == null) {
            result.error("bad_args", "name, mime and text are required", null)
            return
        }
        if (pending != null) {
            result.error("busy", "another file is being saved", null)
            return
        }
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType(mime)
            .putExtra(Intent.EXTRA_TITLE, name)
        try {
            pending = Pending(text, result)
            activity.startActivityForResult(intent, REQUEST_CODE)
        } catch (_: ActivityNotFoundException) {
            pending = null
            result.error("no_picker", "no file picker available", null)
        }
    }

    /** Returns true when the result belonged to this saver. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST_CODE) return false
        val p = pending ?: return true
        pending = null
        val uri: Uri? = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            p.result.success(false)
            return true
        }
        Thread {
            try {
                val stream = activity.contentResolver.openOutputStream(uri, "wt")
                    ?: throw IllegalStateException("cannot open file")
                stream.use { it.write(p.text.toByteArray(Charsets.UTF_8)) }
                main.post { p.result.success(true) }
            } catch (e: Exception) {
                main.post { p.result.error("write_failed", e.javaClass.simpleName, null) }
            }
        }.start()
        return true
    }

    companion object {
        private const val REQUEST_CODE = 4108
    }
}
