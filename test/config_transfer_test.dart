import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gongcheng_suipai/core/database/app_database.dart';
import 'package:gongcheng_suipai/core/location/geocoding_service.dart';
import 'package:gongcheng_suipai/core/storage/app_storage_service.dart';
import 'package:gongcheng_suipai/core/watermark/models/watermark_models.dart';
import 'package:gongcheng_suipai/features/project/project_service.dart';
import 'package:gongcheng_suipai/features/settings/app_settings_service.dart';
import 'package:gongcheng_suipai/features/settings/config_transfer_service.dart';
import 'package:gongcheng_suipai/features/template/template_service.dart';
import 'package:path/path.dart' as p;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  group('ConfigTransferService End-to-End Export & Import Tests', () {
    late Directory dirA;
    late Directory dirB;
    late AppDatabase dbA;
    late AppDatabase dbB;
    late AppStorageService storageA;
    late AppStorageService storageB;
    late ProjectService projectServiceA;
    late ProjectService projectServiceB;
    late TemplateService templateServiceA;
    late TemplateService templateServiceB;
    late ConfigTransferService transferA;
    late ConfigTransferService transferB;

    final fakeBuiltinAssets = <String, List<int>>{
      'assets/logos/huaruicheng.png': <int>[137, 80, 78, 71, 1, 2, 3, 4],
      'assets/logos/lantian.png': <int>[137, 80, 78, 71, 5, 6, 7, 8],
      'assets/logos/shaanjian.png': <int>[137, 80, 78, 71, 9, 10, 11, 12],
    };

    Future<List<int>> mockAssetLoader(String path) async {
      final bytes = fakeBuiltinAssets[path];
      if (bytes == null) throw StateError('Unknown asset: $path');
      return bytes;
    }

    setUp(() async {
      dirA = await Directory.systemTemp.createTemp('cfg_transfer_a_');
      dirB = await Directory.systemTemp.createTemp('cfg_transfer_b_');
      storageA = AppStorageService(baseDirectoryProvider: () async => dirA);
      storageB = AppStorageService(baseDirectoryProvider: () async => dirB);
      await storageA.ensureInitialized();
      await storageB.ensureInitialized();

      dbA = AppDatabase(NativeDatabase.memory());
      dbB = AppDatabase(NativeDatabase.memory());

      projectServiceA = ProjectService(
        projectsDao: dbA.projectsDao,
        storageService: storageA,
      );
      projectServiceB = ProjectService(
        projectsDao: dbB.projectsDao,
        storageService: storageB,
      );
      templateServiceA = TemplateService(
        templatesDao: dbA.templatesDao,
        storageService: storageA,
      );
      templateServiceB = TemplateService(
        templatesDao: dbB.templatesDao,
        storageService: storageB,
      );
      transferA = ConfigTransferService(
        projectsDao: dbA.projectsDao,
        quickPartsDao: dbA.quickPartsDao,
        templatesDao: dbA.templatesDao,
        projectService: projectServiceA,
        templateService: templateServiceA,
        storageService: storageA,
      );
      transferB = ConfigTransferService(
        projectsDao: dbB.projectsDao,
        quickPartsDao: dbB.quickPartsDao,
        templatesDao: dbB.templatesDao,
        projectService: projectServiceB,
        templateService: templateServiceB,
        storageService: storageB,
      );
    });

    tearDown(() async {
      await dbA.close();
      await dbB.close();
      if (await dirA.exists()) await dirA.delete(recursive: true);
      if (await dirB.exists()) await dirB.delete(recursive: true);
    });

    test('Exports full config JSON file (including custom logo, parts, template, settings) and restores identically on device B',
        () async {
      // 设备 A 准备自定义相册 LOGO + 工程信息 + 常用部位 + 自定义模板样式 + 设置
      final customLogoBytes = <int>[137, 80, 78, 71, 42, 43, 44, 45, 46];
      final rawLogoFile = File(p.join(dirA.path, 'custom_company.png'));
      await rawLogoFile.writeAsBytes(customLogoBytes, flush: true);

      final projectIdA = await projectServiceA.createProject(
        name: '高新区智慧园区二期工程',
        address: '西安市雁塔区科技二路',
        clientUnit: '高新建设投资集团',
        contractorUnit: '陕建三建集团',
        supervisorUnit: '华睿诚项目管理有限公司',
        manager: '张工',
        sourceLogoPath: rawLogoFile.path,
        setAsCurrent: true,
      );
      await dbA.quickPartsDao.replaceForProject(
        projectId: projectIdA,
        partNames: const <String>['1#楼主体五层梁板', '地下车库底板防水', '东门围墙基础'],
        idGenerator: () => 'qp_${DateTime.now().microsecondsSinceEpoch}_${projectIdA.hashCode}',
      );

      final tplA = (await dbA.templatesDao.getDefaultTemplate())!;
      final cfgA = WatermarkTemplateConfig.fromJsonString(tplA.configJson);
      final editedCfgA = cfgA.copyWith(
        style: cfgA.style.copyWith(
          backgroundColorHex: '#CCFFFFFF',
          bodyTextColorHex: '#FF212121',
          accentColorHex: '#FF1565C0',
          borderRadius: 28.0,
        ),
        portraitLayout: cfgA.portraitLayout.copyWith(scale: 1.15),
      );
      await templateServiceA.saveConfig(tplA, editedCfgA);

      const settingsA = AppSettingsModel(
        autoSyncToGallery: true,
        showWeather: false,
        addressDetailLevel: AddressDetailLevel.minimal,
        showCoordinates: true,
        useCustomCoordinates: true,
        customLat: 34.231234,
        customLng: 108.887654,
      );

      // 设备 A 导出为 .json 文件
      final bundleA = await transferA.buildCurrentBundle(
        settings: settingsA,
        includeCustomLogoBytes: true,
        assetLoader: mockAssetLoader,
      );
      expect(bundleA.customLogoBase64, isNotNull);
      expect(bundleA.builtinLogoKey, isNull);

      final exportedFile = await transferA.exportBundleToFile(bundleA);
      expect(await exportedFile.exists(), isTrue);

      // 设备 B 读取该文件并导入应用（设备 B 原本关闭了相册自动同步，应保留该本机偏好）
      final rawJson = await exportedFile.readAsString();
      final parsedOnB = ConfigTransferBundle.parseAny(rawJson);

      var settingsB = const AppSettingsModel(autoSyncToGallery: false);
      await transferB.applyBundle(
        bundle: parsedOnB,
        currentSettings: settingsB,
        saveSettings: (next) async => settingsB = next,
        assetLoader: mockAssetLoader,
      );

      // 验证设备 B 工程信息 + LOGO 字节完全一致
      final projB = (await dbB.projectsDao.getCurrentProject())!;
      expect(projB.name, '高新区智慧园区二期工程');
      expect(projB.address, '西安市雁塔区科技二路');
      expect(projB.clientUnit, '高新建设投资集团');
      expect(projB.contractorUnit, '陕建三建集团');
      expect(projB.supervisorUnit, '华睿诚项目管理有限公司');
      expect(projB.manager, '张工');
      expect(projB.logoPath, isNotNull);
      expect(await File(projB.logoPath!).readAsBytes(), customLogoBytes);

      // 验证无孤儿中转 LOGO 残留（Logos 目录下仅保留正式的 1 份 LOGO）
      final logosDirB = await storageB.getLogosDirectory();
      expect(logosDirB.listSync().length, 1);

      // 验证常用施工部位顺序完全一致
      final partsB = await dbB.quickPartsDao.getByProject(projB.id);
      expect(
        partsB.map((e) => e.partName).toList(),
        const <String>['1#楼主体五层梁板', '地下车库底板防水', '东门围墙基础'],
      );

      // 验证水印模板颜色/透明度/圆角/缩放完全一致
      final tplB = (await dbB.templatesDao.getDefaultTemplate())!;
      final cfgB = WatermarkTemplateConfig.fromJsonString(tplB.configJson);
      expect(cfgB.style.backgroundColorHex, '#CCFFFFFF');
      expect(cfgB.style.bodyTextColorHex, '#FF212121');
      expect(cfgB.style.accentColorHex, '#FF1565C0');
      expect(cfgB.style.borderRadius, 28.0);
      expect(cfgB.portraitLayout.scale, closeTo(1.15, 1e-6));

      // 验证显示偏好已同步，同时保留设备 B 本机 autoSyncToGallery = false
      expect(settingsB.autoSyncToGallery, isFalse);
      expect(settingsB.showWeather, isFalse);
      expect(settingsB.addressDetailLevel, AddressDetailLevel.minimal);
      expect(settingsB.useCustomCoordinates, isTrue);
      expect(settingsB.customLat, closeTo(34.231234, 1e-6));
      expect(settingsB.customLng, closeTo(108.887654, 1e-6));
    });

    test('Share code (GCSP1:...) preserves builtin enterprise logo even inside WeChat greeting text',
        () async {
      // 模拟通过 WatermarkInfoPage 选择内置「华睿诚」LOGO 并由 ProjectService 拷贝重命名
      final savedBuiltin = await storageA.saveLogoBytesToPrivateDir(
        bytes: fakeBuiltinAssets['assets/logos/huaruicheng.png']!,
        logoKey: 'huaruicheng',
      );
      await projectServiceA.createProject(
        name: '地铁六号线站点装修',
        contractorUnit: '中铁建工',
        sourceLogoPath: savedBuiltin,
        setAsCurrent: true,
      );

      final bundleA = await transferA.buildCurrentBundle(
        settings: const AppSettingsModel(),
        includeCustomLogoBytes: false,
        assetLoader: mockAssetLoader,
      );
      expect(bundleA.builtinLogoKey, 'huaruicheng');
      expect(bundleA.customLogoOmitted, isFalse);

      final code = bundleA.encodeShareCode();
      expect(code, startsWith(ConfigTransferBundle.shareCodePrefix));
      // 短口令非常适合微信群直接发送
      expect(code.length, lessThan(2000));

      final wechatMessage = '兄弟们这是咱们项目最新水印配置，直接复制回 App 导入就行：\n$code\n收到请回复';
      final parsed = ConfigTransferBundle.parseAny(wechatMessage);
      expect(parsed.projectName, '地铁六号线站点装修');
      expect(parsed.contractorUnit, '中铁建工');
      expect(parsed.builtinLogoKey, 'huaruicheng');

      var settingsB = const AppSettingsModel();
      await transferB.applyBundle(
        bundle: parsed,
        currentSettings: settingsB,
        saveSettings: (next) async => settingsB = next,
        assetLoader: mockAssetLoader,
      );
      final projB = (await dbB.projectsDao.getCurrentProject())!;
      expect(projB.name, '地铁六号线站点装修');
      expect(
        await File(projB.logoPath!).readAsBytes(),
        fakeBuiltinAssets['assets/logos/huaruicheng.png'],
      );
    });

    test('Rejects invalid share code, wrong format magic, and unsupported future version',
        () {
      expect(
        () => ConfigTransferBundle.parseAny('GCSP1:not_valid_base64!!!'),
        throwsFormatException,
      );
      expect(
        () => ConfigTransferBundle.parseAny('{"format":"other_app","bundleVersion":1}'),
        throwsFormatException,
      );
      expect(
        () => ConfigTransferBundle.parseAny(
          '{"format":"${ConfigTransferBundle.formatMagic}","bundleVersion":99}',
        ),
        throwsFormatException,
      );
    });
  });
}
