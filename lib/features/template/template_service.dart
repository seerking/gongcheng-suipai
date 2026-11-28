import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../core/database/app_database.dart';
import '../../core/database/daos/templates_dao.dart';
import '../../core/storage/app_storage_service.dart';
import '../../core/watermark/models/watermark_models.dart';
import '../../core/watermark/presets/preset_templates.dart';
import '../../shared/formatters.dart';

/// 监听全部水印模板（默认模板优先，其次预置模板、更新时间降序）。
final allTemplatesProvider = StreamProvider<List<Template>>((ref) {
  return ref.watch(templatesDaoProvider).watchAllTemplates();
});

/// 最多保留 30 步的不可变模板配置快照栈，用于撤销 / 重做（阶段 5 规范）。
class TemplateHistoryStack {
  TemplateHistoryStack(WatermarkTemplateConfig initial, {this.maxSteps = 30})
      : _history = <WatermarkTemplateConfig>[initial],
        _cursor = 0;

  final int maxSteps;
  final List<WatermarkTemplateConfig> _history;
  int _cursor;

  WatermarkTemplateConfig get current => _history[_cursor];
  bool get canUndo => _cursor > 0;
  bool get canRedo => _cursor < _history.length - 1;
  int get length => _history.length;

  /// 推入新快照（丢弃当前指针后的重做分支，并保持历史栈不超过 `maxSteps + 1`）。
  void push(WatermarkTemplateConfig next) {
    if (next.toJsonString() == current.toJsonString()) {
      return;
    }
    if (_cursor < _history.length - 1) {
      _history.removeRange(_cursor + 1, _history.length);
    }
    _history.add(next);
    while (_history.length > maxSteps + 1) {
      _history.removeAt(0);
    }
    _cursor = _history.length - 1;
  }

  WatermarkTemplateConfig undo() {
    if (canUndo) {
      _cursor--;
    }
    return current;
  }

  WatermarkTemplateConfig redo() {
    if (canRedo) {
      _cursor++;
    }
    return current;
  }

  void reset(WatermarkTemplateConfig config) {
    _history
      ..clear()
      ..add(config);
    _cursor = 0;
  }
}

/// 水印模板管理服务：设默认、复制、重命名、删除、配置保存、恢复默认与 JSON 导入导出。
class TemplateService {
  TemplateService({
    required this.templatesDao,
    required this.storageService,
  });

  static const Uuid _uuid = Uuid();
  static const String exportFormatMagic = 'gongcheng_suipai_template';

  final TemplatesDao templatesDao;
  final AppStorageService storageService;

  Future<void> setDefault(String templateId) {
    return templatesDao.setDefaultTemplate(templateId);
  }

  /// 复制模板（生成的副本均为可删除、可自由修改的自定义模板，并记录来源预置模板 ID）。
  Future<String> duplicateTemplate(
    Template source, {
    String? customName,
  }) async {
    final newId = _uuid.v4();
    final now = DateTime.now();
    final name = (customName ?? '${source.name}（副本）').trim();

    var config = WatermarkTemplateConfig.fromJsonString(source.configJson);
    final originPresetId = source.isPreset ? source.id : config.sourcePresetId;
    if (originPresetId != null && originPresetId != config.sourcePresetId) {
      config = config.copyWith(sourcePresetId: originPresetId);
    }

    await templatesDao.insertTemplate(
      TemplatesCompanion.insert(
        id: newId,
        name: name.isEmpty ? '自定义模板' : name,
        schemaVersion: Value(config.schemaVersion),
        isDefault: const Value(false),
        isPreset: const Value(false),
        configJson: config.toJsonString(),
        createdAt: now,
        updatedAt: now,
      ),
    );
    return newId;
  }

