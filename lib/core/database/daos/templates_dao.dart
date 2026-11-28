import 'dart:convert';

import 'package:drift/drift.dart';

import '../../watermark/presets/preset_templates.dart';
import '../app_database.dart';
import '../tables.dart';

part 'templates_dao.g.dart';

@DriftAccessor(tables: [Templates])
class TemplatesDao extends DatabaseAccessor<AppDatabase>
    with _$TemplatesDaoMixin {
  TemplatesDao(super.db);

  Stream<List<Template>> watchAllTemplates() {
    return (select(templates)
          ..orderBy([
            (t) => OrderingTerm.desc(t.isDefault),
            (t) => OrderingTerm.desc(t.isPreset),
            (t) => OrderingTerm.desc(t.updatedAt),
          ]))
        .watch();
  }

  Future<List<Template>> getAllTemplates() {
    return (select(templates)
          ..orderBy([
            (t) => OrderingTerm.desc(t.isDefault),
            (t) => OrderingTerm.desc(t.isPreset),
            (t) => OrderingTerm.desc(t.updatedAt),
          ]))
        .get();
  }

  Future<Template?> getTemplateById(String id) {
    return (select(templates)..where((t) => t.id.equals(id))).getSingleOrNull();
  }

  Future<Template?> getDefaultTemplate() {
    return (select(templates)
          ..where((t) => t.isDefault.equals(true))
          ..limit(1))
        .getSingleOrNull();
  }

  Stream<Template?> watchDefaultTemplate() {
    return (select(templates)
          ..where((t) => t.isDefault.equals(true))
          ..limit(1))
        .watchSingleOrNull();
  }

  Future<void> insertTemplate(TemplatesCompanion entry) async {
    await transaction(() async {
      final shouldBeDefault =
          entry.isDefault.present && entry.isDefault.value;
      if (shouldBeDefault) {
        await update(templates).write(
          const TemplatesCompanion(isDefault: Value(false)),
        );
      }
      await into(templates).insert(entry);
    });
  }

  Future<bool> updateTemplate(TemplatesCompanion entry) async {
    if (!entry.id.present) {
      throw ArgumentError('updateTemplate requires an id.');
    }
    return transaction(() async {
      final shouldBeDefault =
          entry.isDefault.present && entry.isDefault.value;
      if (shouldBeDefault) {
        await update(templates).write(
          const TemplatesCompanion(isDefault: Value(false)),
        );
      }
      final updatedCount = await (update(templates)
            ..where((t) => t.id.equals(entry.id.value)))
          .write(entry);
      return updatedCount > 0;
    });
  }

  /// 切换默认模板（事务内保证同一时刻仅一个默认模板）。
  Future<void> setDefaultTemplate(String templateId) async {
    await transaction(() async {
      await update(templates).write(
        const TemplatesCompanion(isDefault: Value(false)),
      );
      await (update(templates)..where((t) => t.id.equals(templateId))).write(
        TemplatesCompanion(
          isDefault: const Value(true),
          updatedAt: Value(DateTime.now()),
        ),
      );
    });
  }

  /// 仅允许删除非预置模板（预置模板不可删除）。
  Future<int> deleteCustomTemplate(String id) {
    return (delete(templates)
          ..where((t) => t.id.equals(id) & t.isPreset.equals(false)))
        .go();
  }

  /// 首次启动自动向数据库写入 4 套预置工程水印模板（幂等执行）。
  Future<void> ensurePresetTemplatesSeeded() async {
    await transaction(() async {
      final existing = await select(templates).get();
      final existingIds = existing.map((e) => e.id).toSet();
      final hasDefault = existing.any((e) => e.isDefault);
      final now = DateTime.now();

      for (final spec in PresetTemplates.all) {
        if (existingIds.contains(spec.id)) {
          // 升级兼容：若旧版工程标准款尚未包含 weather 字段，自动无损补入
          if (spec.id == PresetTemplates.standardId) {
            final row = existing.firstWhere((e) => e.id == spec.id);
            try {
              final decoded = jsonDecode(row.configJson);
              if (decoded is Map<String, dynamic>) {
                final fields = decoded['fields'];
                if (fields is List &&
                    !fields.any(
                      (f) => f is Map && f['fieldKey'] == 'weather',
                    )) {
                  final insertAt = fields.indexWhere(
                    (f) => f is Map && f['fieldKey'] == 'shoot_time',
                  );
                  final weatherItem = <String, Object?>{
                    'fieldKey': 'weather',
                    'label': '当天天气',
                    'visible': true,
                  };
                  if (insertAt >= 0) {
                    fields.insert(insertAt + 1, weatherItem);
                  } else {
                    fields.add(weatherItem);
                  }
                  await (update(templates)..where((t) => t.id.equals(row.id)))
                      .write(
                    TemplatesCompanion(
                      configJson: Value(jsonEncode(decoded)),
                    ),
                  );
                }
              }
            } catch (_) {}
          }
          continue;
        }
        await into(templates).insert(
          TemplatesCompanion.insert(
            id: spec.id,
            name: spec.name,
            schemaVersion: const Value(PresetTemplates.currentSchemaVersion),
            isDefault: Value(!hasDefault && spec.isDefault),
            isPreset: const Value(true),
            configJson: spec.configJson,
            createdAt: now,
            updatedAt: now,
          ),
        );
      }
    });
  }
}
