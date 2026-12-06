package com.seerking.gongcheng_suipai.channels

import android.app.Activity
import android.content.Intent
import android.os.Handler
import androidx.core.content.FileProvider
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.concurrent.ExecutorService

/**
 * 配置文件共享与系统文件选择器通道。
 */
class ConfigTransferChannelHandler(
    private val activity: Activity,
    private val ioExecutor: ExecutorService,
    private val mainHandler: Handler,
    private val isAlive: () -> Boolean
) : MethodChannel.MethodCallHandler {

    companion object {
        const val CHANNEL_NAME = "com.seerking.gongcheng_suipai/config_transfer"
        const val REQ_PICK_CONFIG_FILE = 4091
        private const val MAX_CONFIG_FILE_BYTES = 5 * 1024 * 1024
    }

    private var pendingPickConfigResult: MethodChannel.Result? = null

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, CHANNEL_NAME).setMethodCallHandler(this)
    }

    fun dispose() {
        pendingPickConfigResult = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "shareConfigFile" -> handleShareConfigFile(call, result)
            "pickConfigFile" -> handlePickConfigFile(result)
            else -> result.notImplemented()
        }
    }

    private fun handleShareConfigFile(call: MethodCall, result: MethodChannel.Result) {
        val filePath = call.argument<String>("filePath")
        val fileName = call.argument<String>("fileName") ?: "gongcheng_config.json"
        if (filePath.isNullOrBlank()) {
            result.error("INVALID_ARGS", "Missing filePath", null)
            return
        }
        ioExecutor.execute {
            try {
                val srcFile = File(filePath)
                if (!srcFile.exists()) {
                    postError(result, "FILE_NOT_FOUND", "Config file does not exist")
                    return@execute
                }
                val shareDir = File(activity.cacheDir, "shared_configs")
                if (!shareDir.exists()) {
                    shareDir.mkdirs()
                }
                val safeName = fileName.replace(Regex("[\\\\/:*?\"<>|]"), "_")
                val targetFile = File(shareDir, safeName)
                srcFile.copyTo(targetFile, overwrite = true)

                val uri = FileProvider.getUriForFile(
                    activity,
                    "${activity.applicationContext.packageName}.fileprovider",
                    targetFile
                )
                val sendIntent = Intent(Intent.ACTION_SEND).apply {
                    type = "application/json"
                    putExtra(Intent.EXTRA_STREAM, uri)
                    putExtra(Intent.EXTRA_SUBJECT, safeName)
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                }
                val chooser = Intent.createChooser(sendIntent, "分享工程水印配置文件").apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                if (isAlive()) {
                    mainHandler.post {
                        if (isAlive()) {
                            activity.startActivity(chooser)
                            result.success(true)
                        }
                    }
                }
            } catch (e: Exception) {
                postError(result, "SHARE_FAILED", e.message ?: e.toString())
            }
        }
    }

    private fun handlePickConfigFile(result: MethodChannel.Result) {
        if (pendingPickConfigResult != null) {
            result.error("BUSY", "File picker is already open", null)
            return
        }
        try {
            pendingPickConfigResult = result
            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = "*/*"
            }
            @Suppress("DEPRECATION")
            activity.startActivityForResult(intent, REQ_PICK_CONFIG_FILE)
        } catch (e: Exception) {
            pendingPickConfigResult = null
            result.error("PICK_FAILED", e.message ?: e.toString(), null)
        }
    }

    fun handleActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQ_PICK_CONFIG_FILE) return false
        val pending = pendingPickConfigResult
        pendingPickConfigResult = null
        if (pending == null) return true
        if (resultCode != Activity.RESULT_OK || data?.data == null) {
            pending.success(null)
            return true
        }
        val uri = data.data!!
        ioExecutor.execute {
            try {
                val bytes = activity.contentResolver.openInputStream(uri)?.use { input ->
                    val out = ByteArrayOutputStream()
                    val buf = ByteArray(16 * 1024)
                    var total = 0
                    while (true) {
                        val read = input.read(buf)
                        if (read == -1) break
                        total += read
                        if (total > MAX_CONFIG_FILE_BYTES) {
                            throw IllegalStateException("配置文件过大（超过 5MB），请确认选择了正确的配置文件")
                        }
                        out.write(buf, 0, read)
                    }
                    out.toByteArray()
                } ?: throw IllegalStateException("无法读取所选文件")
                val text = String(bytes, Charsets.UTF_8)
                if (isAlive()) {
                    mainHandler.post { if (isAlive()) pending.success(text) }
                }
            } catch (e: Exception) {
                postError(pending, "READ_FAILED", e.message ?: e.toString())
            }
        }
        return true
    }

    private fun postError(result: MethodChannel.Result, code: String, message: String) {
        if (!isAlive()) return
        mainHandler.post {
            if (isAlive()) result.error(code, message, null)
        }
    }
}
