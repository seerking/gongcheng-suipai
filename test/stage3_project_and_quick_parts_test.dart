import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gongcheng_suipai/core/database/app_database.dart';
import 'package:gongcheng_suipai/core/storage/app_storage_service.dart';
import 'package:gongcheng_suipai/features/project/project_service.dart';
import 'package:path/path.dart' as p;

void main() {
  group('Stage 3 Project, Logo & QuickParts Tests', () {
    late Directory tempDir;
    late AppStorageService storageService;
    late AppDatabase db;
    late ProjectService projectService;
    late QuickPartsService quickPartsService;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('stage3_project_test_');
      storageService = AppStorageService(
        baseDirectoryProvider: () async => tempDir,
      );
      await storageService.ensureInitialized();
      db = AppDatabase(NativeDatabase.memory());
      projectService = ProjectService(
        projectsDao: db.projectsDao,
        storageService: storageService,
      );
      quickPartsService = QuickPartsService(quickPartsDao: db.quickPartsDao);
    });

    tearDown(() async {
      await db.close();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('Project CRUD, private logo copy, and current project switching',
        () async {
      final externalLogo = File(p.join(tempDir.path, 'gallery_logo.png'));
      await externalLogo.writeAsBytes(<int>[137, 80, 78, 71, 13, 10, 26, 10]);

      final p1Id = await projectService.createProject(
        name: '一号标段工程',
        address: '北京市海淀区中关村',
        clientUnit: '建设甲方',
        contractorUnit: '施工总包',
        supervisorUnit: '监理单位',
        manager: '王工',
        sourceLogoPath: externalLogo.path,
      );

      // 删除相册原图后，私有目录中的 LOGO 副本必须仍完好
      await externalLogo.delete();
      final p1 = await db.projectsDao.getProjectById(p1Id);
      expect(p1, isNotNull);
      expect(p1!.isCurrent, isTrue);
      expect(p1.logoPath, isNotNull);
      expect(await File(p1.logoPath!).exists(), isTrue);

      final p2Id = await projectService.createProject(
        name: '二号标段工程',
        setAsCurrent: false,
      );
      expect((await db.projectsDao.getCurrentProject())?.id, p1Id);

      await projectService.setCurrentProject(p2Id);
      expect((await db.projectsDao.getCurrentProject())?.id, p2Id);
    });

    test('Delete project respects deleteLocalPhotos flag and promotes fallback',
        () async {
      final p1Id = await projectService.createProject(name: '保留照片工程');
      final p2Id = await projectService.createProject(
        name: '清理照片工程',
        setAsCurrent: true,
      );

      final p1Photo = File(
        await storageService.buildOriginalPhotoPath(p1Id, 'ph1'),
      );
      await p1Photo.writeAsBytes(<int>[1, 2, 3]);

      final p2Photo = File(
        await storageService.buildOriginalPhotoPath(p2Id, 'ph2'),
      );
      await p2Photo.writeAsBytes(<int>[4, 5, 6]);

      // 删除 p2 且清理本地照片 -> p2 目录被删，同时 p1 自动升为当前默认项目
      final p2 = (await db.projectsDao.getProjectById(p2Id))!;
      await projectService.deleteProject(project: p2, deleteLocalPhotos: true);
      expect(await p2Photo.exists(), isFalse);
      expect((await db.projectsDao.getCurrentProject())?.id, p1Id);

      // 删除 p1 但不清理本地照片 -> 记录删除，本地原图文件保留
      final p1 = (await db.projectsDao.getProjectById(p1Id))!;
      await projectService.deleteProject(project: p1, deleteLocalPhotos: false);
      expect(await db.projectsDao.getProjectById(p1Id), isNull);
      expect(await p1Photo.exists(), isTrue);
    });

    test('QuickPartsService supports CRUD and orders by frequency descending',
        () async {
      final pId = await projectService.createProject(name: '高频部位测试工程');

      await quickPartsService.addOrBumpPart(projectId: pId, partName: '地下室底板');
      await quickPartsService.addOrBumpPart(projectId: pId, partName: '一层剪力墙');
      await quickPartsService.addOrBumpPart(projectId: pId, partName: '一层剪力墙');
      await quickPartsService.addOrBumpPart(projectId: pId, partName: '一层剪力墙');

      var parts = await db.quickPartsDao.getByProject(pId);
      expect(parts.length, 2);
      expect(parts.first.partName, '一层剪力墙');
      expect(parts.first.useCount, 3);

      await quickPartsService.renamePart(
        id: parts.last.id,
        newName: '地下室筏板基础',
      );
      parts = await db.quickPartsDao.getByProject(pId);
      expect(parts.any((e) => e.partName == '地下室筏板基础'), isTrue);

      await quickPartsService.deletePart(parts.first.id);
      parts = await db.quickPartsDao.getByProject(pId);
      expect(parts.length, 1);
    });
  });
}
