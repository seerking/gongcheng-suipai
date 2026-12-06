package com.seerking.gongcheng_suipai.channels

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.ExecutorService
import java.util.concurrent.atomic.AtomicBoolean

/**
 * 应用内升级通道：原生重定向下载（支持生命周期取消）、权限检查、FileProvider 拉起安装与浏览器兜底。
 */
class AppUpdaterChannelHandler(
    private val activity: Activity,
    private val ioExecutor: ExecutorService,
    private val mainHandler: Handler,
    private val isAlive: () -> Boolean
) : MethodChannel.MethodCallHandler {

    companion object {
        const val CHANNEL_NAME = "com.seerking.gongcheng_suipai/app_updater"
    }

    private var channel: MethodChannel? = null
    private val cancelled = AtomicBoolean(false)

    fun register(messenger: BinaryMessenger) {
        val ch = MethodChannel(messenger, CHANNEL_NAME)
        ch.setMethodCallHandler(this)
        channel = ch
    }

    fun dispose() {
        cancelled.set(true)
        channel?.setMethodCallHandler(null)
        channel = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "downloadApkNative" -> {
                val downloadUrl = call.argument<String>("url")
                val outputPath = call.argument<String>("outputPath")
                if (downloadUrl.isNullOrBlank() || outputPath.isNullOrBlank()) {
                    result.error("INVALID_ARGS", "Missing url or outputPath.", null)
                    return
                }
                cancelled.set(false)
                ioExecutor.execute {
                    try {
                        val savedPath = downloadWithRedirects(
                            startUrl = downloadUrl,
                            outputPath = outputPath,
                            onProgress = { received, total ->
                                if (isAlive()) {
                                    mainHandler.post {
                                        if (isAlive()) {
                                            channel?.invokeMethod(
                                                "onDownloadProgress",
                                                mapOf(
                                                    "received" to received,
                                                    "total" to total
                                                )
                                            )
                                        }
                                    }
                                }
                            }
                        )
                        if (isAlive()) {
                            mainHandler.post { if (isAlive()) result.success(savedPath) }
                        }
                    } catch (e: Exception) {
                        if (isAlive()) {
                            mainHandler.post {
                                if (isAlive()) {
                                    result.error(
                                        "DOWNLOAD_FAILED",
                                        e.message ?: e.toString(),
                                        null
                                    )
                                }
                            }
                        }
                    }
                }
            }
            "openUrlInBrowser" -> {
                val url = call.argument<String>("url")
                if (url.isNullOrBlank()) {
                    result.error("INVALID_URL", "URL is empty.", null)
                    return
                }
                try {
                    val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url)).apply {
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    }
                    activity.startActivity(intent)
                    result.success(true)
                } catch (e: Exception) {
                    result.error("BROWSER_FAILED", e.message, null)
                }
            }
            "installApk" -> {
                val apkPath = call.argument<String>("apkPath")
                if (apkPath.isNullOrBlank()) {
                    result.error("INVALID_PATH", "APK path is empty.", null)
                    return
                }
                try {
                    val apkFile = File(apkPath)
                    if (!apkFile.exists()) {
                        result.error("FILE_NOT_FOUND", "APK file does not exist.", null)
                        return
                    }
                    val uri = FileProvider.getUriForFile(
                        activity,
                        "${activity.applicationContext.packageName}.fileprovider",
                        apkFile
                    )
                    val intent = Intent(Intent.ACTION_VIEW).apply {
                        setDataAndType(uri, "application/vnd.android.package-archive")
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    }
                    activity.startActivity(intent)
                    result.success(true)
                } catch (e: Exception) {
                    result.error("INSTALL_FAILED", e.message, null)
                }
            }
            "canRequestPackageInstalls" -> {
                val allowed = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    activity.packageManager.canRequestPackageInstalls()
                } else {
                    true
                }
                result.success(allowed)
            }
            "openInstallPermissionSettings" -> {
                try {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        val intent = Intent(
                            Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                            Uri.parse("package:${activity.applicationContext.packageName}")
                        ).apply {
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        activity.startActivity(intent)
                    }
                    result.success(true)
                } catch (e: Exception) {
                    result.error("SETTINGS_FAILED", e.message, null)
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun downloadWithRedirects(
        startUrl: String,
        outputPath: String,
        onProgress: (Long, Long) -> Unit
    ): String {
        var currentUrl = startUrl
        var redirects = 0
        var connection: HttpURLConnection? = null

        try {
            while (redirects < 8) {
                if (cancelled.get() || !isAlive()) {
                    throw IllegalStateException("Download cancelled")
                }
                connection?.disconnect()
                val conn = (URL(currentUrl).openConnection() as HttpURLConnection).apply {
                    instanceFollowRedirects = false
                    connectTimeout = 20_000
                    readTimeout = 30_000
                    requestMethod = "GET"
                    setRequestProperty("User-Agent", "gongcheng-suipai-android")
                }
                connection = conn
                val code = conn.responseCode
                if (code == HttpURLConnection.HTTP_MOVED_TEMP ||
                    code == HttpURLConnection.HTTP_MOVED_PERM ||
                    code == HttpURLConnection.HTTP_SEE_OTHER ||
                    code == 307 || code == 308
                ) {
                    val nextLocation = conn.getHeaderField("Location")
                        ?: throw IllegalStateException("Redirect missing Location header")
                    currentUrl = URL(URL(currentUrl), nextLocation).toString()
                    redirects++
                    continue
                }
                if (code != HttpURLConnection.HTTP_OK) {
                    throw IllegalStateException("HTTP $code")
                }

                val totalBytes = conn.contentLengthLong
                val outFile = File(outputPath)
                outFile.parentFile?.mkdirs()

                conn.inputStream.use { input ->
                    FileOutputStream(outFile).use { output ->
                        val buffer = ByteArray(16 * 1024)
                        var received = 0L
                        var lastReportAt = 0L
                        while (true) {
                            if (cancelled.get() || !isAlive()) {
                                throw IllegalStateException("Download cancelled")
                            }
                            val read = input.read(buffer)
                            if (read == -1) break
                            output.write(buffer, 0, read)
                            received += read
                            val now = System.currentTimeMillis()
                            if (now - lastReportAt >= 120 ||
                                (totalBytes > 0 && received >= totalBytes)
                            ) {
                                lastReportAt = now
                                onProgress(received, totalBytes)
                            }
                        }
                        output.flush()
                    }
                }
                return outputPath
            }
            throw IllegalStateException("Too many redirects")
        } finally {
            connection?.disconnect()
        }
    }
}
