package com.seerking.gongcheng_suipai.channels

import android.content.ContentValues
import android.content.Context
import android.media.MediaScannerConnection
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.provider.MediaStore
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.concurrent.ExecutorService

/**
 * 系统相册写入通道：通过 MediaStore 将成片写入 DCIM/Camera，
 * 并按实际拍摄/EXIF 时间写入 DATE_TAKEN 与文件名时间戳。
 */
class GalleryChannelHandler(
    private val appContext: Context,
    private val ioExecutor: ExecutorService,
    private val mainHandler: Handler,
    private val isAlive: () -> Boolean
) : MethodChannel.MethodCallHandler {

    companion object {
        const val CHANNEL_NAME = "com.seerking.gongcheng_suipai/gallery"
    }

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, CHANNEL_NAME).setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "saveImageToCameraAlbum" -> {
                val filePath = call.argument<String>("filePath")
                val shootTimeMs = call.argument<Number>("shootTimeMs")?.toLong()
                val albumSubfolder = call.argument<String>("albumSubfolder")
                val filePrefix = call.argument<String>("filePrefix")
                if (filePath.isNullOrBlank()) {
                    result.error("INVALID_ARGS", "Missing filePath", null)
                    return
                }
                ioExecutor.execute {
                    try {
                        val ok = saveImageToCameraAlbum(
                            filePath = filePath,
                            shootTimeMs = shootTimeMs,
                            albumSubfolder = albumSubfolder,
                            filePrefix = filePrefix
                        )
                        if (isAlive()) {
                            mainHandler.post { if (isAlive()) result.success(ok) }
                        }
                    } catch (e: Exception) {
                        if (isAlive()) {
                            mainHandler.post {
                                if (isAlive()) result.error("SAVE_FAILED", e.message, null)
                            }
                        }
                    }
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun sanitizeSegment(raw: String?, maxLength: Int): String {
        if (raw.isNullOrBlank()) return ""
        val cleaned = raw
            .replace(Regex("[\\\\/:*?\"<>|\\r\\n\\t]"), "_")
            .replace(Regex("\\.{2,}"), "_")
            .replace(Regex("_+"), "_")
            .trim()
            .trim('.', '_', ' ')
        if (cleaned.isEmpty()) return ""
        return if (cleaned.length > maxLength) cleaned.substring(0, maxLength) else cleaned
    }

    private fun saveImageToCameraAlbum(
        filePath: String,
        shootTimeMs: Long?,
        albumSubfolder: String?,
        filePrefix: String?
    ): Boolean {
        val source = File(filePath)
        if (!source.exists()) return false

        val hasPngMagic = try {
            FileInputStream(source).use { input ->
                val header = ByteArray(4)
                input.read(header) == 4 &&
                    header[0] == 0x89.toByte() &&
                    header[1] == 0x50.toByte() &&
                    header[2] == 0x4E.toByte() &&
                    header[3] == 0x47.toByte()
            }
        } catch (_: Exception) {
            false
        }
        val isPng = hasPngMagic || source.name.lowercase(Locale.US).endsWith(".png")
        val ext = if (isPng) "png" else "jpg"
        val mimeType = if (isPng) "image/png" else "image/jpeg"
        val effectiveTimeMs = if (shootTimeMs != null && shootTimeMs > 0L) {
            shootTimeMs
        } else {
            System.currentTimeMillis()
        }
        val timestamp = SimpleDateFormat("yyyyMMdd_HHmmss_SSS", Locale.US)
            .format(Date(effectiveTimeMs))
        val safeSubfolder = sanitizeSegment(albumSubfolder, 32)
        val safePrefix = sanitizeSegment(filePrefix, 48)
        val displayName = if (safePrefix.isNotEmpty()) {
            "${safePrefix}_$timestamp.$ext"
        } else {
            "IMG_$timestamp.$ext"
        }
        val relativeDir = if (safeSubfolder.isNotEmpty()) {
            "${Environment.DIRECTORY_DCIM}/工程记录/$safeSubfolder"
        } else {
            "${Environment.DIRECTORY_DCIM}/Camera"
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val resolver = appContext.contentResolver
            val values = ContentValues().apply {
                put(MediaStore.Images.Media.DISPLAY_NAME, displayName)
                put(MediaStore.Images.Media.MIME_TYPE, mimeType)
                put(MediaStore.Images.Media.RELATIVE_PATH, relativeDir)
                put(MediaStore.Images.Media.DATE_TAKEN, effectiveTimeMs)
                put(MediaStore.Images.Media.DATE_MODIFIED, effectiveTimeMs / 1000L)
                put(MediaStore.Images.Media.IS_PENDING, 1)
            }
            val uri = resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)
                ?: return false
            try {
                resolver.openOutputStream(uri)?.use { out ->
                    FileInputStream(source).use { input ->
                        input.copyTo(out, 16 * 1024)
                    }
                    out.flush()
                } ?: run {
                    resolver.delete(uri, null, null)
                    return false
                }
                val doneValues = ContentValues().apply {
                    put(MediaStore.Images.Media.IS_PENDING, 0)
                }
                resolver.update(uri, doneValues, null, null)
                return true
            } catch (e: Exception) {
                resolver.delete(uri, null, null)
                throw e
            }
        } else {
            @Suppress("DEPRECATION")
            val targetDir = File(
                Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DCIM),
                if (safeSubfolder.isNotEmpty()) "工程记录/$safeSubfolder" else "Camera"
            )
            if (!targetDir.exists()) {
                targetDir.mkdirs()
            }
            val dest = File(targetDir, displayName)
            FileInputStream(source).use { input ->
                FileOutputStream(dest).use { out ->
                    input.copyTo(out, 16 * 1024)
                    out.flush()
                }
            }
            dest.setLastModified(effectiveTimeMs)
            MediaScannerConnection.scanFile(
                appContext,
                arrayOf(dest.absolutePath),
                arrayOf(mimeType),
                null
            )
            return true
        }
    }
}
