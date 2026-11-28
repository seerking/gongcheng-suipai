import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables.dart';

part 'photos_dao.g.dart';

@DriftAccessor(tables: [Photos])
class PhotosDao extends DatabaseAccessor<AppDatabase> with _$PhotosDaoMixin {
  PhotosDao(super.db);

  Stream<List<Photo>> watchAllPhotos() {
    return (select(photos)..orderBy([(t) => OrderingTerm.desc(t.shootTime)]))
        .watch();
  }

  Future<List<Photo>> getAllPhotos() {
    return (select(photos)..orderBy([(t) => OrderingTerm.desc(t.shootTime)]))
        .get();
  }

  Stream<List<Photo>> watchPhotosByProject(String projectId) {
    return (select(photos)
          ..where((t) => t.projectId.equals(projectId))
          ..orderBy([(t) => OrderingTerm.desc(t.shootTime)]))
        .watch();
  }

  Future<List<Photo>> getPhotosByProject(String projectId) {
    return (select(photos)
          ..where((t) => t.projectId.equals(projectId))
          ..orderBy([(t) => OrderingTerm.desc(t.shootTime)]))
        .get();
  }

  Future<Photo?> getPhotoById(String id) {
    return (select(photos)..where((t) => t.id.equals(id))).getSingleOrNull();
  }

  Future<void> insertPhoto(PhotosCompanion entry) {
    return into(photos).insert(entry);
  }

  Future<bool> updatePhoto(PhotosCompanion entry) async {
    if (!entry.id.present) {
      throw ArgumentError('updatePhoto requires an id.');
    }
    final updatedCount = await (update(photos)
          ..where((t) => t.id.equals(entry.id.value)))
        .write(entry);
    return updatedCount > 0;
  }

  /// 仅清空成品路径，保留 originalPath 与 metadataJson 快照（红线 6）。
  Future<int> clearWatermarkedPath(String photoId) {
    return (update(photos)..where((t) => t.id.equals(photoId))).write(
      const PhotosCompanion(watermarkedPath: Value('')),
    );
  }

  Future<int> deletePhotoById(String id) {
    return (delete(photos)..where((t) => t.id.equals(id))).go();
  }
}
