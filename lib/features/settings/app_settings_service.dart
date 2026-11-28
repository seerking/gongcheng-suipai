import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:share_plus/share_plus.dart';

import '../../core/database/app_database.dart';
import '../../core/location/geocoding_service.dart';
import '../../core/storage/app_storage_service.dart';

/// 应用持久化的系统设置与当前水印扩展字段（天气、自定义经纬度）。
class AppSettingsModel {
  const AppSettingsModel({
    this.geocodingProvider = GeocodingProviderType.amap,
    this.geocodingApiKey = '',
    this.autoSyncToGallery = true,
    this.exportNamingPattern = '{date}_{project}_{part}_{seq}',
    this.showWeather = true,
    this.weatherText = '',
    this.showCoordinates = true,
    this.useCustomCoordinates = false,
    this.customLat,
    this.customLng,
  });

  factory AppSettingsModel.fromJson(Map<String, dynamic> json) {
    final providerName = json['geocodingProvider'] as String? ?? 'amap';
    final provider = providerName == 'tencent'
        ? GeocodingProviderType.tencent
        : GeocodingProviderType.amap;
    return AppSettingsModel(
      geocodingProvider: provider,
      geocodingApiKey: json['geocodingApiKey'] as String? ?? '',
      autoSyncToGallery: json['autoSyncToGallery'] as bool? ?? true,
      exportNamingPattern: json['exportNamingPattern'] as String? ??
          '{date}_{project}_{part}_{seq}',
      showWeather: json['showWeather'] as bool? ?? true,
      weatherText: json['weatherText'] as String? ?? '',
      showCoordinates: json['showCoordinates'] as bool? ?? true,
      useCustomCoordinates: json['useCustomCoordinates'] as bool? ?? false,
      customLat: (json['customLat'] as num?)?.toDouble(),
      customLng: (json['customLng'] as num?)?.toDouble(),
    );
  }

  final GeocodingProviderType geocodingProvider;
  final String geocodingApiKey;
  final bool autoSyncToGallery;
  final String exportNamingPattern;
  final bool showWeather;
  final String weatherText;
  final bool showCoordinates;
  final bool useCustomCoordinates;
  final double? customLat;
  final double? customLng;

  AppSettingsModel copyWith({
    GeocodingProviderType? geocodingProvider,
    String? geocodingApiKey,
    bool? autoSyncToGallery,
    String? exportNamingPattern,
    bool? showWeather,
    String? weatherText,
    bool? showCoordinates,
    bool? useCustomCoordinates,
    double? customLat,
    double? customLng,
    bool clearCustomCoords = false,
  }) {
    return AppSettingsModel(
      geocodingProvider: geocodingProvider ?? this.geocodingProvider,
      geocodingApiKey: geocodingApiKey ?? this.geocodingApiKey,
      autoSyncToGallery: autoSyncToGallery ?? this.autoSyncToGallery,
      exportNamingPattern: exportNamingPattern ?? this.exportNamingPattern,
      showWeather: showWeather ?? this.showWeather,
      weatherText: weatherText ?? this.weatherText,
      showCoordinates: showCoordinates ?? this.showCoordinates,
      useCustomCoordinates: useCustomCoordinates ?? this.useCustomCoordinates,
      customLat: clearCustomCoords ? null : (customLat ?? this.customLat),
      customLng: clearCustomCoords ? null : (customLng ?? this.customLng),
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'geocodingProvider': geocodingProvider.name,
        'geocodingApiKey': geocodingApiKey,
        'autoSyncToGallery': autoSyncToGallery,
        'exportNamingPattern': exportNamingPattern,
        'showWeather': showWeather,
        'weatherText': weatherText,
        'showCoordinates': showCoordinates,
        'useCustomCoordinates': useCustomCoordinates,
        'customLat': customLat,
        'customLng': customLng,
      };
}

/// 备份恢复摘要。
class BackupRestoreSummary {
  const BackupRestoreSummary({
    required this.projectsCount,
    required this.templatesCount,
    required this.quickPartsCount,
    required this.filePath,
  });

  final int projectsCount;
  final int templatesCount;
  final int quickPartsCount;
  final String filePath;
}

class AppSettingsNotifier extends Notifier<AppSettingsModel> {
  static const String _settingsFileName = 'app_settings.json';

  @override
  AppSettingsModel build() => const AppSettingsModel();

  /// 启动时从应用私有目录加载配置并同步逆地理编码 Provider。
  Future<void> loadFromDisk() async {
    try {
      final root = await ref.read(appStorageServiceProvider).getRootDirectory();
      final file = File(p.join(root.path, _settingsFileName));
      if (!await file.exists()) return;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is Map) {
        final loaded =
            AppSettingsModel.fromJson(Map<String, dynamic>.from(decoded));
        state = loaded;
        _syncGeocodingConfig(loaded);
      }
    } catch (_) {
      // 配置文件损坏时使用默认值，不阻塞启动
    }
  }

