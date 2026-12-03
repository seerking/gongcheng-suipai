import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables.dart';

part 'projects_dao.g.dart';

@DriftAccessor(tables: [Projects])
class ProjectsDao extends DatabaseAccessor<AppDatabase>
    with _$ProjectsDaoMixin {
  ProjectsDao(super.db);

  Stream<List<Project>> watchAllProjects() {
    return (select(projects)
          ..orderBy([
            (t) => OrderingTerm.desc(t.isCurrent),
            (t) => OrderingTerm.desc(t.updatedAt),
          ]))
        .watch();
  }

  Future<List<Project>> getAllProjects() {
    return (select(projects)
          ..orderBy([
            (t) => OrderingTerm.desc(t.isCurrent),
            (t) => OrderingTerm.desc(t.updatedAt),
          ]))
        .get();
  }

  Future<Project?> getProjectById(String id) {
    return (select(projects)..where((t) => t.id.equals(id))).getSingleOrNull();
  }

  Future<Project?> getCurrentProject() {
    return (select(projects)
          ..where((t) => t.isCurrent.equals(true))
          ..limit(1))
        .getSingleOrNull();
  }

  Stream<Project?> watchCurrentProject() {
    return (select(projects)
          ..where((t) => t.isCurrent.equals(true))
          ..limit(1))
        .watchSingleOrNull();
  }

  Future<void> insertProject(ProjectsCompanion entry) async {
    await transaction(() async {
      final shouldBeCurrent =
          entry.isCurrent.present && entry.isCurrent.value;
      if (shouldBeCurrent) {
        await update(projects).write(
          const ProjectsCompanion(isCurrent: Value(false)),
        );
      }
      await into(projects).insert(entry);
    });
  }

  Future<bool> updateProject(ProjectsCompanion entry) async {
    if (!entry.id.present) {
      throw ArgumentError('updateProject requires an id.');
    }
    return transaction(() async {
      final existing = await (select(projects)
            ..where((t) => t.id.equals(entry.id.value)))
          .getSingleOrNull();
      if (existing == null) return false;

      final shouldBeCurrent =
          entry.isCurrent.present && entry.isCurrent.value;
      if (shouldBeCurrent) {
        await update(projects).write(
          const ProjectsCompanion(isCurrent: Value(false)),
        );
      }
      final updatedCount = await (update(projects)
            ..where((t) => t.id.equals(entry.id.value)))
          .write(entry);
      return updatedCount > 0;
    });
  }

  /// 切换当前默认生效项目（事务内保证同一时刻至多只有一个 isCurrent = true）。
  Future<void> setCurrentProject(String projectId) async {
    await transaction(() async {
      final existing = await (select(projects)
            ..where((t) => t.id.equals(projectId)))
          .getSingleOrNull();
      if (existing == null) return;

      await update(projects).write(
        const ProjectsCompanion(isCurrent: Value(false)),
      );
      await (update(projects)..where((t) => t.id.equals(projectId))).write(
        ProjectsCompanion(
          isCurrent: const Value(true),
          updatedAt: Value(DateTime.now()),
        ),
      );
    });
  }

  Future<int> deleteProjectById(String id) {
    return (delete(projects)..where((t) => t.id.equals(id))).go();
  }
}
