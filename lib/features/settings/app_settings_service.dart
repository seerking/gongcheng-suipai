import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../core/location/geocoding_service.dart';
import '../../core/storage/app_storage_service.dart';

/// 应用持久化的系统设置与当前水印扩展字段（天气、定位地址精简度、自定义经纬度）。
class AppSettingsModel {
  const AppSettingsModel({
    this.autoSyncToGallery = true,
    this.gallerySubfolderByProject = false,
    this.showGridLines = false,
    this.showWeather = true,
    this.weatherText = '',
    this.weatherFetchedAt,
    this.weatherLat,
    this.weatherLng,
    this.addressDetailLevel = AddressDetailLevel.standard,
    this.showCoordinates = true,
    this.useCustomCoordinates = false,
    this.customLat,
    this.customLng,
    this.photoQualityPreset = 'high',
    this.autoIncrementCode = false,
    this.enforceRealTime = false,
    this.volumeKeyShutter = true,
    this.privateRetentionDays = 0,
  });

  /// 单一画质分辨率事实源（UI 文案与合成管线共用，避免口径漂移）。
  static const int standardMaxLongSide = 1440;
  static const int standardJpegQuality = 82;
  static const int highMaxLongSide = 3000;
  static const int highJpegQuality = 92;

  /// 缓存天气有效期：超过 3 小时、跨自然日或位置移动超 20km 均视为过期。
  static const Duration weatherCacheTtl = Duration(hours: 3);
  static const double weatherMaxDistanceKm = 20.0;

  factory AppSettingsModel.fromJson(Map<String, dynamic> json) {
    final rawLat = (json['customLat'] as num?)?.toDouble();
    final rawLng = (json['customLng'] as num?)?.toDouble();
    final validLat =
        rawLat != null && rawLat.isFinite && rawLat >= -90 && rawLat <= 90
            ? rawLat
            : null;
    final validLng =
        rawLng != null && rawLng.isFinite && rawLng >= -180 && rawLng <= 180
            ? rawLng
            : null;

    final rawWLat = (json['weatherLat'] as num?)?.toDouble();
    final rawWLng = (json['weatherLng'] as num?)?.toDouble();
    final validWLat =
        rawWLat != null && rawWLat.isFinite && rawWLat >= -90 && rawWLat <= 90
            ? rawWLat
            : null;
    final validWLng =
        rawWLng != null && rawWLng.isFinite && rawWLng >= -180 && rawWLng <= 180
            ? rawWLng
            : null;
    final rawFetchedAt = json['weatherFetchedAt'] as String?;
    final parsedFetchedAt =
        rawFetchedAt != null ? DateTime.tryParse(rawFetchedAt) : null;

    final quality = json['photoQualityPreset'] as String?;
    final rawRetention = (json['privateRetentionDays'] as num?)?.toInt() ?? 0;
    final validRetention =
        (rawRetention == 7 || rawRetention == 30) ? rawRetention : 0;
    return AppSettingsModel(
      autoSyncToGallery: json['autoSyncToGallery'] as bool? ?? true,
      gallerySubfolderByProject:
          json['gallerySubfolderByProject'] as bool? ?? false,
      showGridLines: json['showGridLines'] as bool? ?? false,
      showWeather: json['showWeather'] as bool? ?? true,
      weatherText: json['weatherText'] as String? ?? '',
      weatherFetchedAt: parsedFetchedAt,
      weatherLat: validWLat,
      weatherLng: validWLng,
      addressDetailLevel: AddressDetailLevel.fromString(
        json['addressDetailLevel'] as String?,
      ),
      showCoordinates: json['showCoordinates'] as bool? ?? true,
      useCustomCoordinates: json['useCustomCoordinates'] as bool? ?? false,
      customLat: validLat,
      customLng: validLng,
      photoQualityPreset: quality == 'standard' ? 'standard' : 'high',
      autoIncrementCode: json['autoIncrementCode'] as bool? ?? false,
      enforceRealTime: json['enforceRealTime'] as bool? ?? false,
      volumeKeyShutter: json['volumeKeyShutter'] as bool? ?? true,
      privateRetentionDays: validRetention,
    );
  }

  final bool autoSyncToGallery;

  /// 开启后按工程名写入 `DCIM/工程记录/<项目名>/` 并附部位前缀，关闭时写入默认 `DCIM/Camera`。
  final bool gallerySubfolderByProject;

  /// 取景器三分九宫格辅助线（仅取景显示，不写入成片）。
  final bool showGridLines;

  final bool showWeather;
  final String weatherText;
  final DateTime? weatherFetchedAt;
  final double? weatherLat;
  final double? weatherLng;
  final AddressDetailLevel addressDetailLevel;
  final bool showCoordinates;
  final bool useCustomCoordinates;
  final double? customLat;
  final double? customLng;
  final String photoQualityPreset;
  final bool autoIncrementCode;
  final bool enforceRealTime;
  final bool volumeKeyShutter;

  /// 私有副本保留天数：`0` 永久保留，`7` 或 `30` 表示启动时自动清理超过该天数的已同步相册私有副本。
  final int privateRetentionDays;

  int get maxLongSidePx => photoQualityPreset == 'standard'
      ? standardMaxLongSide
      : highMaxLongSide;

  int get jpegQuality => photoQualityPreset == 'standard'
      ? standardJpegQuality
      : highJpegQuality;

