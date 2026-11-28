import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import 'geocoding_service.dart';

/// 定位来源枚举值（与 Photos.locationSource 字段严格对齐）。
class LocationSourceType {
  LocationSourceType._();

  static const String liveGps = 'live_gps';
  static const String cachedGps = 'cached_gps';
  static const String projectPreset = 'project_preset';
  static const String failed = 'failed';
}

/// 定位结果（经纬度恒为原始 WGS-84，严禁伪造地址，遵守红线 5）。
class LocationResult {
  const LocationResult({
    this.wgs84Lat,
    this.wgs84Lng,
    required this.addressText,
    required this.locationSource,
    this.permissionDenied = false,
    this.serviceDisabled = false,
    this.failureReason,
  });

  final double? wgs84Lat;
  final double? wgs84Lng;
  final String addressText;
  final String locationSource;
  final bool permissionDenied;
  final bool serviceDisabled;
  final String? failureReason;
}

class _CachedPosition {
  const _CachedPosition({
    required this.lat,
    required this.lng,
    required this.addressText,
    required this.timestamp,
  });

  final double lat;
  final double lng;
  final String addressText;
  final DateTime timestamp;
}

/// 4 秒超时定位与四级降级调度服务（遵守红线 5）：
/// 1. 实时定位 (`live_gps`)：Android 强制优先走原生 `LocationManager`（不依赖 Google Play 服务，适配国内安卓机）
/// 2. 最近 5 分钟内有效缓存定位 (`cached_gps`)：含应用内存缓存与系统 `getLastKnownPosition`
/// 3. 当前项目预设地址 (`project_preset`)
/// 4. 定位失败 (`failed`，标注“定位失败”)
class LocationService {
  LocationService({
    required this.geocodingService,
    this.livePositionFetcher,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  static const Duration locationTimeout = Duration(seconds: 4);
  static const Duration cacheMaxAge = Duration(minutes: 5);

  final GeocodingService geocodingService;
  final Future<Position?> Function()? livePositionFetcher;
  final DateTime Function() _clock;

  _CachedPosition? _cache;

  /// 执行一次定位调度，最长阻塞不超过 4 秒（绝不阻塞拍照）。
  Future<LocationResult> resolveLocation({
    String? projectPresetAddress,
    bool requestPermissionIfNeeded = false,
  }) async {
    var permissionDenied = false;
    var serviceDisabled = false;
    String? failureReason;

    try {
      Position? position;
      if (livePositionFetcher != null) {
        position = await livePositionFetcher!().timeout(locationTimeout);
      } else {
        final serviceEnabled = await Geolocator.isLocationServiceEnabled();
        if (!serviceEnabled) {
          serviceDisabled = true;
          failureReason = '手机未开启系统定位（GPS）开关';
        } else {
          var permission = await Geolocator.checkPermission();
          if (permission == LocationPermission.denied &&
              requestPermissionIfNeeded) {
            permission = await Geolocator.requestPermission();
          }
          if (permission == LocationPermission.denied ||
              permission == LocationPermission.deniedForever) {
            permissionDenied = true;
            failureReason = '未授予「工程随拍」定位权限';
          } else {
            position = await _fetchAndroidFriendlyPosition();
            if (position == null) {
              failureReason = '室内 GPS 信号弱（4 秒定位超时）';
            }
          }
        }
      }

      if (position != null) {
        final resolvedAddress = await geocodingService.reverseGeocode(
          wgs84Lat: position.latitude,
          wgs84Lng: position.longitude,
          timeout: const Duration(seconds: 4),
        );
        final addressText =
            (resolvedAddress != null && resolvedAddress.trim().isNotEmpty)
                ? resolvedAddress.trim()
                : ((projectPresetAddress ?? '').trim().isNotEmpty
                    ? '${projectPresetAddress!.trim()}（已定位GPS）'
                    : '已获取实时GPS（未配置地址解析Key）');

        _cache = _CachedPosition(
          lat: position.latitude,
          lng: position.longitude,
          addressText: addressText,
          timestamp: _clock(),
        );

        return LocationResult(
          wgs84Lat: position.latitude,
          wgs84Lng: position.longitude,
          addressText: addressText,
          locationSource: LocationSourceType.liveGps,
        );
      }
    } catch (_) {
      failureReason ??= '定位超时或信号不可用';
    }

    // 降级 2A：最近 5 分钟内应用内存缓存定位
    final cached = _cache;
    if (cached != null && _clock().difference(cached.timestamp) <= cacheMaxAge) {
      return LocationResult(
        wgs84Lat: cached.lat,
        wgs84Lng: cached.lng,
        addressText: cached.addressText,
        locationSource: LocationSourceType.cachedGps,
        permissionDenied: permissionDenied,
        serviceDisabled: serviceDisabled,
        failureReason: failureReason,
      );
    }

    // 降级 2B：系统最近 5 分钟内已知位置（无需等待冷启动搜星）
    if (livePositionFetcher == null && !permissionDenied && !serviceDisabled) {
      final sysLast = await _fetchSystemLastKnownPosition();
      if (sysLast != null) {
        final age = _clock().difference(sysLast.timestamp);
        if (age <= cacheMaxAge) {
          final resolvedAddress = await geocodingService.reverseGeocode(
            wgs84Lat: sysLast.latitude,
            wgs84Lng: sysLast.longitude,
            timeout: const Duration(seconds: 2),
          );
          final addressText =
              (resolvedAddress != null && resolvedAddress.trim().isNotEmpty)
                  ? resolvedAddress.trim()
                  : ((projectPresetAddress ?? '').trim().isNotEmpty
                      ? '${projectPresetAddress!.trim()}（缓存GPS）'
                      : '已获取缓存GPS（未配置地址解析Key）');
          return LocationResult(
            wgs84Lat: sysLast.latitude,
            wgs84Lng: sysLast.longitude,
            addressText: addressText,
            locationSource: LocationSourceType.cachedGps,
          );
        }
      }
    }

    // 降级 3：当前项目预设地址
    final preset = (projectPresetAddress ?? '').trim();
    if (preset.isNotEmpty) {
      return LocationResult(
        addressText: preset,
        locationSource: LocationSourceType.projectPreset,
        permissionDenied: permissionDenied,
        serviceDisabled: serviceDisabled,
        failureReason: failureReason,
      );
    }

    // 降级 4：定位失败（严禁伪造地址）
    return LocationResult(
      addressText: '定位失败',
      locationSource: LocationSourceType.failed,
      permissionDenied: permissionDenied,
      serviceDisabled: serviceDisabled,
      failureReason: failureReason ?? '定位失败',
    );
  }

  /// 兼容国内无 GMS 设备的原生定位策略：优先使用 Android 原生 LocationManager。
  Future<Position?> _fetchAndroidFriendlyPosition() async {
    if (Platform.isAndroid) {
      try {
        return await Geolocator.getCurrentPosition(
          locationSettings: AndroidSettings(
            accuracy: LocationAccuracy.medium,
            forceLocationManager: true,
            timeLimit: locationTimeout,
          ),
        ).timeout(locationTimeout);
      } catch (_) {
        // 若 LocationManager 超时，再快速尝试默认 FusedLocationProvider
        try {
          return await Geolocator.getCurrentPosition(
            locationSettings: AndroidSettings(
              accuracy: LocationAccuracy.low,
              forceLocationManager: false,
              timeLimit: const Duration(seconds: 2),
            ),
          ).timeout(const Duration(seconds: 2));
        } catch (_) {
          return null;
        }
      }
    }

    try {
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: locationTimeout,
        ),
      ).timeout(locationTimeout);
    } catch (_) {
      return null;
    }
  }

  Future<Position?> _fetchSystemLastKnownPosition() async {
    try {
      return await Geolocator.getLastKnownPosition(
        forceAndroidLocationManager: Platform.isAndroid,
      );
    } catch (_) {
      try {
        return await Geolocator.getLastKnownPosition();
      } catch (_) {
        return null;
      }
    }
  }

  Future<bool> openAppSettings() => Geolocator.openAppSettings();
  Future<bool> openLocationSettings() => Geolocator.openLocationSettings();
}

final locationServiceProvider = Provider<LocationService>((ref) {
  return LocationService(
    geocodingService: ref.watch(geocodingServiceProvider),
  );
});
