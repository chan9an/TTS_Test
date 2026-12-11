package dev.local.tts

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.DocumentsContract
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

/**
 * The `tts/model_import` channel. Lets the user pick the Kokoro folder with
 * the Storage Access Framework, then copies the requested files into
 * app-internal storage. Needs no storage permission on any Android version.
 *
 * A typed path such as `/storage/emulated/0/My github/kokoro-multi-lang-v1_0`
 * opens the picker already inside that folder, so one tap confirms it.
 * Reading the path directly would need the "All files access" permission.
 *
 * Files are copied into a staging folder first and moved into place only
 * when every copy has finished, so a cancelled or failed import never leaves
 * a truncated model file behind.
 */
class ModelImportChannel(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private var channel: MethodChannel? = null
    private var pending: Pending? = null

    private class Pending(val dest: File, val names: List<String>, val result: MethodChannel.Result)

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
            names = call.argument<List<String>>("names")!!,
            result = result,
        )
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE)
        val startPath = call.argument<String>("startPath")
        if (startPath != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            initialUri(startPath)?.let { intent.putExtra(DocumentsContract.EXTRA_INITIAL_URI, it) }
        }
        activity.startActivityForResult(intent, REQUEST_CODE)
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
                val copied = copyFiles(tree, request.dest, request.names)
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

    /**
     * Maps `/storage/emulated/0/<rel>` to the external-storage provider's
     * `primary:<rel>` document, and `/storage/<VOLUME-ID>/<rel>` (SD card) to
     * `<VOLUME-ID>:<rel>`.
     */
    private fun initialUri(path: String): Uri? {
        val clean = path.trim().trimEnd('/')
        val primary = Regex("^(?:/storage/emulated/0|/storage/self/primary|/sdcard)(?:/(.*))?$").find(clean)
        val sdCard = Regex("^/storage/([0-9A-Fa-f]{4}-[0-9A-Fa-f]{4})(?:/(.*))?$").find(clean)
        val docId = when {
            primary != null -> "primary:" + primary.groupValues[1]
            sdCard != null -> sdCard.groupValues[1] + ":" + sdCard.groupValues[2]
            else -> return null
        }
        return DocumentsContract.buildDocumentUri(EXTERNAL_STORAGE_AUTHORITY, docId)
    }

    /** Copies the files named [names] found directly in [tree] into [dest]. Returns the names copied. */
    private fun copyFiles(tree: Uri, dest: File, names: List<String>): List<String> {
        val staging = File(dest.parentFile, dest.name + ".import")
        staging.deleteRecursively()
        staging.mkdirs()
        try {
            val found = children(tree).filter { it.second in names }
            for ((documentId, name) in found) {
                val uri = DocumentsContract.buildDocumentUriUsingTree(tree, documentId)
                val input = activity.contentResolver.openInputStream(uri) ?: error("Could not open $name")
                input.use { source -> File(staging, name).outputStream().use { source.copyTo(it, BUFFER_BYTES) } }
            }
            dest.mkdirs()
            for ((_, name) in found) {
                val target = File(dest, name)
                target.delete()
                if (!File(staging, name).renameTo(target)) error("Could not move $name into place")
            }
            return found.map { it.second }
        } finally {
            staging.deleteRecursively()
        }
    }

    /** (documentId, displayName) of every regular file directly inside [tree]. */
    private fun children(tree: Uri): List<Pair<String, String>> {
        val uri = DocumentsContract.buildChildDocumentsUriUsingTree(tree, DocumentsContract.getTreeDocumentId(tree))
        val columns = arrayOf(
            DocumentsContract.Document.COLUMN_DOCUMENT_ID,
            DocumentsContract.Document.COLUMN_DISPLAY_NAME,
            DocumentsContract.Document.COLUMN_MIME_TYPE,
        )
        val out = mutableListOf<Pair<String, String>>()
        activity.contentResolver.query(uri, columns, null, null, null)?.use { c ->
            while (c.moveToNext()) {
                if (c.getString(2) != DocumentsContract.Document.MIME_TYPE_DIR) out += c.getString(0) to c.getString(1)
            }
        }
        return out
    }

    private companion object {
        const val REQUEST_CODE = 0x6b6f
        const val BUFFER_BYTES = 1 shl 20
        const val EXTERNAL_STORAGE_AUTHORITY = "com.android.externalstorage.documents"
    }
}
