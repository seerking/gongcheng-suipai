import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'coordinate_converter.dart';

/// 国内逆地理编码服务商类型（严禁接入 Google Geocoding API，遵守红线 5）。
enum GeocodingProviderType {
  amap,
  tencent,
}

/// 逆地理编码配置（可在设置页动态配置 API Key；未配置时自动降级使用系统原生解析）。
class GeocodingConfig {
  const GeocodingConfig({
    this.provider = GeocodingProviderType.amap,
    this.apiKey = '',
  });

  final GeocodingProviderType provider;
  final String apiKey;

  bool get isConfigured => apiKey.trim().isNotEmpty;
}

/// 逆地理编码诊断结果（便于设置页「测试解析」展示精确原因）。
class GeocodingDiagnosticResult {
  const GeocodingDiagnosticResult({
    this.address,
    this.errorDetail,
    required this.sourceName,
  });

  final String? address;
  final String? errorDetail;
  final String sourceName;

  bool get isSuccess => address != null && address!.trim().isNotEmpty;
}

/// 国内逆地理编码抽象接口：入参统一为 WGS-84，实现层内部转换为 GCJ-02 后请求服务。
abstract class GeocodingService {
  Future<String?> reverseGeocode({
    required double wgs84Lat,
    required double wgs84Lng,
    Duration timeout = const Duration(seconds: 4),
  });

  Future<GeocodingDiagnosticResult> reverseGeocodeWithDiagnostic({
    required double wgs84Lat,
    required double wgs84Lng,
    Duration timeout = const Duration(seconds: 4),
  }) async {
    final addr = await reverseGeocode(
      wgs84Lat: wgs84Lat,
      wgs84Lng: wgs84Lng,
      timeout: timeout,
    );
    return GeocodingDiagnosticResult(
      address: addr,
      sourceName: runtimeType.toString(),
    );
  }
}

/// 高德地图逆地理编码实现（自动执行 WGS-84 -> GCJ-02 转换）。
class AmapGeocodingService extends GeocodingService {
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
    Duration timeout = const Duration(seconds: 4),
  }) async {
    final res = await reverseGeocodeWithDiagnostic(
      wgs84Lat: wgs84Lat,
      wgs84Lng: wgs84Lng,
      timeout: timeout,
    );
    return res.address;
  }

  @override
  Future<GeocodingDiagnosticResult> reverseGeocodeWithDiagnostic({
    required double wgs84Lat,
    required double wgs84Lng,
    Duration timeout = const Duration(seconds: 4),
  }) async {
    final key = apiKey.trim();
    if (key.isEmpty) {
      return const GeocodingDiagnosticResult(
        sourceName: '高德地图',
        errorDetail: '未配置高德 Web 服务 API Key',
      );
    }

    final gcj = CoordinateConverter.wgs84ToGcj02(wgs84Lat, wgs84Lng);
    final uri =
        Uri.https('restapi.amap.com', '/v3/geocode/regeo', <String, String>{
      'key': key,
      'location':
          '${gcj.longitude.toStringAsFixed(6)},${gcj.latitude.toStringAsFixed(6)}',
      'extensions': 'base',
      'radius': '200',
    });

    try {
      final response = await _httpClient.get(uri).timeout(timeout);
      if (response.statusCode != 200) {
        return GeocodingDiagnosticResult(
          sourceName: '高德地图',
          errorDetail: 'HTTP ${response.statusCode}',
        );
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map) {
        return const GeocodingDiagnosticResult(
          sourceName: '高德地图',
          errorDetail: '响应格式异常',
        );
      }
      if (decoded['status']?.toString() != '1') {
        final info = decoded['info']?.toString() ?? '未知错误';
        final hint = info == 'USERKEY_PLAT_NOMATCH'
            ? '（请申请高德「Web服务」类型 Key，而非 Android SDK Key）'
            : '';
        return GeocodingDiagnosticResult(
          sourceName: '高德地图',
          errorDetail: '$info$hint',
        );
      }
      final regeocode = decoded['regeocode'];
      if (regeocode is Map) {
        final formatted = regeocode['formatted_address'];
        if (formatted is String && formatted.trim().isNotEmpty) {
          return GeocodingDiagnosticResult(
            sourceName: '高德地图',
            address: formatted.trim(),
          );
        }
      }
      return const GeocodingDiagnosticResult(
        sourceName: '高德地图',
        errorDetail: '未返回有效街道地址',
      );
    } catch (e) {
      return GeocodingDiagnosticResult(
        sourceName: '高德地图',
        errorDetail: '网络请求超时或失败：$e',
      );
    }
  }
}

