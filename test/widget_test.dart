import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gongcheng_suipai/core/database/app_database.dart';
import 'package:gongcheng_suipai/core/storage/app_storage_service.dart';
import 'package:gongcheng_suipai/core/watermark/presets/preset_templates.dart';

void main() {
  group('Stage 1 Foundation Tests', () {
    late Directory tempDir;
    late AppStorageService storageService;
    late AppDatabase db;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('gongcheng_suipai_test_');
      storageService = AppStorageService(
        baseDirectoryProvider: () async => tempDir,
      );
      db = AppDatabase(NativeDatabase.memory());
    });

    tearDown(() async {
      await db.close();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('AppStorageService initializes required private directories and paths',
        () async {
      final snapshot = await storageService.ensureInitialized();
      expect(snapshot.allReady, isTrue);
      expect(await Directory(snapshot.rootPath).exists(), isTrue);
      expect(await Directory(snapshot.projectsPath).exists(), isTrue);
      expect(await Directory(snapshot.logosPath).exists(), isTrue);
      expect(await Directory(snapshot.templatesPath).exists(), isTrue);
      expect(await Directory(snapshot.backupPath).exists(), isTrue);

      final origPath =
          await storageService.buildOriginalPhotoPath('proj_1', 'photo_1');
      final wmPath =
          await storageService.buildWatermarkedPhotoPath('proj_1', 'photo_1');
      expect(origPath.endsWith('Project_proj_1/original/photo_1.jpg'), isTrue);
      expect(
        wmPath.endsWith('Project_proj_1/watermarked/photo_1_wm.jpg'),
        isTrue,
      );
    });

    test('Drift seeds 4 preset templates and supports CRUD on all 4 tables',
        () async {
      // 1. 验证 4 套预置模板首次打开自动写入
      final templates = await db.templatesDao.getAllTemplates();
      expect(templates.length, 4);
      expect(templates.where((t) => t.isPreset).length, 4);
      final defaultTpl = await db.templatesDao.getDefaultTemplate();
      expect(defaultTpl, isNotNull);
      expect(defaultTpl!.id, PresetTemplates.standardId);
      expect(defaultTpl.name, '工程标准款');

      // 预置模板不可删除
      final deletedPreset =
          await db.templatesDao.deleteCustomTemplate(PresetTemplates.standardId);
      expect(deletedPreset, 0);

      // 2. 验证 Projects 表 CRUD 与当前项目唯一性
      final now = DateTime.now();
      await db.projectsDao.insertProject(
        ProjectsCompanion.insert(
          id: 'p1',
          name: '一号楼工程',
          isCurrent: const Value(true),
          createdAt: now,
          updatedAt: now,
        ),
      );
      await db.projectsDao.insertProject(
        ProjectsCompanion.insert(
          id: 'p2',
          name: '二号楼工程',
          isCurrent: const Value(true),
          createdAt: now,
          updatedAt: now,
        ),
      );
      final current = await db.projectsDao.getCurrentProject();
      expect(current?.id, 'p2');

      // 3. 验证 QuickParts 频次累加与排序
      await db.quickPartsDao.recordUsage(
        id: 'qp1',
        projectId: 'p2',
        partName: '地下室底板',
      );
      await db.quickPartsDao.recordUsage(
        id: 'qp2',
        projectId: 'p2',
        partName: '地下室底板',
      );
      final parts = await db.quickPartsDao.getByProject('p2');
      expect(parts.length, 1);
      expect(parts.first.useCount, 2);

      // 4. 验证 Photos 表写入与清成品不删原图路径（红线 6）
      await db.photosDao.insertPhoto(
        PhotosCompanion.insert(
          id: 'ph1',
          projectId: 'p2',
          partName: const Value('地下室底板'),
          shootTime: now,
          originalPath: '/tmp/orig.jpg',
          watermarkedPath: const Value('/tmp/wm.jpg'),
          templateId: PresetTemplates.standardId,
          metadataJson: jsonEncode(<String, Object?>{'projectName': '二号楼工程'}),
        ),
      );
      await db.photosDao.clearWatermarkedPath('ph1');
      final photo = await db.photosDao.getPhotoById('ph1');
      expect(photo?.originalPath, '/tmp/orig.jpg');
      expect(photo?.watermarkedPath, '');
    });
  });
}
