import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 国内逆地理编码抽象接口（严禁接入 Google Geocoding API，遵守红线 5）。
abstract class GeocodingService {
  Future<String?> reverseGeocode({
    required double wgs84Lat,
    required double wgs84Lng,
    Duration timeout = const Duration(seconds: 4),
  });
}

/// Android 系统内置原生 Geocoder 实现（免 API Key，国内机型自动调用厂商位置服务）。
class NativeAndroidGeocodingService extends GeocodingService {
  static const MethodChannel _channel =
      MethodChannel('com.seerking.gongcheng_suipai/geocoder');

  @override
  Future<String?> reverseGeocode({
    required double wgs84Lat,
    required double wgs84Lng,
    Duration timeout = const Duration(seconds: 4),
  }) async {
    if (!Platform.isAndroid) return null;
    try {
      final addr = await _channel
          .invokeMethod<String>(
            'reverseGeocodeNative',
            <String, Object?>{
              'lat': wgs84Lat,
              'lng': wgs84Lng,
            },
          )
          .timeout(timeout);
      if (addr != null && addr.trim().isNotEmpty) {
        return addr.trim();
      }
      return null;
    } catch (_) {
      return null;
    }
  }
}

final geocodingServiceProvider = Provider<GeocodingService>((ref) {
  return NativeAndroidGeocodingService();
});
