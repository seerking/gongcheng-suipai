import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gongcheng_suipai/core/database/app_database.dart';
import 'package:gongcheng_suipai/core/location/location_service.dart';
import 'package:gongcheng_suipai/core/storage/app_storage_service.dart';
import 'package:gongcheng_suipai/core/time/trusted_time_service.dart';
import 'package:gongcheng_suipai/core/watermark/engine/watermark_canvas_drawer.dart';
import 'package:gongcheng_suipai/core/watermark/models/watermark_models.dart';
import 'package:gongcheng_suipai/core/watermark/presets/preset_templates.dart';
import 'package:gongcheng_suipai/features/project/watermark_info_page.dart';
import 'package:gongcheng_suipai/features/settings/app_settings_service.dart';
import 'package:gongcheng_suipai/features/settings/storage_governance_service.dart';
import 'package:http/http.dart' as http;

class _FakeHeadHttpClient extends http.BaseClient {
  _FakeHeadHttpClient(this.handler);

  final Future<http.StreamedResponse> Function(http.BaseRequest request) handler;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) => handler(request);
}

Future<Uint8List> _renderWatermarkBytes(
  WatermarkTemplateConfig config,
  WatermarkRenderContext ctx,
) async {
  const size = ui.Size(540, 720);
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder, ui.Rect.fromLTWH(0, 0, size.width, size.height));
  const WatermarkCanvasDrawer().draw(
    canvas: canvas,
    canvasSize: size,
    config: config,
    context: ctx,
  );
  final picture = recorder.endRecording();
  final image = await picture.toImage(size.width.toInt(), size.height.toInt());
  final byteData = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  image.dispose();
  picture.dispose();
  return byteData!.buffer.asUint8List();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  test('P0-4: WatermarkCanvasDrawer applies style.accentColor to body field labels',
      () async {
    final base = WatermarkTemplateConfig.fromJsonString(
      PresetTemplates.all.first.configJson,
    );
    final redAccent = base.copyWith(
      style: base.style.copyWith(accentColorHex: '#FFFF0000'),
    );
    final greenAccent = base.copyWith(
      style: base.style.copyWith(accentColorHex: '#FF00FF00'),
    );
    final ctx = WatermarkRenderContext(
      projectName: '测试工程',
      partName: 'K1+100',
      remark: '验收记录',
      shootTime: DateTime(2026, 12, 5, 10, 30, 0),
      address: '陕西省西安市测试路',
      wgs84Lat: 34.341574,
      wgs84Lng: 108.939770,
      locationSource: LocationSourceType.liveGps,
      contractorUnit: '测试施工单位',
    );

    final bytesRed = await _renderWatermarkBytes(redAccent, ctx);
    final bytesGreen = await _renderWatermarkBytes(greenAccent, ctx);

    expect(bytesRed.length, bytesGreen.length);
    var diffPixels = 0;
    for (var i = 0; i < bytesRed.length; i += 4) {
      if (bytesRed[i] != bytesGreen[i] ||
          bytesRed[i + 1] != bytesGreen[i + 1] ||
          bytesRed[i + 2] != bytesGreen[i + 2]) {
        diffPixels += 1;
      }
    }
    expect(diffPixels, greaterThan(50));
  });

  test('P0-4: TrustedTimeService syncs HTTP Date header, resists local clock tamper, and falls back offline',
      () async {
    final serverUtc = DateTime.utc(2026, 12, 5, 12, 0, 0);
    final tamperedLocal = DateTime(2000, 1, 1, 0, 0, 0);

    final okClient = _FakeHeadHttpClient((req) async {
      expect(req.method, 'HEAD');
      return http.StreamedResponse(
        const Stream<List<int>>.empty(),
        200,
        headers: <String, String>{
          'date': HttpDate.format(serverUtc),
        },
      );
    });
    final service = TrustedTimeService(
      httpClient: okClient,
      timeEndpoints: <Uri>[Uri.parse('https://time.example.test/ping')],
      localClock: () => tamperedLocal,
    );

    // 校时前应诚实回退本机时钟并标记未校验
    final before = service.now();
    expect(before.isNetworkVerified, isFalse);
    expect(before.time, tamperedLocal);

    // 校时后即使本机时钟停在 2000 年，仍返回接近 2026-12-05 的可信时间
    final synced = await service.sync(force: true);
    expect(synced, isTrue);
    expect(service.isSynced, isTrue);
    final after = service.now();
    expect(after.isNetworkVerified, isTrue);
    expect(
      after.time.toUtc().difference(serverUtc).inSeconds.abs(),
      lessThan(5),
    );

    // 离线失败场景不抛异常，诚实返回 isNetworkVerified = false
    final offlineClient = _FakeHeadHttpClient((_) async {
      throw const SocketException('offline');
    });
    final offlineService = TrustedTimeService(
      httpClient: offlineClient,
      timeEndpoints: <Uri>[Uri.parse('https://offline.example.test/ping')],
      localClock: () => tamperedLocal,
    );
    expect(await offlineService.sync(force: true), isFalse);
    final offlineNow = offlineService.now();
    expect(offlineNow.isNetworkVerified, isFalse);
    expect(offlineNow.time, tamperedLocal);
  });

  test('P0-4: WatermarkRenderContext serializes altitude, heading, timeVerified and formats safely',
      () {
    final original = WatermarkRenderContext(
      projectName: '高海拔隧道工程',
      partName: 'K8+500 掌子面',
      remark: '初支喷砼',
      shootTime: DateTime(2026, 12, 5, 14, 20, 30),
      address: '四川省甘孜州',
      wgs84Lat: 30.05,
      wgs84Lng: 101.96,
      altitude: 3425.6,
      heading: 68.0,
      timeVerified: true,
      locationSource: LocationSourceType.liveGps,
    );

    final restored = WatermarkRenderContext.fromSnapshotJson(
      original.toSnapshotJson(),
    );
    expect(restored.altitude, closeTo(3425.6, 1e-6));
    expect(restored.heading, closeTo(68.0, 1e-6));
    expect(restored.timeVerified, isTrue);
    expect(
      restored.resolveFieldValue(
        const WatermarkField(
          fieldKey: WatermarkFieldKey.altitude,
          label: '海拔',
          visible: true,
        ),
      ),
      '3425.6 m',
    );
    expect(
      restored.resolveFieldValue(
        const WatermarkField(
          fieldKey: WatermarkFieldKey.heading,
          label: '方位',
          visible: true,
        ),
      ),
      '正东 68°',
    );

    // 边界角度：NaN 与负值哨兵（如 GPS 无效方位 -1.0）安全隐藏，超 360° 正确取模
    final invalidCtx = WatermarkRenderContext(
      projectName: '边界测试',
      partName: '',
      remark: '',
      shootTime: DateTime(2026, 12, 5),
      address: '',
      altitude: double.nan,
      heading: -1.0,
    );
    expect(
      invalidCtx.resolveFieldValue(
        const WatermarkField(
          fieldKey: WatermarkFieldKey.altitude,
          label: '海拔',
          visible: true,
        ),
      ),
      '',
    );
    expect(
      invalidCtx.resolveFieldValue(
        const WatermarkField(
          fieldKey: WatermarkFieldKey.heading,
          label: '方位',
          visible: true,
        ),
      ),
      '',
    );

    final wrapCtx = WatermarkRenderContext(
      projectName: '边界测试',
      partName: '',
      remark: '',
      shootTime: DateTime(2026, 12, 5),
      address: '',
      heading: 405.0,
    );
    expect(
      wrapCtx.resolveFieldValue(
        const WatermarkField(
          fieldKey: WatermarkFieldKey.heading,
          label: '方位',
          visible: true,
        ),
      ),
      '东北 45°',
    );
  });

  test('P0-2: WatermarkInfoPage.mergeFieldVisibility inserts missing client_unit/manager and preserves layout/style',
      () {
    final standard = WatermarkTemplateConfig.fromJsonString(
      PresetTemplates.all.first.configJson,
    );
    final customized = standard.copyWith(
      portraitLayout: standard.portraitLayout.copyWith(x: 0.12, y: 0.25, scale: 1.35),
      style: standard.style.copyWith(accentColorHex: '#FF00BCD4', borderRadius: 20),
    );

    // 标准预置模板默认不含 client_unit 与 manager
    expect(
      customized.fields.any((f) => f.fieldKey == WatermarkFieldKey.clientUnit),
      isFalse,
    );
    expect(
      customized.fields.any((f) => f.fieldKey == WatermarkFieldKey.manager),
      isFalse,
    );

    final merged = WatermarkInfoPage.mergeFieldVisibility(
      customized,
      const <String, bool>{
        WatermarkFieldKey.clientUnit: true,
        WatermarkFieldKey.manager: true,
        WatermarkFieldKey.supervisorUnit: false,
      },
    );

    // 1. 保留 TemplateEditorPage 的布局与样式修改，不被覆盖
    expect(merged.portraitLayout.x, closeTo(0.12, 1e-6));
    expect(merged.portraitLayout.scale, closeTo(1.35, 1e-6));
    expect(merged.style.accentColorHex, '#FF00BCD4');
    expect(merged.style.borderRadius, 20);

    // 2. 自动补齐建设单位与现场负责人且插在备注之前
    final keys = merged.fields.map((f) => f.fieldKey).toList();
    expect(keys, contains(WatermarkFieldKey.clientUnit));
    expect(keys, contains(WatermarkFieldKey.manager));
    expect(
      keys.indexOf(WatermarkFieldKey.clientUnit),
      lessThan(keys.indexOf(WatermarkFieldKey.remark)),
    );

    // 3. 已有字段显隐更新生效
    final sup = merged.fields.firstWhere(
      (f) => f.fieldKey == WatermarkFieldKey.supervisorUnit,
    );
    expect(sup.visible, isFalse);
  });

  test('P0-4 & P0-5: AppSettingsModel quality presets and privateRetentionDays stay consistent',
      () {
    const standard = AppSettingsModel(photoQualityPreset: 'standard');
    expect(standard.maxLongSidePx, 1440);
    expect(standard.jpegQuality, 82);

    const high = AppSettingsModel(photoQualityPreset: 'high');
    expect(high.maxLongSidePx, 3000);
    expect(high.jpegQuality, 92);

    final withRetention = standard.copyWith(privateRetentionDays: 30);
    final restored = AppSettingsModel.fromJson(
      Map<String, dynamic>.from(
        jsonDecode(jsonEncode(withRetention.toJson())) as Map,
      ),
    );
    expect(restored.privateRetentionDays, 30);

    // 非法保留天数回退为 0（永久保留）
    final sanitized = AppSettingsModel.fromJson(<String, dynamic>{
      'privateRetentionDays': 999,
    });
    expect(sanitized.privateRetentionDays, 0);
  });

  test('P0-5: StorageGovernanceService preserves originals on cache cleanup and skips unsynced photos',
      () async {
    final tempDir = await Directory.systemTemp.createTemp('storage_gov_test_');
    final db = AppDatabase(NativeDatabase.memory());
    try {
      final storage = AppStorageService(baseDirectoryProvider: () async => tempDir);
      await storage.ensureInitialized();
      final governance = StorageGovernanceService(
        storageService: storage,
        photosDao: db.photosDao,
      );

      final now = DateTime.now();
      await db.projectsDao.insertProject(
        ProjectsCompanion.insert(
          id: 'proj-1',
          name: '治理测试项目',
          createdAt: now,
          updatedAt: now,
        ),
      );

      final origSynced = await storage.buildOriginalPhotoPath('proj-1', 'p-synced');
      final wmSynced = await storage.buildWatermarkedPhotoPath('proj-1', 'p-synced');
      final origUnsynced = await storage.buildOriginalPhotoPath('proj-1', 'p-unsynced');
      final wmUnsynced = await storage.buildWatermarkedPhotoPath('proj-1', 'p-unsynced');

      await File(origSynced).writeAsBytes(List<int>.filled(4000, 1), flush: true);
      await File(wmSynced).writeAsBytes(List<int>.filled(2000, 2), flush: true);
      await File(origUnsynced).writeAsBytes(List<int>.filled(5000, 3), flush: true);
      await File(wmUnsynced).writeAsBytes(List<int>.filled(3000, 4), flush: true);

      await db.photosDao.insertPhoto(
        PhotosCompanion.insert(
          id: 'p-synced',
          projectId: 'proj-1',
          templateId: PresetTemplates.standardId,
          originalPath: origSynced,
          watermarkedPath: Value(wmSynced),
          shootTime: now.subtract(const Duration(days: 15)),
          syncedToGallery: const Value(true),
          metadataJson: '{}',
        ),
      );
      await db.photosDao.insertPhoto(
        PhotosCompanion.insert(
          id: 'p-unsynced',
          projectId: 'proj-1',
          templateId: PresetTemplates.standardId,
          originalPath: origUnsynced,
          watermarkedPath: Value(wmUnsynced),
          shootTime: now.subtract(const Duration(days: 15)),
          syncedToGallery: const Value(false),
          metadataJson: '{}',
        ),
      );

      // 1. 占用统计应准确
      final statsBefore = await governance.getStats();
      expect(statsBefore.originalCount, 2);
      expect(statsBefore.watermarkedCount, 2);
      expect(statsBefore.originalBytes, 9000);
      expect(statsBefore.watermarkedBytes, 5000);

      // 2. 清理成品缓存：删除 watermarked/ 且清空 DB watermarkedPath，但无水印原图必须完好（红线 6）
      final cacheRes = await governance.cleanupWatermarkedCache();
      expect(cacheRes.deletedFiles, 2);
      expect(cacheRes.freedBytes, 5000);
      expect(await File(wmSynced).exists(), isFalse);
      expect(await File(wmUnsynced).exists(), isFalse);
      expect(await File(origSynced).exists(), isTrue);
      expect(await File(origUnsynced).exists(), isTrue);
      final syncedRow = await db.photosDao.getPhotoById('p-synced');
      expect(syncedRow?.watermarkedPath, '');

      // 3. 清理已同步原图（>7天）：删除 p-synced，跳过未同步相册的 p-unsynced
      final syncedRes = await governance.cleanupSyncedPrivatePhotos(
        olderThan: const Duration(days: 7),
      );
      expect(syncedRes.deletedFiles, 1);
      expect(syncedRes.freedBytes, 4000);
      expect(syncedRes.skippedUnsynced, 1);
      expect(await File(origSynced).exists(), isFalse);
      expect(await File(origUnsynced).exists(), isTrue);
      expect(await db.photosDao.getPhotoById('p-synced'), isNull);
      expect(await db.photosDao.getPhotoById('p-unsynced'), isNotNull);
    } finally {
      await db.close();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    }
  });
}