  Future<void> updateSettings(AppSettingsModel next) async {
    state = next;
    _syncGeocodingConfig(next);
    final root = await ref.read(appStorageServiceProvider).getRootDirectory();
    final file = File(p.join(root.path, _settingsFileName));
    const encoder = JsonEncoder.withIndent('  ');
    await file.writeAsString(encoder.convert(next.toJson()), flush: true);
  }

  void _syncGeocodingConfig(AppSettingsModel model) {
    ref.read(geocodingConfigProvider.notifier).updateConfig(
          GeocodingConfig(
            provider: model.geocodingProvider,
            apiKey: model.geocodingApiKey,
          ),
        );
  }
}

final appSettingsProvider =
    NotifierProvider<AppSettingsNotifier, AppSettingsModel>(
  AppSettingsNotifier.new,
);

/// 数据库与模板一键备份与恢复服务。
class BackupRestoreService {
  BackupRestoreService({
    required this.storageService,
    required this.db,
    required this.settingsNotifier,
    required this.currentSettings,
  });

  static const String backupFormatMagic = 'gongcheng_suipai_backup';
  static const int backupSchemaVersion = 1;

  final AppStorageService storageService;
  final AppDatabase db;
  final AppSettingsNotifier settingsNotifier;
  final AppSettingsModel currentSettings;

  /// 导出全量项目、模板、高频部位与系统配置 JSON 备份包至 `/EngineeringSnapshot/Backup/`。
  Future<BackupRestoreSummary> createBackup({bool shareAfter = false}) async {
    final backupDir = await storageService.getBackupDirectory();
    final stamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    final outFile = File(p.join(backupDir.path, 'backup_$stamp.json'));

    final projects = await db.projectsDao.getAllProjects();
    final templates = await db.templatesDao.getAllTemplates();
    final allQuickParts = <QuickPart>[];
    for (final proj in projects) {
      allQuickParts.addAll(await db.quickPartsDao.getByProject(proj.id));
    }

    final payload = <String, Object?>{
      'format': backupFormatMagic,
      'schemaVersion': backupSchemaVersion,
      'exportedAt': DateTime.now().toIso8601String(),
      'settings': currentSettings.toJson(),
      'projects': projects
          .map(
            (e) => <String, Object?>{
              'id': e.id,
              'name': e.name,
              'address': e.address,
              'clientUnit': e.clientUnit,
              'contractorUnit': e.contractorUnit,
              'supervisorUnit': e.supervisorUnit,
              'manager': e.manager,
              'logoPath': e.logoPath,
              'isCurrent': e.isCurrent,
              'createdAt': e.createdAt.toIso8601String(),
              'updatedAt': e.updatedAt.toIso8601String(),
            },
          )
          .toList(growable: false),
      'templates': templates
          .map(
            (e) => <String, Object?>{
              'id': e.id,
              'name': e.name,
              'schemaVersion': e.schemaVersion,
              'isDefault': e.isDefault,
              'isPreset': e.isPreset,
              'configJson': e.configJson,
              'createdAt': e.createdAt.toIso8601String(),
              'updatedAt': e.updatedAt.toIso8601String(),
            },
          )
          .toList(growable: false),
      'quickParts': allQuickParts
          .map(
            (e) => <String, Object?>{
              'id': e.id,
              'projectId': e.projectId,
              'partName': e.partName,
              'useCount': e.useCount,
              'lastUsedAt': e.lastUsedAt.toIso8601String(),
            },
          )
          .toList(growable: false),
    };

    const encoder = JsonEncoder.withIndent('  ');
    await outFile.writeAsString(encoder.convert(payload), flush: true);

    if (shareAfter) {
      await SharePlus.instance.share(
        ShareParams(
          files: <XFile>[XFile(outFile.path)],
          text: '工程随拍数据备份包（$stamp）',
        ),
      );
    }

    return BackupRestoreSummary(
      projectsCount: projects.length,
      templatesCount: templates.length,
      quickPartsCount: allQuickParts.length,
      filePath: outFile.path,
    );
  }

  /// 从备份 JSON 字符串安全幂等恢复项目、模板、常用部位与配置。
  Future<BackupRestoreSummary> restoreFromJsonString(
    String rawJson, {
    String sourcePath = '',
  }) async {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map) {
      throw const FormatException('备份文件格式无效');
    }
    final root = Map<String, dynamic>.from(decoded);
    if (root['format'] != backupFormatMagic) {
      throw const FormatException('不是有效的「工程随拍」备份文件');
    }

