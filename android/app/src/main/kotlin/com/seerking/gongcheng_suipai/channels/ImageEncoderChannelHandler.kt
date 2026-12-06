package com.seerking.gongcheng_suipai.channels

import android.graphics.Bitmap
import android.os.Handler
import androidx.exifinterface.media.ExifInterface
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.io.RandomAccessFile
import java.nio.ByteBuffer
import java.nio.channels.FileChannel
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.concurrent.ExecutorService

/**
 * 原生 JPEG 编码通道：
 * - 优先使用 `encodeRgbaFileToJpeg` 通过 FileChannel.map 零 JVM 堆拷贝读取 RGBA 临时文件；
 * - 保留 `encodeRgbaToJpeg` 内存字节兜底；
 * - 编码完成后使用 AndroidX ExifInterface 回写拍摄时间与 WGS-84 经纬度。
 */
class ImageEncoderChannelHandler(
    private val ioExecutor: ExecutorService,
    private val mainHandler: Handler,
    private val isAlive: () -> Boolean
) : MethodChannel.MethodCallHandler {

    companion object {
        const val CHANNEL_NAME = "com.seerking.gongcheng_suipai/image_encoder"
    }

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, CHANNEL_NAME).setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "encodeRgbaFileToJpeg" -> handleEncodeFromFile(call, result)
            "encodeRgbaToJpeg" -> handleEncodeFromBytes(call, result)
            else -> result.notImplemented()
        }
    }

    private fun handleEncodeFromFile(call: MethodCall, result: MethodChannel.Result) {
        val rgbaPath = call.argument<String>("rgbaPath")
        val width = call.argument<Int>("width")
        val height = call.argument<Int>("height")
        val quality = call.argument<Int>("quality") ?: 92
        val outputPath = call.argument<String>("outputPath")
        val shootTimeMs = call.argument<Number>("shootTimeMs")?.toLong()
        val wgs84Lat = call.argument<Number>("wgs84Lat")?.toDouble()
        val wgs84Lng = call.argument<Number>("wgs84Lng")?.toDouble()

        if (rgbaPath.isNullOrBlank() || width == null || height == null || outputPath.isNullOrBlank()) {
            result.error("INVALID_ARGS", "Missing required arguments for file JPEG encoding.", null)
            return
        }

        ioExecutor.execute {
            var bitmap: Bitmap? = null
            try {
                val rgbaFile = File(rgbaPath)
                val expectedBytes = width.toLong() * height.toLong() * 4L
                if (!rgbaFile.exists() || rgbaFile.length() < expectedBytes) {
                    throw IllegalStateException("RGBA temp file missing or truncated.")
                }

                val bmp = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
                bitmap = bmp
                RandomAccessFile(rgbaFile, "r").use { raf ->
                    raf.channel.use { channel ->
                        val mapped = channel.map(FileChannel.MapMode.READ_ONLY, 0L, expectedBytes)
                        bmp.copyPixelsFromBuffer(mapped)
                    }
                }

                compressAndWriteExif(
                    bitmap = bmp,
                    outputPath = outputPath,
                    quality = quality,
                    shootTimeMs = shootTimeMs,
                    wgs84Lat = wgs84Lat,
                    wgs84Lng = wgs84Lng
                )
                postSuccess(result, outputPath)
            } catch (e: Exception) {
                postError(result, "ENCODE_FAILED", e.message ?: e.toString())
            } finally {
                bitmap?.recycle()
            }
        }
    }

    private fun handleEncodeFromBytes(call: MethodCall, result: MethodChannel.Result) {
        val rgbaBytes = call.argument<ByteArray>("rgbaBytes")
        val width = call.argument<Int>("width")
        val height = call.argument<Int>("height")
        val quality = call.argument<Int>("quality") ?: 92
        val outputPath = call.argument<String>("outputPath")
        val shootTimeMs = call.argument<Number>("shootTimeMs")?.toLong()
        val wgs84Lat = call.argument<Number>("wgs84Lat")?.toDouble()
        val wgs84Lng = call.argument<Number>("wgs84Lng")?.toDouble()

        if (rgbaBytes == null || width == null || height == null || outputPath == null) {
            result.error("INVALID_ARGS", "Missing required arguments for JPEG encoding.", null)
            return
        }

        ioExecutor.execute {
            var bitmap: Bitmap? = null
            try {
                val bmp = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
                bitmap = bmp
                bmp.copyPixelsFromBuffer(ByteBuffer.wrap(rgbaBytes))
                compressAndWriteExif(
                    bitmap = bmp,
                    outputPath = outputPath,
                    quality = quality,
                    shootTimeMs = shootTimeMs,
                    wgs84Lat = wgs84Lat,
                    wgs84Lng = wgs84Lng
                )
                postSuccess(result, outputPath)
            } catch (e: Exception) {
                postError(result, "ENCODE_FAILED", e.message ?: e.toString())
            } finally {
                bitmap?.recycle()
            }
        }
    }

    private fun compressAndWriteExif(
        bitmap: Bitmap,
        outputPath: String,
        quality: Int,
        shootTimeMs: Long?,
        wgs84Lat: Double?,
        wgs84Lng: Double?
    ) {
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

        // 回写拍摄时间与 WGS-84 坐标到成片 JPEG EXIF，失败不阻断成片落盘。
        try {
            val exif = ExifInterface(outFile.absolutePath)
            exif.setAttribute(
                ExifInterface.TAG_ORIENTATION,
                ExifInterface.ORIENTATION_NORMAL.toString()
            )
            if (shootTimeMs != null && shootTimeMs > 0L) {
                val exifDate = SimpleDateFormat("yyyy:MM:dd HH:mm:ss", Locale.US)
                    .format(Date(shootTimeMs))
                exif.setAttribute(ExifInterface.TAG_DATETIME, exifDate)
                exif.setAttribute(ExifInterface.TAG_DATETIME_ORIGINAL, exifDate)
                exif.setAttribute(ExifInterface.TAG_DATETIME_DIGITIZED, exifDate)
            }
            if (wgs84Lat != null &&
                wgs84Lng != null &&
                wgs84Lat.isFinite() &&
                wgs84Lng.isFinite() &&
                wgs84Lat in -90.0..90.0 &&
                wgs84Lng in -180.0..180.0
            ) {
                exif.setLatLong(wgs84Lat, wgs84Lng)
            }
            exif.saveAttributes()
        } catch (_: Exception) {
            // 忽略 EXIF 写入失败，确保主成片正常可用
        }
    }

    private fun postSuccess(result: MethodChannel.Result, value: Any?) {
        if (!isAlive()) return
        mainHandler.post {
            if (isAlive()) result.success(value)
        }
    }

    private fun postError(result: MethodChannel.Result, code: String, message: String) {
        if (!isAlive()) return
        mainHandler.post {
            if (isAlive()) result.error(code, message, null)
        }
    }
}
