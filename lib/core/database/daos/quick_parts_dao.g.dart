// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'quick_parts_dao.dart';

// ignore_for_file: type=lint
mixin _$QuickPartsDaoMixin on DatabaseAccessor<AppDatabase> {
  $ProjectsTable get projects => attachedDatabase.projects;
  $QuickPartsTable get quickParts => attachedDatabase.quickParts;
  QuickPartsDaoManager get managers => QuickPartsDaoManager(this);
}

class QuickPartsDaoManager {
  final _$QuickPartsDaoMixin _db;
  QuickPartsDaoManager(this._db);
  $$ProjectsTableTableManager get projects =>
      $$ProjectsTableTableManager(_db.attachedDatabase, _db.projects);
  $$QuickPartsTableTableManager get quickParts =>
      $$QuickPartsTableTableManager(_db.attachedDatabase, _db.quickParts);
}
