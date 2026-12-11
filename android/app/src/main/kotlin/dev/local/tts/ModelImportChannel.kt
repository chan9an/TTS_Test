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
 * the Storage Access Framework, then copies the requested files and folders
 * (folders with everything inside them) into app-internal storage. Needs no
 * storage permission on any Android version.
 *
 * A typed path such as `/storage/emulated/0/My github/kokoro-multi-lang-v1_0`
 * opens the picker already inside that folder, so one tap confirms it.
 * Reading the path directly would need the "All files access" permission.
 *
 * `nativeLog` returns the app's own recent sherpa-onnx and crash log lines,
 * so a crash in the voice engine can be diagnosed on the phone.
 *
 * Everything is copied into a staging folder first and moved into place only
 * when every copy has finished, so a cancelled or failed import never leaves
 * a truncated model file or a half-copied folder behind.
 */
class ModelImportChannel(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private var channel: MethodChannel? = null
    private var pending: Pending? = null

    private class Pending(
        val dest: File,
        val names: List<String>,
        val folders: List<String>,
        val result: MethodChannel.Result,
    )

    private class Child(val documentId: String, val name: String, val isFolder: Boolean)

    fun register(messenger: BinaryMessenger) {
        channel = MethodChannel(messenger, "tts/model_import").also { it.setMethodCallHandler(this) }
    }

    fun unregister() {
        channel?.setMethodCallHandler(null)
        channel = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "importFolder" -> importFolder(call, result)
            "nativeLog" -> worker.execute {
                val log = runCatching { nativeLog() }.getOrElse { "Could not read the log: ${it.message}" }
                main.post { result.success(log) }
            }
            else -> result.notImplemented()
        }
    }

    private fun importFolder(call: MethodCall, result: MethodChannel.Result) {
        if (pending != null) return result.error("BUSY", "An import is already running", null)
        pending = Pending(
            dest = File(call.argument<String>("dest")!!),
            names = call.argument<List<String>>("names")!!,
            folders = call.argument<List<String>>("folders")!!,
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
                val copied = copy(tree, request.dest, request.names, request.folders)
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

    /**
     * Copies the files named [names] and the folders named [folders] (with
     * everything inside them) found directly in [tree] into [dest]. Returns
     * the names copied.
     */
    private fun copy(tree: Uri, dest: File, names: List<String>, folders: List<String>): List<String> {
        val staging = File(dest.parentFile, dest.name + ".import")
        staging.deleteRecursively()
        staging.mkdirs()
        try {
            val found = children(tree, DocumentsContract.getTreeDocumentId(tree)).filter {
                if (it.isFolder) it.name in folders else it.name in names
            }
            for (child in found) copyChild(tree, child, staging)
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

    private fun copyChild(tree: Uri, child: Child, into: File) {
        val target = File(into, child.name)
        if (child.isFolder) {
            target.mkdirs()
            for (grandchild in children(tree, child.documentId)) copyChild(tree, grandchild, target)
            return
        }
        val uri = DocumentsContract.buildDocumentUriUsingTree(tree, child.documentId)
        val input = activity.contentResolver.openInputStream(uri) ?: error("Could not open ${child.name}")
        input.use { source -> target.outputStream().use { source.copyTo(it, BUFFER_BYTES) } }
    }

    /** Every file and folder directly inside the document [parentId] of [tree]. */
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
                out += Child(c.getString(0), c.getString(1), c.getString(2) == DocumentsContract.Document.MIME_TYPE_DIR)
            }
        }
        return out
    }

    /**
     * The newest sherpa-onnx, native-crash and Java-crash lines from logcat.
     * An app may read its own UID's log without any permission, and logd
     * keeps lines from the process that just died, so this shows why the
     * engine killed the app without needing adb.
     */
    private fun nativeLog(): String {
        val process = ProcessBuilder(
            "logcat", "-d", "-v", "time", "-t", "4000",
            "sherpa-onnx:V", "libc:V", "DEBUG:V", "AndroidRuntime:V", "lowmemorykiller:V", "*:S",
        ).redirectErrorStream(true).start()
        val lines = process.inputStream.bufferedReader().use { it.readLines() }
        process.waitFor()
        return lines.filterNot { it.startsWith("---------") }.takeLast(LOG_LINES).joinToString("\n")
    }

    private companion object {
        const val LOG_LINES = 60
        const val REQUEST_CODE = 0x6b6f
        const val BUFFER_BYTES = 1 shl 20
        const val EXTERNAL_STORAGE_AUTHORITY = "com.android.externalstorage.documents"
    }
}
