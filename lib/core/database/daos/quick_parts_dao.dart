import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables.dart';

part 'quick_parts_dao.g.dart';

@DriftAccessor(tables: [QuickParts])
class QuickPartsDao extends DatabaseAccessor<AppDatabase>
    with _$QuickPartsDaoMixin {
  QuickPartsDao(super.db);

  /// 按使用频次与最近使用时间降序监听指定项目的常用施工部位。
  Stream<List<QuickPart>> watchByProject(String projectId) {
    return (select(quickParts)
          ..where((t) => t.projectId.equals(projectId))
          ..orderBy([
            (t) => OrderingTerm.desc(t.useCount),
            (t) => OrderingTerm.desc(t.lastUsedAt),
          ]))
        .watch();
  }

  Future<List<QuickPart>> getByProject(String projectId) {
    return (select(quickParts)
          ..where((t) => t.projectId.equals(projectId))
          ..orderBy([
            (t) => OrderingTerm.desc(t.useCount),
            (t) => OrderingTerm.desc(t.lastUsedAt),
          ]))
        .get();
  }

  /// 记录一次施工部位使用：同项目同名部位则累加 useCount 并刷新时间，否则新建。
  Future<void> recordUsage({
    required String id,
    required String projectId,
    required String partName,
  }) async {
    final normalized = partName.trim();
    if (normalized.isEmpty) {
      return;
    }
    final now = DateTime.now();
    await transaction(() async {
      final existing = await (select(quickParts)
            ..where(
              (t) =>
                  t.projectId.equals(projectId) &
                  t.partName.equals(normalized),
            )
            ..limit(1))
          .getSingleOrNull();

      if (existing != null) {
        await (update(quickParts)..where((t) => t.id.equals(existing.id)))
            .write(
          QuickPartsCompanion(
            useCount: Value(existing.useCount + 1),
            lastUsedAt: Value(now),
          ),
        );
      } else {
        await into(quickParts).insert(
          QuickPartsCompanion.insert(
            id: id,
            projectId: projectId,
            partName: normalized,
            useCount: const Value(1),
            lastUsedAt: now,
          ),
        );
      }
    });
  }

  /// 重命名常用施工部位（禁止同项目内重名）。
  Future<bool> renameById({
    required String id,
    required String newPartName,
  }) async {
    final normalized = newPartName.trim();
    if (normalized.isEmpty) return false;

    return transaction(() async {
      final current = await (select(quickParts)
            ..where((t) => t.id.equals(id)))
          .getSingleOrNull();
      if (current == null) return false;

      final duplicate = await (select(quickParts)
            ..where(
              (t) =>
                  t.projectId.equals(current.projectId) &
                  t.partName.equals(normalized) &
                  t.id.isNotValue(id),
            )
            ..limit(1))
          .getSingleOrNull();
      if (duplicate != null) return false;

      final count = await (update(quickParts)..where((t) => t.id.equals(id)))
          .write(
        QuickPartsCompanion(
          partName: Value(normalized),
          lastUsedAt: Value(DateTime.now()),
        ),
      );
      return count > 0;
    });
  }

  Future<int> deleteById(String id) {
    return (delete(quickParts)..where((t) => t.id.equals(id))).go();
  }

  /// 使用导入的常用部位列表替换指定项目的快捷词（按列表顺序赋递减 useCount 保持排序）。
  Future<void> replaceForProject({
    required String projectId,
    required List<String> partNames,
    required String Function() idGenerator,
  }) async {
    final cleaned = <String>[];
    final seen = <String>{};
    for (final raw in partNames) {
      final t = raw.trim();
      if (t.isNotEmpty && seen.add(t)) {
        cleaned.add(t);
      }
    }
    final now = DateTime.now();
    await transaction(() async {
      await (delete(quickParts)..where((t) => t.projectId.equals(projectId)))
          .go();
      for (var i = 0; i < cleaned.length; i++) {
        await into(quickParts).insert(
          QuickPartsCompanion.insert(
            id: idGenerator(),
            projectId: projectId,
            partName: cleaned[i],
            useCount: Value(cleaned.length - i),
            lastUsedAt: now.subtract(Duration(seconds: i)),
          ),
        );
      }
    });
  }
}
