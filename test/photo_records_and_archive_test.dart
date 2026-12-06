import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:camera/camera.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gongcheng_suipai/core/camera/camera_controller_manager.dart';
import 'package:gongcheng_suipai/core/database/app_database.dart';
import 'package:gongcheng_suipai/core/location/location_service.dart';
import 'package:gongcheng_suipai/core/storage/app_storage_service.dart';
import 'package:gongcheng_suipai/core/storage/gallery_export_service.dart';
import 'package:gongcheng_suipai/core/watermark/models/watermark_models.dart';
import 'package:gongcheng_suipai/core/watermark/presets/preset_templates.dart';
import 'package:gongcheng_suipai/features/photo/photo_record_service.dart';
import 'package:gongcheng_suipai/features/settings/app_settings_service.dart';

class _RecordingGalleryExportService extends GalleryExportService {
  _RecordingGalleryExportService();

  final List<Map<String, Object?>> calls = <Map<String, Object?>>[];

  @override
  Future<bool> syncWatermarkedPhotoToAlbum({
    required String watermarkedFilePath,
    required String projectName,
    DateTime? shootTime,
    bool groupByProject = false,
    String? partName,
  }) async {
    calls.add(<String, Object?>{
      'path': watermarkedFilePath,
      'projectName': projectName,
      'shootTime': shootTime,
      'groupByProject': groupByProject,
      'partName': partName,
    });
    return File(watermarkedFilePath).exists();
  }
}

