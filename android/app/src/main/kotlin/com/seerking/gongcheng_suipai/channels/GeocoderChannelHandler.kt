package com.seerking.gongcheng_suipai.channels

import android.content.Context
import android.location.Address
import android.location.Geocoder
import android.os.Build
import android.os.Handler
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.Locale
import java.util.concurrent.ExecutorService

/**
 * Android 原生 Geocoder 逆地理编码通道。
 */
class GeocoderChannelHandler(
    private val appContext: Context,
    private val ioExecutor: ExecutorService,
    private val mainHandler: Handler,
    private val isAlive: () -> Boolean
) : MethodChannel.MethodCallHandler {

    companion object {
        const val CHANNEL_NAME = "com.seerking.gongcheng_suipai/geocoder"
    }

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, CHANNEL_NAME).setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val structured = when (call.method) {
            "reverseGeocodeNative" -> false
            "reverseGeocodeStructured" -> true
            else -> {
                result.notImplemented()
                return
            }
        }

        val lat = call.argument<Double>("lat")
        val lng = call.argument<Double>("lng")
        if (lat == null || lng == null) {
            result.error("INVALID_ARGS", "Missing lat/lng", null)
            return
        }
        if (!Geocoder.isPresent()) {
            result.success(null)
            return
        }

        val geocoder = Geocoder(appContext, Locale.CHINA)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            geocoder.getFromLocation(lat, lng, 1, object : Geocoder.GeocodeListener {
                override fun onGeocode(addresses: MutableList<Address>) {
                    val payload: Any? = if (structured) {
                        addressToMap(addresses.firstOrNull())
                    } else {
                        formatAndroidAddress(addresses.firstOrNull())
                    }
                    postSuccess(result, payload)
                }

                override fun onError(errorMessage: String?) {
                    postSuccess(result, null)
                }
            })
        } else {
            ioExecutor.execute {
                try {
                    @Suppress("DEPRECATION")
                    val addresses = geocoder.getFromLocation(lat, lng, 1)
                    val payload: Any? = if (structured) {
                        addressToMap(addresses?.firstOrNull())
                    } else {
                        formatAndroidAddress(addresses?.firstOrNull())
                    }
                    postSuccess(result, payload)
                } catch (_: Exception) {
                    postSuccess(result, null)
                }
            }
        }
    }

    private fun postSuccess(result: MethodChannel.Result, value: Any?) {
        if (!isAlive()) return
        mainHandler.post {
            if (isAlive()) result.success(value)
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
}
