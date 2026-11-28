package com.seerking.gongcheng_suipai

import android.content.Intent
import android.graphics.Bitmap
import android.os.Build
import android.os.Handler
import android.os.Looper
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.nio.ByteBuffer
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    companion object {
        private const val IMAGE_ENCODER_CHANNEL = "com.seerking.gongcheng_suipai/image_encoder"
        private const val APP_UPDATER_CHANNEL = "com.seerking.gongcheng_suipai/app_updater"
    }

    private val ioExecutor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            IMAGE_ENCODER_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "encodeRgbaToJpeg" -> {
                    val rgbaBytes = call.argument<ByteArray>("rgbaBytes")
                    val width = call.argument<Int>("width")
                    val height = call.argument<Int>("height")
                    val quality = call.argument<Int>("quality") ?: 92
                    val outputPath = call.argument<String>("outputPath")

                    if (rgbaBytes == null || width == null || height == null || outputPath == null) {
                        result.error("INVALID_ARGS", "Missing required arguments for JPEG encoding.", null)
                        return@setMethodCallHandler
                    }

                    ioExecutor.execute {
                        var bitmap: Bitmap? = null
                        try {
                            bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
                            bitmap.copyPixelsFromBuffer(ByteBuffer.wrap(rgbaBytes))
                            val outFile = File(outputPath)
                            outFile.parentFile?.mkdirs()
                            FileOutputStream(outFile).use { fos ->
                                val ok = bitmap.compress(
                                    Bitmap.CompressFormat.JPEG,
                                    quality.coerceIn(50, 100),
                                    fos
                                )
                                if (!ok) {
                                    throw IllegalStateException("Bitmap.compress returned false")
                                }
                                fos.flush()
                            }
                            mainHandler.post { result.success(outputPath) }
                        } catch (e: Exception) {
                            mainHandler.post {
                                result.error("ENCODE_FAILED", e.message, null)
                            }
                        } finally {
                            bitmap?.recycle()
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            APP_UPDATER_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "installApk" -> {
                    val apkPath = call.argument<String>("apkPath")
                    if (apkPath.isNullOrBlank()) {
                        result.error("INVALID_PATH", "APK path is empty.", null)
                        return@setMethodCallHandler
                    }
                    try {
                        val apkFile = File(apkPath)
                        if (!apkFile.exists()) {
                            result.error("FILE_NOT_FOUND", "APK file does not exist.", null)
                            return@setMethodCallHandler
                        }
                        val uri = FileProvider.getUriForFile(
                            this,
                            "${applicationContext.packageName}.fileprovider",
                            apkFile
                        )
                        val intent = Intent(Intent.ACTION_VIEW).apply {
                            setDataAndType(uri, "application/vnd.android.package-archive")
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        }
                        startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("INSTALL_FAILED", e.message, null)
                    }
                }
                "canRequestPackageInstalls" -> {
                    val allowed = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        packageManager.canRequestPackageInstalls()
                    } else {
                        true
                    }
                    result.success(allowed)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onDestroy() {
        ioExecutor.shutdown()
        super.onDestroy()
    }
}
