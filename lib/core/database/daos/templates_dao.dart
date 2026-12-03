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
      final existing = await (select(templates)
            ..where((t) => t.id.equals(entry.id.value)))
          .getSingleOrNull();
      if (existing == null) return false;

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
      final existing = await (select(templates)
            ..where((t) => t.id.equals(templateId)))
          .getSingleOrNull();
      if (existing == null) return;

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

  /// 数据库 v2 -> v3 一次性迁移：横拍水印默认宽度整体收窄约 10%。
  ///
  /// 仅当预置模板的横屏 `maxWidth` 仍为旧默认值时才迁移；用户手动调过的宽度保持不动。
  Future<void> migratePresetLandscapeMaxWidthToV3() async {
    const legacyToNext = <String, (double, double)>{
      PresetTemplates.standardId: (0.52, 0.47),
      PresetTemplates.minimalId: (0.54, 0.49),
      PresetTemplates.enterpriseId: (0.56, 0.50),
      PresetTemplates.portraitSpecialId: (0.56, 0.50),
    };

    await transaction(() async {
      final rows = await select(templates).get();
      for (final row in rows) {
        if (!row.isPreset) continue;
        final pair = legacyToNext[row.id];
        if (pair == null) continue;
        try {
          final decoded = jsonDecode(row.configJson);
          if (decoded is! Map<String, dynamic>) continue;
          final layout = decoded['landscapeLayout'];
          if (layout is! Map) continue;
          final curWidth = layout['maxWidth'];
          if (curWidth is num &&
              (curWidth.toDouble() - pair.$1).abs() < 0.001) {
            layout['maxWidth'] = pair.$2;
            await (update(templates)..where((t) => t.id.equals(row.id))).write(
              TemplatesCompanion(
                configJson: Value(jsonEncode(decoded)),
              ),
            );
          }
        } catch (_) {}
      }
    });
  }

  /// 数据库 v1 -> v2 一次性迁移：将旧版预置模板尚未修改过的默认圆角（12/14/10）平滑升级为 22/24/20。
  Future<void> migratePresetBorderRadiusToV2() async {
    const legacyToNext = <String, (double, double)>{
      PresetTemplates.standardId: (12.0, 22.0),
      PresetTemplates.enterpriseId: (14.0, 24.0),
      PresetTemplates.portraitSpecialId: (10.0, 20.0),
    };

    await transaction(() async {
      final rows = await select(templates).get();
      for (final row in rows) {
        final pair = legacyToNext[row.id];
        if (pair == null) continue;
        try {
          final decoded = jsonDecode(row.configJson);
          if (decoded is! Map<String, dynamic>) continue;
          final style = decoded['style'];
          if (style is! Map) continue;
          final curRadius = style['borderRadius'];
          if (curRadius is num && (curRadius.toDouble() - pair.$1).abs() < 0.01) {
            style['borderRadius'] = pair.$2;
            await (update(templates)..where((t) => t.id.equals(row.id))).write(
              TemplatesCompanion(
                configJson: Value(jsonEncode(decoded)),
              ),
            );
          }
        } catch (_) {}
      }
    });
  }
}
