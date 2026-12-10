package dev.local.tts

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.DocumentsContract
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

/**
 * The `tts/model_import` channel. Lets the user pick the Kokoro folder (for
 * example `Download/kokoro-multi-lang-v1_0`) with the Storage Access
 * Framework, then copies the requested top-level entries into app-internal
 * storage. Needs no storage permission on any Android version.
 *
 * Entries are copied into a staging folder first and moved into place only
 * when every copy has finished, so a cancelled or failed import never leaves
 * a truncated model file that looks installed.
 */
class ModelImportChannel(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private var channel: MethodChannel? = null
    private var pending: Pending? = null

    private class Pending(val dest: File, val entries: List<String>, val result: MethodChannel.Result)

    fun register(messenger: BinaryMessenger) {
        channel = MethodChannel(messenger, "tts/model_import").also { it.setMethodCallHandler(this) }
    }

    fun unregister() {
        channel?.setMethodCallHandler(null)
        channel = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "importFolder") return result.notImplemented()
        if (pending != null) return result.error("BUSY", "An import is already running", null)
        pending = Pending(
            dest = File(call.argument<String>("dest")!!),
            entries = call.argument<List<String>>("entries")!!,
            result = result,
        )
        activity.startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT_TREE), REQUEST_CODE)
    }

    /** Returns true if the result belonged to this channel. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST_CODE) return false
        val request = pending ?: return true
        val tree = data?.data
        if (resultCode != Activity.RESULT_OK || tree == null) {
            pending = null
            request.result.success(null) // Cancelled.
            return true
        }
        worker.execute {
            try {
                val copied = copyEntries(tree, request.dest, request.entries)
                main.post {
                    pending = null
                    request.result.success(copied)
                }
            } catch (e: Exception) {
                main.post {
                    pending = null
                    request.result.error("IMPORT_FAILED", e.message, null)
                }
            }
        }
        return true
    }

    /** Copies the top-level [entries] found in [tree] into [dest]. Returns the names copied. */
    private fun copyEntries(tree: Uri, dest: File, entries: List<String>): List<String> {
        val staging = File(dest.parentFile, dest.name + ".import")
        staging.deleteRecursively()
        staging.mkdirs()
        try {
            val found = children(tree, DocumentsContract.getTreeDocumentId(tree)).filter { it.name in entries }
            for (child in found) copy(tree, child, File(staging, child.name))
            dest.mkdirs()
            for (child in found) {
                val target = File(dest, child.name)
                target.deleteRecursively()
                if (!File(staging, child.name).renameTo(target)) error("Could not move ${child.name} into place")
            }
            return found.map { it.name }
        } finally {
            staging.deleteRecursively()
        }
    }

    private class Child(val documentId: String, val name: String, val isDirectory: Boolean)

    private fun children(tree: Uri, parentId: String): List<Child> {
        val uri = DocumentsContract.buildChildDocumentsUriUsingTree(tree, parentId)
        val columns = arrayOf(
            DocumentsContract.Document.COLUMN_DOCUMENT_ID,
            DocumentsContract.Document.COLUMN_DISPLAY_NAME,
            DocumentsContract.Document.COLUMN_MIME_TYPE,
        )
        val out = mutableListOf<Child>()
        activity.contentResolver.query(uri, columns, null, null, null)?.use { c ->
            while (c.moveToNext()) {
                out += Child(
                    documentId = c.getString(0),
                    name = c.getString(1),
                    isDirectory = c.getString(2) == DocumentsContract.Document.MIME_TYPE_DIR,
                )
            }
        }
        return out
    }

    private fun copy(tree: Uri, child: Child, target: File) {
        if (child.isDirectory) {
            target.mkdirs()
            for (grandchild in children(tree, child.documentId)) {
                copy(tree, grandchild, File(target, grandchild.name))
            }
            return
        }
        val uri = DocumentsContract.buildDocumentUriUsingTree(tree, child.documentId)
        val input = activity.contentResolver.openInputStream(uri) ?: error("Could not open ${child.name}")
        input.use { source -> target.outputStream().use { source.copyTo(it, BUFFER_BYTES) } }
    }

    private companion object {
        const val REQUEST_CODE = 0x6b6f
        const val BUFFER_BYTES = 1 shl 20
    }
}
