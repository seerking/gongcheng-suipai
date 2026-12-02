package com.seerking.gongcheng_suipai

import android.app.Activity
import android.content.ContentValues
import android.content.Intent
import android.graphics.Bitmap
import android.hardware.SensorManager
import android.location.Address
import android.location.Geocoder
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.provider.Settings
import android.view.KeyEvent
import android.view.OrientationEventListener
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.nio.ByteBuffer
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    companion object {
        private const val IMAGE_ENCODER_CHANNEL = "com.seerking.gongcheng_suipai/image_encoder"
        private const val APP_UPDATER_CHANNEL = "com.seerking.gongcheng_suipai/app_updater"
        private const val DEVICE_ORIENTATION_CHANNEL = "com.seerking.gongcheng_suipai/device_orientation"
        private const val GEOCODER_CHANNEL = "com.seerking.gongcheng_suipai/geocoder"
        private const val GALLERY_CHANNEL = "com.seerking.gongcheng_suipai/gallery"
        private const val CONFIG_TRANSFER_CHANNEL = "com.seerking.gongcheng_suipai/config_transfer"
        private const val VOLUME_SHUTTER_CHANNEL = "com.seerking.gongcheng_suipai/volume_shutter"
        private const val REQ_PICK_CONFIG_FILE = 4091
        private const val MAX_CONFIG_FILE_BYTES = 5 * 1024 * 1024
    }

    private val ioExecutor = Executors.newCachedThreadPool()
    private val mainHandler = Handler(Looper.getMainLooper())
    private var orientationListener: OrientationEventListener? = null
    private var volumeShutterSink: EventChannel.EventSink? = null
    private var pendingPickConfigResult: MethodChannel.Result? = null

    override fun onKeyDown(keyCode: Int, event: KeyEvent?): Boolean {
        val sink = volumeShutterSink
        if (sink != null &&
            (keyCode == KeyEvent.KEYCODE_VOLUME_UP || keyCode == KeyEvent.KEYCODE_VOLUME_DOWN)
        ) {
            if (event?.repeatCount == 0) {
                sink.success(keyCode)
            }
            return true
        }
        return super.onKeyDown(keyCode, event)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            VOLUME_SHUTTER_CHANNEL
        ).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                volumeShutterSink = events
            }

            override fun onCancel(arguments: Any?) {
                volumeShutterSink = null
            }
        })

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            GALLERY_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "saveImageToCameraAlbum" -> {
                    val filePath = call.argument<String>("filePath")
                    if (filePath.isNullOrBlank()) {
                        result.error("INVALID_ARGS", "Missing filePath", null)
                        return@setMethodCallHandler
                    }
                    ioExecutor.execute {
                        try {
                            val ok = saveImageToCameraAlbum(filePath)
                            mainHandler.post { result.success(ok) }
                        } catch (e: Exception) {
                            mainHandler.post {
                                result.error("SAVE_FAILED", e.message, null)
                            }
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }

        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            DEVICE_ORIENTATION_CHANNEL
        ).setStreamHandler(object : EventChannel.StreamHandler {
            private var lastQuarterTurns = 0

            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                orientationListener?.disable()
                lastQuarterTurns = 0
                events?.success(0)

                val listener = object : OrientationEventListener(
                    applicationContext,
                    SensorManager.SENSOR_DELAY_NORMAL
                ) {
                    override fun onOrientationChanged(orientation: Int) {
                        if (orientation == ORIENTATION_UNKNOWN) return
                        // 带滞回区间避免 45° 附近抖动：
                        // 0=竖屏正向，3=右横屏(顶部朝右，预览逆时针90°)，2=倒置180°，1=左横屏(顶部朝左，预览顺时针90°)
                        val nextTurns = when {
                            orientation in 60..120 -> 3
                            orientation in 150..210 -> 2
                            orientation in 240..300 -> 1
                            orientation >= 330 || orientation <= 30 -> 0
                            else -> lastQuarterTurns
                        }
                        if (nextTurns != lastQuarterTurns) {
                            lastQuarterTurns = nextTurns
                            mainHandler.post { events?.success(nextTurns) }
                        }
                    }
                }
                if (listener.canDetectOrientation()) {
                    listener.enable()
                }
                orientationListener = listener
            }

            override fun onCancel(arguments: Any?) {
                orientationListener?.disable()
                orientationListener = null
            }
        })

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            GEOCODER_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "reverseGeocodeNative" -> {
                    val lat = call.argument<Double>("lat")
                    val lng = call.argument<Double>("lng")
                    if (lat == null || lng == null) {
                        result.error("INVALID_ARGS", "Missing lat/lng", null)
                        return@setMethodCallHandler
                    }
                    if (!Geocoder.isPresent()) {
                        result.success(null)
                        return@setMethodCallHandler
                    }
                    val geocoder = Geocoder(applicationContext, Locale.CHINA)
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        geocoder.getFromLocation(lat, lng, 1, object : Geocoder.GeocodeListener {
                            override fun onGeocode(addresses: MutableList<Address>) {
                                val text = formatAndroidAddress(addresses.firstOrNull())
                                mainHandler.post { result.success(text) }
                            }

                            override fun onError(errorMessage: String?) {
                                mainHandler.post { result.success(null) }
                            }
                        })
                    } else {
                        ioExecutor.execute {
                            try {
                                @Suppress("DEPRECATION")
                                val addresses = geocoder.getFromLocation(lat, lng, 1)
                                val text = formatAndroidAddress(addresses?.firstOrNull())
                                mainHandler.post { result.success(text) }
                            } catch (_: Exception) {
                                mainHandler.post { result.success(null) }
                            }
                        }
                    }
                }
                "reverseGeocodeStructured" -> {
                    val lat = call.argument<Double>("lat")
                    val lng = call.argument<Double>("lng")
                    if (lat == null || lng == null) {
                        result.error("INVALID_ARGS", "Missing lat/lng", null)
                        return@setMethodCallHandler
                    }
                    if (!Geocoder.isPresent()) {
                        result.success(null)
                        return@setMethodCallHandler
                    }
                    val geocoder = Geocoder(applicationContext, Locale.CHINA)
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        geocoder.getFromLocation(lat, lng, 1, object : Geocoder.GeocodeListener {
                            override fun onGeocode(addresses: MutableList<Address>) {
                                val data = addressToMap(addresses.firstOrNull())
                                mainHandler.post { result.success(data) }
                            }

                            override fun onError(errorMessage: String?) {
                                mainHandler.post { result.success(null) }
                            }
                        })
                    } else {
                        ioExecutor.execute {
                            try {
                                @Suppress("DEPRECATION")
                                val addresses = geocoder.getFromLocation(lat, lng, 1)
                                val data = addressToMap(addresses?.firstOrNull())
                                mainHandler.post { result.success(data) }
                            } catch (_: Exception) {
                                mainHandler.post { result.success(null) }
                            }
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }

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

        val updaterChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            APP_UPDATER_CHANNEL
        )

        updaterChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "downloadApkNative" -> {
                    val downloadUrl = call.argument<String>("url")
                    val outputPath = call.argument<String>("outputPath")
                    if (downloadUrl.isNullOrBlank() || outputPath.isNullOrBlank()) {
                        result.error("INVALID_ARGS", "Missing url or outputPath.", null)
                        return@setMethodCallHandler
                    }
                    ioExecutor.execute {
                        try {
                            val savedPath = downloadWithRedirects(
                                startUrl = downloadUrl,
                                outputPath = outputPath,
                                onProgress = { received, total ->
                                    mainHandler.post {
                                        updaterChannel.invokeMethod(
                                            "onDownloadProgress",
                                            mapOf(
                                                "received" to received,
                                                "total" to total
                                            )
                                        )
                                    }
                                }
                            )
                            mainHandler.post { result.success(savedPath) }
                        } catch (e: Exception) {
                            mainHandler.post {
                                result.error("DOWNLOAD_FAILED", e.message ?: e.toString(), null)
                            }
                        }
                    }
                }
                "openUrlInBrowser" -> {
                    val url = call.argument<String>("url")
                    if (url.isNullOrBlank()) {
                        result.error("INVALID_URL", "URL is empty.", null)
                        return@setMethodCallHandler
                    }
                    try {
                        val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url)).apply {
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("BROWSER_FAILED", e.message, null)
                    }
                }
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
                "openInstallPermissionSettings" -> {
                    try {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            val intent = Intent(
                                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                Uri.parse("package:${applicationContext.packageName}")
                            ).apply {
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(intent)
                        }
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("SETTINGS_FAILED", e.message, null)
                    }
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CONFIG_TRANSFER_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "shareConfigFile" -> {
                    val filePath = call.argument<String>("filePath")
                    val fileName = call.argument<String>("fileName") ?: "gongcheng_config.json"
                    if (filePath.isNullOrBlank()) {
                        result.error("INVALID_ARGS", "Missing filePath", null)
                        return@setMethodCallHandler
                    }
                    ioExecutor.execute {
                        try {
                            val srcFile = File(filePath)
                            if (!srcFile.exists()) {
                                mainHandler.post {
                                    result.error("FILE_NOT_FOUND", "Config file does not exist", null)
                                }
                                return@execute
                            }
                            val shareDir = File(cacheDir, "shared_configs")
                            if (!shareDir.exists()) {
                                shareDir.mkdirs()
                            }
                            val safeName = fileName.replace(Regex("[\\\\/:*?\"<>|]"), "_")
                            val targetFile = File(shareDir, safeName)
                            srcFile.copyTo(targetFile, overwrite = true)

                            val uri = FileProvider.getUriForFile(
                                this,
                                "${applicationContext.packageName}.fileprovider",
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
                            mainHandler.post {
                                startActivity(chooser)
                                result.success(true)
                            }
                        } catch (e: Exception) {
                            mainHandler.post {
                                result.error("SHARE_FAILED", e.message ?: e.toString(), null)
                            }
                        }
                    }
                }
                "pickConfigFile" -> {
                    if (pendingPickConfigResult != null) {
                        result.error("BUSY", "File picker is already open", null)
                        return@setMethodCallHandler
                    }
                    try {
                        pendingPickConfigResult = result
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "*/*"
                        }
                        @Suppress("DEPRECATION")
                        startActivityForResult(intent, REQ_PICK_CONFIG_FILE)
                    } catch (e: Exception) {
                        pendingPickConfigResult = null
                        result.error("PICK_FAILED", e.message ?: e.toString(), null)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == REQ_PICK_CONFIG_FILE) {
            val pending = pendingPickConfigResult
            pendingPickConfigResult = null
            if (pending == null) return
            if (resultCode != Activity.RESULT_OK || data?.data == null) {
                pending.success(null)
                return
            }
            val uri = data.data!!
            ioExecutor.execute {
                try {
                    val bytes = contentResolver.openInputStream(uri)?.use { input ->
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
                    mainHandler.post { pending.success(text) }
                } catch (e: Exception) {
                    mainHandler.post {
                        pending.error("READ_FAILED", e.message ?: e.toString(), null)
                    }
                }
            }
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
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
                            val read = input.read(buffer)
                            if (read == -1) break
                            output.write(buffer, 0, read)
                            received += read
                            val now = System.currentTimeMillis()
                            if (now - lastReportAt >= 120 || (totalBytes > 0 && received >= totalBytes)) {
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

    private fun formatAndroidAddress(addr: Address?): String? {
        if (addr == null) return null
        val line0 = addr.getAddressLine(0)?.trim()
        if (!line0.isNullOrEmpty()) return line0
        val parts = listOfNotNull(
            addr.adminArea,
            addr.locality,
            addr.subLocality,
            addr.thoroughfare,
            addr.featureName
        ).map { it.trim() }.filter { it.isNotEmpty() }.distinct()
        return if (parts.isEmpty()) null else parts.joinToString("")
    }

    private fun addressToMap(addr: Address?): Map<String, String?>? {
        if (addr == null) return null
        val map = mapOf(
            "adminArea" to addr.adminArea?.trim(),
            "locality" to addr.locality?.trim(),
            "subLocality" to addr.subLocality?.trim(),
            "thoroughfare" to addr.thoroughfare?.trim(),
            "subThoroughfare" to addr.subThoroughfare?.trim(),
            "featureName" to addr.featureName?.trim(),
            "addressLine" to addr.getAddressLine(0)?.trim()
        )
        return if (map.values.all { it.isNullOrEmpty() }) null else map
    }

    private fun saveImageToCameraAlbum(filePath: String): Boolean {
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
        val timestamp = SimpleDateFormat("yyyyMMdd_HHmmss_SSS", Locale.US).format(Date())
        val displayName = "IMG_$timestamp.$ext"

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val resolver = applicationContext.contentResolver
            val values = ContentValues().apply {
                put(MediaStore.Images.Media.DISPLAY_NAME, displayName)
                put(MediaStore.Images.Media.MIME_TYPE, mimeType)
                put(
                    MediaStore.Images.Media.RELATIVE_PATH,
                    "${Environment.DIRECTORY_DCIM}/Camera"
                )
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
            val cameraDir = File(
                Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DCIM),
                "Camera"
            )
            if (!cameraDir.exists()) {
                cameraDir.mkdirs()
            }
            val dest = File(cameraDir, displayName)
            FileInputStream(source).use { input ->
                FileOutputStream(dest).use { out ->
                    input.copyTo(out, 16 * 1024)
                    out.flush()
                }
            }
            MediaScannerConnection.scanFile(
                applicationContext,
                arrayOf(dest.absolutePath),
                arrayOf(mimeType),
                null
            )
            return true
        }
    }

    override fun onDestroy() {
        orientationListener?.disable()
        orientationListener = null
        ioExecutor.shutdown()
        super.onDestroy()
    }
}