  /// 返回当前仍有效的天气文本；超过 3 小时、跨天或跨城（>20km）时自动失效为空串。
  String effectiveWeatherText({
    DateTime? now,
    double? currentLat,
    double? currentLng,
  }) {
    if (!showWeather) return '';
    final trimmed = weatherText.trim();
    if (trimmed.isEmpty) return '';

    final fetchedAt = weatherFetchedAt;
    if (fetchedAt != null) {
      final refTime = now ?? DateTime.now();
      final sameDay = fetchedAt.year == refTime.year &&
          fetchedAt.month == refTime.month &&
          fetchedAt.day == refTime.day;
      if (!sameDay || refTime.difference(fetchedAt).abs() > weatherCacheTtl) {
        return '';
      }
    }

    if (currentLat != null &&
        currentLng != null &&
        weatherLat != null &&
        weatherLng != null) {
      final distKm = _haversineKm(weatherLat!, weatherLng!, currentLat, currentLng);
      if (distKm > weatherMaxDistanceKm) {
        return '';
      }
    }
    return trimmed;
  }

  static double _haversineKm(
    double lat1,
    double lng1,
    double lat2,
    double lng2,
  ) {
    const earthRadiusKm = 6371.0;
    final dLat = (lat2 - lat1) * math.pi / 180.0;
    final dLng = (lng2 - lng1) * math.pi / 180.0;
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(lat1 * math.pi / 180.0) *
            math.cos(lat2 * math.pi / 180.0) *
            math.sin(dLng / 2) *
            math.sin(dLng / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return earthRadiusKm * c;
  }

  AppSettingsModel copyWith({
    bool? autoSyncToGallery,
    bool? gallerySubfolderByProject,
    bool? showGridLines,
    bool? showWeather,
    String? weatherText,
    DateTime? weatherFetchedAt,
    double? weatherLat,
    double? weatherLng,
    bool clearWeatherMeta = false,
    AddressDetailLevel? addressDetailLevel,
    bool? showCoordinates,
    bool? useCustomCoordinates,
    double? customLat,
    double? customLng,
    bool clearCustomCoords = false,
    String? photoQualityPreset,
    bool? autoIncrementCode,
    bool? enforceRealTime,
    bool? volumeKeyShutter,
    int? privateRetentionDays,
  }) {
    return AppSettingsModel(
      autoSyncToGallery: autoSyncToGallery ?? this.autoSyncToGallery,
      gallerySubfolderByProject:
          gallerySubfolderByProject ?? this.gallerySubfolderByProject,
      showGridLines: showGridLines ?? this.showGridLines,
      showWeather: showWeather ?? this.showWeather,
      weatherText: weatherText ?? this.weatherText,
      weatherFetchedAt:
          clearWeatherMeta ? null : (weatherFetchedAt ?? this.weatherFetchedAt),
      weatherLat: clearWeatherMeta ? null : (weatherLat ?? this.weatherLat),
      weatherLng: clearWeatherMeta ? null : (weatherLng ?? this.weatherLng),
      addressDetailLevel: addressDetailLevel ?? this.addressDetailLevel,
      showCoordinates: showCoordinates ?? this.showCoordinates,
      useCustomCoordinates: useCustomCoordinates ?? this.useCustomCoordinates,
      customLat: clearCustomCoords ? null : (customLat ?? this.customLat),
      customLng: clearCustomCoords ? null : (customLng ?? this.customLng),
      photoQualityPreset: photoQualityPreset ?? this.photoQualityPreset,
      autoIncrementCode: autoIncrementCode ?? this.autoIncrementCode,
      enforceRealTime: enforceRealTime ?? this.enforceRealTime,
      volumeKeyShutter: volumeKeyShutter ?? this.volumeKeyShutter,
      privateRetentionDays: privateRetentionDays ?? this.privateRetentionDays,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'autoSyncToGallery': autoSyncToGallery,
        'gallerySubfolderByProject': gallerySubfolderByProject,
        'showGridLines': showGridLines,
        'showWeather': showWeather,
        'weatherText': weatherText,
        if (weatherFetchedAt != null)
          'weatherFetchedAt': weatherFetchedAt!.toIso8601String(),
        if (weatherLat != null) 'weatherLat': weatherLat,
        if (weatherLng != null) 'weatherLng': weatherLng,
        'addressDetailLevel': addressDetailLevel.name,
        'showCoordinates': showCoordinates,
        'useCustomCoordinates': useCustomCoordinates,
        'customLat': customLat,
        'customLng': customLng,
        'photoQualityPreset': photoQualityPreset,
        'autoIncrementCode': autoIncrementCode,
        'enforceRealTime': enforceRealTime,
        'volumeKeyShutter': volumeKeyShutter,
        'privateRetentionDays': privateRetentionDays,
      };
}

class AppSettingsNotifier extends Notifier<AppSettingsModel> {
  static const String _settingsFileName = 'app_settings.json';

  @override
  AppSettingsModel build() => const AppSettingsModel();

  /// 启动时从应用私有目录加载配置。
  Future<void> loadFromDisk() async {
    try {
      final root = await ref.read(appStorageServiceProvider).getRootDirectory();
      final file = File(p.join(root.path, _settingsFileName));
      if (!await file.exists()) return;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is Map) {
        state = AppSettingsModel.fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {
      // 配置文件损坏时使用默认值，不阻塞启动
    }
  }

  Future<void> updateSettings(AppSettingsModel next) async {
    final root = await ref.read(appStorageServiceProvider).getRootDirectory();
    final file = File(p.join(root.path, _settingsFileName));
    const encoder = JsonEncoder.withIndent('  ');
    await file.writeAsString(encoder.convert(next.toJson()), flush: true);
    state = next;
  }
}

final appSettingsProvider =
    NotifierProvider<AppSettingsNotifier, AppSettingsModel>(
  AppSettingsNotifier.new,
);
