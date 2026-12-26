package com.pocketr.app

import android.content.Intent
import android.graphics.Color
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.DocumentsContract
import android.provider.OpenableColumns
import android.webkit.MimeTypeMap
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsControllerCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val fileSaveExecutor = Executors.newSingleThreadExecutor()
    private var pendingFileSaveResult: MethodChannel.Result? = null
    private var pendingFileExtension: String? = null
    private var pendingFileBytes: ByteArray? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        WindowCompat.setDecorFitsSystemWindows(window, false)
        window.statusBarColor = Color.TRANSPARENT
        window.navigationBarColor = Color.TRANSPARENT
        window.navigationBarDividerColor = Color.TRANSPARENT
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            window.isStatusBarContrastEnforced = false
            window.isNavigationBarContrastEnforced = false
        }

        WindowInsetsControllerCompat(window, window.decorView).apply {
            isAppearanceLightStatusBars = true
            isAppearanceLightNavigationBars = true
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "pocketr/android_file_save",
        ).setMethodCallHandler { call, result ->
            if (call.method != "saveFile") {
                result.notImplemented()
                return@setMethodCallHandler
            }

            val fileName = call.argument<String>("fileName")
            val extension = call.argument<String>("extension")
            val bytes = call.argument<ByteArray>("bytes")
            if (fileName.isNullOrBlank() || extension.isNullOrBlank() ||
                extension.any { !it.isLetterOrDigit() } ||
                fileName.contains('/') ||
                fileName.contains('\\') ||
                bytes == null
            ) {
                result.error("invalid_save_request", "Nama atau isi berkas tidak valid.", null)
                return@setMethodCallHandler
            }
            if (pendingFileSaveResult != null) {
                result.error("save_in_progress", "Penyimpanan berkas lain sedang berjalan.", null)
                return@setMethodCallHandler
            }

            pendingFileSaveResult = result
            pendingFileExtension = extension
            pendingFileBytes = bytes

            val mimeType = MimeTypeMap.getSingleton()
                .getMimeTypeFromExtension(extension.lowercase()) ?: "*/*"
            val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = mimeType
                putExtra(Intent.EXTRA_TITLE, fileName)
            }
            try {
                startActivityForResult(intent, SAVE_FILE_REQUEST_CODE)
            } catch (error: Exception) {
                finishFileSaveWithError(result, error)
            }
        }
    }

        override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != SAVE_FILE_REQUEST_CODE) return

        val result = pendingFileSaveResult ?: return
        val fileUri = data?.data
        if (resultCode != RESULT_OK || fileUri == null) {
            finishFileSave(result, null)
            return
        }

        val extension = pendingFileExtension
        val bytes = pendingFileBytes
        if (extension == null || bytes == null) {
            finishFileSaveWithError(result, IllegalStateException("Data berkas tidak tersedia."))
            return
        }
        fileSaveExecutor.execute {
            try {
                // 1) Tulis isi berkas dulu ke URI aslinya
                val isDrive = fileUri.authority
                    ?.startsWith("com.google.android.apps.docs") == true
                val mode = if (isDrive) "w" else "wt"
                val output = contentResolver.openOutputStream(fileUri, mode)
                    ?: throw IllegalStateException("Berkas tidak bisa dibuka untuk ditulis.")
                output.use {
                    it.write(bytes)
                    it.flush()
                }

                // 2) Baru pastikan ekstensi
                val selectedName = queryDisplayName(fileUri)
                val fileName = ensureExtension(selectedName, extension)
                if (fileName != selectedName) {
                    DocumentsContract.renameDocument(
                        contentResolver,
                        fileUri,
                        fileName,
                    ) ?: throw IllegalStateException(
                        "Ekstensi berkas tidak dapat dipulihkan oleh file manager ini.",
                    )
                }
                finishFileSave(result, fileName)
            } catch (error: Exception) {
                finishFileSaveWithError(result, error)
            }
        }
    }

    private fun queryDisplayName(fileUri: Uri): String {
        val cursor = contentResolver.query(
            fileUri,
            arrayOf(OpenableColumns.DISPLAY_NAME),
            null,
            null,
            null,
        ) ?: throw IllegalStateException("Nama berkas yang dipilih tidak terbaca.")
        cursor.use {
            if (!cursor.moveToFirst()) {
                throw IllegalStateException("Nama berkas yang dipilih tidak tersedia.")
            }
            return cursor.getString(
                cursor.getColumnIndexOrThrow(OpenableColumns.DISPLAY_NAME),
            )
        }
    }

    private fun ensureExtension(fileName: String, extension: String): String {
        val suffix = ".$extension"
        if (fileName.endsWith(suffix, ignoreCase = true)) return fileName
        val extensionSeparator = fileName.lastIndexOf('.')
        val baseName = if (extensionSeparator > 0) {
            fileName.substring(0, extensionSeparator)
        } else {
            fileName
        }
        if (baseName.isBlank()) {
            throw IllegalArgumentException("Nama berkas tidak boleh kosong.")
        }
        return "$baseName$suffix"
    }

    private fun finishFileSave(result: MethodChannel.Result, value: String?) {
        runOnUiThread {
            if (pendingFileSaveResult !== result) return@runOnUiThread
            clearPendingFileSave()
            result.success(value)
        }
    }

    private fun finishFileSaveWithError(
        result: MethodChannel.Result,
        error: Exception,
    ) {
        runOnUiThread {
            if (pendingFileSaveResult !== result) return@runOnUiThread
            clearPendingFileSave()
            result.error(
                "file_save_failed",
                error.message ?: "Gagal menyimpan berkas.",
                null,
            )
        }
    }

    private fun clearPendingFileSave() {
        pendingFileSaveResult = null
        pendingFileExtension = null
        pendingFileBytes = null
    }

    companion object {
        private const val SAVE_FILE_REQUEST_CODE = 8274
    }
}
