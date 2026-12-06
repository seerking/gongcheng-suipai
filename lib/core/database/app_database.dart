import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../storage/app_storage_service.dart';
import 'daos/photos_dao.dart';
import 'daos/projects_dao.dart';
import 'daos/quick_parts_dao.dart';
import 'daos/templates_dao.dart';
import 'tables.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [Projects, Photos, Templates, QuickParts],
  daos: [ProjectsDao, PhotosDao, TemplatesDao, QuickPartsDao],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  /// 使用应用私有目录中的 SQLite 文件创建单实例数据库。
  factory AppDatabase.forStorage(AppStorageService storageService) {
    return AppDatabase(
      LazyDatabase(() async {
        final dbFile = await storageService.getDatabaseFile();
        return NativeDatabase.createInBackground(dbFile);
      }),
    );
  }

  @override
  int get schemaVersion => 4;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          await _ensureIndexesAndConstraints();
        },
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            await templatesDao.migratePresetBorderRadiusToV2();
          }
          if (from < 3) {
            await templatesDao.migratePresetLandscapeMaxWidthToV3();
          }
          if (from < 4) {
            await m.addColumn(photos, photos.syncedToGallery);
            await _deduplicateBeforeUniqueIndexes();
            await _ensureIndexesAndConstraints();
          }
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
          await templatesDao.ensurePresetTemplatesSeeded();
        },
      );

  /// 升级 v4 创建唯一索引前先清理历史脏数据，确保老用户无损升级不触发约束冲突。
  Future<void> _deduplicateBeforeUniqueIndexes() async {
    await customStatement('''
      UPDATE projects
      SET is_current = 0
      WHERE is_current = 1
        AND id NOT IN (
          SELECT id FROM projects WHERE is_current = 1 ORDER BY updated_at DESC LIMIT 1
        )
    ''');
    await customStatement('''
      UPDATE templates
      SET is_default = 0
      WHERE is_default = 1
        AND id NOT IN (
          SELECT id FROM templates WHERE is_default = 1 ORDER BY updated_at DESC LIMIT 1
        )
    ''');
    await customStatement('''
      DELETE FROM quick_parts
      WHERE id NOT IN (
        SELECT id FROM (
          SELECT id,
                 ROW_NUMBER() OVER (
                   PARTITION BY project_id, part_name
                   ORDER BY use_count DESC, last_used_at DESC
                 ) AS rn
          FROM quick_parts
        )
        WHERE rn = 1
      )
    ''');
  }

  /// 创建高频查询索引与数据完整性唯一约束。
  Future<void> _ensureIndexesAndConstraints() async {
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_photos_project_shoot_time '
      'ON photos (project_id, shoot_time DESC)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_quick_parts_project_usage '
      'ON quick_parts (project_id, use_count DESC, last_used_at DESC)',
    );
    await customStatement(
      'CREATE UNIQUE INDEX IF NOT EXISTS idx_projects_single_current '
      'ON projects (is_current) WHERE is_current = 1',
    );
    await customStatement(
      'CREATE UNIQUE INDEX IF NOT EXISTS idx_templates_single_default '
      'ON templates (is_default) WHERE is_default = 1',
    );
    await customStatement(
      'CREATE UNIQUE INDEX IF NOT EXISTS idx_quick_parts_project_name '
      'ON quick_parts (project_id, part_name)',
    );
  }
}

/// 全局数据库单实例 Provider。
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final storageService = ref.watch(appStorageServiceProvider);
  final db = AppDatabase.forStorage(storageService);
  ref.onDispose(db.close);
  return db;
});

final projectsDaoProvider = Provider<ProjectsDao>((ref) {
  return ref.watch(appDatabaseProvider).projectsDao;
});

final photosDaoProvider = Provider<PhotosDao>((ref) {
  return ref.watch(appDatabaseProvider).photosDao;
});

final templatesDaoProvider = Provider<TemplatesDao>((ref) {
  return ref.watch(appDatabaseProvider).templatesDao;
});

final quickPartsDaoProvider = Provider<QuickPartsDao>((ref) {
  return ref.watch(appDatabaseProvider).quickPartsDao;
});
