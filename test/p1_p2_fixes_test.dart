import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gongcheng_suipai/core/database/app_database.dart';
import 'package:gongcheng_suipai/core/location/geocoding_service.dart';
import 'package:gongcheng_suipai/core/location/location_service.dart';
import 'package:gongcheng_suipai/core/storage/app_storage_service.dart';
import 'package:gongcheng_suipai/core/storage/gallery_export_service.dart';
import 'package:gongcheng_suipai/core/update/app_update_service.dart';
import 'package:gongcheng_suipai/core/watermark/engine/watermark_canvas_drawer.dart';
import 'package:gongcheng_suipai/core/watermark/engine/watermark_composer.dart';
import 'package:gongcheng_suipai/core/watermark/models/watermark_models.dart';
import 'package:gongcheng_suipai/core/watermark/presets/preset_templates.dart';
import 'package:gongcheng_suipai/features/camera/photo_capture_pipeline.dart';
import 'package:gongcheng_suipai/features/project/project_service.dart';
import 'package:gongcheng_suipai/features/settings/app_settings_service.dart';
import 'package:gongcheng_suipai/features/settings/config_transfer_service.dart';
import 'package:gongcheng_suipai/features/template/template_editor_page.dart';
import 'package:gongcheng_suipai/features/template/template_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

class _NoopGeocodingService extends GeocodingService {
  @override
  Future<String?> reverseGeocode({
    required double wgs84Lat,
    required double wgs84Lng,
    Duration timeout = const Duration(seconds: 4),
  }) async =>
      null;
}

class _FailingGalleryExportService extends GalleryExportService {
  const _FailingGalleryExportService();