/// 腾讯位置服务逆地理编码实现（自动执行 WGS-84 -> GCJ-02 转换）。
class TencentGeocodingService extends GeocodingService {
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
    Duration timeout = const Duration(seconds: 4),
  }) async {
    final res = await reverseGeocodeWithDiagnostic(
      wgs84Lat: wgs84Lat,
      wgs84Lng: wgs84Lng,
      timeout: timeout,
    );
    return res.address;
  }

  @override
  Future<GeocodingDiagnosticResult> reverseGeocodeWithDiagnostic({
    required double wgs84Lat,
    required double wgs84Lng,
    Duration timeout = const Duration(seconds: 4),
  }) async {
    final key = apiKey.trim();
    if (key.isEmpty) {
      return const GeocodingDiagnosticResult(
        sourceName: '腾讯位置服务',
        errorDetail: '未配置腾讯位置服务 API Key',
      );
    }

    final gcj = CoordinateConverter.wgs84ToGcj02(wgs84Lat, wgs84Lng);
    final uri =
        Uri.https('apis.map.qq.com', '/ws/geocoder/v1/', <String, String>{
      'key': key,
      'location':
          '${gcj.latitude.toStringAsFixed(6)},${gcj.longitude.toStringAsFixed(6)}',
      'get_poi': '0',
    });

    try {
      final response = await _httpClient.get(uri).timeout(timeout);
      if (response.statusCode != 200) {
        return GeocodingDiagnosticResult(
          sourceName: '腾讯位置服务',
          errorDetail: 'HTTP ${response.statusCode}',
        );
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map) {
        return const GeocodingDiagnosticResult(
          sourceName: '腾讯位置服务',
          errorDetail: '响应格式异常',
        );
      }
      if (decoded['status'] != 0) {
        final msg = decoded['message']?.toString() ?? '未知错误';
        return GeocodingDiagnosticResult(
          sourceName: '腾讯位置服务',
          errorDetail: '$msg（请确认已勾选「WebServiceAPI」权限）',
        );
      }
      final result = decoded['result'];
      if (result is Map) {
        final address = result['address'];
        if (address is String && address.trim().isNotEmpty) {
          return GeocodingDiagnosticResult(
            sourceName: '腾讯位置服务',
            address: address.trim(),
          );
        }
      }
      return const GeocodingDiagnosticResult(
        sourceName: '腾讯位置服务',
        errorDetail: '未返回有效街道地址',
      );
    } catch (e) {
      return GeocodingDiagnosticResult(
        sourceName: '腾讯位置服务',
        errorDetail: '网络请求超时或失败：$e',
      );
    }
  }
}

/// Android 系统内置原生 Geocoder 兜底实现（免 API Key，国内机型走系统自带厂商位置服务）。
class NativeAndroidGeocodingService extends GeocodingService {
  static const MethodChannel _channel =
      MethodChannel('com.seerking.gongcheng_suipai/geocoder');

  @override
  Future<String?> reverseGeocode({
    required double wgs84Lat,
    required double wgs84Lng,
    Duration timeout = const Duration(seconds: 4),
  }) async {
    final res = await reverseGeocodeWithDiagnostic(
      wgs84Lat: wgs84Lat,
      wgs84Lng: wgs84Lng,
      timeout: timeout,
    );
    return res.address;
  }

  @override
  Future<GeocodingDiagnosticResult> reverseGeocodeWithDiagnostic({
    required double wgs84Lat,
    required double wgs84Lng,
    Duration timeout = const Duration(seconds: 4),
  }) async {
    if (!Platform.isAndroid) {
      return const GeocodingDiagnosticResult(
        sourceName: '系统原生解析',
        errorDetail: '仅支持 Android 设备',
      );
    }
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
        return GeocodingDiagnosticResult(
          sourceName: '系统原生解析',
          address: addr.trim(),
        );
      }
      return const GeocodingDiagnosticResult(
        sourceName: '系统原生解析',
        errorDetail: '系统 Geocoder 未返回地址（建议在设置中配置高德/腾讯 Web 服务 Key）',
      );
    } catch (e) {
      return GeocodingDiagnosticResult(
        sourceName: '系统原生解析',
        errorDetail: '系统解析不可用：$e',
      );
    }
  }
}

/// 组合调度器：优先使用已配置的高德/腾讯 Key；未配置或失败时自动回退 Android 系统原生解析。
class FallbackGeocodingService extends GeocodingService {
  FallbackGeocodingService({
    required this.primary,
    required this.hasPrimaryKey,
    GeocodingService? nativeFallback,
  }) : _nativeFallback = nativeFallback ?? NativeAndroidGeocodingService();

  final GeocodingService primary;
  final bool hasPrimaryKey;
  final GeocodingService _nativeFallback;

  @override
  Future<String?> reverseGeocode({
    required double wgs84Lat,
    required double wgs84Lng,
    Duration timeout = const Duration(seconds: 4),
  }) async {
    final res = await reverseGeocodeWithDiagnostic(
      wgs84Lat: wgs84Lat,
      wgs84Lng: wgs84Lng,
      timeout: timeout,
    );
    return res.address;
  }

  @override
  Future<GeocodingDiagnosticResult> reverseGeocodeWithDiagnostic({
    required double wgs84Lat,
    required double wgs84Lng,
    Duration timeout = const Duration(seconds: 4),
  }) async {
    GeocodingDiagnosticResult? primaryRes;
    if (hasPrimaryKey) {
      primaryRes = await primary.reverseGeocodeWithDiagnostic(
        wgs84Lat: wgs84Lat,
        wgs84Lng: wgs84Lng,
        timeout: timeout,
      );
      if (primaryRes.isSuccess) return primaryRes;
    }

    final nativeRes = await _nativeFallback.reverseGeocodeWithDiagnostic(
      wgs84Lat: wgs84Lat,
      wgs84Lng: wgs84Lng,
      timeout: timeout,
    );
    if (nativeRes.isSuccess) return nativeRes;

    // 若都失败，优先返回已配置服务商的精确错误原因便于排查 Key 问题
    return primaryRes ?? nativeRes;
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
  final primary = switch (config.provider) {
    GeocodingProviderType.amap => AmapGeocodingService(apiKey: config.apiKey),
    GeocodingProviderType.tencent =>
      TencentGeocodingService(apiKey: config.apiKey),
  };
  return FallbackGeocodingService(
    primary: primary,
    hasPrimaryKey: config.isConfigured,
  );
});
