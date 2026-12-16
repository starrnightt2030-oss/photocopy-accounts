package com.eldawly.photocopy_accounts

import android.content.ContentValues
import android.media.MediaScannerConnection
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

// FlutterFragmentActivity is required for the fingerprint prompt (local_auth).
class MainActivity : FlutterFragmentActivity() {
    private val galleryChannel = "printora/gallery"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, galleryChannel).setMethodCallHandler { call, result ->
            if (call.method != "saveImage") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            try {
                val bytes = call.argument<ByteArray>("bytes")
                if (bytes == null) {
                    result.error("no_bytes", "No image data", null)
                    return@setMethodCallHandler
                }
                val rawName = call.argument<String>("name") ?: "printora-report"
                val safe = rawName.replace(Regex("[^A-Za-z0-9._-]"), "_")
                val name = if (safe.endsWith(".png")) safe else "$safe.png"

                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    val values = ContentValues().apply {
                        put(MediaStore.Images.Media.DISPLAY_NAME, name)
                        put(MediaStore.Images.Media.MIME_TYPE, "image/png")
                        put(MediaStore.Images.Media.RELATIVE_PATH, Environment.DIRECTORY_PICTURES + "/Printora")
                        put(MediaStore.Images.Media.IS_PENDING, 1)
                    }
                    val resolver = contentResolver
                    val uri = resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)
                    if (uri == null) {
                        result.error("save_failed", "Could not create image file", null)
                        return@setMethodCallHandler
                    }
                    resolver.openOutputStream(uri)?.use { it.write(bytes) }
                    values.clear()
                    values.put(MediaStore.Images.Media.IS_PENDING, 0)
                    resolver.update(uri, values, null, null)
                    result.success(uri.toString())
                } else {
                    val dir = File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_PICTURES), "Printora")
                    if (!dir.exists()) dir.mkdirs()
                    val file = File(dir, name)
                    file.writeBytes(bytes)
                    MediaScannerConnection.scanFile(this, arrayOf(file.absolutePath), arrayOf("image/png"), null)
                    result.success(file.absolutePath)
                }
            } catch (e: Exception) {
                result.error("save_failed", e.message, null)
            }
        }
    }
}
