import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../core/location/geocoding_service.dart';
import '../../core/storage/app_storage_service.dart';

/// 应用持久化的系统设置与当前水印扩展字段（天气、定位地址精简度、自定义经纬度）。
class AppSettingsModel {
  const AppSettingsModel({
    this.autoSyncToGallery = true,
    this.showWeather = true,
    this.weatherText = '',
    this.addressDetailLevel = AddressDetailLevel.standard,
    this.showCoordinates = true,
    this.useCustomCoordinates = false,
    this.customLat,
    this.customLng,
    this.photoQualityPreset = 'high',
    this.autoIncrementCode = false,
    this.enforceRealTime = false,
    this.volumeKeyShutter = true,
  });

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

    final quality = json['photoQualityPreset'] as String?;
    return AppSettingsModel(
      autoSyncToGallery: json['autoSyncToGallery'] as bool? ?? true,
      showWeather: json['showWeather'] as bool? ?? true,
      weatherText: json['weatherText'] as String? ?? '',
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
    );
  }

  final bool autoSyncToGallery;
  final bool showWeather;
  final String weatherText;
  final AddressDetailLevel addressDetailLevel;
  final bool showCoordinates;
  final bool useCustomCoordinates;
  final double? customLat;
  final double? customLng;
  final String photoQualityPreset;
  final bool autoIncrementCode;
  final bool enforceRealTime;
  final bool volumeKeyShutter;

  AppSettingsModel copyWith({
    bool? autoSyncToGallery,
    bool? showWeather,
    String? weatherText,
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
  }) {
    return AppSettingsModel(
      autoSyncToGallery: autoSyncToGallery ?? this.autoSyncToGallery,
      showWeather: showWeather ?? this.showWeather,
      weatherText: weatherText ?? this.weatherText,
      addressDetailLevel: addressDetailLevel ?? this.addressDetailLevel,
      showCoordinates: showCoordinates ?? this.showCoordinates,
      useCustomCoordinates: useCustomCoordinates ?? this.useCustomCoordinates,
      customLat: clearCustomCoords ? null : (customLat ?? this.customLat),
      customLng: clearCustomCoords ? null : (customLng ?? this.customLng),
      photoQualityPreset: photoQualityPreset ?? this.photoQualityPreset,
      autoIncrementCode: autoIncrementCode ?? this.autoIncrementCode,
      enforceRealTime: enforceRealTime ?? this.enforceRealTime,
      volumeKeyShutter: volumeKeyShutter ?? this.volumeKeyShutter,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'autoSyncToGallery': autoSyncToGallery,
        'showWeather': showWeather,
        'weatherText': weatherText,
        'addressDetailLevel': addressDetailLevel.name,
        'showCoordinates': showCoordinates,
        'useCustomCoordinates': useCustomCoordinates,
        'customLat': customLat,
        'customLng': customLng,
        'photoQualityPreset': photoQualityPreset,
        'autoIncrementCode': autoIncrementCode,
        'enforceRealTime': enforceRealTime,
        'volumeKeyShutter': volumeKeyShutter,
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
