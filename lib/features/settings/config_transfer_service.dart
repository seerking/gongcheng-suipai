import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../core/database/app_database.dart';
import '../../core/database/daos/projects_dao.dart';
import '../../core/database/daos/quick_parts_dao.dart';
import '../../core/database/daos/templates_dao.dart';
import '../../core/location/geocoding_service.dart';
import '../../core/storage/app_storage_service.dart';
import '../../core/watermark/models/watermark_models.dart';
import '../../core/watermark/presets/builtin_logos.dart';
import '../../core/watermark/presets/preset_templates.dart';
import '../../shared/formatters.dart';
import '../project/project_service.dart';
import '../template/template_service.dart';
import 'app_settings_service.dart';

/// 完整工程水印配置共享包（用于同事间导出文件或复制口令一键同步配置）。
class ConfigTransferBundle {
  const ConfigTransferBundle({
    required this.projectName,
    required this.address,
    required this.clientUnit,
    required this.contractorUnit,
    required this.supervisorUnit,
    required this.manager,
    required this.quickParts,
    required this.templateName,
    required this.templateConfig,
    required this.showWeather,
    required this.addressDetailLevel,
    required this.showCoordinates,
    required this.useCustomCoordinates,
    this.customLat,
    this.customLng,
    this.builtinLogoKey,
    this.customLogoBase64,
    this.customLogoExt,
    this.customLogoOmitted = false,
    this.exportedAt,
  });

  static const String formatMagic = 'gongcheng_suipai_config_bundle';
  static const int currentBundleVersion = 1;
  static const String shareCodePrefix = 'GCSP1:';
  static const int maxLogoBytes = 3 * 1024 * 1024;

  final String projectName;
  final String address;
  final String clientUnit;
  final String contractorUnit;
  final String supervisorUnit;
  final String manager;
  final List<String> quickParts;
  final String templateName;
  final WatermarkTemplateConfig templateConfig;
  final bool showWeather;
  final AddressDetailLevel addressDetailLevel;
  final bool showCoordinates;
  final bool useCustomCoordinates;
  final double? customLat;
  final double? customLng;
  final String? builtinLogoKey;
  final String? customLogoBase64;
  final String? customLogoExt;

  /// 口令分享模式因字数限制省略了自选相册 LOGO 图片时为 true（导入时保留对方现有 LOGO）。
  final bool customLogoOmitted;
  final DateTime? exportedAt;

  String get logoSummary {
    if (builtinLogoKey != null && builtinLogoKey!.isNotEmpty) {
      for (final spec in kBuiltinLogos) {
        if (spec.key == builtinLogoKey) return '内置企业 LOGO（${spec.label}）';
      }
      return '内置企业 LOGO';
    }
    if (customLogoBase64 != null && customLogoBase64!.isNotEmpty) {
      return '自定义相册 LOGO（已打包）';
    }
    if (customLogoOmitted) {
      return '自定义相册 LOGO（口令不含图片，将保留本机原 LOGO）';
    }
    return '无 LOGO';
  }

  Map<String, Object?> toJson({bool includeCustomLogoBytes = true}) {
    final hasCustom = customLogoBase64 != null && customLogoBase64!.isNotEmpty;
    final omitCustom = !includeCustomLogoBytes && hasCustom;
    return <String, Object?>{
      'format': formatMagic,
      'bundleVersion': currentBundleVersion,
      'exportedAt': (exportedAt ?? DateTime.now()).toIso8601String(),
      'project': <String, Object?>{
        'name': projectName,
        'address': address,
        'clientUnit': clientUnit,
        'contractorUnit': contractorUnit,
        'supervisorUnit': supervisorUnit,
        'manager': manager,
      },
      'logo': <String, Object?>{
        if (builtinLogoKey != null && builtinLogoKey!.isNotEmpty)
          'builtinKey': builtinLogoKey,
        if (includeCustomLogoBytes && hasCustom) ...<String, Object?>{
          'base64': customLogoBase64,
          if (customLogoExt != null && customLogoExt!.isNotEmpty)
            'fileExt': customLogoExt,
        },
        if (omitCustom || customLogoOmitted) 'omitted': true,
      },
      'quickParts': quickParts,
      'template': <String, Object?>{
        'name': templateName,
        'config': templateConfig.toJson(),
      },
      'settings': <String, Object?>{
        'showWeather': showWeather,
        'addressDetailLevel': addressDetailLevel.name,
        'showCoordinates': showCoordinates,
        'useCustomCoordinates': useCustomCoordinates,
        'customLat': customLat,
        'customLng': customLng,
      },
    };
  }

