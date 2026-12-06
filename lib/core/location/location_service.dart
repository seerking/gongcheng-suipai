import 'dart:async';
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
    this.altitude,
    this.heading,
    required this.addressText,
    required this.locationSource,
    this.structuredAddress,
    this.permissionDenied = false,
    this.serviceDisabled = false,
    this.failureReason,
  });

  final double? wgs84Lat;
  final double? wgs84Lng;
  final double? altitude;
  final double? heading;
  final String addressText;
  final String locationSource;

  /// 结构化逆地理结果（用于离线即时切换极简/标准/详细显示档位）。
  final GeocodedAddress? structuredAddress;
  final bool permissionDenied;
  final bool serviceDisabled;
  final String? failureReason;
}

class _CachedPosition {
  const _CachedPosition({
    required this.lat,
    required this.lng,
    this.altitude,
    this.heading,
    required this.accuracy,
    required this.addressText,
    this.structuredAddress,
    required this.timestamp,
  });

  final double lat;
  final double lng;
  final double? altitude;
  final double? heading;
  final double accuracy;
  final String addressText;
  final GeocodedAddress? structuredAddress;
  final DateTime timestamp;
}

/// 4 秒超时定位与四级降级调度服务（遵守红线 5）：
/// 1. 实时定位 (`live_gps`)：Android 并发启用卫星 GPS（高精度）与网络定位（室内兜底），择优取精度更高者
/// 2. 最近 5 分钟内有效缓存定位 (`cached_gps`)：高精度缓存保留 5 分钟，粗略基站缓存仅保留 30 秒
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
  static const Duration coarseCacheMaxAge = Duration(seconds: 30);
  static const double coarseAccuracyThresholdMeters = 80.0;
  static const double highAccuracyShortCircuitMeters = 35.0;

  final GeocodingService geocodingService;
  final Future<Position?> Function()? livePositionFetcher;
  final DateTime Function() _clock;

  _CachedPosition? _cache;

  static double? _extractValidAltitude(Position p) {
    if (!p.altitude.isFinite) return null;
    // 部分网络定位固定返回 altitude=0 且 altitudeAccuracy=0，仅在有高度精度或非零有效值时采用。
    if (p.altitude == 0.0 && p.altitudeAccuracy <= 0.0) return null;
    if (p.altitude < -500.0 || p.altitude > 12000.0) return null;
    return p.altitude;
  }

  static double? _extractValidHeading(Position p) {
    if (!p.heading.isFinite || p.heading < 0 || p.heading > 360) return null;
    if (p.heading == 0.0 && p.headingAccuracy <= 0.0 && p.speed <= 0.1) {
      return null;
    }
    return p.heading % 360.0;
  }

  static String _formatResolved(
    GeocodedAddress? structured,
    AddressDetailLevel? detailLevel,
  ) {
    if (structured == null || structured.isEmpty) return '';
    if (detailLevel != null) {
      return AddressFormatter.format(structured, detailLevel).trim();
    }
    if (structured.hasStructuredFields) {
      return AddressFormatter.format(structured, AddressDetailLevel.standard)
          .trim();
    }
    return (structured.addressLine ?? '').trim();
  }

  /// 执行一次定位调度，最长阻塞不超过 4 秒（绝不阻塞拍照）。
  Future<LocationResult> resolveLocation({
    String? projectPresetAddress,
    bool requestPermissionIfNeeded = false,
    AddressDetailLevel? addressDetailLevel,
  }) async {
    final stopwatch = Stopwatch()..start();
    Duration remainingBudget() {
      final left = locationTimeout - stopwatch.elapsed;
      return left > Duration.zero ? left : Duration.zero;
    }

    var permissionDenied = false;
    var serviceDisabled = false;
    String? failureReason;
    final preset = (projectPresetAddress ?? '').trim();

    try {
      Position? position;
      if (livePositionFetcher != null) {
        final budget = remainingBudget();
        if (budget > Duration.zero) {
          position = await livePositionFetcher!().timeout(budget);
        }
      } else {
        final serviceBudget = remainingBudget();
        final serviceEnabled = serviceBudget > Duration.zero
            ? await Geolocator.isLocationServiceEnabled().timeout(serviceBudget)
            : false;
        if (!serviceEnabled) {
          serviceDisabled = true;
          failureReason = '手机未开启系统定位（GPS）开关';
        } else {
          final checkBudget = remainingBudget();
          var permission = checkBudget > Duration.zero
              ? await Geolocator.checkPermission().timeout(checkBudget)
              : LocationPermission.denied;
          if (permission == LocationPermission.denied &&
              requestPermissionIfNeeded) {
            final reqBudget = remainingBudget();
            if (reqBudget > Duration.zero) {
              permission =
                  await Geolocator.requestPermission().timeout(reqBudget);
            }
          }
          if (permission == LocationPermission.denied ||
              permission == LocationPermission.deniedForever) {
            permissionDenied = true;
            failureReason = '未授予「工程记录」定位权限';
          } else {
            position = await _fetchAndroidFriendlyPosition(remainingBudget());
            if (position == null) {
              failureReason = '室内 GPS 信号弱（4 秒定位超时）';
            }
          }
        }
      }

      if (position != null) {
        final alt = _extractValidAltitude(position);
        final hdg = _extractValidHeading(position);
        final geocodeBudget = remainingBudget();
        GeocodedAddress? structured;
        if (geocodeBudget > Duration.zero) {
          structured = await geocodingService.reverseGeocodeStructured(
            wgs84Lat: position.latitude,
            wgs84Lng: position.longitude,
            timeout: geocodeBudget,
          );
        }
        final trimmedAddr = _formatResolved(structured, addressDetailLevel);
        if (trimmedAddr.isNotEmpty) {
          _cache = _CachedPosition(
            lat: position.latitude,
            lng: position.longitude,
            altitude: alt,
            heading: hdg,
            accuracy: position.accuracy,
            addressText: trimmedAddr,
            structuredAddress: structured,
            // 使用本地时钟记录写入时间，避免设备系统时钟与 GPS fix 时间偏差导致缓存立即失效。
            timestamp: _clock(),
          );
          return LocationResult(
            wgs84Lat: position.latitude,
            wgs84Lng: position.longitude,
            altitude: alt,
            heading: hdg,
            addressText: trimmedAddr,
            structuredAddress: structured,
            locationSource: LocationSourceType.liveGps,
          );
        }
        if (preset.isNotEmpty) {
          return LocationResult(
            wgs84Lat: position.latitude,
            wgs84Lng: position.longitude,
            altitude: alt,
            heading: hdg,
            addressText: preset,
            locationSource: LocationSourceType.projectPreset,
            failureReason: '逆地理编码未返回地址，已使用项目预设地址',
          );
        }
        return LocationResult(
          wgs84Lat: position.latitude,
          wgs84Lng: position.longitude,
          altitude: alt,
          heading: hdg,
          addressText: '仅定位坐标（地址解析超时）',
          locationSource: LocationSourceType.liveGps,
        );
      }
    } catch (_) {
      failureReason ??= '定位超时或信号不可用';
    }

    // 降级 2A：应用内存缓存定位（高精度保留 5 分钟，粗略基站定位仅保留 30 秒防持续飘移）
    final cached = _cache;
    final effectiveCacheMaxAge = cached != null &&
            cached.accuracy > coarseAccuracyThresholdMeters
        ? coarseCacheMaxAge
        : cacheMaxAge;
    if (cached != null &&
        _clock().difference(cached.timestamp) <= effectiveCacheMaxAge) {
      final cachedFormatted = cached.structuredAddress != null &&
              addressDetailLevel != null
          ? AddressFormatter.format(
              cached.structuredAddress!,
              addressDetailLevel,
            ).trim()
          : cached.addressText;
      return LocationResult(
        wgs84Lat: cached.lat,
        wgs84Lng: cached.lng,
        altitude: cached.altitude,
        heading: cached.heading,
        addressText:
            cachedFormatted.isNotEmpty ? cachedFormatted : cached.addressText,
        structuredAddress: cached.structuredAddress,
        locationSource: LocationSourceType.cachedGps,
        permissionDenied: permissionDenied,
        serviceDisabled: serviceDisabled,
        failureReason: failureReason,
      );
    }

    // 降级 2B：系统最近 5 分钟内已知位置（无需等待冷启动搜星）
    if (livePositionFetcher == null &&
        !permissionDenied &&
        !serviceDisabled &&
        remainingBudget() > Duration.zero) {
      final sysLast = await _fetchSystemLastKnownPosition()
          .timeout(remainingBudget(), onTimeout: () => null);
      if (sysLast != null) {
        final age = _clock().difference(sysLast.timestamp);
        final maxAge = sysLast.accuracy > coarseAccuracyThresholdMeters
            ? coarseCacheMaxAge
            : cacheMaxAge;
        if (age <= maxAge) {
          final alt = _extractValidAltitude(sysLast);
          final hdg = _extractValidHeading(sysLast);
          final geocodeBudget = remainingBudget();
          GeocodedAddress? structured;
          if (geocodeBudget > Duration.zero) {
            structured = await geocodingService.reverseGeocodeStructured(
              wgs84Lat: sysLast.latitude,
              wgs84Lng: sysLast.longitude,
              timeout: geocodeBudget,
            );
          }
          final trimmedAddr = _formatResolved(structured, addressDetailLevel);
          if (trimmedAddr.isNotEmpty) {
            return LocationResult(
              wgs84Lat: sysLast.latitude,
              wgs84Lng: sysLast.longitude,
              altitude: alt,
              heading: hdg,
              addressText: trimmedAddr,
              structuredAddress: structured,
              locationSource: LocationSourceType.cachedGps,
            );
          }
          if (preset.isNotEmpty) {
            return LocationResult(
              wgs84Lat: sysLast.latitude,
              wgs84Lng: sysLast.longitude,
              altitude: alt,
              heading: hdg,
              addressText: preset,
              locationSource: LocationSourceType.projectPreset,
              failureReason: failureReason ?? '缓存定位逆地理失败，已使用项目预设地址',
            );
          }
          return LocationResult(
            wgs84Lat: sysLast.latitude,
            wgs84Lng: sysLast.longitude,
            altitude: alt,
            heading: hdg,
            addressText: '仅缓存坐标（地址解析超时）',
            locationSource: LocationSourceType.cachedGps,
          );
        }
      }
    }

    // 降级 3：当前项目预设地址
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

  /// 判断新定位 [candidate] 是否比已有定位 [current] 更准确（精度米数更小优先）。
  static bool isBetterPosition(Position candidate, Position current) {
    final candAcc = candidate.accuracy;
    final currAcc = current.accuracy;
    final candValid = candAcc.isFinite && candAcc > 0;
    final currValid = currAcc.isFinite && currAcc > 0;
    if (candValid && !currValid) return true;
    if (!candValid && currValid) return false;
    if (candValid && currValid && (candAcc - currAcc).abs() > 1.0) {
      return candAcc < currAcc;
    }
    return candidate.timestamp.isAfter(current.timestamp);
  }

  /// 兼容国内无 GMS 设备的原生高精度定位策略：
  /// 并发启用 Android 原生卫星 GPS（`LocationAccuracy.high`）与网络定位（`LocationAccuracy.medium`），
  /// 优先采用高精度结果（`<= 35m` 立即返回），避免仅走基站/Wi-Fi 导致几百米飘移。
  Future<Position?> _fetchAndroidFriendlyPosition(Duration totalBudget) async {
    if (totalBudget <= Duration.zero) return null;
    if (!Platform.isAndroid) {
      try {
        return await Geolocator.getCurrentPosition(
          locationSettings: LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: totalBudget,
          ),
        ).timeout(totalBudget);
      } catch (_) {
        return null;
      }
    }

    // 为逆地理编码预留至少 1200ms，定位阶段最多占用 2800ms
    final posBudget = totalBudget > const Duration(milliseconds: 2800)
        ? const Duration(milliseconds: 2800)
        : totalBudget;

    final gpsFuture = Geolocator.getCurrentPosition(
      locationSettings: AndroidSettings(
        accuracy: LocationAccuracy.high,
        forceLocationManager: true,
        timeLimit: posBudget,
      ),
    ).timeout(posBudget).then<Position?>((p) => p).catchError((_) => null);

    final netFuture = Geolocator.getCurrentPosition(
      locationSettings: AndroidSettings(
        accuracy: LocationAccuracy.medium,
        forceLocationManager: true,
        timeLimit: posBudget,
      ),
    ).timeout(posBudget).then<Position?>((p) => p).catchError((_) => null);

    final completer = Completer<Position?>();
    Position? best;
    var pending = 2;

    void consider(Position? p) {
      if (p != null) {
        if (best == null || isBetterPosition(p, best!)) {
          best = p;
        }
        if (!completer.isCompleted &&
            p.accuracy.isFinite &&
            p.accuracy > 0 &&
            p.accuracy <= highAccuracyShortCircuitMeters) {
          completer.complete(best);
        }
      }
      pending--;
      if (pending == 0 && !completer.isCompleted) {
        completer.complete(best);
      }
    }

    unawaited(gpsFuture.then(consider));
    unawaited(netFuture.then(consider));

    return completer.future.timeout(posBudget, onTimeout: () => best);
  }

  Future<Position?> _fetchSystemLastKnownPosition() async {
    Position? best;
    for (final forceLm in Platform.isAndroid ? const [true, false] : const [false]) {
      try {
        final pos = await Geolocator.getLastKnownPosition(
          forceAndroidLocationManager: forceLm,
        );
        if (pos != null && (best == null || isBetterPosition(pos, best))) {
          best = pos;
        }
      } catch (_) {}
    }
    return best;
  }

  Future<bool> openAppSettings() => Geolocator.openAppSettings();
  Future<bool> openLocationSettings() => Geolocator.openLocationSettings();
}

final locationServiceProvider = Provider<LocationService>((ref) {
  return LocationService(
    geocodingService: ref.watch(geocodingServiceProvider),
  );
});
