package com.example.hisaabmitra

import android.content.ClipData
import android.content.ContentValues
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import androidx.core.content.FileProvider
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.android.FlutterActivity
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "hisaabmitra/share")
            .setMethodCallHandler { call, result ->
                if (call.method != "shareTransactionImage") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }

                val imageBytes = call.arguments as? ByteArray
                if (imageBytes == null) {
                    result.error("INVALID_IMAGE", "Transaction record image is missing.", null)
                    return@setMethodCallHandler
                }

                try {
                    val shareDirectory = File(cacheDir, "shared").apply { mkdirs() }
                    val imageFile = File(
                        shareDirectory,
                        "transaction_record_${System.currentTimeMillis()}.png",
                    )
                    imageFile.writeBytes(imageBytes)
                    val imageUri: Uri = FileProvider.getUriForFile(
                        this,
                        "$packageName.fileprovider",
                        imageFile,
                    )

                    val shareIntent = Intent(Intent.ACTION_SEND).apply {
                        type = "image/png"
                        putExtra(Intent.EXTRA_STREAM, imageUri)
                        clipData = ClipData.newUri(contentResolver, "Transaction record", imageUri)
                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    }
                    startActivity(Intent.createChooser(shareIntent, "Share image"))
                    result.success(null)
                } catch (error: Exception) {
                    result.error("SHARE_FAILED", error.message, null)
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "hisaabmitra/download")
            .setMethodCallHandler { call, result ->
                if (call.method != "saveTransactionFile") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }

                val arguments = call.arguments as? Map<*, *>
                val bytes = arguments?.get("bytes") as? ByteArray
                val fileName = arguments?.get("fileName") as? String
                val mimeType = arguments?.get("mimeType") as? String
                if (bytes == null || fileName.isNullOrBlank() || mimeType.isNullOrBlank()) {
                    result.error("INVALID_DOWNLOAD", "The transaction file data is incomplete.", null)
                    return@setMethodCallHandler
                }

                if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
                    result.error(
                        "UNSUPPORTED_ANDROID_VERSION",
                        "Saving directly to Downloads requires Android 10 or newer.",
                        null,
                    )
                    return@setMethodCallHandler
                }

                var fileUri: Uri? = null
                try {
                    val values = ContentValues().apply {
                        put(MediaStore.Downloads.DISPLAY_NAME, fileName)
                        put(MediaStore.Downloads.MIME_TYPE, mimeType)
                        put(MediaStore.Downloads.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS)
                        put(MediaStore.Downloads.IS_PENDING, 1)
                    }
                    fileUri = contentResolver.insert(
                        MediaStore.Downloads.EXTERNAL_CONTENT_URI,
                        values,
                    ) ?: throw IllegalStateException("Android could not create the download file.")

                    contentResolver.openOutputStream(fileUri)?.use { output ->
                        output.write(bytes)
                    } ?: throw IllegalStateException("Android could not open the download file.")

                    val completedValues = ContentValues().apply {
                        put(MediaStore.Downloads.IS_PENDING, 0)
                    }
                    contentResolver.update(fileUri, completedValues, null, null)
                    result.success(fileUri.toString())
                } catch (error: Exception) {
                    fileUri?.let { contentResolver.delete(it, null, null) }
                    result.error("DOWNLOAD_FAILED", error.message, null)
                }
            }
    }
}