  String toPrettyJsonString() {
    const encoder = JsonEncoder.withIndent('  ');
    return encoder.convert(toJson(includeCustomLogoBytes: true));
  }

  /// 编码为可直接在微信/QQ 复制粘贴的短配置口令（`GCSP1:...`）。
  String encodeShareCode() {
    final compactJson = jsonEncode(toJson(includeCustomLogoBytes: false));
    final compressed = gzip.encode(utf8.encode(compactJson));
    return '$shareCodePrefix${base64Url.encode(compressed)}';
  }

  /// 自动识别配置文件 JSON 或微信粘贴的 `GCSP1:...` 配置口令。
  factory ConfigTransferBundle.parseAny(String rawInput) {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('配置内容为空');
    }
    // 防止误粘贴超大文本：口令/JSON 均设硬上限，避免解析阶段直接占满内存。
    if (trimmed.length > 8 * 1024 * 1024) {
      throw const FormatException('配置内容过大（超过 8MB），请确认选择了正确的配置文件');
    }

    // 1. 优先识别带口令前缀的文本（允许前后附带微信聊天说明文字）
    final codeMatch =
        RegExp(r'GCSP1:([A-Za-z0-9\-_=]+)').firstMatch(trimmed);
    String jsonText;
    if (codeMatch != null) {
      try {
        final compressed = base64Url.decode(codeMatch.group(1)!);
        if (compressed.length > 2 * 1024 * 1024) {
          throw const FormatException('配置口令过大');
        }
        // 解压过程限制输出字节数，防止高压缩比口令造成内存耗尽。
        final decodedBytes = <int>[];
        final sink = _LimitedByteSink(decodedBytes, 8 * 1024 * 1024);
        final inflater = gzip.decoder.startChunkedConversion(sink);
        inflater.add(compressed);
        inflater.close();
        jsonText = utf8.decode(decodedBytes);
      } catch (_) {
        throw const FormatException('配置口令损坏或不完整，请确认已完整复制');
      }
    } else {
      jsonText = trimmed;
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(jsonText);
    } catch (_) {
      throw const FormatException('不是有效的配置 JSON 或配置口令');
    }
    if (decoded is! Map) {
      throw const FormatException('配置根节点格式无效');
    }
    return ConfigTransferBundle.fromJson(Map<String, dynamic>.from(decoded));
  }

  factory ConfigTransferBundle.fromJson(Map<String, dynamic> json) {
    if (json['format'] != formatMagic) {
      throw const FormatException('不是有效的「工程记录」配置共享文件');
    }
    final version = json['bundleVersion'];
    if (version is! int || version < 1) {
      throw const FormatException('配置包版本号无效');
    }
    if (version > currentBundleVersion) {
      throw FormatException(
        '该配置包版本（v$version）高于当前 App 支持版本（v$currentBundleVersion），请先升级 App',
      );
    }

    final projectMap = _asMap(json['project']);
    if (projectMap == null) {
      throw const FormatException('配置包缺少工程信息（project）');
    }

    final templateMap = _asMap(json['template']);
    final templateConfigMap = _asMap(templateMap?['config']);
    if (templateConfigMap == null) {
      throw const FormatException('配置包缺少水印布局配置（template.config）');
    }
    final templateConfig = WatermarkTemplateConfig.fromJson(templateConfigMap);
    if (templateConfig.fields.isEmpty) {
      throw const FormatException('配置包中的水印字段为空');
    }
    for (final field in templateConfig.fields) {
      if (field.fieldKey == WatermarkFieldKey.shootTime &&
          !WatermarkTemplateConfig.isValidTimeFormat(field.timeFormat)) {
        throw FormatException('配置包包含无效的时间格式：${field.timeFormat}');
      }
    }

    final logoMap = _asMap(json['logo']);
    final builtinLogoKey = _asNullableString(logoMap?['builtinKey']);
    final customLogoBase64 = _asNullableString(logoMap?['base64']);
    final customLogoExt = _asNullableString(logoMap?['fileExt']);
    final customLogoOmitted = logoMap?['omitted'] == true;

    if (customLogoBase64 != null) {
      try {
        final bytes = base64Decode(customLogoBase64);
        if (bytes.length > maxLogoBytes) {
          throw const FormatException('配置包内 LOGO 图片超过 3MB 上限');
        }
      } on FormatException {
        rethrow;
      } catch (_) {
        throw const FormatException('配置包内 LOGO 图片数据损坏');
      }
    }

    final rawParts = json['quickParts'];
    final parts = <String>[];
    if (rawParts is List) {
      for (final item in rawParts) {
        if (item is String && item.trim().isNotEmpty) {
          parts.add(item.trim());
        }
      }
    }

    final settingsMap = _asMap(json['settings']);
    final rawLat = _asNum(settingsMap?['customLat'])?.toDouble();
    final rawLng = _asNum(settingsMap?['customLng'])?.toDouble();
    final validLat =
        rawLat != null && rawLat.isFinite && rawLat >= -90 && rawLat <= 90
            ? rawLat
            : null;
    final validLng =
        rawLng != null && rawLng.isFinite && rawLng >= -180 && rawLng <= 180
            ? rawLng
            : null;
    // 经纬度必须成对有效；缺一时不能沿用接收方旧坐标，否则会拼出错误位置。
    final hasCustomPair = validLat != null && validLng != null;
    final useCustomCoordinates = hasCustomPair &&
        _asBool(settingsMap?['useCustomCoordinates'], fallback: false);

    return ConfigTransferBundle(
      projectName: _asString(projectMap['name']),
      address: _asString(projectMap['address']),
      clientUnit: _asString(projectMap['clientUnit']),
      contractorUnit: _asString(projectMap['contractorUnit']),
      supervisorUnit: _asString(projectMap['supervisorUnit']),
      manager: _asString(projectMap['manager']),
      quickParts: parts,
      templateName: _asString(templateMap?['name'], fallback: '工程标准款'),
      templateConfig: templateConfig,
      showWeather: _asBool(settingsMap?['showWeather'], fallback: true),
      addressDetailLevel: AddressDetailLevel.fromString(
        _asStringOrNull(settingsMap?['addressDetailLevel']),
      ),
      showCoordinates: _asBool(
        settingsMap?['showCoordinates'],
        fallback: true,
      ),
      useCustomCoordinates: useCustomCoordinates,
      customLat: hasCustomPair ? validLat : null,
      customLng: hasCustomPair ? validLng : null,
      builtinLogoKey: builtinLogoKey,
      customLogoBase64: customLogoBase64,
      customLogoExt: customLogoExt,
      customLogoOmitted: customLogoOmitted,
      exportedAt: DateTime.tryParse(_asString(json['exportedAt'])),
    );
  }

  static Map<String, dynamic>? _asMap(Object? value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    return null;
  }

  static String _asString(Object? value, {String fallback = ''}) {
    return value is String ? value : fallback;
  }

  static String? _asStringOrNull(Object? value) {
    return value is String ? value : null;
  }

  static num? _asNum(Object? value) {
    return value is num ? value : null;
  }

  static bool _asBool(Object? value, {required bool fallback}) {
    return value is bool ? value : fallback;
  }

  static String? _asNullableString(Object? value) {
    if (value is! String) return null;
    final t = value.trim();
    return t.isEmpty ? null : t;
  }
}

