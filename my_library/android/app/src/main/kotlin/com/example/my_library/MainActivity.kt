package com.example.my_library

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.IOException

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "com.example.my_library/phase4"
        private const val CREATE_DOCUMENT_REQUEST = 4172
    }

    private var pendingSaveResult: MethodChannel.Result? = null
    private var pendingSaveBytes: ByteArray? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "openWhatsApp" -> openWhatsApp(call, result)
                    "saveReport" -> saveReport(call, result)
                    else -> result.notImplemented()
                }
            }
    }

    private fun openWhatsApp(call: MethodCall, result: MethodChannel.Result) {
        val phone = call.argument<String>("phone")
        val message = call.argument<String>("message")
        if (phone.isNullOrBlank() || message == null) {
            result.error("INVALID_MESSAGE", "A phone number and message are required", null)
            return
        }
        try {
            val uri = Uri.parse("https://wa.me/$phone?text=${Uri.encode(message)}")
            startActivity(Intent(Intent.ACTION_VIEW, uri))
            result.success(true)
        } catch (error: ActivityNotFoundException) {
            result.error("WHATSAPP_UNAVAILABLE", "No app can open this WhatsApp link", null)
        }
    }

    private fun saveReport(call: MethodCall, result: MethodChannel.Result) {
        if (pendingSaveResult != null) {
            result.error("SAVE_IN_PROGRESS", "Finish the current save before exporting another report", null)
            return
        }
        val fileName = call.argument<String>("fileName")
        val mimeType = call.argument<String>("mimeType")
        val bytes = call.argument<ByteArray>("bytes")
        if (fileName.isNullOrBlank() || mimeType.isNullOrBlank() || bytes == null) {
            result.error("INVALID_REPORT", "Report name, type and content are required", null)
            return
        }
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = mimeType
            putExtra(Intent.EXTRA_TITLE, fileName)
        }
        try {
            pendingSaveResult = result
            pendingSaveBytes = bytes
            startActivityForResult(intent, CREATE_DOCUMENT_REQUEST)
        } catch (error: ActivityNotFoundException) {
            pendingSaveResult = null
            pendingSaveBytes = null
            result.error("SAVE_UNAVAILABLE", "This device cannot save exported files", null)
        }
    }

    @Deprecated("The document picker API requires this callback for the platform channel")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != CREATE_DOCUMENT_REQUEST) return
        val result = pendingSaveResult ?: return
        val uri: Uri? = if (resultCode == Activity.RESULT_OK) data?.data else null
        if (uri == null) {
            result.success(false)
        } else {
            try {
                val bytes = pendingSaveBytes ?: throw IOException("Report data is missing")
                contentResolver.openOutputStream(uri)?.use { stream -> stream.write(bytes) }
                    ?: throw IOException("Could not open the selected file")
                result.success(true)
            } catch (error: IOException) {
                result.error("SAVE_FAILED", error.localizedMessage, null)
            }
        }
        pendingSaveResult = null
        pendingSaveBytes = null
    }
}