    final now = DateTime.now();
    var restoredProjects = 0;
    var restoredTemplates = 0;
    var restoredParts = 0;

    if (root['settings'] is Map) {
      final restoredSettings = AppSettingsModel.fromJson(
        Map<String, dynamic>.from(root['settings'] as Map),
      );
      await settingsNotifier.updateSettings(restoredSettings);
    }

    final rawProjects = root['projects'];
    if (rawProjects is List) {
      for (final item in rawProjects) {
        if (item is! Map) continue;
        final m = Map<String, dynamic>.from(item);
        final id = (m['id'] as String? ?? '').trim();
        final name = (m['name'] as String? ?? '').trim();
        if (id.isEmpty || name.isEmpty) continue;

        final existing = await db.projectsDao.getProjectById(id);
        final companion = ProjectsCompanion(
          id: Value(id),
          name: Value(name),
          address: Value(m['address'] as String? ?? ''),
          clientUnit: Value(m['clientUnit'] as String? ?? ''),
          contractorUnit: Value(m['contractorUnit'] as String? ?? ''),
          supervisorUnit: Value(m['supervisorUnit'] as String? ?? ''),
          manager: Value(m['manager'] as String? ?? ''),
          logoPath: Value(m['logoPath'] as String?),
          isCurrent: Value(m['isCurrent'] as bool? ?? false),
          createdAt: Value(
            DateTime.tryParse(m['createdAt'] as String? ?? '') ?? now,
          ),
          updatedAt: Value(
            DateTime.tryParse(m['updatedAt'] as String? ?? '') ?? now,
          ),
        );
        if (existing == null) {
          await db.projectsDao.insertProject(companion);
        } else {
          await db.projectsDao.updateProject(companion);
        }
        restoredProjects++;
      }
    }

    final rawTemplates = root['templates'];
    if (rawTemplates is List) {
      for (final item in rawTemplates) {
        if (item is! Map) continue;
        final m = Map<String, dynamic>.from(item);
        final id = (m['id'] as String? ?? '').trim();
        final name = (m['name'] as String? ?? '').trim();
        final configJson = (m['configJson'] as String? ?? '').trim();
        if (id.isEmpty || name.isEmpty || configJson.isEmpty) continue;

        final existing = await db.templatesDao.getTemplateById(id);
        final companion = TemplatesCompanion(
          id: Value(id),
          name: Value(name),
          schemaVersion: Value((m['schemaVersion'] as num?)?.toInt() ?? 1),
          isDefault: Value(m['isDefault'] as bool? ?? false),
          isPreset: Value(m['isPreset'] as bool? ?? false),
          configJson: Value(configJson),
          createdAt: Value(
            DateTime.tryParse(m['createdAt'] as String? ?? '') ?? now,
          ),
          updatedAt: Value(
            DateTime.tryParse(m['updatedAt'] as String? ?? '') ?? now,
          ),
        );
        if (existing == null) {
          await db.templatesDao.insertTemplate(companion);
        } else {
          await db.templatesDao.updateTemplate(companion);
        }
        restoredTemplates++;
      }
    }

    final rawParts = root['quickParts'];
    if (rawParts is List) {
      for (final item in rawParts) {
        if (item is! Map) continue;
        final m = Map<String, dynamic>.from(item);
        final id = (m['id'] as String? ?? '').trim();
        final projectId = (m['projectId'] as String? ?? '').trim();
        final partName = (m['partName'] as String? ?? '').trim();
        if (id.isEmpty || projectId.isEmpty || partName.isEmpty) continue;

        await db.quickPartsDao.recordUsage(
          id: id,
          projectId: projectId,
          partName: partName,
        );
        restoredParts++;
      }
    }

    return BackupRestoreSummary(
      projectsCount: restoredProjects,
      templatesCount: restoredTemplates,
      quickPartsCount: restoredParts,
      filePath: sourcePath,
    );
  }

  /// 拉起系统文件选择器选取备份 JSON 并恢复。
  Future<BackupRestoreSummary?> pickAndRestoreBackup() async {
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const <String>['json'],
    );
    if (picked == null || picked.path == null || picked.path!.isEmpty) {
      return null;
    }
    final raw = await File(picked.path!).readAsString();
    return restoreFromJsonString(raw, sourcePath: picked.path!);
  }
}

final backupRestoreServiceProvider = Provider<BackupRestoreService>((ref) {
  return BackupRestoreService(
    storageService: ref.watch(appStorageServiceProvider),
    db: ref.watch(appDatabaseProvider),
    settingsNotifier: ref.read(appSettingsProvider.notifier),
    currentSettings: ref.watch(appSettingsProvider),
  );
});