/// 配置导出与导入服务：整合工程水印信息、LOGO、常用施工部位、布局模板与显示偏好。
class ConfigTransferService {
  ConfigTransferService({
    required this.projectsDao,
    required this.quickPartsDao,
    required this.templatesDao,
    required this.projectService,
    required this.templateService,
    required this.storageService,
  });

  static const MethodChannel _channel =
      MethodChannel('com.seerking.gongcheng_suipai/config_transfer');
  static const Uuid _uuid = Uuid();

  final ProjectsDao projectsDao;
  final QuickPartsDao quickPartsDao;
  final TemplatesDao templatesDao;
  final ProjectService projectService;
  final TemplateService templateService;
  final AppStorageService storageService;

  /// 收集当前应用全部水印配置，构建可共享的 [ConfigTransferBundle]。
  Future<ConfigTransferBundle> buildCurrentBundle({
    required AppSettingsModel settings,
    bool includeCustomLogoBytes = true,
    Future<List<int>> Function(String assetPath)? assetLoader,
  }) async {
    final loadAsset = assetLoader ??
        (String path) async => (await rootBundle.load(path)).buffer.asUint8List();

    var project = await projectsDao.getCurrentProject();
    if (project == null) {
      final all = await projectsDao.getAllProjects();
      if (all.isNotEmpty) project = all.first;
    }

    final quickParts = project != null
        ? (await quickPartsDao.getByProject(project.id))
            .map((e) => e.partName)
            .toList(growable: false)
        : const <String>[];

    final templates = await templatesDao.getAllTemplates();
    Template? activeTemplate;
    for (final t in templates) {
      if (t.isDefault) {
        activeTemplate = t;
        break;
      }
    }
    activeTemplate ??= templates.isNotEmpty ? templates.first : null;

    final templateConfig = activeTemplate != null
        ? WatermarkTemplateConfig.fromJsonString(activeTemplate.configJson)
        : WatermarkTemplateConfig.fromJsonString(
            PresetTemplates.all.first.configJson,
          );

    // 识别内置 LOGO（按文件名或内容字节比对）或打包自定义相册 LOGO
    String? builtinKey;
    String? customBase64;
    String? customExt;
    var customOmitted = false;

    final logoPath = project?.logoPath;
    if (logoPath != null && logoPath.trim().isNotEmpty) {
      final fileName = p.basename(logoPath);
      for (final spec in kBuiltinLogos) {
        if (fileName == 'builtin_${spec.key}.png' ||
            fileName.contains('builtin_${spec.key}')) {
          builtinKey = spec.key;
          break;
        }
      }

      final logoFile = File(logoPath);
      if (builtinKey == null && await logoFile.exists()) {
        final bytes = await logoFile.readAsBytes();
        // 兼容 ProjectService 拷贝重命名后的内置 LOGO：按字节精确识别
        for (final spec in kBuiltinLogos) {
          try {
            final assetBytes = await loadAsset(spec.assetPath);
            if (_bytesEqual(bytes, assetBytes)) {
              builtinKey = spec.key;
              break;
            }
          } catch (_) {}
        }
        if (builtinKey == null && bytes.isNotEmpty) {
          if (bytes.length <= ConfigTransferBundle.maxLogoBytes) {
            if (includeCustomLogoBytes) {
              customBase64 = base64Encode(bytes);
              customExt = p.extension(logoPath).isNotEmpty
                  ? p.extension(logoPath).toLowerCase()
                  : '.png';
            } else {
              customOmitted = true;
            }
          } else {
            // 超过打包上限时标记为“已省略”，导入方会保留本机 LOGO，而不是误清空。
            customOmitted = true;
          }
        }
      }
    }

    return ConfigTransferBundle(
      projectName: project?.name ?? '',
      address: project?.address ?? '',
      clientUnit: project?.clientUnit ?? '',
      contractorUnit: project?.contractorUnit ?? '',
      supervisorUnit: project?.supervisorUnit ?? '',
      manager: project?.manager ?? '',
      quickParts: quickParts,
      templateName: activeTemplate?.name ?? '工程标准款',
      templateConfig: templateConfig,
      showWeather: settings.showWeather,
      addressDetailLevel: settings.addressDetailLevel,
      showCoordinates: settings.showCoordinates,
      useCustomCoordinates: settings.useCustomCoordinates,
      customLat: settings.customLat,
      customLng: settings.customLng,
      builtinLogoKey: builtinKey,
      customLogoBase64: customBase64,
      customLogoExt: customExt,
      customLogoOmitted: customOmitted,
      exportedAt: DateTime.now(),
    );
  }

