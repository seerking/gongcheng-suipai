package com.seerking.gongcheng_suipai

import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.view.KeyEvent
import com.seerking.gongcheng_suipai.channels.AppUpdaterChannelHandler
import com.seerking.gongcheng_suipai.channels.ConfigTransferChannelHandler
import com.seerking.gongcheng_suipai.channels.GalleryChannelHandler
import com.seerking.gongcheng_suipai.channels.GeocoderChannelHandler
import com.seerking.gongcheng_suipai.channels.ImageEncoderChannelHandler
import com.seerking.gongcheng_suipai.channels.SensorChannelHandler
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    // 使用有界线程池替代无界 CachedThreadPool，避免连拍与并发 I/O 线程膨胀。
    private val ioExecutor = Executors.newFixedThreadPool(3)
    private val mainHandler = Handler(Looper.getMainLooper())

    @Volatile
    private var isActivityDestroyed = false

    private var sensorHandler: SensorChannelHandler? = null
    private var updaterHandler: AppUpdaterChannelHandler? = null
    private var configTransferHandler: ConfigTransferChannelHandler? = null

    private fun isAlive(): Boolean = !isActivityDestroyed && !isFinishing && !isDestroyed

    override fun onKeyDown(keyCode: Int, event: KeyEvent?): Boolean {
        if (sensorHandler?.handleKeyDown(keyCode, event) == true) {
            return true
        }
        return super.onKeyDown(keyCode, event)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        sensorHandler = SensorChannelHandler(
            appContext = applicationContext,
            mainHandler = mainHandler,
            isAlive = ::isAlive
        ).also { it.register(messenger) }

        GalleryChannelHandler(
            appContext = applicationContext,
            ioExecutor = ioExecutor,
            mainHandler = mainHandler,
            isAlive = ::isAlive
        ).register(messenger)

        GeocoderChannelHandler(
            appContext = applicationContext,
            ioExecutor = ioExecutor,
            mainHandler = mainHandler,
            isAlive = ::isAlive
        ).register(messenger)

        ImageEncoderChannelHandler(
            ioExecutor = ioExecutor,
            mainHandler = mainHandler,
            isAlive = ::isAlive
        ).register(messenger)

        updaterHandler = AppUpdaterChannelHandler(
            activity = this,
            ioExecutor = ioExecutor,
            mainHandler = mainHandler,
            isAlive = ::isAlive
        ).also { it.register(messenger) }

        configTransferHandler = ConfigTransferChannelHandler(
            activity = this,
            ioExecutor = ioExecutor,
            mainHandler = mainHandler,
            isAlive = ::isAlive
        ).also { it.register(messenger) }
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (configTransferHandler?.handleActivityResult(requestCode, resultCode, data) == true) {
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
    }

    override fun onDestroy() {
        isActivityDestroyed = true
        sensorHandler?.dispose()
        sensorHandler = null
        updaterHandler?.dispose()
        updaterHandler = null
        configTransferHandler?.dispose()
        configTransferHandler = null
        ioExecutor.shutdownNow()
        super.onDestroy()
    }
}
