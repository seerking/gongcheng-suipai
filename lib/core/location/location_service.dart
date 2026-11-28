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
  });

  final double? wgs84Lat;
  final double? wgs84Lng;
  final String addressText;
  final String locationSource;
  final bool permissionDenied;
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
/// 1. 实时定位 (`live_gps`)
/// 2. 最近 5 分钟内有效缓存定位 (`cached_gps`)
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

    try {
      Position? position;
      if (livePositionFetcher != null) {
        position = await livePositionFetcher!().timeout(locationTimeout);
      } else {
        final serviceEnabled = await Geolocator.isLocationServiceEnabled();
        if (serviceEnabled) {
          var permission = await Geolocator.checkPermission();
          if (permission == LocationPermission.denied &&
              requestPermissionIfNeeded) {
            permission = await Geolocator.requestPermission();
          }
          if (permission == LocationPermission.denied ||
              permission == LocationPermission.deniedForever) {
            permissionDenied = true;
          } else {
            position = await Geolocator.getCurrentPosition(
              locationSettings: const LocationSettings(
                accuracy: LocationAccuracy.high,
                timeLimit: locationTimeout,
              ),
            ).timeout(locationTimeout);
          }
        }
      }

      if (position != null) {
        final resolvedAddress = await geocodingService.reverseGeocode(
          wgs84Lat: position.latitude,
          wgs84Lng: position.longitude,
          timeout: const Duration(seconds: 2),
        );
        final addressText =
            (resolvedAddress != null && resolvedAddress.trim().isNotEmpty)
                ? resolvedAddress.trim()
                : '已获取实时GPS（离线/未配置地址解析）';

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
      // 超时或断网/异常安全进入降级分支
    }

    // 降级 2：最近 5 分钟内有效缓存定位
    final cached = _cache;
    if (cached != null && _clock().difference(cached.timestamp) <= cacheMaxAge) {
      return LocationResult(
        wgs84Lat: cached.lat,
        wgs84Lng: cached.lng,
        addressText: cached.addressText,
        locationSource: LocationSourceType.cachedGps,
        permissionDenied: permissionDenied,
      );
    }

    // 降级 3：当前项目预设地址
    final preset = (projectPresetAddress ?? '').trim();
    if (preset.isNotEmpty) {
      return LocationResult(
        addressText: preset,
        locationSource: LocationSourceType.projectPreset,
        permissionDenied: permissionDenied,
      );
    }

    // 降级 4：定位失败（严禁伪造地址）
    return LocationResult(
      addressText: '定位失败',
      locationSource: LocationSourceType.failed,
      permissionDenied: permissionDenied,
    );
  }

  Future<bool> openAppSettings() => Geolocator.openAppSettings();
  Future<bool> openLocationSettings() => Geolocator.openLocationSettings();
}

final locationServiceProvider = Provider<LocationService>((ref) {
  return LocationService(
    geocodingService: ref.watch(geocodingServiceProvider),
  );
});