  @override
  Future<bool> syncWatermarkedPhotoToAlbum({
    required String watermarkedFilePath,
    required String projectName,
    DateTime? shootTime,
    bool groupByProject = false,
    String? partName,
  }) async =>
      false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  test('WatermarkCanvasDrawer auto-fits tall watermark without clipping and matches measureBounds',
      () {
    final base = WatermarkTemplateConfig.fromJsonString(
      PresetTemplates.all.first.configJson,
    );
    final hugeConfig = base.copyWith(
      portraitLayout: base.portraitLayout.copyWith(scale: 1.8, maxWidth: 0.7),
    );
    final longCtx = WatermarkRenderContext(
      projectName: '超长工程名称测试项目一二三四五六七八九十标段综合施工改造工程',
      partName: '1#楼地上二十八层核心筒剪力墙钢筋隐蔽验收及混凝土浇筑全过程记录',
      remark: '现场监理旁站验收合格，保护层厚度实测满足设计规范要求，留存影像归档备查',
      shootTime: DateTime(2026, 12, 5, 10, 30, 0),
      address: '陕西省西安市雁塔区丈八沟街道科技二路高新软件园示范施工现场东区北门',
      wgs84Lat: 34.231234,
      wgs84Lng: 108.887654,
      locationSource: LocationSourceType.liveGps,
      contractorUnit: '陕西建工集团股份有限公司市政工程建设总承包项目经理部',
      supervisorUnit: '华睿诚项目管理有限公司西安高新区工程监理处',
      weather: '多云 16℃',
    );

    const canvasSize = ui.Size(400, 500);
    const drawer = WatermarkCanvasDrawer();
    final measured = drawer.measureBounds(
      canvasSize: canvasSize,
      config: hugeConfig,
      context: longCtx,
    );

    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder, const ui.Rect.fromLTWH(0, 0, 400, 500));
    final drawn = drawer.draw(
      canvas: canvas,
      canvasSize: canvasSize,
      config: hugeConfig,
      context: longCtx,
    );
    recorder.endRecording().dispose();

    // 应触发自适应缩字号（effectiveScaleFactor < 原始 (400/1080)*1.8 = 0.6667）
    final rawScale = (400.0 / 1080.0) * 1.8;
    expect(drawn.scaleFactor, lessThan(rawScale));
    expect(drawn.rect.height, lessThanOrEqualTo(canvasSize.height));
    expect(measured.rect, drawn.rect);
    expect(measured.scaleFactor, closeTo(drawn.scaleFactor, 1e-6));
  });

  testWidgets('TemplateEditorPage nudge from bottomRight moves smoothly without dead zone',
      (tester) async {
    final now = DateTime(2026, 12, 5, 10, 0, 0);
    final tpl = Template(
      id: PresetTemplates.standardId,
      name: '工程标准款',
      schemaVersion: 1,
      isDefault: true,
      isPreset: true,
      configJson: PresetTemplates.all.first.configJson,
      createdAt: now,
      updatedAt: now,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentProjectProvider.overrideWith((ref) => Stream<Project?>.value(null)),
        ],
        child: MaterialApp(home: TemplateEditorPage(template: tpl)),
      ),
    );
    await tester.pumpAndSettle();

    // 先停靠到「右下」再点「向上 1%」微调，验证不会停留在死区且撤销栈生效
    await tester.tap(find.text('右下'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.keyboard_arrow_up));
    await tester.pumpAndSettle();

    // 撤销按钮此时应处于可点击状态（表示微调产生了真实位移）
    final undoButton = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.undo),
    );
    expect(undoButton.onPressed, isNotNull);
  });

  test('AppUpdateService parses sha256 and verifies APK integrity strictly', () async {
    final tempDir = await Directory.systemTemp.createTemp('apk_sha_test_');
    try {
      final apkFile = File(p.join(tempDir.path, 'test.apk'));
      final payload = utf8.encode('fake-apk-binary-content-12345');
      await apkFile.writeAsBytes(payload, flush: true);
      final expectedSha = sha256.convert(payload).toString();

      final manifestJson = jsonEncode(<String, Object?>{
        'version': '1.0.40',
        'tagName': 'v1.0.40',
        'apkUrl': 'https://example.com/test.apk',
        'apkFileName': 'test.apk',
        'sizeBytes': payload.length,
        'sha256': expectedSha.toUpperCase(),
        'releaseNotes': 'SHA-256 test',
      });
      final release = AppUpdateService.parseManifestJson(manifestJson);
      expect(release, isNotNull);
      expect(release!.apkSha256, expectedSha);

      // 完整匹配通过
      expect(await AppUpdateService.verifyApkFile(apkFile.path, release), isNull);

      // 等长篡改字节：sizeBytes 相同但 SHA-256 必须拦住
      final tampered = utf8.encode('fake-apk-binary-content-99999');
      expect(tampered.length, payload.length);
      await apkFile.writeAsBytes(tampered, flush: true);
      final err = await AppUpdateService.verifyApkFile(apkFile.path, release);
      expect(err, isNotNull);
      expect(err, contains('SHA-256'));
    } finally {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    }
  });

  test('AppSettingsModel.effectiveWeatherText expires by TTL, cross-day, and >20km move',
      () {
    final fetchedAt = DateTime(2026, 12, 5, 10, 0, 0);
    final settings = AppSettingsModel(
      showWeather: true,
      weatherText: '晴 18℃',
      weatherFetchedAt: fetchedAt,
      weatherLat: 34.23,
      weatherLng: 108.88,
    );

    // JSON 持久化往返
    final restored = AppSettingsModel.fromJson(
      Map<String, dynamic>.from(jsonDecode(jsonEncode(settings.toJson())) as Map),
    );
    expect(restored.weatherFetchedAt, fetchedAt);
    expect(restored.weatherLat, 34.23);
    expect(restored.weatherLng, 108.88);

    // 1 小时后同城有效
    expect(
      restored.effectiveWeatherText(
        now: DateTime(2026, 12, 5, 11, 0, 0),
        currentLat: 34.24,
        currentLng: 108.89,
      ),
      '晴 18℃',
    );
    // 超过 3 小时失效
    expect(
      restored.effectiveWeatherText(
        now: DateTime(2026, 12, 5, 13, 30, 0),
        currentLat: 34.23,
        currentLng: 108.88,
      ),
      '',
    );
    // 跨自然日失效（即使不到 3 小时）
    final lateNight = settings.copyWith(
      weatherFetchedAt: DateTime(2026, 12, 5, 23, 30, 0),
    );
    expect(
      lateNight.effectiveWeatherText(
        now: DateTime(2026, 12, 6, 0, 15, 0),
        currentLat: 34.23,
        currentLng: 108.88,
      ),
      '',
    );
    // 跨城（西安 -> 咸阳机场 >25km）失效
    expect(
      restored.effectiveWeatherText(
        now: DateTime(2026, 12, 5, 10, 10, 0),
        currentLat: 34.45,
        currentLng: 108.75,
      ),
      '',
    );
  });

  test('ConfigTransferService.applyBundle writes auto-backup and rolls back atomically on failure',
      () async {
    final tempDir = await Directory.systemTemp.createTemp('cfg_atomic_test_');
    final db = AppDatabase(NativeDatabase.memory());
    try {
      final storage = AppStorageService(baseDirectoryProvider: () async => tempDir);
      await storage.ensureInitialized();
      final projectService = ProjectService(
        projectsDao: db.projectsDao,
        storageService: storage,
      );
      final templateService = TemplateService(
        templatesDao: db.templatesDao,
        storageService: storage,
      );
      final transfer = ConfigTransferService(
        projectsDao: db.projectsDao,
        quickPartsDao: db.quickPartsDao,
        templatesDao: db.templatesDao,
        projectService: projectService,
        templateService: templateService,
        storageService: storage,
      );

      final origPid = await projectService.createProject(
        name: '原工程A',
        contractorUnit: '原施工单位',
        setAsCurrent: true,
      );
      await db.quickPartsDao.replaceForProject(
        projectId: origPid,
        partNames: const <String>['原部位1', '原部位2'],
        idGenerator: () => 'qp_${DateTime.now().microsecondsSinceEpoch}',
      );

      final defaultTpl = (await db.templatesDao.getDefaultTemplate())!;
      final incomingBundle = ConfigTransferBundle(
        projectName: '新工程B',
        address: '新地址',
        clientUnit: '',
        contractorUnit: '新施工单位',
        supervisorUnit: '',
        manager: '',
        quickParts: const <String>['新部位X'],
        templateName: defaultTpl.name,
        templateConfig: WatermarkTemplateConfig.fromJsonString(defaultTpl.configJson)
            .copyWith(
          style: WatermarkTemplateConfig.fromJsonString(defaultTpl.configJson)
              .style
              .copyWith(borderRadius: 40.0),
        ),
        showWeather: false,
        addressDetailLevel: AddressDetailLevel.minimal,
        showCoordinates: false,
        useCustomCoordinates: false,
        customLogoBase64: base64Encode(const <int>[137, 80, 78, 71, 9, 8, 7]),
        customLogoExt: '.png',
      );

      // 模拟最后一步保存 settings 失败，触发完整回滚
      await expectLater(
        () => transfer.applyBundle(
          bundle: incomingBundle,
          currentSettings: const AppSettingsModel(),
          saveSettings: (_) async => throw StateError('disk full'),
        ),
        throwsStateError,
      );

      // 数据库项目、常用部位、模板与 LOGO 必须全部回滚到导入前状态
      final afterProj = (await db.projectsDao.getCurrentProject())!;
      expect(afterProj.name, '原工程A');
      expect(afterProj.contractorUnit, '原施工单位');
      expect(afterProj.logoPath, isNull);
      final afterParts = await db.quickPartsDao.getByProject(afterProj.id);
      expect(afterParts.map((e) => e.partName).toList(), ['原部位1', '原部位2']);
      final afterTpl = (await db.templatesDao.getDefaultTemplate())!;
      expect(
        WatermarkTemplateConfig.fromJsonString(afterTpl.configJson).style.borderRadius,
        22.0,
      );
      // 孤儿新 LOGO 已清理
      final logosDir = await storage.getLogosDirectory();
      expect(logosDir.listSync(), isEmpty);
      // 导入前自动备份已生成
      final backupDir = await storage.getBackupDirectory();
      expect(
        backupDir
            .listSync()
            .where((f) => p.basename(f.path).startsWith('auto_backup_before_import_')),
        isNotEmpty,
      );
    } finally {
      await db.close();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    }
  });

  test('AppDatabase v4 creates query indexes and unique constraints and tracks syncedToGallery',
      () async {
    final tempDir = await Directory.systemTemp.createTemp('db_v4_test_');
    final db = AppDatabase(NativeDatabase.memory());
    try {
      final storage = AppStorageService(baseDirectoryProvider: () async => tempDir);
      await storage.ensureInitialized();

      // 验证 v4 索引均已创建
      final rows = await db
          .customSelect("SELECT name FROM sqlite_master WHERE type = 'index'")
          .get();
      final indexNames = rows.map((r) => r.read<String>('name')).toSet();
      expect(indexNames, contains('idx_photos_project_shoot_time'));
      expect(indexNames, contains('idx_quick_parts_project_usage'));
      expect(indexNames, contains('idx_projects_single_current'));
      expect(indexNames, contains('idx_templates_single_default'));
      expect(indexNames, contains('idx_quick_parts_project_name'));

      // 验证相册导出失败时 syncedToGallery 记为 false，且合成异常时清理孤儿原图
      final projectService = ProjectService(
        projectsDao: db.projectsDao,
        storageService: storage,
      );
      final pid = await projectService.createProject(name: 'v4索引测试工程');
      final project = (await db.projectsDao.getProjectById(pid))!;
      final tpl = (await db.templatesDao.getDefaultTemplate())!;

      const composer = WatermarkComposer();
      final srcBytes = await composer.generateTestPhotoBytes(width: 400, height: 300);
      final srcFile = File(p.join(tempDir.path, 'cam.png'));
      await srcFile.writeAsBytes(srcBytes, flush: true);

      final pipeline = PhotoCapturePipeline(
        storageService: storage,
        galleryExportService: const _FailingGalleryExportService(),
        photosDao: db.photosDao,
        quickPartsDao: db.quickPartsDao,
        geocodingService: _NoopGeocodingService(),
        composer: composer,
      );

      final res = await pipeline.processPhoto(
        sourceFilePath: srcFile.path,
        project: project,
        template: tpl,
        partName: '一层柱',
        remark: '',
        location: const LocationResult(
          addressText: '测试地址',
          locationSource: LocationSourceType.projectPreset,
        ),
        syncToGallery: true,
        preloadedSourceBytes: srcBytes,
      );
      expect(res.syncedToGallery, isFalse);
      final photoRow = (await db.photosDao.getPhotoById(res.photoId))!;
      expect(photoRow.syncedToGallery, isFalse);

      // 损坏模板配置导致合成失败时，original/ 目录不应残留孤儿原图
      final origDir = await storage.getProjectOriginalDirectory(pid);
      final countBefore = origDir.listSync().length;
      final badTpl = tpl.copyWith(configJson: '{invalid_json');
      await expectLater(
        () => pipeline.processPhoto(
          sourceFilePath: srcFile.path,
          project: project,
          template: badTpl,
          partName: '坏模板测试',
          remark: '',
          location: const LocationResult(
            addressText: '测试地址',
            locationSource: LocationSourceType.projectPreset,
          ),
          syncToGallery: false,
          preloadedSourceBytes: srcBytes,
        ),
        throwsFormatException,
      );
      expect(origDir.listSync().length, countBefore);
    } finally {
      await db.close();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    }
  });
}
