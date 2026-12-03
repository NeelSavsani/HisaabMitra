package com.example.hisaabmitra

import android.content.ClipData
import android.content.ContentValues
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import androidx.core.content.FileProvider
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterFragmentActivity() {
    companion object {
        private const val downloadNotificationChannelId = "transaction_downloads"
        private const val notificationPermissionRequestCode = 4107
        private const val notificationPermissionRequestedKey = "notification_permission_requested"
        private const val notificationPermissionPreferences = "hisaabmitra_permissions"
    }

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        super.onCreate(savedInstanceState)
        ensureDownloadNotificationChannel()

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            val preferences = getSharedPreferences(
                notificationPermissionPreferences,
                MODE_PRIVATE,
            )
            val permissionGranted = checkSelfPermission(
                android.Manifest.permission.POST_NOTIFICATIONS,
            ) == android.content.pm.PackageManager.PERMISSION_GRANTED
            if (
                !permissionGranted &&
                !preferences.getBoolean(notificationPermissionRequestedKey, false)
            ) {
                preferences.edit().putBoolean(notificationPermissionRequestedKey, true).apply()
                requestPermissions(
                    arrayOf(android.Manifest.permission.POST_NOTIFICATIONS),
                    notificationPermissionRequestCode,
                )
            }
        }
    }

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
                    val savedUri = fileUri
                        ?: throw IllegalStateException("Android could not locate the saved PDF.")
                    showDownloadNotification(savedUri, fileName)
                    result.success(savedUri.toString())
                } catch (error: Exception) {
                    fileUri?.let { contentResolver.delete(it, null, null) }
                    result.error("DOWNLOAD_FAILED", error.message, null)
                }
            }
    }

    private fun showDownloadNotification(uri: Uri, fileName: String) {
        ensureDownloadNotificationChannel()

        val openPdfIntent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/pdf")
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        val openPdfPendingIntent = PendingIntent.getActivity(
            this,
            System.currentTimeMillis().toInt(),
            openPdfIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                    PendingIntent.FLAG_IMMUTABLE
                } else {
                    0
                },
        )
        val notification = NotificationCompat.Builder(this, downloadNotificationChannelId)
            .setSmallIcon(android.R.drawable.stat_sys_download_done)
            .setContentTitle("PDF downloaded successfully")
            .setContentText("Tap to open your transaction statement.")
            .setStyle(NotificationCompat.BigTextStyle().bigText("$fileName has been downloaded. Tap to open it."))
            .setContentIntent(openPdfPendingIntent)
            .setAutoCancel(true)
            .build()

        try {
            NotificationManagerCompat.from(this).notify(
                System.currentTimeMillis().toInt(),
                notification,
            )
        } catch (_: SecurityException) {
            // The PDF is already saved; notification permission may be disabled in settings.
        }
    }

    private fun ensureDownloadNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            getSystemService(NotificationManager::class.java).createNotificationChannel(
                NotificationChannel(
                    downloadNotificationChannelId,
                    "Downloaded statements",
                    NotificationManager.IMPORTANCE_DEFAULT,
                ),
            )
        }
    }
}