  static bool _bytesEqual(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// 将配置包写入应用私有 `Backup/` 目录下的 `.json` 文件。
  Future<File> exportBundleToFile(ConfigTransferBundle bundle) async {
    final backupDir = await storageService.getBackupDirectory();
    final safeProject = SharedFormatters.sanitizeFileName(
      bundle.projectName.trim().isEmpty ? '默认工程' : bundle.projectName.trim(),
    );
    final stamp = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
    final fileName = '工程水印配置_${safeProject}_$stamp.json';
    final outFile = File(p.join(backupDir.path, fileName));
    await outFile.writeAsString(bundle.toPrettyJsonString(), flush: true);
    return outFile;
  }

  /// 调起 Android 原生系统分享面板（可直接发给微信/QQ/钉钉好友或群）。
  Future<bool> shareConfigFile(File file) async {
    if (!Platform.isAndroid) return false;
    final ok = await _channel.invokeMethod<bool>(
      'shareConfigFile',
      <String, Object?>{
        'filePath': file.path,
        'fileName': p.basename(file.path),
      },
    );
    return ok == true;
  }

  /// 调起 Android 系统文件选择器读取同事分享的 `.json` 配置文件文本。
  Future<String?> pickConfigFileContent() async {
    if (!Platform.isAndroid) return null;
    return _channel.invokeMethod<String>('pickConfigFile');
  }

  /// 将导入的配置包原子化应用到当前设备（导入前自动备份，任一步失败自动回滚，绝不删除历史照片）。
  Future<void> applyBundle({
    required ConfigTransferBundle bundle,
    required AppSettingsModel currentSettings,
    required Future<void> Function(AppSettingsModel next) saveSettings,
    Future<List<int>> Function(String assetPath)? assetLoader,
  }) async {
    final loadAsset = assetLoader ??
        (String path) async => (await rootBundle.load(path)).buffer.asUint8List();

    // 0. 导入前自动备份当前配置（保留最近 3 份，失败不阻断正常导入）。
    try {
      await _writeAutoBackupBeforeImport(
        settings: currentSettings,
        assetLoader: loadAsset,
      );
    } catch (_) {}

    // 1. 捕获导入前快照，用于异常回滚。
    var existingProject = await projectsDao.getCurrentProject();
    if (existingProject == null) {
      final all = await projectsDao.getAllProjects();
      if (all.isNotEmpty) existingProject = all.first;
    }
    final previousQuickParts = existingProject != null
        ? await quickPartsDao.getByProject(existingProject.id)
        : const <QuickPart>[];

    final templates = await templatesDao.getAllTemplates();
    Template? activeTemplate;
    for (final t in templates) {
      if (t.isDefault) {
        activeTemplate = t;
        break;
      }
    }
    activeTemplate ??= templates.isNotEmpty ? templates.first : null;

    // 校验模板时间格式，提前拦截异常，避免进入写库阶段。
    for (final field in bundle.templateConfig.fields) {
      if (field.fieldKey == WatermarkFieldKey.shootTime &&
          !WatermarkTemplateConfig.isValidTimeFormat(field.timeFormat)) {
        throw FormatException('时间格式无效：${field.timeFormat}');
      }
    }

    // 2. 准备目标 LOGO 文件（仅先落盘新文件，全部提交成功后再删旧文件，失败则删除新文件）。
    final targetProjectId = existingProject?.id ?? _uuid.v4();
    String? newlyCreatedLogoPath;
    String? nextLogoPath = existingProject?.logoPath;
    var clearLogo = false;

    if (bundle.builtinLogoKey != null && bundle.builtinLogoKey!.isNotEmpty) {
      BuiltinLogoSpec? matchedSpec;
      for (final spec in kBuiltinLogos) {
        if (spec.key == bundle.builtinLogoKey) {
          matchedSpec = spec;
          break;
        }
      }
      if (matchedSpec != null) {
        final bytes = await loadAsset(matchedSpec.assetPath);
        nextLogoPath = await storageService.saveLogoBytesToPrivateDir(
          bytes: bytes,
          logoKey: matchedSpec.key,
        );
      }
    } else if (bundle.customLogoBase64 != null &&
        bundle.customLogoBase64!.isNotEmpty) {
      final bytes = base64Decode(bundle.customLogoBase64!);
      newlyCreatedLogoPath = await storageService.saveImportedLogoBytes(
        bytes: bytes,
        projectId: targetProjectId,
        fileExt: bundle.customLogoExt ?? '.png',
      );
      nextLogoPath = newlyCreatedLogoPath;
    } else if (bundle.customLogoOmitted) {
      nextLogoPath = existingProject?.logoPath;
    } else {
      clearLogo = true;
      nextLogoPath = null;
    }

    final prevProject = existingProject;
    final prevTemplate = activeTemplate;
    final finalProjectName = bundle.projectName.trim().isEmpty
        ? '默认工程水印'
        : bundle.projectName.trim();
    final now = DateTime.now();

    // 3. 在单个数据库事务内原子更新：工程信息、常用施工部位、默认模板配置。
    var dbCommitted = false;
    try {
      await projectsDao.attachedDatabase.transaction(() async {
        if (prevProject == null) {
          await projectsDao.insertProject(
            ProjectsCompanion.insert(
              id: targetProjectId,
              name: finalProjectName,
              address: Value(bundle.address.trim()),
              clientUnit: Value(bundle.clientUnit.trim()),
              contractorUnit: Value(bundle.contractorUnit.trim()),
              supervisorUnit: Value(bundle.supervisorUnit.trim()),
              manager: Value(bundle.manager.trim()),
              logoPath: Value(nextLogoPath),
              isCurrent: const Value(true),
              createdAt: now,
              updatedAt: now,
            ),
          );
        } else {
          await projectsDao.updateProject(
            ProjectsCompanion(
              id: Value(prevProject.id),
              name: Value(finalProjectName),
              address: Value(bundle.address.trim()),
              clientUnit: Value(bundle.clientUnit.trim()),
              contractorUnit: Value(bundle.contractorUnit.trim()),
              supervisorUnit: Value(bundle.supervisorUnit.trim()),
              manager: Value(bundle.manager.trim()),
              logoPath: Value(nextLogoPath),
              isCurrent: const Value(true),
              updatedAt: Value(now),
            ),
          );
        }

        await quickPartsDao.replaceForProject(
          projectId: targetProjectId,
          partNames: bundle.quickParts,
          idGenerator: _uuid.v4,
        );

        if (prevTemplate != null) {
          await templatesDao.updateTemplate(
            TemplatesCompanion(
              id: Value(prevTemplate.id),
              schemaVersion: Value(bundle.templateConfig.schemaVersion),
              configJson: Value(bundle.templateConfig.toJsonString()),
              updatedAt: Value(now),
            ),
          );
        }
      });
      dbCommitted = true;

      // 4. 同步天气显示、地址精简度与经纬度偏好（保留本机相册自动同步开关）。
      await saveSettings(
        currentSettings.copyWith(
          showWeather: bundle.showWeather,
          addressDetailLevel: bundle.addressDetailLevel,
          showCoordinates: bundle.showCoordinates,
          useCustomCoordinates: bundle.useCustomCoordinates,
          customLat: bundle.customLat,
          customLng: bundle.customLng,
          clearCustomCoords: !bundle.useCustomCoordinates ||
              bundle.customLat == null ||
              bundle.customLng == null,
        ),
      );
    } catch (_) {
      // 异常回滚：清理本次新建 LOGO，并在 DB 已提交但设置保存失败时恢复原数据库快照。
      if (newlyCreatedLogoPath != null) {
        await storageService.deleteLogoFileIfExists(newlyCreatedLogoPath);
      }
      if (dbCommitted) {
        try {
          await projectsDao.attachedDatabase.transaction(() async {
            if (prevProject == null) {
              await projectsDao.deleteProjectById(targetProjectId);
            } else {
              await projectsDao.updateProject(
                ProjectsCompanion(
                  id: Value(prevProject.id),
                  name: Value(prevProject.name),
                  address: Value(prevProject.address),
                  clientUnit: Value(prevProject.clientUnit),
                  contractorUnit: Value(prevProject.contractorUnit),
                  supervisorUnit: Value(prevProject.supervisorUnit),
                  manager: Value(prevProject.manager),
                  logoPath: Value(prevProject.logoPath),
                  isCurrent: Value(prevProject.isCurrent),
                  updatedAt: Value(prevProject.updatedAt),
                ),
              );
              await quickPartsDao.replaceForProject(
                projectId: prevProject.id,
                partNames: previousQuickParts
                    .map((e) => e.partName)
                    .toList(growable: false),
                idGenerator: _uuid.v4,
              );
            }
            if (prevTemplate != null) {
              await templatesDao.updateTemplate(
                TemplatesCompanion(
                  id: Value(prevTemplate.id),
                  schemaVersion: Value(prevTemplate.schemaVersion),
                  configJson: Value(prevTemplate.configJson),
                  updatedAt: Value(prevTemplate.updatedAt),
                ),
              );
            }
          });
        } catch (_) {}
      }
      rethrow;
    }

    // 5. 全部提交成功后，再安全清理已被替换或清除的旧自定义 LOGO（内置 LOGO 自动受保护）。
    final oldLogoPath = prevProject?.logoPath;
    if (oldLogoPath != null &&
        (clearLogo || (nextLogoPath != null && nextLogoPath != oldLogoPath))) {
      await storageService.deleteLogoFileIfExists(oldLogoPath);
    }
  }

  Future<void> _writeAutoBackupBeforeImport({
    required AppSettingsModel settings,
    required Future<List<int>> Function(String assetPath) assetLoader,
  }) async {
    final backupDir = await storageService.getBackupDirectory();
    final snapshot = await buildCurrentBundle(
      settings: settings,
      includeCustomLogoBytes: true,
      assetLoader: assetLoader,
    );
    final stamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    final outFile = File(p.join(backupDir.path, 'auto_backup_before_import_$stamp.json'));
    await outFile.writeAsString(snapshot.toPrettyJsonString(), flush: true);

    // 仅保留最近 3 份自动备份，防止 Backup/ 目录无限增长。
    final backups = backupDir
        .listSync()
        .whereType<File>()
        .where((f) => p.basename(f.path).startsWith('auto_backup_before_import_'))
        .toList()
      ..sort((a, b) => b.path.compareTo(a.path));
    for (final stale in backups.skip(3)) {
      try {
        await stale.delete();
      } catch (_) {}
    }
  }
}

/// 限制解压输出大小的 Sink，防止配置口令解压炸弹。
class _LimitedByteSink implements Sink<List<int>> {
  _LimitedByteSink(this._target, this._maxBytes);

  final List<int> _target;
  final int _maxBytes;
  int _length = 0;

  @override
  void add(List<int> data) {
    _length += data.length;
    if (_length > _maxBytes) {
      throw const FormatException('配置口令解压后内容过大');
    }
    _target.addAll(data);
  }

  @override
  void close() {}
}

final configTransferServiceProvider = Provider<ConfigTransferService>((ref) {
  return ConfigTransferService(
    projectsDao: ref.watch(projectsDaoProvider),
    quickPartsDao: ref.watch(quickPartsDaoProvider),
    templatesDao: ref.watch(templatesDaoProvider),
    projectService: ref.watch(projectServiceProvider),
    templateService: ref.watch(templateServiceProvider),
    storageService: ref.watch(appStorageServiceProvider),
  );
});
