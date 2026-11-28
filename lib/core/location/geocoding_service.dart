import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'coordinate_converter.dart';

/// 国内逆地理编码服务商类型（严禁接入 Google Geocoding API，遵守红线 5）。
enum GeocodingProviderType {
  amap,
  tencent,
}

/// 逆地理编码配置（可在设置页动态配置 API Key；未配置时安全跳过）。
class GeocodingConfig {
  const GeocodingConfig({
    this.provider = GeocodingProviderType.amap,
    this.apiKey = '',
  });

  final GeocodingProviderType provider;
  final String apiKey;

  bool get isConfigured => apiKey.trim().isNotEmpty;
}

/// 国内逆地理编码抽象接口：入参统一为 WGS-84，实现层内部转换为 GCJ-02 后请求服务。
abstract class GeocodingService {
  Future<String?> reverseGeocode({
    required double wgs84Lat,
    required double wgs84Lng,
    Duration timeout = const Duration(seconds: 3),
  });
}

/// 高德地图逆地理编码实现（自动执行 WGS-84 -> GCJ-02 转换）。
class AmapGeocodingService implements GeocodingService {
  AmapGeocodingService({
    required this.apiKey,
    http.Client? httpClient,
  }) : _httpClient = httpClient ?? http.Client();

  final String apiKey;
  final http.Client _httpClient;

  @override
  Future<String?> reverseGeocode({
    required double wgs84Lat,
    required double wgs84Lng,
    Duration timeout = const Duration(seconds: 3),
  }) async {
    final key = apiKey.trim();
    if (key.isEmpty) return null;

    final gcj = CoordinateConverter.wgs84ToGcj02(wgs84Lat, wgs84Lng);
    final uri = Uri.https('restapi.amap.com', '/v3/geocode/regeo', <String, String>{
      'key': key,
      'location':
          '${gcj.longitude.toStringAsFixed(6)},${gcj.latitude.toStringAsFixed(6)}',
      'extensions': 'base',
      'radius': '200',
    });

    try {
      final response = await _httpClient.get(uri).timeout(timeout);
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(response.body);
      if (decoded is! Map) return null;
      if (decoded['status']?.toString() != '1') return null;
      final regeocode = decoded['regeocode'];
      if (regeocode is Map) {
        final formatted = regeocode['formatted_address'];
        if (formatted is String && formatted.trim().isNotEmpty) {
          return formatted.trim();
        }
      }
      return null;
    } catch (_) {
      return null;
    }
  }
}

/// 腾讯位置服务逆地理编码实现（自动执行 WGS-84 -> GCJ-02 转换）。
class TencentGeocodingService implements GeocodingService {
  TencentGeocodingService({
    required this.apiKey,
    http.Client? httpClient,
  }) : _httpClient = httpClient ?? http.Client();

  final String apiKey;
  final http.Client _httpClient;

  @override
  Future<String?> reverseGeocode({
    required double wgs84Lat,
    required double wgs84Lng,
    Duration timeout = const Duration(seconds: 3),
  }) async {
    final key = apiKey.trim();
    if (key.isEmpty) return null;

    final gcj = CoordinateConverter.wgs84ToGcj02(wgs84Lat, wgs84Lng);
    final uri = Uri.https('apis.map.qq.com', '/ws/geocoder/v1/', <String, String>{
      'key': key,
      'location':
          '${gcj.latitude.toStringAsFixed(6)},${gcj.longitude.toStringAsFixed(6)}',
      'get_poi': '0',
    });

    try {
      final response = await _httpClient.get(uri).timeout(timeout);
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(response.body);
      if (decoded is! Map) return null;
      if (decoded['status'] != 0) return null;
      final result = decoded['result'];
      if (result is Map) {
        final address = result['address'];
        if (address is String && address.trim().isNotEmpty) {
          return address.trim();
        }
      }
      return null;
    } catch (_) {
      return null;
    }
  }
}

final geocodingConfigProvider =
    NotifierProvider<GeocodingConfigNotifier, GeocodingConfig>(
  GeocodingConfigNotifier.new,
);

class GeocodingConfigNotifier extends Notifier<GeocodingConfig> {
  @override
  GeocodingConfig build() => const GeocodingConfig();

  void updateConfig(GeocodingConfig config) {
    state = config;
  }
}

final geocodingServiceProvider = Provider<GeocodingService>((ref) {
  final config = ref.watch(geocodingConfigProvider);
  switch (config.provider) {
    case GeocodingProviderType.amap:
      return AmapGeocodingService(apiKey: config.apiKey);
    case GeocodingProviderType.tencent:
      return TencentGeocodingService(apiKey: config.apiKey);
  }
});
