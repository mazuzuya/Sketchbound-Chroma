package com.sketchbound.chroma

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

private const val SAVE_REQUEST = 4107

class MainActivity : FlutterActivity() {
    private var pendingBytes: ByteArray? = null
    private var pendingResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "bristle/device")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "vibrate" -> {
                        vibrate(call.arguments<List<Int>>()!!)
                        result.success(null)
                    }
                    "saveFile" -> saveFile(
                        call.argument<ByteArray>("bytes")!!,
                        call.argument<String>("name")!!,
                        call.argument<String>("mime")!!,
                        result,
                    )
                    else -> result.notImplemented()
                }
            }
    }

    /** Durations in ms, starting with "on": on, off, on, ... */
    private fun vibrate(pattern: List<Int>) {
        val vibrator = getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator ?: return
        val timings = longArrayOf(0) + pattern.map { it.toLong() }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            vibrator.vibrate(VibrationEffect.createWaveform(timings, -1))
        } else {
            @Suppress("DEPRECATION")
            vibrator.vibrate(timings, -1)
        }
    }

    /** The system file picker needs no storage permission on any Android version. */
    private fun saveFile(bytes: ByteArray, name: String, mime: String, result: MethodChannel.Result) {
        pendingResult?.success(false)
        pendingBytes = bytes
        pendingResult = result
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType(mime)
            .putExtra(Intent.EXTRA_TITLE, name)
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(intent, SAVE_REQUEST)
        } catch (e: Exception) {
            pendingResult = null
            pendingBytes = null
            result.error("save", e.message, null)
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != SAVE_REQUEST) {
            @Suppress("DEPRECATION")
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val result = pendingResult ?: return
        val bytes = pendingBytes
        pendingResult = null
        pendingBytes = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null || bytes == null) {
            result.success(false)
            return
        }
        try {
            contentResolver.openOutputStream(uri)!!.use { it.write(bytes) }
            result.success(true)
        } catch (e: Exception) {
            result.error("save", e.message, null)
        }
    }
}