  Future<bool> renameTemplate(Template target, String newName) {
    final trimmed = newName.trim();
    if (trimmed.isEmpty) return Future<bool>.value(false);
    return templatesDao.updateTemplate(
      TemplatesCompanion(
        id: Value(target.id),
        name: Value(trimmed),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<bool> saveConfig(Template target, WatermarkTemplateConfig config) {
    for (final field in config.fields) {
      if (field.fieldKey == WatermarkFieldKey.shootTime &&
          !WatermarkTemplateConfig.isValidTimeFormat(field.timeFormat)) {
        throw FormatException('时间格式无效：${field.timeFormat}');
      }
    }
    return templatesDao.updateTemplate(
      TemplatesCompanion(
        id: Value(target.id),
        schemaVersion: Value(config.schemaVersion),
        configJson: Value(config.toJsonString()),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  /// 获取某模板的恢复默认配置（优先按自身 ID 或来源预置 ID 匹配，否则回退工程标准款）。
  WatermarkTemplateConfig getFactoryDefaultConfig(Template target) {
    final currentConfig =
        WatermarkTemplateConfig.fromJsonString(target.configJson);
    final matchId = currentConfig.sourcePresetId ?? target.id;
    for (final spec in PresetTemplates.all) {
      if (spec.id == matchId) {
        final presetConfig =
            WatermarkTemplateConfig.fromJsonString(spec.configJson);
        return target.isPreset
            ? presetConfig
            : presetConfig.copyWith(sourcePresetId: spec.id);
      }
    }
    return WatermarkTemplateConfig.fromJsonString(
      PresetTemplates.all.first.configJson,
    );
  }

  /// 删除自定义模板（预置模板不可删除，返回 false）。
  Future<bool> deleteCustomTemplate(Template target) async {
    if (target.isPreset) return false;
    final deleted = await templatesDao.deleteCustomTemplate(target.id);
    if (deleted > 0 && target.isDefault) {
      await templatesDao.setDefaultTemplate(PresetTemplates.standardId);
    }
    return deleted > 0;
  }

  /// 将模板导出为标准 `.json` 文件并保存到 `/EngineeringSnapshot/Templates/` 目录。
  Future<File> exportTemplateToFile(Template target) async {
    final dir = await storageService.getTemplatesDirectory();
    final safeName = SharedFormatters.sanitizeFileName(target.name);
    final fileName =
        '${safeName.isEmpty ? "template" : safeName}_${DateTime.now().millisecondsSinceEpoch}.json';
    final outFile = File(p.join(dir.path, fileName));

    final config = WatermarkTemplateConfig.fromJsonString(target.configJson);
    final payload = <String, Object?>{
      'format': exportFormatMagic,
      'schemaVersion': config.schemaVersion,
      'name': target.name,
      'exportedAt': DateTime.now().toIso8601String(),
      'config': config.toJson(),
    };
    const encoder = JsonEncoder.withIndent('  ');
    await outFile.writeAsString(encoder.convert(payload), flush: true);
    return outFile;
  }

  /// 校验并导入模板 JSON 字符串（校验 format 魔数、schemaVersion 一致性及字段合法性）。
  Future<String> importTemplateFromJsonString(
    String rawJson, {
    String? fallbackName,
  }) async {
    final Object? decoded;
    try {
      decoded = jsonDecode(rawJson);
    } catch (_) {
      throw const FormatException('文件不是有效的 JSON 格式');
    }
    if (decoded is! Map) {
      throw const FormatException('模板 JSON 根节点必须是对象');
    }

    final root = Map<String, dynamic>.from(decoded);
    Map<String, dynamic> configMap;
    String importedName;

    if (root['config'] is Map) {
      final format = root['format'];
      if (format != null && format != exportFormatMagic) {
        throw const FormatException('不是有效的工程随拍水印模板文件');
      }
      configMap = Map<String, dynamic>.from(root['config'] as Map);
      importedName = (root['name'] as String? ?? '').trim();
    } else {
      configMap = root;
      importedName = '';
    }

    final topSchema = root['schemaVersion'];
    final innerSchema = configMap['schemaVersion'];
    final rawSchema = topSchema ?? innerSchema ?? 1;
    if (rawSchema is! int || rawSchema < 1) {
      throw const FormatException('模板 schemaVersion 无效');
    }
    if (rawSchema > WatermarkTemplateConfig.supportedSchemaVersion) {
      throw FormatException(
        '模板版本（v$rawSchema）高于当前 App 支持版本（v${WatermarkTemplateConfig.supportedSchemaVersion}），请先升级 App',
      );
    }
    if (topSchema is int && innerSchema is int && topSchema != innerSchema) {
      throw const FormatException('模板外层与内层 schemaVersion 不一致');
    }

    final parsedConfig = WatermarkTemplateConfig.fromJson(configMap);
    if (parsedConfig.fields.isEmpty) {
      throw const FormatException('模板缺少有效字段配置（fields 不能为空）');
    }
    for (final field in parsedConfig.fields) {
      if (field.fieldKey == WatermarkFieldKey.shootTime &&
          !WatermarkTemplateConfig.isValidTimeFormat(field.timeFormat)) {
        throw FormatException('模板包含无效的时间格式：${field.timeFormat}');
      }
    }

    final finalName = importedName.isNotEmpty
        ? importedName
        : (fallbackName != null && fallbackName.trim().isNotEmpty
            ? fallbackName.trim()
            : '导入模板');

    final newId = _uuid.v4();
    final now = DateTime.now();
    await templatesDao.insertTemplate(
      TemplatesCompanion.insert(
        id: newId,
        name: finalName,
        schemaVersion: Value(parsedConfig.schemaVersion),
        isDefault: const Value(false),
        isPreset: const Value(false),
        configJson: parsedConfig.toJsonString(),
        createdAt: now,
        updatedAt: now,
      ),
    );
    return newId;
  }
}

final templateServiceProvider = Provider<TemplateService>((ref) {
  return TemplateService(
    templatesDao: ref.watch(templatesDaoProvider),
    storageService: ref.watch(appStorageServiceProvider),
  );
});
