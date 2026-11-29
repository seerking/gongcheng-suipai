import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gongcheng_suipai/core/database/app_database.dart';
import 'package:gongcheng_suipai/core/storage/app_storage_service.dart';
import 'package:gongcheng_suipai/core/watermark/engine/watermark_canvas_drawer.dart';
import 'package:gongcheng_suipai/core/watermark/models/watermark_models.dart';
import 'package:gongcheng_suipai/core/watermark/presets/preset_templates.dart';
import 'package:gongcheng_suipai/features/project/project_service.dart';
import 'package:gongcheng_suipai/features/template/template_editor_page.dart';
import 'package:gongcheng_suipai/features/template/template_service.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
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

  group('Content Section Color, Opacity & Canvas Independence Tests', () {
    test('Hex opacity and RGB replacement helpers preserve channels cleanly', () {
      // 修改内容段透明度仅改变 Alpha，不改变 RGB
      expect(withHexOpacity('#99000000', 0.5), '#80000000');
      expect(withHexOpacity('#99FFFFFF', 0.0), '#00FFFFFF');
      expect(withHexOpacity('#00FFFFFF', 0.8), '#CCFFFFFF');

      // 切换颜色时保留原透明度
      expect(
        replaceHexRgbKeepingAlpha(
          '#99000000',
          '#FFFFFFFF',
          fallbackArgb: 0x99000000,
        ),
        '#99FFFFFF',
      );

      // 原先完全透明时选新颜色自动赋予默认可见不透明度
      expect(
        replaceHexRgbKeepingAlpha(
          '#00000000',
          '#FF1565C0',
          fallbackArgb: 0x99000000,
          defaultOpacityIfZero: 0.6,
        ),
        '#991565C0',
      );

      // 选无背景时保留 RGB 并将 Alpha 归零
      expect(
        replaceHexRgbKeepingAlpha(
          '#E61565C0',
          '#00000000',
          fallbackArgb: 0xE61565C0,
        ),
        '#001565C0',
      );
    });

    test('WatermarkStyle.bodyTextColorHex round-trips and falls back to textColor',
        () {
      final defaultStyle = WatermarkStyle.defaults();
      expect(defaultStyle.bodyTextColorHex, isNull);
      expect(defaultStyle.bodyTextColor, defaultStyle.textColor);
      expect(defaultStyle.toJson().containsKey('bodyTextColor'), isFalse);

      final custom = defaultStyle.copyWith(
        backgroundColorHex: '#CCFFFFFF',
        bodyTextColorHex: '#FF212121',
        accentColorHex: '#FF1565C0',
      );
      final restored = WatermarkStyle.fromJson(
        Map<String, dynamic>.from(jsonDecode(jsonEncode(custom.toJson())) as Map),
      );
      expect(restored.backgroundColorHex, '#CCFFFFFF');
      expect(restored.bodyTextColorHex, '#FF212121');
      expect(restored.bodyTextColor, parseHexColor('#FF212121', 0));
      expect(restored.textColorHex, '#FFFFFFFF');
      expect(restored.accentColorHex, '#FF1565C0');
    });

    test('WatermarkCanvasDrawer paints content and header/unit backgrounds independently',
        () async {
      const width = 400;
      const height = 500;
      final base = WatermarkTemplateConfig.fromJsonString(
        PresetTemplates.all.first.configJson,
      );
      // 标题/单位栏 50% 纯蓝 (#800000FF)，内容段 100% 纯绿 (#FF00FF00)
      final customConfig = base.copyWith(
        style: base.style.copyWith(
          headerColorHex: '#800000FF',
          backgroundColorHex: '#FF00FF00',
          borderRadius: 0.0,
          textShadow: false,
        ),
        logoConfig: base.logoConfig.copyWith(visible: false),
        portraitLayout: const WatermarkLayout(
          anchor: WatermarkAnchor.topLeft,
          x: 0.0,
          y: 0.0,
          maxWidth: 0.9,
          scale: 1.0,
          opacity: 1.0,
        ),
        fields: const <WatermarkField>[
          WatermarkField(
            fieldKey: WatermarkFieldKey.projectName,
            label: '工程名称',
            visible: true,
            isHeader: true,
          ),
          WatermarkField(
            fieldKey: WatermarkFieldKey.partName,
            label: '施工部位',
            visible: true,
          ),
          WatermarkField(
            fieldKey: WatermarkFieldKey.contractorUnit,
            label: '施工单位',
            visible: true,
          ),
        ],
      );
      final ctx = WatermarkRenderContext(
        projectName: 'A',
        partName: 'B',
        remark: '',
        shootTime: DateTime(2026, 11, 28, 12, 0, 0),
        address: '',
        contractorUnit: 'C',
      );

      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(
        recorder,
        const ui.Rect.fromLTWH(0, 0, 400, 500),
      );
      // 底层画布填充纯红 (#FFFF0000)，方便检测半透明混合是否串色
      canvas.drawRect(
        const ui.Rect.fromLTWH(0, 0, 400, 500),
        ui.Paint()..color = const ui.Color(0xFFFF0000),
      );

      const drawer = WatermarkCanvasDrawer();
      final bounds = drawer.draw(
        canvas: canvas,
        canvasSize: const ui.Size(400, 500),
        config: customConfig,
        context: ctx,
      );

      final picture = recorder.endRecording();
      final image = await picture.toImage(width, height);
      try {
        final byteData =
            await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        expect(byteData, isNotNull);
        final bytes = byteData!.buffer.asUint8List();

        (int r, int g, int b) samplePixel(int x, int y) {
          final offset = (y * width + x) * 4;
          return (bytes[offset], bytes[offset + 1], bytes[offset + 2]);
        }

        // 在面板右侧空白区域采样（避开左侧文字），分别检测标题栏、内容段、单位栏
        final sampleX = (bounds.rect.right - 8).round();
        final topY = (bounds.rect.top + 6).round();
        final midY = (bounds.rect.top + bounds.rect.height * 0.50).round();
        final bottomY = (bounds.rect.bottom - 6).round();

        final headerPx = samplePixel(sampleX, topY);
        final contentPx = samplePixel(sampleX, midY);
        final unitPx = samplePixel(sampleX, bottomY);

        // 标题栏：50% 纯蓝叠在纯红上 -> R≈127, G≈0（绝无绿色串色！）, B≈128
        expect(headerPx.$1, inInclusiveRange(110, 145));
        expect(headerPx.$2, lessThan(15));
        expect(headerPx.$3, inInclusiveRange(110, 145));

        // 内容段：100% 纯绿 -> R≈0, G≈255, B≈0
        expect(contentPx.$1, lessThan(15));
        expect(contentPx.$2, greaterThan(240));
        expect(contentPx.$3, lessThan(15));

        // 单位栏：50% 纯蓝叠在纯红上 -> R≈127, G≈0（绝无内容段绿色串色！）, B≈128
        expect(unitPx.$1, inInclusiveRange(110, 145));
        expect(unitPx.$2, lessThan(15));
        expect(unitPx.$3, inInclusiveRange(110, 145));
      } finally {
        image.dispose();
        picture.dispose();
      }
    });

    testWidgets('TemplateEditorPage Style tab exposes content-section color and opacity controls',
        (tester) async {
      final now = DateTime(2026, 11, 28, 12, 0, 0);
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
          child: MaterialApp(
            home: TemplateEditorPage(template: tpl),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 切换到「样式」Tab
      await tester.tap(find.text('样式'));
      await tester.pumpAndSettle();

      expect(find.text('内容段背景颜色'), findsOneWidget);
      expect(find.text('内容段背景不透明度：60%'), findsOneWidget);
      expect(find.text('内容段文字颜色'), findsOneWidget);

      // 拖动内容段背景不透明度滑块并验证百分比实时更新
      final bgSlider = find.byType(Slider).first;
      await tester.drag(bgSlider, const Offset(80, 0));
      await tester.pumpAndSettle();
      expect(find.text('内容段背景不透明度：60%'), findsNothing);
      expect(find.textContaining('内容段背景不透明度：'), findsOneWidget);

      // 向下滚动确认内容段标签色与标题/单位栏独立控制项均存在
      final styleList = find.byType(Scrollable).last;
      await tester.scrollUntilVisible(
        find.text('内容段标签颜色'),
        150,
        scrollable: styleList,
      );
      expect(find.text('内容段标签颜色'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('标题/单位背景不透明度：90%'),
        150,
        scrollable: styleList,
      );
      expect(find.text('标题/单位背景颜色'), findsOneWidget);
      expect(find.text('标题/单位背景不透明度：90%'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('卡片圆角（基准短边 1080）：22'),
        150,
        scrollable: styleList,
      );
      expect(find.text('卡片圆角（基准短边 1080）：22'), findsOneWidget);
    });

    test('Landscape watermark defaults are narrower and v3 migration preserves custom widths',
        () async {
      final db = AppDatabase(NativeDatabase.memory());
      try {
        const expected = <String, double>{
          PresetTemplates.standardId: 0.47,
          PresetTemplates.minimalId: 0.49,
          PresetTemplates.enterpriseId: 0.50,
          PresetTemplates.portraitSpecialId: 0.50,
        };
        for (final entry in expected.entries) {
          final row = (await db.templatesDao.getTemplateById(entry.key))!;
          final config =
              WatermarkTemplateConfig.fromJsonString(row.configJson);
          expect(
            config.landscapeLayout.maxWidth,
            closeTo(entry.value, 1e-6),
          );
        }
        expect(WatermarkLayout.landscapeDefaults().maxWidth, 0.47);

        // 模拟旧版 0.52（应迁移至 0.47）与用户自定义的 0.62（应保留不动）
        final std = (await db.templatesDao.getTemplateById(
          PresetTemplates.standardId,
        ))!;
        final stdConfig =
            WatermarkTemplateConfig.fromJsonString(std.configJson);
        await db.templatesDao.updateTemplate(
          TemplatesCompanion(
            id: Value(std.id),
            configJson: Value(
              stdConfig
                  .copyWith(
                    landscapeLayout:
                        stdConfig.landscapeLayout.copyWith(maxWidth: 0.52),
                  )
                  .toJsonString(),
            ),
          ),
        );

        final ent = (await db.templatesDao.getTemplateById(
          PresetTemplates.enterpriseId,
        ))!;
        final entConfig =
            WatermarkTemplateConfig.fromJsonString(ent.configJson);
        await db.templatesDao.updateTemplate(
          TemplatesCompanion(
            id: Value(ent.id),
            configJson: Value(
              entConfig
                  .copyWith(
                    landscapeLayout:
                        entConfig.landscapeLayout.copyWith(maxWidth: 0.62),
                  )
                  .toJsonString(),
            ),
          ),
        );

        await db.templatesDao.migratePresetLandscapeMaxWidthToV3();

        final migratedStd = (await db.templatesDao.getTemplateById(
          PresetTemplates.standardId,
        ))!;
        final preservedEnt = (await db.templatesDao.getTemplateById(
          PresetTemplates.enterpriseId,
        ))!;
        expect(
          WatermarkTemplateConfig.fromJsonString(migratedStd.configJson)
              .landscapeLayout
              .maxWidth,
          0.47,
        );
        expect(
          WatermarkTemplateConfig.fromJsonString(preservedEnt.configJson)
              .landscapeLayout
              .maxWidth,
          0.62,
        );
      } finally {
        await db.close();
      }
    });

    test('Preset borderRadius defaults to 22/24/20 and v2 migration preserves custom values',
        () async {
      final db = AppDatabase(NativeDatabase.memory());
      try {
        final std = (await db.templatesDao.getTemplateById(PresetTemplates.standardId))!;
        final ent = (await db.templatesDao.getTemplateById(PresetTemplates.enterpriseId))!;
        final por = (await db.templatesDao.getTemplateById(PresetTemplates.portraitSpecialId))!;
        final min = (await db.templatesDao.getTemplateById(PresetTemplates.minimalId))!;

        expect(WatermarkTemplateConfig.fromJsonString(std.configJson).style.borderRadius, 22.0);
        expect(WatermarkTemplateConfig.fromJsonString(ent.configJson).style.borderRadius, 24.0);
        expect(WatermarkTemplateConfig.fromJsonString(por.configJson).style.borderRadius, 20.0);
        expect(WatermarkTemplateConfig.fromJsonString(min.configJson).style.borderRadius, 0.0);

        // 模拟旧版 12.0（应迁移至 22.0）与用户自定义的 34.0（应保留不动）
        final legacyStd = WatermarkTemplateConfig.fromJsonString(std.configJson);
        await db.templatesDao.updateTemplate(
          TemplatesCompanion(
            id: Value(std.id),
            configJson: Value(
              legacyStd
                  .copyWith(style: legacyStd.style.copyWith(borderRadius: 12.0))
                  .toJsonString(),
            ),
          ),
        );
        final customEnt = WatermarkTemplateConfig.fromJsonString(ent.configJson);
        await db.templatesDao.updateTemplate(
          TemplatesCompanion(
            id: Value(ent.id),
            configJson: Value(
              customEnt
                  .copyWith(style: customEnt.style.copyWith(borderRadius: 34.0))
                  .toJsonString(),
            ),
          ),
        );

        await db.templatesDao.migratePresetBorderRadiusToV2();

        final migratedStd =
            (await db.templatesDao.getTemplateById(PresetTemplates.standardId))!;
        final preservedEnt =
            (await db.templatesDao.getTemplateById(PresetTemplates.enterpriseId))!;
        expect(
          WatermarkTemplateConfig.fromJsonString(migratedStd.configJson)
              .style
              .borderRadius,
          22.0,
        );
        expect(
          WatermarkTemplateConfig.fromJsonString(preservedEnt.configJson)
              .style
              .borderRadius,
          34.0,
        );
      } finally {
        await db.close();
      }
    });
  });
}
