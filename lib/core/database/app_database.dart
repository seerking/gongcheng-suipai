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
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
        },
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            await templatesDao.migratePresetBorderRadiusToV2();
          }
          if (from < 3) {
            await templatesDao.migratePresetLandscapeMaxWidthToV3();
          }
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
          await templatesDao.ensurePresetTemplatesSeeded();
        },
      );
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