Future<Uint8List> _createSolidPngBytes(int width, int height) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(
    recorder,
    ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
  );
  canvas.drawRect(
    ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    ui.Paint()..color = const ui.Color(0xFF336699),
  );
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return png!.buffer.asUint8List();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  test('GalleryExportService.sanitizeSegment blocks traversal & AppSettingsModel persists new toggles',
      () {
    expect(
      GalleryExportService.sanitizeSegment('../高新/标段*1?:<>"|'),
      '高新_标段_1',
    );
    expect(GalleryExportService.sanitizeSegment('   ...///   '), '');
    expect(
      GalleryExportService.sanitizeSegment('A' * 60, maxLength: 32).length,
      32,
    );

    const model = AppSettingsModel(
      gallerySubfolderByProject: true,
      showGridLines: true,
    );
    final restored = AppSettingsModel.fromJson(
      Map<String, dynamic>.from(jsonDecode(jsonEncode(model.toJson())) as Map),
    );
    expect(restored.gallerySubfolderByProject, isTrue);
    expect(restored.showGridLines, isTrue);
  });

  test('PhotoRecordService.restampPhoto rebuilds watermark losslessly from original without touching original file',
      () async {
    final tempDir = await Directory.systemTemp.createTemp('restamp_test_');
    final db = AppDatabase(NativeDatabase.memory());
    try {
      final storage =
          AppStorageService(baseDirectoryProvider: () async => tempDir);
      await storage.ensureInitialized();
      final gallery = _RecordingGalleryExportService();
      final service = PhotoRecordService(
        photosDao: db.photosDao,
        templatesDao: db.templatesDao,
        storageService: storage,
        galleryExportService: gallery,
      );

      final shootTime = DateTime(2026, 12, 5, 9, 15, 0);
      await db.projectsDao.insertProject(
        ProjectsCompanion.insert(
          id: 'proj-r1',
          name: '原工程名称',
          createdAt: shootTime,
          updatedAt: shootTime,
        ),
      );
      final origPath = await storage.buildOriginalPhotoPath('proj-r1', 'photo-1');
      final originalBytes = await _createSolidPngBytes(640, 480);
      await File(origPath).writeAsBytes(originalBytes, flush: true);

      final initialMeta = WatermarkRenderContext(
        projectName: '原工程名称',
        partName: '写错的部位',
        remark: '旧备注',
        shootTime: shootTime,
        address: '西安市未央区',
        wgs84Lat: 34.341574,
        wgs84Lng: 108.939770,
        altitude: 420.5,
        heading: 45.0,
        timeVerified: true,
        locationSource: LocationSourceType.liveGps,
      );

      // 模拟成品缓存曾被清理（watermarkedPath 为空），仅剩无水印原图
      await db.photosDao.insertPhoto(
        PhotosCompanion.insert(
          id: 'photo-1',
          projectId: 'proj-r1',
          templateId: PresetTemplates.standardId,
          partName: const Value('写错的部位'),
          remark: const Value('旧备注'),
          originalPath: origPath,
          watermarkedPath: const Value(''),
          shootTime: shootTime,
          syncedToGallery: const Value(false),
          metadataJson: initialMeta.toSnapshotJson(),
        ),
      );

      final photo = (await db.photosDao.getPhotoById('photo-1'))!;
      final minimalTpl =
          (await db.templatesDao.getTemplateById(PresetTemplates.minimalId))!;

      final res = await service.restampPhoto(
        photo: photo,
        template: minimalTpl,
        projectName: '修正后标段工程',
        partName: 'K2+300 桥梁墩柱',
        remark: '监理复检通过',
        syncToGallery: true,
        groupByProject: true,
        maxLongSide: 1440,
      );

      // 1. 原图字节完全不变（红线 6）
      expect(await File(origPath).readAsBytes(), originalBytes);
      // 2. 重建成品文件存在且非空
      expect(await File(res.watermarkedPath).exists(), isTrue);
      expect(await File(res.watermarkedPath).length(), greaterThan(0));
      expect(res.syncedToGallery, isTrue);

      // 3. 数据库与固化快照更新，且保留原始拍摄时间/坐标/海拔/校时标记
      final updated = (await db.photosDao.getPhotoById('photo-1'))!;
      expect(updated.partName, 'K2+300 桥梁墩柱');
      expect(updated.remark, '监理复检通过');
      expect(updated.templateId, PresetTemplates.minimalId);
      expect(updated.syncedToGallery, isTrue);
      final parsedMeta = service.parseMetadata(updated);
      expect(parsedMeta.projectName, '修正后标段工程');
      expect(parsedMeta.shootTime, shootTime);
      expect(parsedMeta.altitude, closeTo(420.5, 1e-6));
      expect(parsedMeta.timeVerified, isTrue);

      // 4. 系统相册导出收到按工程分目录参数
      expect(gallery.calls.length, 1);
      expect(gallery.calls.first['groupByProject'], isTrue);
      expect(gallery.calls.first['partName'], 'K2+300 桥梁墩柱');
    } finally {
      await db.close();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    }
  });

  test('PhotoRecordService.retrySyncUnsyncedPhotos rebuilds missing cache and syncs all unsynced records',
      () async {
    final tempDir = await Directory.systemTemp.createTemp('retry_sync_test_');
    final db = AppDatabase(NativeDatabase.memory());
    try {
      final storage =
          AppStorageService(baseDirectoryProvider: () async => tempDir);
      await storage.ensureInitialized();
      final gallery = _RecordingGalleryExportService();
      final service = PhotoRecordService(
        photosDao: db.photosDao,
        templatesDao: db.templatesDao,
        storageService: storage,
        galleryExportService: gallery,
      );

      final now = DateTime(2026, 12, 5, 11, 0, 0);
      await db.projectsDao.insertProject(
        ProjectsCompanion.insert(
          id: 'proj-s1',
          name: '补同步测试工程',
          createdAt: now,
          updatedAt: now,
        ),
      );

      final pngBytes = await _createSolidPngBytes(320, 240);
      final orig1 = await storage.buildOriginalPhotoPath('proj-s1', 'u1');
      final orig2 = await storage.buildOriginalPhotoPath('proj-s1', 'u2');
      final wm2 = await storage.buildWatermarkedPhotoPath('proj-s1', 'u2');
      await File(orig1).writeAsBytes(pngBytes, flush: true);
      await File(orig2).writeAsBytes(pngBytes, flush: true);
      await File(wm2).writeAsBytes(pngBytes, flush: true);

      final metaJson = WatermarkRenderContext(
        projectName: '补同步测试工程',
        partName: 'A区',
        remark: '',
        shootTime: now,
        address: '现场',
      ).toSnapshotJson();

      // u1: 成品缓存已被清，仅有原图
      await db.photosDao.insertPhoto(
        PhotosCompanion.insert(
          id: 'u1',
          projectId: 'proj-s1',
          templateId: PresetTemplates.standardId,
          originalPath: orig1,
          watermarkedPath: const Value(''),
          shootTime: now,
          syncedToGallery: const Value(false),
          metadataJson: metaJson,
        ),
      );
      // u2: 成品缓存仍在
      await db.photosDao.insertPhoto(
        PhotosCompanion.insert(
          id: 'u2',
          projectId: 'proj-s1',
          templateId: PresetTemplates.standardId,
          originalPath: orig2,
          watermarkedPath: Value(wm2),
          shootTime: now,
          syncedToGallery: const Value(false),
          metadataJson: metaJson,
        ),
      );

      final retry = await service.retrySyncUnsyncedPhotos(
        projectId: 'proj-s1',
        groupByProject: true,
      );
      expect(retry.syncedCount, 2);
      expect(retry.failedCount, 0);
      expect((await db.photosDao.getPhotoById('u1'))?.syncedToGallery, isTrue);
      expect((await db.photosDao.getPhotoById('u2'))?.syncedToGallery, isTrue);

      // 删除记录默认保留原图（红线 6）
      final u2Row = (await db.photosDao.getPhotoById('u2'))!;
      await service.deletePhotoRecord(u2Row, deleteOriginalFile: false);
      expect(await File(wm2).exists(), isFalse);
      expect(await File(orig2).exists(), isTrue);
      expect(await db.photosDao.getPhotoById('u2'), isNull);
    } finally {
      await db.close();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    }
  });

  test('PhotoRecordService.batchRestampPhotos applies non-empty overrides, isolates missing originals, and reports progress',
      () async {
    final tempDir = await Directory.systemTemp.createTemp('batch_restamp_');
    final db = AppDatabase(NativeDatabase.memory());
    try {
      final storage =
          AppStorageService(baseDirectoryProvider: () async => tempDir);
      await storage.ensureInitialized();
      final gallery = _RecordingGalleryExportService();
      final service = PhotoRecordService(
        photosDao: db.photosDao,
        templatesDao: db.templatesDao,
        storageService: storage,
        galleryExportService: gallery,
      );

      final t1 = DateTime(2026, 12, 5, 8, 0, 0);
      final t2 = DateTime(2026, 12, 5, 9, 0, 0);
      await db.projectsDao.insertProject(
        ProjectsCompanion.insert(
          id: 'proj-b1',
          name: '旧项目名',
          createdAt: t1,
          updatedAt: t1,
        ),
      );
      final png = await _createSolidPngBytes(320, 240);
      final orig1 = await storage.buildOriginalPhotoPath('proj-b1', 'b1');
      final orig2Missing = await storage.buildOriginalPhotoPath('proj-b1', 'b2');
      await File(orig1).writeAsBytes(png, flush: true);
      // orig2Missing 故意不落盘，验证单张缺失不中断整批

      await db.photosDao.insertPhoto(
        PhotosCompanion.insert(
          id: 'b1',
          projectId: 'proj-b1',
          templateId: PresetTemplates.standardId,
          partName: const Value('旧部位'),
          remark: const Value('保留的原备注'),
          originalPath: orig1,
          watermarkedPath: const Value(''),
          shootTime: t1,
          syncedToGallery: const Value(false),
          metadataJson: WatermarkRenderContext(
            projectName: '旧项目名',
            partName: '旧部位',
            remark: '保留的原备注',
            shootTime: t1,
            address: '原地址A',
          ).toSnapshotJson(),
        ),
      );
      await db.photosDao.insertPhoto(
        PhotosCompanion.insert(
          id: 'b2',
          projectId: 'proj-b1',
          templateId: PresetTemplates.standardId,
          originalPath: orig2Missing,
          watermarkedPath: const Value(''),
          shootTime: t2,
          syncedToGallery: const Value(false),
          metadataJson: '{}',
        ),
      );

      final rows = await db.photosDao.getPhotosByProject('proj-b1');
      final progressEvents = <(int, int)>[];
      final res = await service.batchRestampPhotos(
        photos: rows,
        partNameOverride: '统一新部位 K3+100',
        remarkOverride: '', // 留空则保留原备注
        syncToGallery: true,
        onProgress: (c, t) => progressEvents.add((c, t)),
      );

      expect(progressEvents, <(int, int)>[(1, 2), (2, 2)]);
      expect(res.succeededCount, 1);
      expect(res.failedCount, 1);
      expect(res.syncedToGalleryCount, 1);

      final b1Updated = (await db.photosDao.getPhotoById('b1'))!;
      expect(b1Updated.partName, '统一新部位 K3+100');
      expect(b1Updated.remark, '保留的原备注');
      expect(b1Updated.syncedToGallery, isTrue);
    } finally {
      await db.close();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    }
  });

  test('CameraControllerManager.nextFlashMode cycles off -> auto -> always -> torch -> off',
      () {
    expect(CameraControllerManager.nextFlashMode(FlashMode.off), FlashMode.auto);
    expect(
      CameraControllerManager.nextFlashMode(FlashMode.auto),
      FlashMode.always,
    );
    expect(
      CameraControllerManager.nextFlashMode(FlashMode.always),
      FlashMode.torch,
    );
    expect(
      CameraControllerManager.nextFlashMode(FlashMode.torch),
      FlashMode.off,
    );
  });
}
