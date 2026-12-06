import 'package:drift/drift.dart';

/// 工程项目表：存储项目基础信息、参建单位与 LOGO 路径。
/// 同一时刻至多有一个 `isCurrent = true` 的默认生效项目。
class Projects extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get address => text().withDefault(const Constant(''))();
  TextColumn get clientUnit => text().withDefault(const Constant(''))();
  TextColumn get contractorUnit => text().withDefault(const Constant(''))();
  TextColumn get supervisorUnit => text().withDefault(const Constant(''))();
  TextColumn get manager => text().withDefault(const Constant(''))();
  TextColumn get logoPath => text().nullable()();
  BoolColumn get isCurrent => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// 照片记录表：原图与带水印成品图分离存储，并固化拍摄瞬间的 metadataJson 快照。
class Photos extends Table {
  TextColumn get id => text()();
  TextColumn get projectId => text().references(
        Projects,
        #id,
        onDelete: KeyAction.cascade,
      )();
  TextColumn get partName => text().withDefault(const Constant(''))();
  TextColumn get remark => text().withDefault(const Constant(''))();
  DateTimeColumn get shootTime => dateTime()();
  RealColumn get wgs84Lat => real().nullable()();
  RealColumn get wgs84Lng => real().nullable()();
  TextColumn get addressText => text().withDefault(const Constant(''))();
  TextColumn get locationSource =>
      text().withDefault(const Constant('failed'))();
  TextColumn get orientation =>
      text().withDefault(const Constant('portrait'))();
  TextColumn get originalPath => text()();
  TextColumn get watermarkedPath => text().withDefault(const Constant(''))();
  TextColumn get templateId => text()();
  TextColumn get metadataJson => text()();
  BoolColumn get isImported => boolean().withDefault(const Constant(false))();
  BoolColumn get syncedToGallery => boolean().withDefault(const Constant(true))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// 水印模板表：存放横竖屏双布局及元素绑定配置 JSON。
class Templates extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  IntColumn get schemaVersion => integer().withDefault(const Constant(1))();
  BoolColumn get isDefault => boolean().withDefault(const Constant(false))();
  BoolColumn get isPreset => boolean().withDefault(const Constant(false))();
  TextColumn get configJson => text()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// 施工部位高频词表：按项目记录常用施工部位，供拍照页悬浮栏一键点选。
class QuickParts extends Table {
  TextColumn get id => text()();
  TextColumn get projectId => text().references(
        Projects,
        #id,
        onDelete: KeyAction.cascade,
      )();
  TextColumn get partName => text()();
  IntColumn get useCount => integer().withDefault(const Constant(1))();
  DateTimeColumn get lastUsedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}
