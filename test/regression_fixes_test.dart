import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:gongcheng_suipai/core/camera/camera_controller_manager.dart';
import 'package:gongcheng_suipai/core/camera/exif_helper.dart';
import 'package:gongcheng_suipai/core/database/app_database.dart';
import 'package:gongcheng_suipai/core/location/geocoding_service.dart';
import 'package:gongcheng_suipai/core/location/location_service.dart';
import 'package:gongcheng_suipai/core/storage/app_storage_service.dart';
import 'package:gongcheng_suipai/core/update/app_update_service.dart';
import 'package:gongcheng_suipai/core/watermark/models/watermark_models.dart';
import 'package:gongcheng_suipai/core/watermark/presets/preset_templates.dart';
import 'package:gongcheng_suipai/features/project/project_service.dart';
import 'package:gongcheng_suipai/features/settings/app_settings_service.dart';
import 'package:gongcheng_suipai/features/template/template_service.dart';

class _NullGeocodingService extends GeocodingService {
  @override
  Future<String?> reverseGeocode({
    required double wgs84Lat,
    required double wgs84Lng,
    Duration timeout = const Duration(seconds: 4),
  }) async {
    return null;
  }
}

Position _pos(double lat, double lng) {
  return Position(
    longitude: lng,
    latitude: lat,
    timestamp: DateTime(2026, 11, 28, 12, 0, 0),
    accuracy: 5.0,
    altitude: 0.0,
    altitudeAccuracy: 0.0,
    heading: 0.0,
    headingAccuracy: 0.0,
    speed: 0.0,
    speedAccuracy: 0.0,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('#2 LocationService downgrades source to projectPreset when geocoder returns null',
      () async {
    final service = LocationService(
      geocodingService: _NullGeocodingService(),
      livePositionFetcher: () async => _pos(39.908722, 116.468214),
    );
    final result = await service.resolveLocation(projectPresetAddress: '某工地大门');
    expect(result.locationSource, LocationSourceType.projectPreset);
    expect(result.addressText, '某工地大门');
    expect(result.wgs84Lat, 39.908722);
    expect(result.wgs84Lng, 116.468214);
  });

  test('#10 WatermarkRenderContext falls back on invalid DateFormat pattern', () {
    final ctx = WatermarkRenderContext(
      projectName: '测试工程',
      partName: '1#楼',
      remark: '',
      shootTime: DateTime(2026, 11, 28, 9, 30, 0),
      address: '测试地址',
      locationSource: 'live_gps',
      clientUnit: '',
      contractorUnit: '',
      supervisorUnit: '',
      manager: '',
    );
    const badField = WatermarkField(
      fieldKey: WatermarkFieldKey.shootTime,
      label: '拍摄时间',
      visible: true,
      timeFormat: "'unclosed_quote",
    );
    expect(ctx.resolveFieldValue(badField), '2026-11-28 09:30:00');
    expect(WatermarkTemplateConfig.isValidTimeFormat("'unclosed_quote"), isFalse);
    expect(WatermarkTemplateConfig.isValidTimeFormat('yyyy/MM/dd HH:mm'), isTrue);
  });

  test('#12 #13 #14 Template schema validation, format magic, and sourcePresetId restore',
      () async {
    final tempDir = await Directory.systemTemp.createTemp('reg_tpl_test_');
    final db = AppDatabase(NativeDatabase.memory());
    try {
      await db.templatesDao.ensurePresetTemplatesSeeded();
      final storage = AppStorageService(baseDirectoryProvider: () async => tempDir);
      final service = TemplateService(
        templatesDao: db.templatesDao,
        storageService: storage,
      );

      // #14: WatermarkTemplateConfig.fromJson rejects unsupported schemaVersion
      final baseConfig = WatermarkTemplateConfig.fromJsonString(
        PresetTemplates.all.first.configJson,
      );
      final badMap = baseConfig.toJson()..['schemaVersion'] = 99;
      expect(
        () => WatermarkTemplateConfig.fromJson(badMap),
        throwsFormatException,
      );

      // #13: Rejects mismatched top/inner schemaVersion and bad format magic
      final mismatchedPayload = jsonEncode(<String, Object?>{
        'format': TemplateService.exportFormatMagic,
        'schemaVersion': 1,
        'config': baseConfig.toJson()..['schemaVersion'] = 99,
      });
      expect(
        () => service.importTemplateFromJsonString(mismatchedPayload),
        throwsFormatException,
      );

      final badMagicPayload = jsonEncode(<String, Object?>{
        'format': 'wrong_magic',
        'schemaVersion': 1,
        'config': baseConfig.toJson(),
      });
      expect(
        () => service.importTemplateFromJsonString(badMagicPayload),
        throwsFormatException,
      );

      // #12: Duplicating second preset retains its own preset as factory default
      final all = await db.templatesDao.getAllTemplates();
      final secondPreset = all.firstWhere((t) => t.id != PresetTemplates.all.first.id);
      final dupId = await service.duplicateTemplate(secondPreset);
      final dup = (await db.templatesDao.getAllTemplates())
          .firstWhere((t) => t.id == dupId);
      final restored = service.getFactoryDefaultConfig(dup);
      final secondPresetCfg =
          WatermarkTemplateConfig.fromJsonString(secondPreset.configJson);
      expect(restored.style.headerColor, secondPresetCfg.style.headerColor);
      expect(restored.sourcePresetId, secondPreset.id);
    } finally {
      await db.close();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    }
  });

  test('#17 AppSettingsModel.fromJson discards out-of-range coordinates', () {
    final model = AppSettingsModel.fromJson(<String, dynamic>{
      'customLat': 999.0,
      'customLng': -181.0,
    });
    expect(model.customLat, isNull);
    expect(model.customLng, isNull);

    final valid = AppSettingsModel.fromJson(<String, dynamic>{
      'customLat': 39.9,
      'customLng': 116.4,
    });
    expect(valid.customLat, 39.9);
    expect(valid.customLng, 116.4);
  });

  test('#19 QuickPartsDao.renameById prevents duplicate names in same project',
      () async {
    final tempDir = await Directory.systemTemp.createTemp('reg_qp_test_');
    final db = AppDatabase(NativeDatabase.memory());
    try {
      final storage = AppStorageService(baseDirectoryProvider: () async => tempDir);
      final projectService = ProjectService(
        projectsDao: db.projectsDao,
        storageService: storage,
      );
      final pid = await projectService.createProject(name: '测试工程');

      await db.quickPartsDao.recordUsage(id: 'p1', projectId: pid, partName: '一层柱');
      await db.quickPartsDao.recordUsage(id: 'p2', projectId: pid, partName: '二层梁');

      final dupRenamed =
          await db.quickPartsDao.renameById(id: 'p2', newPartName: '一层柱');
      expect(dupRenamed, isFalse);

      final okRenamed =
          await db.quickPartsDao.renameById(id: 'p2', newPartName: '三层板');
      expect(okRenamed, isTrue);
    } finally {
      await db.close();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    }
  });

  test('#31 AppUpdateService.isNewerVersion compares pre-release versions properly',
      () {
    expect(AppUpdateService.isNewerVersion('1.2.3', '1.2.3-beta'), isTrue);
    expect(AppUpdateService.isNewerVersion('1.2.3-beta', '1.2.3'), isFalse);
    expect(AppUpdateService.isNewerVersion('1.2.3-beta.2', '1.2.3-beta.1'), isTrue);
  });

  test('#6 ExifHelper rejects invalid bytes cleanly without throwing', () async {
    final meta = await ExifHelper.parseFromBytes(
      // non-EXIF bytes
      File('pubspec.yaml').readAsBytesSync(),
    );
    expect(meta.orientation, 1);
    expect(meta.shootTime, isNull);
    expect(meta.wgs84Lat, isNull);
  });

  test('CameraControllerManager.resolveInitialZoom defaults to 1.0x on ultra-wide devices',
      () {
    expect(
      CameraControllerManager.resolveInitialZoom(minZoom: 0.6, maxZoom: 10.0),
      1.0,
    );
    expect(
      CameraControllerManager.resolveInitialZoom(minZoom: 0.5, maxZoom: 8.0),
      1.0,
    );
    expect(
      CameraControllerManager.resolveInitialZoom(minZoom: 1.0, maxZoom: 6.0),
      1.0,
    );
    expect(
      CameraControllerManager.resolveInitialZoom(minZoom: 1.5, maxZoom: 5.0),
      1.5,
    );
  });

  test('keeps shared builtin enterprise logo when a project switches or is deleted',
      () async {
    final tempDir = await Directory.systemTemp.createTemp('logo_keep_');
    final storage = AppStorageService(baseDirectoryProvider: () async => tempDir);
    await storage.ensureInitialized();
    final logosDir = await storage.getLogosDirectory();
    final builtin = File('${logosDir.path}/builtin_huaruicheng.png');
    final custom = File('${logosDir.path}/logo_project_1.png');
    await builtin.writeAsBytes(const <int>[1, 2, 3], flush: true);
    await custom.writeAsBytes(const <int>[4, 5, 6], flush: true);

    try {
      // 内置 LOGO 被多个工程共享，删除单个工程不能连带删除文件。
      await storage.deleteLogoFileIfExists(builtin.path);
      expect(await builtin.exists(), isTrue);

      // 自定义 LOGO 属于单个工程，仍应正常清理。
      await storage.deleteLogoFileIfExists(custom.path);
      expect(await custom.exists(), isFalse);
    } finally {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    }
  });
}
