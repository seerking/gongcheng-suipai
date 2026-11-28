import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gongcheng_suipai/core/database/app_database.dart';
import 'package:gongcheng_suipai/core/storage/app_storage_service.dart';
import 'package:gongcheng_suipai/core/watermark/models/watermark_models.dart';
import 'package:gongcheng_suipai/core/watermark/presets/preset_templates.dart';
import 'package:gongcheng_suipai/features/template/template_service.dart';

void main() {
  group('Stage 5 TemplateHistoryStack Tests', () {
    test('Supports undo/redo and caps history at 30 steps', () {
      final base = WatermarkTemplateConfig.fromJsonString(
        PresetTemplates.all.first.configJson,
      );
      final stack = TemplateHistoryStack(base, maxSteps: 30);
      expect(stack.canUndo, isFalse);
      expect(stack.canRedo, isFalse);

      // 推入 35 步，确认最多保留 30 步撤销（含当前态共 31 个快照）
      for (var i = 1; i <= 35; i++) {
        stack.push(
          base.copyWith(
            portraitLayout: base.portraitLayout.copyWith(x: i * 0.01),
          ),
        );
      }
      expect(stack.length, 31);
      expect(stack.canUndo, isTrue);

      final undone = stack.undo();
      expect(undone.portraitLayout.x, closeTo(0.34, 1e-6));
      expect(stack.canRedo, isTrue);

      final redone = stack.redo();
      expect(redone.portraitLayout.x, closeTo(0.35, 1e-6));

      // 撤销后推入新变更应清空重做栈
      stack.undo();
      stack.push(
        base.copyWith(
          portraitLayout: base.portraitLayout.copyWith(x: 0.77),
        ),
      );
      expect(stack.canRedo, isFalse);
      expect(stack.current.portraitLayout.x, closeTo(0.77, 1e-6));
    });
  });

  group('Stage 5 TemplateService CRUD & JSON Export/Import Tests', () {
    late Directory tempDir;
    late AppStorageService storageService;
    late AppDatabase db;
    late TemplateService service;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('stage5_tpl_test_');
      storageService = AppStorageService(
        baseDirectoryProvider: () async => tempDir,
      );
      await storageService.ensureInitialized();
      db = AppDatabase(NativeDatabase.memory());
      service = TemplateService(
        templatesDao: db.templatesDao,
        storageService: storageService,
      );
    });

    tearDown(() async {
      await db.close();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('Duplicate, edit portrait/landscape independently, export, delete, re-import',
        () async {
      final preset =
          (await db.templatesDao.getTemplateById(PresetTemplates.standardId))!;

      // 预置模板不可删除
      expect(await service.deleteCustomTemplate(preset), isFalse);

      // 复制并修改横竖屏独立布局
      final copyId =
          await service.duplicateTemplate(preset, customName: '工地定制版');
      var custom = (await db.templatesDao.getTemplateById(copyId))!;
      final origConfig =
          WatermarkTemplateConfig.fromJsonString(custom.configJson);

      final editedConfig = origConfig.copyWith(
        portraitLayout: origConfig.portraitLayout.copyWith(
          anchor: WatermarkAnchor.topRight,
          x: 0.85,
          y: 0.05,
        ),
        landscapeLayout: origConfig.landscapeLayout.copyWith(
          anchor: WatermarkAnchor.bottomLeft,
          x: 0.04,
          y: 0.72,
        ),
      );
      await service.saveConfig(custom, editedConfig);
      custom = (await db.templatesDao.getTemplateById(copyId))!;

      // 导出 JSON -> 删除 -> 再导入，配置必须完全一致
      final exportedFile = await service.exportTemplateToFile(custom);
      expect(await exportedFile.exists(), isTrue);

      expect(await service.deleteCustomTemplate(custom), isTrue);
      expect(await db.templatesDao.getTemplateById(copyId), isNull);

      final rawJson = await exportedFile.readAsString();
      final reimportedId = await service.importTemplateFromJsonString(rawJson);
      final reimported = (await db.templatesDao.getTemplateById(reimportedId))!;
      expect(reimported.name, '工地定制版');

      final restoredConfig =
          WatermarkTemplateConfig.fromJsonString(reimported.configJson);
      expect(restoredConfig.portraitLayout.anchor, WatermarkAnchor.topRight);
      expect(restoredConfig.portraitLayout.x, closeTo(0.85, 1e-6));
      expect(restoredConfig.landscapeLayout.anchor, WatermarkAnchor.bottomLeft);
      expect(restoredConfig.landscapeLayout.y, closeTo(0.72, 1e-6));
    });

    test('Rejects unsupported future schemaVersion on import', () async {
      final badJson = jsonEncode(<String, Object?>{
        'schemaVersion': 99,
        'name': '未来版本模板',
        'config': <String, Object?>{'schemaVersion': 99, 'fields': <Object?>[]},
      });
      await expectLater(
        () => service.importTemplateFromJsonString(badJson),
        throwsA(isA<FormatException>()),
      );
    });
  });
}
