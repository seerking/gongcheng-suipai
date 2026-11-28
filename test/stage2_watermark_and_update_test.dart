import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gongcheng_suipai/core/camera/exif_helper.dart';
import 'package:gongcheng_suipai/core/update/app_update_service.dart';
import 'package:gongcheng_suipai/core/watermark/engine/watermark_composer.dart';
import 'package:gongcheng_suipai/core/watermark/models/watermark_models.dart';
import 'package:gongcheng_suipai/core/watermark/presets/preset_templates.dart';
import 'package:path/path.dart' as p;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Stage 2 Watermark Models & Composer Tests', () {
    test('All 4 preset templates parse and round-trip cleanly', () {
      for (final spec in PresetTemplates.all) {
        final config = WatermarkTemplateConfig.fromJsonString(spec.configJson);
        expect(config.schemaVersion, 1);
        expect(config.baseShortSide, 1080.0);
        expect(config.fields, isNotEmpty);

        final roundTrip =
            WatermarkTemplateConfig.fromJsonString(config.toJsonString());
        expect(roundTrip.fields.length, config.fields.length);
        expect(roundTrip.portraitLayout.maxWidth, config.portraitLayout.maxWidth);
        expect(roundTrip.landscapeLayout.maxWidth, config.landscapeLayout.maxWidth);
      }
    });

    test('WatermarkRenderContext snapshot round-trips and formats location source',
        () {
      final ctx = WatermarkRenderContext(
        projectName: '测试示范工程',
        partName: '2#楼主体三层',
        remark: '验收合格',
        shootTime: DateTime(2026, 11, 28, 10, 30, 0),
        address: '北京市朝阳区',
        wgs84Lat: 39.908722,
        wgs84Lng: 116.468214,
        locationSource: 'project_preset',
        contractorUnit: '测试施工单位',
      );
      final restored = WatermarkRenderContext.fromSnapshotJson(
        ctx.toSnapshotJson(),
      );
      expect(restored.projectName, '测试示范工程');
      expect(
        restored.resolveFieldValue(
          const WatermarkField(
            fieldKey: WatermarkFieldKey.address,
            label: '拍摄地点',
            visible: true,
          ),
        ),
        '北京市朝阳区（预设）',
      );
    });

    test('WatermarkComposer downsamples >3000px image and outputs file cleanly',
        () async {
      final tempDir = await Directory.systemTemp.createTemp('wm_compose_test_');
      try {
        const composer = WatermarkComposer();
        final config = WatermarkTemplateConfig.fromJsonString(
          PresetTemplates.all.first.configJson,
        );
        final ctx = WatermarkRenderContext(
          projectName: '雄安新区起步区东西轴线市政综合管廊与地下空间一体化示范工程（二期三标段）',
          partName: '1#综合管廊K12+350至K12+420段主体结构顶板钢筋绑扎隐蔽验收及防水卷材附加层施工部位检查',
          remark: '超长文本自动折行与底板撑开测试',
          shootTime: DateTime(2026, 11, 28, 12, 0, 0),
          address: '河北省保定市容城县雄安新区启动区施工现场',
          wgs84Lat: 39.045812,
          wgs84Lng: 115.982341,
          locationSource: 'live_gps',
        );

        // 生成 3200×2400 原图，验证红线 4 自动降采样至最长边 <= 3000px
        final srcBytes = await composer.generateTestPhotoBytes(
          width: 3200,
          height: 2400,
          title: 'Downsample Test',
        );
        final outPath = p.join(tempDir.path, 'out_wm.jpg');
        final result = await composer.composeFromBytes(
          sourceBytes: srcBytes,
          outputImagePath: outPath,
          config: config,
          renderContext: ctx,
        );

        expect(result.width, lessThanOrEqualTo(WatermarkComposer.maxLongSidePx));
        expect(result.height, lessThanOrEqualTo(WatermarkComposer.maxLongSidePx));
        expect(await File(outPath).exists(), isTrue);
        expect(await File(outPath).length(), greaterThan(1024));
      } finally {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      }
    });

    test('ExifHelper orientation mapping', () {
      expect(ExifHelper.quarterTurnsForOrientation(1), 0);
      expect(ExifHelper.quarterTurnsForOrientation(6), 1);
      expect(ExifHelper.quarterTurnsForOrientation(3), 2);
      expect(ExifHelper.quarterTurnsForOrientation(8), 3);
    });

    test('WatermarkComposer crops to 4:3 and rotates portrait to landscape when desiredLandscapeQuarterTurns is set',
        () async {
      final tempDir = await Directory.systemTemp.createTemp('wm_43_rot_test_');
      try {
        const composer = WatermarkComposer();
        final config = WatermarkTemplateConfig.fromJsonString(
          PresetTemplates.all.first.configJson,
        );
        final ctx = WatermarkRenderContext(
          projectName: '4比3横拍自动旋转测试工程',
          partName: '主体结构',
          remark: '',
          shootTime: DateTime(2026, 11, 28, 12, 0, 0),
          address: '测试现场',
        );

        // 模拟竖屏 9:16 原图（900×1600），横握手机（turns=1）且开启 4:3
        final srcBytes = await composer.generateTestPhotoBytes(
          width: 900,
          height: 1600,
        );
        final outPath = p.join(tempDir.path, 'out_43_land.jpg');
        final res = await composer.composeFromBytes(
          sourceBytes: srcBytes,
          outputImagePath: outPath,
          config: config,
          renderContext: ctx,
          targetAspectRatio: 4.0 / 3.0,
          desiredLandscapeQuarterTurns: 1,
        );

        expect(res.width, greaterThan(res.height));
        expect(res.width / res.height, closeTo(4.0 / 3.0, 0.02));
      } finally {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      }
    });
  });

  group('AppUpdateService Version Comparison Tests', () {
    test('normalizeVersion and isNewerVersion work accurately', () {
      expect(AppUpdateService.normalizeVersion('v1.2.3+4'), '1.2.3');
      expect(AppUpdateService.normalizeVersion('V2.0.0-beta'), '2.0.0');
      expect(AppUpdateService.isNewerVersion('v1.0.1', '1.0.0'), isTrue);
      expect(AppUpdateService.isNewerVersion('v1.1.0', '1.0.9'), isTrue);
      expect(AppUpdateService.isNewerVersion('v1.0.1', '1.0.1'), isFalse);
      expect(AppUpdateService.isNewerVersion('v0.9.9', '1.0.0'), isFalse);
    });

    test('parseManifestJson parses seerking.com latest.json accurately', () {
      const raw = '''
      {
        "version": "1.0.8",
        "tagName": "v1.0.8",
        "apkUrl": "https://seerking.com/downloads/gongcheng-suipai/gongcheng-suipai-v1.0.8-arm64.apk",
        "apkFileName": "gongcheng-suipai-v1.0.8-arm64.apk",
        "sizeBytes": 23038379,
        "releaseNotes": "国内服务器高速直连升级"
      }
      ''';
      final info = AppUpdateService.parseManifestJson(raw);
      expect(info, isNotNull);
      expect(info!.versionName, '1.0.8');
      expect(info.tagName, 'v1.0.8');
      expect(info.apkSizeBytes, 23038379);
      expect(info.apkDownloadUrl, contains('seerking.com'));
    });
  });
}
