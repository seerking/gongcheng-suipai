import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gongcheng_suipai/core/database/app_database.dart';
import 'package:gongcheng_suipai/core/location/geocoding_service.dart';
import 'package:gongcheng_suipai/core/location/location_service.dart';
import 'package:gongcheng_suipai/core/storage/app_storage_service.dart';
import 'package:gongcheng_suipai/core/storage/gallery_export_service.dart';
import 'package:gongcheng_suipai/core/watermark/engine/watermark_composer.dart';
import 'package:gongcheng_suipai/core/watermark/models/watermark_models.dart';
import 'package:gongcheng_suipai/core/watermark/presets/preset_templates.dart';
import 'package:gongcheng_suipai/features/camera/photo_capture_pipeline.dart';
import 'package:gongcheng_suipai/features/photo/photo_archive_service.dart';
import 'package:gongcheng_suipai/features/project/project_service.dart';
import 'package:gongcheng_suipai/features/settings/app_settings_service.dart';
import 'package:path/path.dart' as p;

class _NoopGeocodingService implements GeocodingService {
  @override
  Future<String?> reverseGeocode({
    required double wgs84Lat,
    required double wgs84Lng,
    Duration timeout = const Duration(seconds: 3),
  }) async =>
      null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Stage 6 Archive, Snapshot Recompose, Batch Export & Backup Tests', () {
    late Directory tempDir;
    late AppStorageService storageService;
    late AppDatabase db;
    late PhotoArchiveService archiveService;
    late ProjectService projectService;
    late PhotoCapturePipeline pipeline;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('stage6_archive_test_');
      storageService = AppStorageService(
        baseDirectoryProvider: () async => tempDir,
      );
      await storageService.ensureInitialized();
      db = AppDatabase(NativeDatabase.memory());
      projectService = ProjectService(
        projectsDao: db.projectsDao,
        storageService: storageService,
      );
      pipeline = PhotoCapturePipeline(
        storageService: storageService,
        galleryExportService: const GalleryExportService(),
        photosDao: db.photosDao,
        quickPartsDao: db.quickPartsDao,
        geocodingService: _NoopGeocodingService(),
      );
      archiveService = PhotoArchiveService(
        photosDao: db.photosDao,
        storageService: storageService,
        galleryExportService: const GalleryExportService(),
      );
    });

    tearDown(() async {
      await db.close();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test(
        'Recompose preserves historical snapshot project name even after project rename, and deleteWatermarkedOnly keeps original',
        () async {
      final projectId = await projectService.createProject(
        name: '一期历史原项目名',
        address: '北京市通州区',
      );
      final project = (await db.projectsDao.getProjectById(projectId))!;
      final standardTpl =
          (await db.templatesDao.getTemplateById(PresetTemplates.standardId))!;
      final minimalTpl =
          (await db.templatesDao.getTemplateById(PresetTemplates.minimalId))!;

      const composer = WatermarkComposer();
      final srcBytes = await composer.generateTestPhotoBytes(
        width: 600,
        height: 800,
      );
      final srcFile = File(p.join(tempDir.path, 'cam_src.png'));
      await srcFile.writeAsBytes(srcBytes);

      final captured = await pipeline.processPhoto(
        sourceFilePath: srcFile.path,
        project: project,
        template: standardTpl,
        partName: '主体一层',
        remark: '原始备注',
        location: const LocationResult(
          addressText: '北京市通州区',
          locationSource: LocationSourceType.projectPreset,
        ),
        syncToGallery: false,
      );

      // 模拟半年后修改工程名称
      await db.projectsDao.updateProject(
        ProjectsCompanion(
          id: Value(projectId),
          name: const Value('已改名的新工程名称'),
          updatedAt: Value(DateTime.now()),
        ),
      );

      // 独立删除成品 -> 原图必须完好
      var photo = (await db.photosDao.getPhotoById(captured.photoId))!;
      await archiveService.deleteWatermarkedOnly(photo);
      photo = (await db.photosDao.getPhotoById(captured.photoId))!;
      expect(photo.watermarkedPath, '');
      expect(await File(photo.originalPath).exists(), isTrue);

      // 切换模板并微调部位重合成 -> 必须仍保持历史快照项目名「一期历史原项目名」
      final recomposed = await archiveService.recomposeFromSnapshot(
        photo: photo,
        template: minimalTpl,
        updatedPartName: '主体一层（复核）',
        syncToGallery: false,
      );
      expect(await File(recomposed.outputPath).exists(), isTrue);

      final updated = (await db.photosDao.getPhotoById(captured.photoId))!;
      expect(updated.templateId, minimalTpl.id);
      final snap = WatermarkRenderContext.fromSnapshotJson(updated.metadataJson);
      expect(snap.projectName, '一期历史原项目名');
      expect(snap.partName, '主体一层（复核）');
    });

    test('Batch export 20 photos produces accurately sanitized filenames',
        () async {
      final projectId = await projectService.createProject(
        name: 'A/B:标段*测试工程',
      );
      final dummyFile = File(p.join(tempDir.path, 'dummy.jpg'));
      await dummyFile.writeAsBytes(<int>[0xFF, 0xD8, 0xFF, 0xD9]);

      final photos = <Photo>[];
      for (var i = 0; i < 20; i++) {
        final dt = DateTime(2026, 11, 28, 9, 0, i);
        final ctx = WatermarkRenderContext(
          projectName: 'A/B:标段*测试工程',
          partName: '1#楼/柱:$i',
          remark: '',
          shootTime: dt,
          address: '',
        );
        photos.add(
          Photo(
            id: 'ph_$i',
            projectId: projectId,
            partName: '1#楼/柱:$i',
            remark: '',
            shootTime: dt,
            wgs84Lat: null,
            wgs84Lng: null,
            addressText: '',
            locationSource: 'failed',
            orientation: 'portrait',
            originalPath: dummyFile.path,
            watermarkedPath: dummyFile.path,
            templateId: PresetTemplates.standardId,
            metadataJson: ctx.toSnapshotJson(),
            isImported: false,
          ),
        );
      }

      final exportResult = await archiveService.batchExportPhotos(
        photos: photos,
        projectNameById: <String, String>{projectId: 'A/B:标段*测试工程'},
        syncToGallery: false,
        shareFiles: false,
      );

      expect(exportResult.exportedFiles.length, 20);
      final firstName = p.basename(exportResult.exportedFiles.first.path);
      final lastName = p.basename(exportResult.exportedFiles.last.path);
      expect(firstName, '20261128_090000_A_B_标段_测试工程_1#楼_柱_0_001.jpg');
      expect(lastName, '20261128_090019_A_B_标段_测试工程_1#楼_柱_19_020.jpg');
    });

    test('Backup and restore preserves projects, templates, quickParts, and settings',
        () async {
      final container = ProviderContainer(
        overrides: [
          appStorageServiceProvider.overrideWithValue(storageService),
          appDatabaseProvider.overrideWithValue(db),
        ],
      );
      addTearDown(container.dispose);

      await container.read(appSettingsProvider.notifier).updateSettings(
            const AppSettingsModel(
              geocodingProvider: GeocodingProviderType.tencent,
              geocodingApiKey: 'TEST_KEY_123',
              autoSyncToGallery: false,
            ),
          );

      final pId = await projectService.createProject(name: '备份测试工程');
      await db.quickPartsDao.recordUsage(
        id: 'qp_bk_1',
        projectId: pId,
        partName: '屋面防水层',
      );

      final backupSummary = await container
          .read(backupRestoreServiceProvider)
          .createBackup(shareAfter: false);
      expect(backupSummary.projectsCount, 1);
      expect(backupSummary.templatesCount, 4);
      expect(backupSummary.quickPartsCount, 1);

      // 删除项目并重置设置，再从备份恢复
      await db.projectsDao.deleteProjectById(pId);
      await container
          .read(appSettingsProvider.notifier)
          .updateSettings(const AppSettingsModel());

      final rawBackup = await File(backupSummary.filePath).readAsString();
      final restored = await container
          .read(backupRestoreServiceProvider)
          .restoreFromJsonString(rawBackup);
      expect(restored.projectsCount, 1);
      expect(await db.projectsDao.getProjectById(pId), isNotNull);
      expect(
        container.read(appSettingsProvider).geocodingApiKey,
        'TEST_KEY_123',
      );
      expect(container.read(appSettingsProvider).autoSyncToGallery, isFalse);
    });
  });
}
