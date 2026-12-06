package com.seerking.gongcheng_suipai.channels

import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.Handler
import android.view.KeyEvent
import android.view.OrientationEventListener
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import kotlin.math.abs

/**
 * 设备重力方向、电子罗盘方位角与音量键快门事件通道。
 */
class SensorChannelHandler(
    private val appContext: Context,
    private val mainHandler: Handler,
    private val isAlive: () -> Boolean
) {
    companion object {
        const val DEVICE_ORIENTATION_CHANNEL =
            "com.seerking.gongcheng_suipai/device_orientation"
        const val VOLUME_SHUTTER_CHANNEL =
            "com.seerking.gongcheng_suipai/volume_shutter"
        const val COMPASS_HEADING_CHANNEL =
            "com.seerking.gongcheng_suipai/compass_heading"
    }

    private var orientationListener: OrientationEventListener? = null
    private var volumeShutterSink: EventChannel.EventSink? = null
    private var compassSensorManager: SensorManager? = null
    private var compassListener: SensorEventListener? = null

    fun register(messenger: BinaryMessenger) {
        EventChannel(messenger, VOLUME_SHUTTER_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    volumeShutterSink = events
                }

                override fun onCancel(arguments: Any?) {
                    volumeShutterSink = null
                }
            })

        EventChannel(messenger, DEVICE_ORIENTATION_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                private var lastQuarterTurns = 0

                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    orientationListener?.disable()
                    lastQuarterTurns = 0
                    events?.success(0)

                    val listener = object : OrientationEventListener(
                        appContext,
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
                                if (isAlive()) {
                                    mainHandler.post {
                                        if (isAlive()) events?.success(nextTurns)
                                    }
                                }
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

        EventChannel(messenger, COMPASS_HEADING_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    stopCompass()
                    val sm = appContext.getSystemService(Context.SENSOR_SERVICE) as? SensorManager
                        ?: return
                    val rotSensor = sm.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR) ?: return
                    val rotationMatrix = FloatArray(9)
                    val orientationAngles = FloatArray(3)
                    var lastEmitted = -999.0
                    var lastEmitAt = 0L

                    val listener = object : SensorEventListener {
                        override fun onSensorChanged(event: SensorEvent) {
                            val now = System.currentTimeMillis()
                            if (now - lastEmitAt < 200L) return
                            SensorManager.getRotationMatrixFromVector(rotationMatrix, event.values)
                            SensorManager.getOrientation(rotationMatrix, orientationAngles)
                            var azimuthDeg = Math.toDegrees(orientationAngles[0].toDouble())
                            if (azimuthDeg < 0) azimuthDeg += 360.0
                            azimuthDeg %= 360.0

                            val delta = abs(azimuthDeg - lastEmitted)
                            val wrappedDelta = if (delta > 180.0) 360.0 - delta else delta
                            if (lastEmitted < 0 || wrappedDelta >= 2.0) {
                                lastEmitted = azimuthDeg
                                lastEmitAt = now
                                if (isAlive()) {
                                    mainHandler.post {
                                        if (isAlive()) events?.success(azimuthDeg)
                                    }
                                }
                            }
                        }

                        override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}
                    }
                    compassSensorManager = sm
                    compassListener = listener
                    sm.registerListener(listener, rotSensor, SensorManager.SENSOR_DELAY_UI)
                }

                override fun onCancel(arguments: Any?) {
                    stopCompass()
                }
            })
    }

    private fun stopCompass() {
        val listener = compassListener
        if (listener != null) {
            compassSensorManager?.unregisterListener(listener)
        }
        compassListener = null
        compassSensorManager = null
    }

    fun handleKeyDown(keyCode: Int, event: KeyEvent?): Boolean {
        val sink = volumeShutterSink
        if (sink != null &&
            (keyCode == KeyEvent.KEYCODE_VOLUME_UP || keyCode == KeyEvent.KEYCODE_VOLUME_DOWN)
        ) {
            if (event?.repeatCount == 0) {
                sink.success(keyCode)
            }
            return true
        }
        return false
    }

    fun dispose() {
        orientationListener?.disable()
        orientationListener = null
        volumeShutterSink = null
        stopCompass()
    }
}
