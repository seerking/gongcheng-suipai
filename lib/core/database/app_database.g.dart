// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database.dart';

// ignore_for_file: type=lint
class $ProjectsTable extends Projects with TableInfo<$ProjectsTable, Project> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ProjectsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _addressMeta = const VerificationMeta(
    'address',
  );
  @override
  late final GeneratedColumn<String> address = GeneratedColumn<String>(
    'address',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _clientUnitMeta = const VerificationMeta(
    'clientUnit',
  );
  @override
  late final GeneratedColumn<String> clientUnit = GeneratedColumn<String>(
    'client_unit',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _contractorUnitMeta = const VerificationMeta(
    'contractorUnit',
  );
  @override
  late final GeneratedColumn<String> contractorUnit = GeneratedColumn<String>(
    'contractor_unit',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _supervisorUnitMeta = const VerificationMeta(
    'supervisorUnit',
  );
  @override
  late final GeneratedColumn<String> supervisorUnit = GeneratedColumn<String>(
    'supervisor_unit',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _managerMeta = const VerificationMeta(
    'manager',
  );
  @override
  late final GeneratedColumn<String> manager = GeneratedColumn<String>(
    'manager',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _logoPathMeta = const VerificationMeta(
    'logoPath',
  );
  @override
  late final GeneratedColumn<String> logoPath = GeneratedColumn<String>(
    'logo_path',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _isCurrentMeta = const VerificationMeta(
    'isCurrent',
  );
  @override
  late final GeneratedColumn<bool> isCurrent = GeneratedColumn<bool>(
    'is_current',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_current" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    name,
    address,
    clientUnit,
    contractorUnit,
    supervisorUnit,
    manager,
    logoPath,
    isCurrent,
    createdAt,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'projects';
  @override
  VerificationContext validateIntegrity(
    Insertable<Project> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('address')) {
      context.handle(
        _addressMeta,
        address.isAcceptableOrUnknown(data['address']!, _addressMeta),
      );
    }
    if (data.containsKey('client_unit')) {
      context.handle(
        _clientUnitMeta,
        clientUnit.isAcceptableOrUnknown(data['client_unit']!, _clientUnitMeta),
      );
    }
    if (data.containsKey('contractor_unit')) {
      context.handle(
        _contractorUnitMeta,
        contractorUnit.isAcceptableOrUnknown(
          data['contractor_unit']!,
          _contractorUnitMeta,
        ),
      );
    }
    if (data.containsKey('supervisor_unit')) {
      context.handle(
        _supervisorUnitMeta,
        supervisorUnit.isAcceptableOrUnknown(
          data['supervisor_unit']!,
          _supervisorUnitMeta,
        ),
      );
    }
    if (data.containsKey('manager')) {
      context.handle(
        _managerMeta,
        manager.isAcceptableOrUnknown(data['manager']!, _managerMeta),
      );
    }
    if (data.containsKey('logo_path')) {
      context.handle(
        _logoPathMeta,
        logoPath.isAcceptableOrUnknown(data['logo_path']!, _logoPathMeta),
      );
    }
    if (data.containsKey('is_current')) {
      context.handle(
        _isCurrentMeta,
        isCurrent.isAcceptableOrUnknown(data['is_current']!, _isCurrentMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Project map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Project(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      address: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}address'],
      )!,
      clientUnit: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}client_unit'],
      )!,
      contractorUnit: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}contractor_unit'],
      )!,
      supervisorUnit: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}supervisor_unit'],
      )!,
      manager: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}manager'],
      )!,
      logoPath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}logo_path'],
      ),
      isCurrent: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_current'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $ProjectsTable createAlias(String alias) {
    return $ProjectsTable(attachedDatabase, alias);
  }
}

class Project extends DataClass implements Insertable<Project> {
  final String id;
  final String name;
  final String address;
  final String clientUnit;
  final String contractorUnit;
  final String supervisorUnit;
  final String manager;
  final String? logoPath;
  final bool isCurrent;
  final DateTime createdAt;
  final DateTime updatedAt;
  const Project({
    required this.id,
    required this.name,
    required this.address,
    required this.clientUnit,
    required this.contractorUnit,
    required this.supervisorUnit,
    required this.manager,
    this.logoPath,
    required this.isCurrent,
    required this.createdAt,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    map['address'] = Variable<String>(address);
    map['client_unit'] = Variable<String>(clientUnit);
    map['contractor_unit'] = Variable<String>(contractorUnit);
    map['supervisor_unit'] = Variable<String>(supervisorUnit);
    map['manager'] = Variable<String>(manager);
    if (!nullToAbsent || logoPath != null) {
      map['logo_path'] = Variable<String>(logoPath);
    }
    map['is_current'] = Variable<bool>(isCurrent);
    map['created_at'] = Variable<DateTime>(createdAt);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  ProjectsCompanion toCompanion(bool nullToAbsent) {
    return ProjectsCompanion(
      id: Value(id),
      name: Value(name),
      address: Value(address),
      clientUnit: Value(clientUnit),
      contractorUnit: Value(contractorUnit),
      supervisorUnit: Value(supervisorUnit),
      manager: Value(manager),
      logoPath: logoPath == null && nullToAbsent
          ? const Value.absent()
          : Value(logoPath),
      isCurrent: Value(isCurrent),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
    );
  }

  factory Project.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Project(
      id: serializer.fromJson<String>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      address: serializer.fromJson<String>(json['address']),
      clientUnit: serializer.fromJson<String>(json['clientUnit']),
      contractorUnit: serializer.fromJson<String>(json['contractorUnit']),
      supervisorUnit: serializer.fromJson<String>(json['supervisorUnit']),
      manager: serializer.fromJson<String>(json['manager']),
      logoPath: serializer.fromJson<String?>(json['logoPath']),
      isCurrent: serializer.fromJson<bool>(json['isCurrent']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'name': serializer.toJson<String>(name),
      'address': serializer.toJson<String>(address),
      'clientUnit': serializer.toJson<String>(clientUnit),
      'contractorUnit': serializer.toJson<String>(contractorUnit),
      'supervisorUnit': serializer.toJson<String>(supervisorUnit),
      'manager': serializer.toJson<String>(manager),
      'logoPath': serializer.toJson<String?>(logoPath),
      'isCurrent': serializer.toJson<bool>(isCurrent),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  Project copyWith({
    String? id,
    String? name,
    String? address,
    String? clientUnit,
    String? contractorUnit,
    String? supervisorUnit,
    String? manager,
    Value<String?> logoPath = const Value.absent(),
    bool? isCurrent,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) => Project(
    id: id ?? this.id,
    name: name ?? this.name,
    address: address ?? this.address,
    clientUnit: clientUnit ?? this.clientUnit,
    contractorUnit: contractorUnit ?? this.contractorUnit,
    supervisorUnit: supervisorUnit ?? this.supervisorUnit,
    manager: manager ?? this.manager,
    logoPath: logoPath.present ? logoPath.value : this.logoPath,
    isCurrent: isCurrent ?? this.isCurrent,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  Project copyWithCompanion(ProjectsCompanion data) {
    return Project(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      address: data.address.present ? data.address.value : this.address,
      clientUnit: data.clientUnit.present
          ? data.clientUnit.value
          : this.clientUnit,
      contractorUnit: data.contractorUnit.present
          ? data.contractorUnit.value
          : this.contractorUnit,
      supervisorUnit: data.supervisorUnit.present
          ? data.supervisorUnit.value
          : this.supervisorUnit,
      manager: data.manager.present ? data.manager.value : this.manager,
      logoPath: data.logoPath.present ? data.logoPath.value : this.logoPath,
      isCurrent: data.isCurrent.present ? data.isCurrent.value : this.isCurrent,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Project(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('address: $address, ')
          ..write('clientUnit: $clientUnit, ')
          ..write('contractorUnit: $contractorUnit, ')
          ..write('supervisorUnit: $supervisorUnit, ')
          ..write('manager: $manager, ')
          ..write('logoPath: $logoPath, ')
          ..write('isCurrent: $isCurrent, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    name,
    address,
    clientUnit,
    contractorUnit,
    supervisorUnit,
    manager,
    logoPath,
    isCurrent,
    createdAt,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Project &&
          other.id == this.id &&
          other.name == this.name &&
          other.address == this.address &&
          other.clientUnit == this.clientUnit &&
          other.contractorUnit == this.contractorUnit &&
          other.supervisorUnit == this.supervisorUnit &&
          other.manager == this.manager &&
          other.logoPath == this.logoPath &&
          other.isCurrent == this.isCurrent &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class ProjectsCompanion extends UpdateCompanion<Project> {
  final Value<String> id;
  final Value<String> name;
  final Value<String> address;
  final Value<String> clientUnit;
  final Value<String> contractorUnit;
  final Value<String> supervisorUnit;
  final Value<String> manager;
  final Value<String?> logoPath;
  final Value<bool> isCurrent;
  final Value<DateTime> createdAt;
  final Value<DateTime> updatedAt;
  final Value<int> rowid;
  const ProjectsCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.address = const Value.absent(),
    this.clientUnit = const Value.absent(),
    this.contractorUnit = const Value.absent(),
    this.supervisorUnit = const Value.absent(),
    this.manager = const Value.absent(),
    this.logoPath = const Value.absent(),
    this.isCurrent = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ProjectsCompanion.insert({
    required String id,
    required String name,
    this.address = const Value.absent(),
    this.clientUnit = const Value.absent(),
    this.contractorUnit = const Value.absent(),
    this.supervisorUnit = const Value.absent(),
    this.manager = const Value.absent(),
    this.logoPath = const Value.absent(),
    this.isCurrent = const Value.absent(),
    required DateTime createdAt,
    required DateTime updatedAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       name = Value(name),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<Project> custom({
    Expression<String>? id,
    Expression<String>? name,
    Expression<String>? address,
    Expression<String>? clientUnit,
    Expression<String>? contractorUnit,
    Expression<String>? supervisorUnit,
    Expression<String>? manager,
    Expression<String>? logoPath,
    Expression<bool>? isCurrent,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (address != null) 'address': address,
      if (clientUnit != null) 'client_unit': clientUnit,
      if (contractorUnit != null) 'contractor_unit': contractorUnit,
      if (supervisorUnit != null) 'supervisor_unit': supervisorUnit,
      if (manager != null) 'manager': manager,
      if (logoPath != null) 'logo_path': logoPath,
      if (isCurrent != null) 'is_current': isCurrent,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ProjectsCompanion copyWith({
    Value<String>? id,
    Value<String>? name,
    Value<String>? address,
    Value<String>? clientUnit,
    Value<String>? contractorUnit,
    Value<String>? supervisorUnit,
    Value<String>? manager,
    Value<String?>? logoPath,
    Value<bool>? isCurrent,
    Value<DateTime>? createdAt,
    Value<DateTime>? updatedAt,
    Value<int>? rowid,
  }) {
    return ProjectsCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      address: address ?? this.address,
      clientUnit: clientUnit ?? this.clientUnit,
      contractorUnit: contractorUnit ?? this.contractorUnit,
      supervisorUnit: supervisorUnit ?? this.supervisorUnit,
      manager: manager ?? this.manager,
      logoPath: logoPath ?? this.logoPath,
      isCurrent: isCurrent ?? this.isCurrent,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (address.present) {
      map['address'] = Variable<String>(address.value);
    }
    if (clientUnit.present) {
      map['client_unit'] = Variable<String>(clientUnit.value);
    }
    if (contractorUnit.present) {
      map['contractor_unit'] = Variable<String>(contractorUnit.value);
    }
    if (supervisorUnit.present) {
      map['supervisor_unit'] = Variable<String>(supervisorUnit.value);
    }
    if (manager.present) {
      map['manager'] = Variable<String>(manager.value);
    }
    if (logoPath.present) {
      map['logo_path'] = Variable<String>(logoPath.value);
    }
    if (isCurrent.present) {
      map['is_current'] = Variable<bool>(isCurrent.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ProjectsCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('address: $address, ')
          ..write('clientUnit: $clientUnit, ')
          ..write('contractorUnit: $contractorUnit, ')
          ..write('supervisorUnit: $supervisorUnit, ')
          ..write('manager: $manager, ')
          ..write('logoPath: $logoPath, ')
          ..write('isCurrent: $isCurrent, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $PhotosTable extends Photos with TableInfo<$PhotosTable, Photo> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PhotosTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _projectIdMeta = const VerificationMeta(
    'projectId',
  );
  @override
  late final GeneratedColumn<String> projectId = GeneratedColumn<String>(
    'project_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES projects (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _partNameMeta = const VerificationMeta(
    'partName',
  );
  @override
  late final GeneratedColumn<String> partName = GeneratedColumn<String>(
    'part_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _remarkMeta = const VerificationMeta('remark');
  @override
  late final GeneratedColumn<String> remark = GeneratedColumn<String>(
    'remark',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _shootTimeMeta = const VerificationMeta(
    'shootTime',
  );
  @override
  late final GeneratedColumn<DateTime> shootTime = GeneratedColumn<DateTime>(
    'shoot_time',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _wgs84LatMeta = const VerificationMeta(
    'wgs84Lat',
  );
  @override
  late final GeneratedColumn<double> wgs84Lat = GeneratedColumn<double>(
    'wgs84_lat',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _wgs84LngMeta = const VerificationMeta(
    'wgs84Lng',
  );
  @override
  late final GeneratedColumn<double> wgs84Lng = GeneratedColumn<double>(
    'wgs84_lng',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _addressTextMeta = const VerificationMeta(
    'addressText',
  );
  @override
  late final GeneratedColumn<String> addressText = GeneratedColumn<String>(
    'address_text',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _locationSourceMeta = const VerificationMeta(
    'locationSource',
  );
  @override
  late final GeneratedColumn<String> locationSource = GeneratedColumn<String>(
    'location_source',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('failed'),
  );
  static const VerificationMeta _orientationMeta = const VerificationMeta(
    'orientation',
  );
  @override
  late final GeneratedColumn<String> orientation = GeneratedColumn<String>(
    'orientation',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('portrait'),
  );
  static const VerificationMeta _originalPathMeta = const VerificationMeta(
    'originalPath',
  );
  @override
  late final GeneratedColumn<String> originalPath = GeneratedColumn<String>(
    'original_path',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _watermarkedPathMeta = const VerificationMeta(
    'watermarkedPath',
  );
  @override
  late final GeneratedColumn<String> watermarkedPath = GeneratedColumn<String>(
    'watermarked_path',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _templateIdMeta = const VerificationMeta(
    'templateId',
  );
  @override
  late final GeneratedColumn<String> templateId = GeneratedColumn<String>(
    'template_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _metadataJsonMeta = const VerificationMeta(
    'metadataJson',
  );
  @override
  late final GeneratedColumn<String> metadataJson = GeneratedColumn<String>(
    'metadata_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _isImportedMeta = const VerificationMeta(
    'isImported',
  );
  @override
  late final GeneratedColumn<bool> isImported = GeneratedColumn<bool>(
    'is_imported',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_imported" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _syncedToGalleryMeta = const VerificationMeta(
    'syncedToGallery',
  );
  @override
  late final GeneratedColumn<bool> syncedToGallery = GeneratedColumn<bool>(
    'synced_to_gallery',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("synced_to_gallery" IN (0, 1))',
    ),
    defaultValue: const Constant(true),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    projectId,
    partName,
    remark,
    shootTime,
    wgs84Lat,
    wgs84Lng,
    addressText,
    locationSource,
    orientation,
    originalPath,
    watermarkedPath,
    templateId,
    metadataJson,
    isImported,
    syncedToGallery,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'photos';
  @override
  VerificationContext validateIntegrity(
    Insertable<Photo> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('project_id')) {
      context.handle(
        _projectIdMeta,
        projectId.isAcceptableOrUnknown(data['project_id']!, _projectIdMeta),
      );
    } else if (isInserting) {
      context.missing(_projectIdMeta);
    }
    if (data.containsKey('part_name')) {
      context.handle(
        _partNameMeta,
        partName.isAcceptableOrUnknown(data['part_name']!, _partNameMeta),
      );
    }
    if (data.containsKey('remark')) {
      context.handle(
        _remarkMeta,
        remark.isAcceptableOrUnknown(data['remark']!, _remarkMeta),
      );
    }
    if (data.containsKey('shoot_time')) {
      context.handle(
        _shootTimeMeta,
        shootTime.isAcceptableOrUnknown(data['shoot_time']!, _shootTimeMeta),
      );
    } else if (isInserting) {
      context.missing(_shootTimeMeta);
    }
    if (data.containsKey('wgs84_lat')) {
      context.handle(
        _wgs84LatMeta,
        wgs84Lat.isAcceptableOrUnknown(data['wgs84_lat']!, _wgs84LatMeta),
      );
    }
    if (data.containsKey('wgs84_lng')) {
      context.handle(
        _wgs84LngMeta,
        wgs84Lng.isAcceptableOrUnknown(data['wgs84_lng']!, _wgs84LngMeta),
      );
    }
    if (data.containsKey('address_text')) {
      context.handle(
        _addressTextMeta,
        addressText.isAcceptableOrUnknown(
          data['address_text']!,
          _addressTextMeta,
        ),
      );
    }
    if (data.containsKey('location_source')) {
      context.handle(
        _locationSourceMeta,
        locationSource.isAcceptableOrUnknown(
          data['location_source']!,
          _locationSourceMeta,
        ),
      );
    }
    if (data.containsKey('orientation')) {
      context.handle(
        _orientationMeta,
        orientation.isAcceptableOrUnknown(
          data['orientation']!,
          _orientationMeta,
        ),
      );
    }
    if (data.containsKey('original_path')) {
      context.handle(
        _originalPathMeta,
        originalPath.isAcceptableOrUnknown(
          data['original_path']!,
          _originalPathMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_originalPathMeta);
    }
    if (data.containsKey('watermarked_path')) {
      context.handle(
        _watermarkedPathMeta,
        watermarkedPath.isAcceptableOrUnknown(
          data['watermarked_path']!,
          _watermarkedPathMeta,
        ),
      );
    }
    if (data.containsKey('template_id')) {
      context.handle(
        _templateIdMeta,
        templateId.isAcceptableOrUnknown(data['template_id']!, _templateIdMeta),
      );
    } else if (isInserting) {
      context.missing(_templateIdMeta);
    }
    if (data.containsKey('metadata_json')) {
      context.handle(
        _metadataJsonMeta,
        metadataJson.isAcceptableOrUnknown(
          data['metadata_json']!,
          _metadataJsonMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_metadataJsonMeta);
    }
    if (data.containsKey('is_imported')) {
      context.handle(
        _isImportedMeta,
        isImported.isAcceptableOrUnknown(data['is_imported']!, _isImportedMeta),
      );
    }
    if (data.containsKey('synced_to_gallery')) {
      context.handle(
        _syncedToGalleryMeta,
        syncedToGallery.isAcceptableOrUnknown(
          data['synced_to_gallery']!,
          _syncedToGalleryMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Photo map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Photo(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      projectId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}project_id'],
      )!,
      partName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}part_name'],
      )!,
      remark: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}remark'],
      )!,
      shootTime: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}shoot_time'],
      )!,
      wgs84Lat: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}wgs84_lat'],
      ),
      wgs84Lng: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}wgs84_lng'],
      ),
      addressText: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}address_text'],
      )!,
      locationSource: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}location_source'],
      )!,
      orientation: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}orientation'],
      )!,
      originalPath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}original_path'],
      )!,
      watermarkedPath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}watermarked_path'],
      )!,
      templateId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}template_id'],
      )!,
      metadataJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}metadata_json'],
      )!,
      isImported: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_imported'],
      )!,
      syncedToGallery: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}synced_to_gallery'],
      )!,
    );
  }

  @override
  $PhotosTable createAlias(String alias) {
    return $PhotosTable(attachedDatabase, alias);
  }
}

class Photo extends DataClass implements Insertable<Photo> {
  final String id;
  final String projectId;
  final String partName;
  final String remark;
  final DateTime shootTime;
  final double? wgs84Lat;
  final double? wgs84Lng;
  final String addressText;
  final String locationSource;
  final String orientation;
  final String originalPath;
  final String watermarkedPath;
  final String templateId;
  final String metadataJson;
  final bool isImported;
  final bool syncedToGallery;
  const Photo({
    required this.id,
    required this.projectId,
    required this.partName,
    required this.remark,
    required this.shootTime,
    this.wgs84Lat,
    this.wgs84Lng,
    required this.addressText,
    required this.locationSource,
    required this.orientation,
    required this.originalPath,
    required this.watermarkedPath,
    required this.templateId,
    required this.metadataJson,
    required this.isImported,
    required this.syncedToGallery,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['project_id'] = Variable<String>(projectId);
    map['part_name'] = Variable<String>(partName);
    map['remark'] = Variable<String>(remark);
    map['shoot_time'] = Variable<DateTime>(shootTime);
    if (!nullToAbsent || wgs84Lat != null) {
      map['wgs84_lat'] = Variable<double>(wgs84Lat);
    }
    if (!nullToAbsent || wgs84Lng != null) {
      map['wgs84_lng'] = Variable<double>(wgs84Lng);
    }
    map['address_text'] = Variable<String>(addressText);
    map['location_source'] = Variable<String>(locationSource);
    map['orientation'] = Variable<String>(orientation);
    map['original_path'] = Variable<String>(originalPath);
    map['watermarked_path'] = Variable<String>(watermarkedPath);
    map['template_id'] = Variable<String>(templateId);
    map['metadata_json'] = Variable<String>(metadataJson);
    map['is_imported'] = Variable<bool>(isImported);
    map['synced_to_gallery'] = Variable<bool>(syncedToGallery);
    return map;
  }

  PhotosCompanion toCompanion(bool nullToAbsent) {
    return PhotosCompanion(
      id: Value(id),
      projectId: Value(projectId),
      partName: Value(partName),
      remark: Value(remark),
      shootTime: Value(shootTime),
      wgs84Lat: wgs84Lat == null && nullToAbsent
          ? const Value.absent()
          : Value(wgs84Lat),
      wgs84Lng: wgs84Lng == null && nullToAbsent
          ? const Value.absent()
          : Value(wgs84Lng),
      addressText: Value(addressText),
      locationSource: Value(locationSource),
      orientation: Value(orientation),
      originalPath: Value(originalPath),
      watermarkedPath: Value(watermarkedPath),
      templateId: Value(templateId),
      metadataJson: Value(metadataJson),
      isImported: Value(isImported),
      syncedToGallery: Value(syncedToGallery),
    );
  }

  factory Photo.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Photo(
      id: serializer.fromJson<String>(json['id']),
      projectId: serializer.fromJson<String>(json['projectId']),
      partName: serializer.fromJson<String>(json['partName']),
      remark: serializer.fromJson<String>(json['remark']),
      shootTime: serializer.fromJson<DateTime>(json['shootTime']),
      wgs84Lat: serializer.fromJson<double?>(json['wgs84Lat']),
      wgs84Lng: serializer.fromJson<double?>(json['wgs84Lng']),
      addressText: serializer.fromJson<String>(json['addressText']),
      locationSource: serializer.fromJson<String>(json['locationSource']),
      orientation: serializer.fromJson<String>(json['orientation']),
      originalPath: serializer.fromJson<String>(json['originalPath']),
      watermarkedPath: serializer.fromJson<String>(json['watermarkedPath']),
      templateId: serializer.fromJson<String>(json['templateId']),
      metadataJson: serializer.fromJson<String>(json['metadataJson']),
      isImported: serializer.fromJson<bool>(json['isImported']),
      syncedToGallery: serializer.fromJson<bool>(json['syncedToGallery']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'projectId': serializer.toJson<String>(projectId),
      'partName': serializer.toJson<String>(partName),
      'remark': serializer.toJson<String>(remark),
      'shootTime': serializer.toJson<DateTime>(shootTime),
      'wgs84Lat': serializer.toJson<double?>(wgs84Lat),
      'wgs84Lng': serializer.toJson<double?>(wgs84Lng),
      'addressText': serializer.toJson<String>(addressText),
      'locationSource': serializer.toJson<String>(locationSource),
      'orientation': serializer.toJson<String>(orientation),
      'originalPath': serializer.toJson<String>(originalPath),
      'watermarkedPath': serializer.toJson<String>(watermarkedPath),
      'templateId': serializer.toJson<String>(templateId),
      'metadataJson': serializer.toJson<String>(metadataJson),
      'isImported': serializer.toJson<bool>(isImported),
      'syncedToGallery': serializer.toJson<bool>(syncedToGallery),
    };
  }

  Photo copyWith({
    String? id,
    String? projectId,
    String? partName,
    String? remark,
    DateTime? shootTime,
    Value<double?> wgs84Lat = const Value.absent(),
    Value<double?> wgs84Lng = const Value.absent(),
    String? addressText,
    String? locationSource,
    String? orientation,
    String? originalPath,
    String? watermarkedPath,
    String? templateId,
    String? metadataJson,
    bool? isImported,
    bool? syncedToGallery,
  }) => Photo(
    id: id ?? this.id,
    projectId: projectId ?? this.projectId,
    partName: partName ?? this.partName,
    remark: remark ?? this.remark,
    shootTime: shootTime ?? this.shootTime,
    wgs84Lat: wgs84Lat.present ? wgs84Lat.value : this.wgs84Lat,
    wgs84Lng: wgs84Lng.present ? wgs84Lng.value : this.wgs84Lng,
    addressText: addressText ?? this.addressText,
    locationSource: locationSource ?? this.locationSource,
    orientation: orientation ?? this.orientation,
    originalPath: originalPath ?? this.originalPath,
    watermarkedPath: watermarkedPath ?? this.watermarkedPath,
    templateId: templateId ?? this.templateId,
    metadataJson: metadataJson ?? this.metadataJson,
    isImported: isImported ?? this.isImported,
    syncedToGallery: syncedToGallery ?? this.syncedToGallery,
  );
  Photo copyWithCompanion(PhotosCompanion data) {
    return Photo(
      id: data.id.present ? data.id.value : this.id,
      projectId: data.projectId.present ? data.projectId.value : this.projectId,
      partName: data.partName.present ? data.partName.value : this.partName,
      remark: data.remark.present ? data.remark.value : this.remark,
      shootTime: data.shootTime.present ? data.shootTime.value : this.shootTime,
      wgs84Lat: data.wgs84Lat.present ? data.wgs84Lat.value : this.wgs84Lat,
      wgs84Lng: data.wgs84Lng.present ? data.wgs84Lng.value : this.wgs84Lng,
      addressText: data.addressText.present
          ? data.addressText.value
          : this.addressText,
      locationSource: data.locationSource.present
          ? data.locationSource.value
          : this.locationSource,
      orientation: data.orientation.present
          ? data.orientation.value
          : this.orientation,
      originalPath: data.originalPath.present
          ? data.originalPath.value
          : this.originalPath,
      watermarkedPath: data.watermarkedPath.present
          ? data.watermarkedPath.value
          : this.watermarkedPath,
      templateId: data.templateId.present
          ? data.templateId.value
          : this.templateId,
      metadataJson: data.metadataJson.present
          ? data.metadataJson.value
          : this.metadataJson,
      isImported: data.isImported.present
          ? data.isImported.value
          : this.isImported,
      syncedToGallery: data.syncedToGallery.present
          ? data.syncedToGallery.value
          : this.syncedToGallery,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Photo(')
          ..write('id: $id, ')
          ..write('projectId: $projectId, ')
          ..write('partName: $partName, ')
          ..write('remark: $remark, ')
          ..write('shootTime: $shootTime, ')
          ..write('wgs84Lat: $wgs84Lat, ')
          ..write('wgs84Lng: $wgs84Lng, ')
          ..write('addressText: $addressText, ')
          ..write('locationSource: $locationSource, ')
          ..write('orientation: $orientation, ')
          ..write('originalPath: $originalPath, ')
          ..write('watermarkedPath: $watermarkedPath, ')
          ..write('templateId: $templateId, ')
          ..write('metadataJson: $metadataJson, ')
          ..write('isImported: $isImported, ')
          ..write('syncedToGallery: $syncedToGallery')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    projectId,
    partName,
    remark,
    shootTime,
    wgs84Lat,
    wgs84Lng,
    addressText,
    locationSource,
    orientation,
    originalPath,
    watermarkedPath,
    templateId,
    metadataJson,
    isImported,
    syncedToGallery,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Photo &&
          other.id == this.id &&
          other.projectId == this.projectId &&
          other.partName == this.partName &&
          other.remark == this.remark &&
          other.shootTime == this.shootTime &&
          other.wgs84Lat == this.wgs84Lat &&
          other.wgs84Lng == this.wgs84Lng &&
          other.addressText == this.addressText &&
          other.locationSource == this.locationSource &&
          other.orientation == this.orientation &&
          other.originalPath == this.originalPath &&
          other.watermarkedPath == this.watermarkedPath &&
          other.templateId == this.templateId &&
          other.metadataJson == this.metadataJson &&
          other.isImported == this.isImported &&
          other.syncedToGallery == this.syncedToGallery);
}

class PhotosCompanion extends UpdateCompanion<Photo> {
  final Value<String> id;
  final Value<String> projectId;
  final Value<String> partName;
  final Value<String> remark;
  final Value<DateTime> shootTime;
  final Value<double?> wgs84Lat;
  final Value<double?> wgs84Lng;
  final Value<String> addressText;
  final Value<String> locationSource;
  final Value<String> orientation;
  final Value<String> originalPath;
  final Value<String> watermarkedPath;
  final Value<String> templateId;
  final Value<String> metadataJson;
  final Value<bool> isImported;
  final Value<bool> syncedToGallery;
  final Value<int> rowid;
  const PhotosCompanion({
    this.id = const Value.absent(),
    this.projectId = const Value.absent(),
    this.partName = const Value.absent(),
    this.remark = const Value.absent(),
    this.shootTime = const Value.absent(),
    this.wgs84Lat = const Value.absent(),
    this.wgs84Lng = const Value.absent(),
    this.addressText = const Value.absent(),
    this.locationSource = const Value.absent(),
    this.orientation = const Value.absent(),
    this.originalPath = const Value.absent(),
    this.watermarkedPath = const Value.absent(),
    this.templateId = const Value.absent(),
    this.metadataJson = const Value.absent(),
    this.isImported = const Value.absent(),
    this.syncedToGallery = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PhotosCompanion.insert({
    required String id,
    required String projectId,
    this.partName = const Value.absent(),
    this.remark = const Value.absent(),
    required DateTime shootTime,
    this.wgs84Lat = const Value.absent(),
    this.wgs84Lng = const Value.absent(),
    this.addressText = const Value.absent(),
    this.locationSource = const Value.absent(),
    this.orientation = const Value.absent(),
    required String originalPath,
    this.watermarkedPath = const Value.absent(),
    required String templateId,
    required String metadataJson,
    this.isImported = const Value.absent(),
    this.syncedToGallery = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       projectId = Value(projectId),
       shootTime = Value(shootTime),
       originalPath = Value(originalPath),
       templateId = Value(templateId),
       metadataJson = Value(metadataJson);
  static Insertable<Photo> custom({
    Expression<String>? id,
    Expression<String>? projectId,
    Expression<String>? partName,
    Expression<String>? remark,
    Expression<DateTime>? shootTime,
    Expression<double>? wgs84Lat,
    Expression<double>? wgs84Lng,
    Expression<String>? addressText,
    Expression<String>? locationSource,
    Expression<String>? orientation,
    Expression<String>? originalPath,
    Expression<String>? watermarkedPath,
    Expression<String>? templateId,
    Expression<String>? metadataJson,
    Expression<bool>? isImported,
    Expression<bool>? syncedToGallery,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (projectId != null) 'project_id': projectId,
      if (partName != null) 'part_name': partName,
      if (remark != null) 'remark': remark,
      if (shootTime != null) 'shoot_time': shootTime,
      if (wgs84Lat != null) 'wgs84_lat': wgs84Lat,
      if (wgs84Lng != null) 'wgs84_lng': wgs84Lng,
      if (addressText != null) 'address_text': addressText,
      if (locationSource != null) 'location_source': locationSource,
      if (orientation != null) 'orientation': orientation,
      if (originalPath != null) 'original_path': originalPath,
      if (watermarkedPath != null) 'watermarked_path': watermarkedPath,
      if (templateId != null) 'template_id': templateId,
      if (metadataJson != null) 'metadata_json': metadataJson,
      if (isImported != null) 'is_imported': isImported,
      if (syncedToGallery != null) 'synced_to_gallery': syncedToGallery,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PhotosCompanion copyWith({
    Value<String>? id,
    Value<String>? projectId,
    Value<String>? partName,
    Value<String>? remark,
    Value<DateTime>? shootTime,
    Value<double?>? wgs84Lat,
    Value<double?>? wgs84Lng,
    Value<String>? addressText,
    Value<String>? locationSource,
    Value<String>? orientation,
    Value<String>? originalPath,
    Value<String>? watermarkedPath,
    Value<String>? templateId,
    Value<String>? metadataJson,
    Value<bool>? isImported,
    Value<bool>? syncedToGallery,
    Value<int>? rowid,
  }) {
    return PhotosCompanion(
      id: id ?? this.id,
      projectId: projectId ?? this.projectId,
      partName: partName ?? this.partName,
      remark: remark ?? this.remark,
      shootTime: shootTime ?? this.shootTime,
      wgs84Lat: wgs84Lat ?? this.wgs84Lat,
      wgs84Lng: wgs84Lng ?? this.wgs84Lng,
      addressText: addressText ?? this.addressText,
      locationSource: locationSource ?? this.locationSource,
      orientation: orientation ?? this.orientation,
      originalPath: originalPath ?? this.originalPath,
      watermarkedPath: watermarkedPath ?? this.watermarkedPath,
      templateId: templateId ?? this.templateId,
      metadataJson: metadataJson ?? this.metadataJson,
      isImported: isImported ?? this.isImported,
      syncedToGallery: syncedToGallery ?? this.syncedToGallery,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (projectId.present) {
      map['project_id'] = Variable<String>(projectId.value);
    }
    if (partName.present) {
      map['part_name'] = Variable<String>(partName.value);
    }
    if (remark.present) {
      map['remark'] = Variable<String>(remark.value);
    }
    if (shootTime.present) {
      map['shoot_time'] = Variable<DateTime>(shootTime.value);
    }
    if (wgs84Lat.present) {
      map['wgs84_lat'] = Variable<double>(wgs84Lat.value);
    }
    if (wgs84Lng.present) {
      map['wgs84_lng'] = Variable<double>(wgs84Lng.value);
    }
    if (addressText.present) {
      map['address_text'] = Variable<String>(addressText.value);
    }
    if (locationSource.present) {
      map['location_source'] = Variable<String>(locationSource.value);
    }
    if (orientation.present) {
      map['orientation'] = Variable<String>(orientation.value);
    }
    if (originalPath.present) {
      map['original_path'] = Variable<String>(originalPath.value);
    }
    if (watermarkedPath.present) {
      map['watermarked_path'] = Variable<String>(watermarkedPath.value);
    }
    if (templateId.present) {
      map['template_id'] = Variable<String>(templateId.value);
    }
    if (metadataJson.present) {
      map['metadata_json'] = Variable<String>(metadataJson.value);
    }
    if (isImported.present) {
      map['is_imported'] = Variable<bool>(isImported.value);
    }
    if (syncedToGallery.present) {
      map['synced_to_gallery'] = Variable<bool>(syncedToGallery.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PhotosCompanion(')
          ..write('id: $id, ')
          ..write('projectId: $projectId, ')
          ..write('partName: $partName, ')
          ..write('remark: $remark, ')
          ..write('shootTime: $shootTime, ')
          ..write('wgs84Lat: $wgs84Lat, ')
          ..write('wgs84Lng: $wgs84Lng, ')
          ..write('addressText: $addressText, ')
          ..write('locationSource: $locationSource, ')
          ..write('orientation: $orientation, ')
          ..write('originalPath: $originalPath, ')
          ..write('watermarkedPath: $watermarkedPath, ')
          ..write('templateId: $templateId, ')
          ..write('metadataJson: $metadataJson, ')
          ..write('isImported: $isImported, ')
          ..write('syncedToGallery: $syncedToGallery, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $TemplatesTable extends Templates
    with TableInfo<$TemplatesTable, Template> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $TemplatesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _schemaVersionMeta = const VerificationMeta(
    'schemaVersion',
  );
  @override
  late final GeneratedColumn<int> schemaVersion = GeneratedColumn<int>(
    'schema_version',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(1),
  );
  static const VerificationMeta _isDefaultMeta = const VerificationMeta(
    'isDefault',
  );
  @override
  late final GeneratedColumn<bool> isDefault = GeneratedColumn<bool>(
    'is_default',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_default" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _isPresetMeta = const VerificationMeta(
    'isPreset',
  );
  @override
  late final GeneratedColumn<bool> isPreset = GeneratedColumn<bool>(
    'is_preset',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_preset" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _configJsonMeta = const VerificationMeta(
    'configJson',
  );
  @override
  late final GeneratedColumn<String> configJson = GeneratedColumn<String>(
    'config_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    name,
    schemaVersion,
    isDefault,
    isPreset,
    configJson,
    createdAt,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'templates';
  @override
  VerificationContext validateIntegrity(
    Insertable<Template> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('schema_version')) {
      context.handle(
        _schemaVersionMeta,
        schemaVersion.isAcceptableOrUnknown(
          data['schema_version']!,
          _schemaVersionMeta,
        ),
      );
    }
    if (data.containsKey('is_default')) {
      context.handle(
        _isDefaultMeta,
        isDefault.isAcceptableOrUnknown(data['is_default']!, _isDefaultMeta),
      );
    }
    if (data.containsKey('is_preset')) {
      context.handle(
        _isPresetMeta,
        isPreset.isAcceptableOrUnknown(data['is_preset']!, _isPresetMeta),
      );
    }
    if (data.containsKey('config_json')) {
      context.handle(
        _configJsonMeta,
        configJson.isAcceptableOrUnknown(data['config_json']!, _configJsonMeta),
      );
    } else if (isInserting) {
      context.missing(_configJsonMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Template map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Template(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      schemaVersion: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}schema_version'],
      )!,
      isDefault: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_default'],
      )!,
      isPreset: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_preset'],
      )!,
      configJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}config_json'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $TemplatesTable createAlias(String alias) {
    return $TemplatesTable(attachedDatabase, alias);
  }
}

class Template extends DataClass implements Insertable<Template> {
  final String id;
  final String name;
  final int schemaVersion;
  final bool isDefault;
  final bool isPreset;
  final String configJson;
  final DateTime createdAt;
  final DateTime updatedAt;
  const Template({
    required this.id,
    required this.name,
    required this.schemaVersion,
    required this.isDefault,
    required this.isPreset,
    required this.configJson,
    required this.createdAt,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    map['schema_version'] = Variable<int>(schemaVersion);
    map['is_default'] = Variable<bool>(isDefault);
    map['is_preset'] = Variable<bool>(isPreset);
    map['config_json'] = Variable<String>(configJson);
    map['created_at'] = Variable<DateTime>(createdAt);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  TemplatesCompanion toCompanion(bool nullToAbsent) {
    return TemplatesCompanion(
      id: Value(id),
      name: Value(name),
      schemaVersion: Value(schemaVersion),
      isDefault: Value(isDefault),
      isPreset: Value(isPreset),
      configJson: Value(configJson),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
    );
  }

  factory Template.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Template(
      id: serializer.fromJson<String>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      schemaVersion: serializer.fromJson<int>(json['schemaVersion']),
      isDefault: serializer.fromJson<bool>(json['isDefault']),
      isPreset: serializer.fromJson<bool>(json['isPreset']),
      configJson: serializer.fromJson<String>(json['configJson']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'name': serializer.toJson<String>(name),
      'schemaVersion': serializer.toJson<int>(schemaVersion),
      'isDefault': serializer.toJson<bool>(isDefault),
      'isPreset': serializer.toJson<bool>(isPreset),
      'configJson': serializer.toJson<String>(configJson),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  Template copyWith({
    String? id,
    String? name,
    int? schemaVersion,
    bool? isDefault,
    bool? isPreset,
    String? configJson,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) => Template(
    id: id ?? this.id,
    name: name ?? this.name,
    schemaVersion: schemaVersion ?? this.schemaVersion,
    isDefault: isDefault ?? this.isDefault,
    isPreset: isPreset ?? this.isPreset,
    configJson: configJson ?? this.configJson,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  Template copyWithCompanion(TemplatesCompanion data) {
    return Template(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      schemaVersion: data.schemaVersion.present
          ? data.schemaVersion.value
          : this.schemaVersion,
      isDefault: data.isDefault.present ? data.isDefault.value : this.isDefault,
      isPreset: data.isPreset.present ? data.isPreset.value : this.isPreset,
      configJson: data.configJson.present
          ? data.configJson.value
          : this.configJson,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Template(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('schemaVersion: $schemaVersion, ')
          ..write('isDefault: $isDefault, ')
          ..write('isPreset: $isPreset, ')
          ..write('configJson: $configJson, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    name,
    schemaVersion,
    isDefault,
    isPreset,
    configJson,
    createdAt,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Template &&
          other.id == this.id &&
          other.name == this.name &&
          other.schemaVersion == this.schemaVersion &&
          other.isDefault == this.isDefault &&
          other.isPreset == this.isPreset &&
          other.configJson == this.configJson &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class TemplatesCompanion extends UpdateCompanion<Template> {
  final Value<String> id;
  final Value<String> name;
  final Value<int> schemaVersion;
  final Value<bool> isDefault;
  final Value<bool> isPreset;
  final Value<String> configJson;
  final Value<DateTime> createdAt;
  final Value<DateTime> updatedAt;
  final Value<int> rowid;
  const TemplatesCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.schemaVersion = const Value.absent(),
    this.isDefault = const Value.absent(),
    this.isPreset = const Value.absent(),
    this.configJson = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  TemplatesCompanion.insert({
    required String id,
    required String name,
    this.schemaVersion = const Value.absent(),
    this.isDefault = const Value.absent(),
    this.isPreset = const Value.absent(),
    required String configJson,
    required DateTime createdAt,
    required DateTime updatedAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       name = Value(name),
       configJson = Value(configJson),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<Template> custom({
    Expression<String>? id,
    Expression<String>? name,
    Expression<int>? schemaVersion,
    Expression<bool>? isDefault,
    Expression<bool>? isPreset,
    Expression<String>? configJson,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (schemaVersion != null) 'schema_version': schemaVersion,
      if (isDefault != null) 'is_default': isDefault,
      if (isPreset != null) 'is_preset': isPreset,
      if (configJson != null) 'config_json': configJson,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  TemplatesCompanion copyWith({
    Value<String>? id,
    Value<String>? name,
    Value<int>? schemaVersion,
    Value<bool>? isDefault,
    Value<bool>? isPreset,
    Value<String>? configJson,
    Value<DateTime>? createdAt,
    Value<DateTime>? updatedAt,
    Value<int>? rowid,
  }) {
    return TemplatesCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      schemaVersion: schemaVersion ?? this.schemaVersion,
      isDefault: isDefault ?? this.isDefault,
      isPreset: isPreset ?? this.isPreset,
      configJson: configJson ?? this.configJson,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (schemaVersion.present) {
      map['schema_version'] = Variable<int>(schemaVersion.value);
    }
    if (isDefault.present) {
      map['is_default'] = Variable<bool>(isDefault.value);
    }
    if (isPreset.present) {
      map['is_preset'] = Variable<bool>(isPreset.value);
    }
    if (configJson.present) {
      map['config_json'] = Variable<String>(configJson.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TemplatesCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('schemaVersion: $schemaVersion, ')
          ..write('isDefault: $isDefault, ')
          ..write('isPreset: $isPreset, ')
          ..write('configJson: $configJson, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $QuickPartsTable extends QuickParts
    with TableInfo<$QuickPartsTable, QuickPart> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $QuickPartsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _projectIdMeta = const VerificationMeta(
    'projectId',
  );
  @override
  late final GeneratedColumn<String> projectId = GeneratedColumn<String>(
    'project_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES projects (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _partNameMeta = const VerificationMeta(
    'partName',
  );
  @override
  late final GeneratedColumn<String> partName = GeneratedColumn<String>(
    'part_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _useCountMeta = const VerificationMeta(
    'useCount',
  );
  @override
  late final GeneratedColumn<int> useCount = GeneratedColumn<int>(
    'use_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(1),
  );
  static const VerificationMeta _lastUsedAtMeta = const VerificationMeta(
    'lastUsedAt',
  );
  @override
  late final GeneratedColumn<DateTime> lastUsedAt = GeneratedColumn<DateTime>(
    'last_used_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    projectId,
    partName,
    useCount,
    lastUsedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'quick_parts';
  @override
  VerificationContext validateIntegrity(
    Insertable<QuickPart> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('project_id')) {
      context.handle(
        _projectIdMeta,
        projectId.isAcceptableOrUnknown(data['project_id']!, _projectIdMeta),
      );
    } else if (isInserting) {
      context.missing(_projectIdMeta);
    }
    if (data.containsKey('part_name')) {
      context.handle(
        _partNameMeta,
        partName.isAcceptableOrUnknown(data['part_name']!, _partNameMeta),
      );
    } else if (isInserting) {
      context.missing(_partNameMeta);
    }
    if (data.containsKey('use_count')) {
      context.handle(
        _useCountMeta,
        useCount.isAcceptableOrUnknown(data['use_count']!, _useCountMeta),
      );
    }
    if (data.containsKey('last_used_at')) {
      context.handle(
        _lastUsedAtMeta,
        lastUsedAt.isAcceptableOrUnknown(
          data['last_used_at']!,
          _lastUsedAtMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_lastUsedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  QuickPart map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return QuickPart(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      projectId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}project_id'],
      )!,
      partName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}part_name'],
      )!,
      useCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}use_count'],
      )!,
      lastUsedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}last_used_at'],
      )!,
    );
  }

  @override
  $QuickPartsTable createAlias(String alias) {
    return $QuickPartsTable(attachedDatabase, alias);
  }
}

class QuickPart extends DataClass implements Insertable<QuickPart> {
  final String id;
  final String projectId;
  final String partName;
  final int useCount;
  final DateTime lastUsedAt;
  const QuickPart({
    required this.id,
    required this.projectId,
    required this.partName,
    required this.useCount,
    required this.lastUsedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['project_id'] = Variable<String>(projectId);
    map['part_name'] = Variable<String>(partName);
    map['use_count'] = Variable<int>(useCount);
    map['last_used_at'] = Variable<DateTime>(lastUsedAt);
    return map;
  }

  QuickPartsCompanion toCompanion(bool nullToAbsent) {
    return QuickPartsCompanion(
      id: Value(id),
      projectId: Value(projectId),
      partName: Value(partName),
      useCount: Value(useCount),
      lastUsedAt: Value(lastUsedAt),
    );
  }

  factory QuickPart.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return QuickPart(
      id: serializer.fromJson<String>(json['id']),
      projectId: serializer.fromJson<String>(json['projectId']),
      partName: serializer.fromJson<String>(json['partName']),
      useCount: serializer.fromJson<int>(json['useCount']),
      lastUsedAt: serializer.fromJson<DateTime>(json['lastUsedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'projectId': serializer.toJson<String>(projectId),
      'partName': serializer.toJson<String>(partName),
      'useCount': serializer.toJson<int>(useCount),
      'lastUsedAt': serializer.toJson<DateTime>(lastUsedAt),
    };
  }

  QuickPart copyWith({
    String? id,
    String? projectId,
    String? partName,
    int? useCount,
    DateTime? lastUsedAt,
  }) => QuickPart(
    id: id ?? this.id,
    projectId: projectId ?? this.projectId,
    partName: partName ?? this.partName,
    useCount: useCount ?? this.useCount,
    lastUsedAt: lastUsedAt ?? this.lastUsedAt,
  );
  QuickPart copyWithCompanion(QuickPartsCompanion data) {
    return QuickPart(
      id: data.id.present ? data.id.value : this.id,
      projectId: data.projectId.present ? data.projectId.value : this.projectId,
      partName: data.partName.present ? data.partName.value : this.partName,
      useCount: data.useCount.present ? data.useCount.value : this.useCount,
      lastUsedAt: data.lastUsedAt.present
          ? data.lastUsedAt.value
          : this.lastUsedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('QuickPart(')
          ..write('id: $id, ')
          ..write('projectId: $projectId, ')
          ..write('partName: $partName, ')
          ..write('useCount: $useCount, ')
          ..write('lastUsedAt: $lastUsedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, projectId, partName, useCount, lastUsedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is QuickPart &&
          other.id == this.id &&
          other.projectId == this.projectId &&
          other.partName == this.partName &&
          other.useCount == this.useCount &&
          other.lastUsedAt == this.lastUsedAt);
}

class QuickPartsCompanion extends UpdateCompanion<QuickPart> {
  final Value<String> id;
  final Value<String> projectId;
  final Value<String> partName;
  final Value<int> useCount;
  final Value<DateTime> lastUsedAt;
  final Value<int> rowid;
  const QuickPartsCompanion({
    this.id = const Value.absent(),
    this.projectId = const Value.absent(),
    this.partName = const Value.absent(),
    this.useCount = const Value.absent(),
    this.lastUsedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  QuickPartsCompanion.insert({
    required String id,
    required String projectId,
    required String partName,
    this.useCount = const Value.absent(),
    required DateTime lastUsedAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       projectId = Value(projectId),
       partName = Value(partName),
       lastUsedAt = Value(lastUsedAt);
  static Insertable<QuickPart> custom({
    Expression<String>? id,
    Expression<String>? projectId,
    Expression<String>? partName,
    Expression<int>? useCount,
    Expression<DateTime>? lastUsedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (projectId != null) 'project_id': projectId,
      if (partName != null) 'part_name': partName,
      if (useCount != null) 'use_count': useCount,
      if (lastUsedAt != null) 'last_used_at': lastUsedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  QuickPartsCompanion copyWith({
    Value<String>? id,
    Value<String>? projectId,
    Value<String>? partName,
    Value<int>? useCount,
    Value<DateTime>? lastUsedAt,
    Value<int>? rowid,
  }) {
    return QuickPartsCompanion(
      id: id ?? this.id,
      projectId: projectId ?? this.projectId,
      partName: partName ?? this.partName,
      useCount: useCount ?? this.useCount,
      lastUsedAt: lastUsedAt ?? this.lastUsedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (projectId.present) {
      map['project_id'] = Variable<String>(projectId.value);
    }
    if (partName.present) {
      map['part_name'] = Variable<String>(partName.value);
    }
    if (useCount.present) {
      map['use_count'] = Variable<int>(useCount.value);
    }
    if (lastUsedAt.present) {
      map['last_used_at'] = Variable<DateTime>(lastUsedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('QuickPartsCompanion(')
          ..write('id: $id, ')
          ..write('projectId: $projectId, ')
          ..write('partName: $partName, ')
          ..write('useCount: $useCount, ')
          ..write('lastUsedAt: $lastUsedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $ProjectsTable projects = $ProjectsTable(this);
  late final $PhotosTable photos = $PhotosTable(this);
  late final $TemplatesTable templates = $TemplatesTable(this);
  late final $QuickPartsTable quickParts = $QuickPartsTable(this);
  late final ProjectsDao projectsDao = ProjectsDao(this as AppDatabase);
  late final PhotosDao photosDao = PhotosDao(this as AppDatabase);
  late final TemplatesDao templatesDao = TemplatesDao(this as AppDatabase);
  late final QuickPartsDao quickPartsDao = QuickPartsDao(this as AppDatabase);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    projects,
    photos,
    templates,
    quickParts,
  ];
  @override
  StreamQueryUpdateRules get streamUpdateRules => const StreamQueryUpdateRules([
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'projects',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('photos', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'projects',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('quick_parts', kind: UpdateKind.delete)],
    ),
  ]);
}

typedef $$ProjectsTableCreateCompanionBuilder = ProjectsCompanion Function({
  required String id,
  required String name,
  Value<String> address,
  Value<String> clientUnit,
  Value<String> contractorUnit,
  Value<String> supervisorUnit,
  Value<String> manager,
  Value<String?> logoPath,
  Value<bool> isCurrent,
  required DateTime createdAt,
  required DateTime updatedAt,
  Value<int> rowid,
});
typedef $$ProjectsTableUpdateCompanionBuilder = ProjectsCompanion Function({
  Value<String> id,
  Value<String> name,
  Value<String> address,
  Value<String> clientUnit,
  Value<String> contractorUnit,
  Value<String> supervisorUnit,
  Value<String> manager,
  Value<String?> logoPath,
  Value<bool> isCurrent,
  Value<DateTime> createdAt,
  Value<DateTime> updatedAt,
  Value<int> rowid,
});

final class $$ProjectsTableReferences
    extends BaseReferences<_$AppDatabase, $ProjectsTable, Project> {
  $$ProjectsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$PhotosTable, List<Photo>> _photosRefsTable(
    _$AppDatabase db,
  ) => MultiTypedResultKey.fromTable(
    db.photos,
    aliasName: 'projects__id__photos__project_id',
  );

  $$PhotosTableProcessedTableManager get photosRefs {
    final manager = $$PhotosTableTableManager(
      $_db,
      $_db.photos,
    ).filter((f) => f.projectId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_photosRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$QuickPartsTable, List<QuickPart>>
  _quickPartsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.quickParts,
    aliasName: 'projects__id__quick_parts__project_id',
  );

  $$QuickPartsTableProcessedTableManager get quickPartsRefs {
    final manager = $$QuickPartsTableTableManager(
      $_db,
      $_db.quickParts,
    ).filter((f) => f.projectId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_quickPartsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$ProjectsTableFilterComposer
    extends Composer<_$AppDatabase, $ProjectsTable> {
  $$ProjectsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get address => $composableBuilder(
    column: $table.address,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get clientUnit => $composableBuilder(
    column: $table.clientUnit,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get contractorUnit => $composableBuilder(
    column: $table.contractorUnit,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get supervisorUnit => $composableBuilder(
    column: $table.supervisorUnit,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get manager => $composableBuilder(
    column: $table.manager,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get logoPath => $composableBuilder(
    column: $table.logoPath,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isCurrent => $composableBuilder(
    column: $table.isCurrent,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> photosRefs(
    Expression<bool> Function($$PhotosTableFilterComposer f) f,
  ) {
    final $$PhotosTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.photos,
      getReferencedColumn: (t) => t.projectId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PhotosTableFilterComposer(
            $db: $db,
            $table: $db.photos,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> quickPartsRefs(
    Expression<bool> Function($$QuickPartsTableFilterComposer f) f,
  ) {
    final $$QuickPartsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.quickParts,
      getReferencedColumn: (t) => t.projectId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$QuickPartsTableFilterComposer(
            $db: $db,
            $table: $db.quickParts,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$ProjectsTableOrderingComposer
    extends Composer<_$AppDatabase, $ProjectsTable> {
  $$ProjectsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get address => $composableBuilder(
    column: $table.address,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get clientUnit => $composableBuilder(
    column: $table.clientUnit,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get contractorUnit => $composableBuilder(
    column: $table.contractorUnit,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get supervisorUnit => $composableBuilder(
    column: $table.supervisorUnit,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get manager => $composableBuilder(
    column: $table.manager,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get logoPath => $composableBuilder(
    column: $table.logoPath,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isCurrent => $composableBuilder(
    column: $table.isCurrent,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ProjectsTableAnnotationComposer
    extends Composer<_$AppDatabase, $ProjectsTable> {
  $$ProjectsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get address =>
      $composableBuilder(column: $table.address, builder: (column) => column);

  GeneratedColumn<String> get clientUnit => $composableBuilder(
    column: $table.clientUnit,
    builder: (column) => column,
  );

  GeneratedColumn<String> get contractorUnit => $composableBuilder(
    column: $table.contractorUnit,
    builder: (column) => column,
  );

  GeneratedColumn<String> get supervisorUnit => $composableBuilder(
    column: $table.supervisorUnit,
    builder: (column) => column,
  );

  GeneratedColumn<String> get manager =>
      $composableBuilder(column: $table.manager, builder: (column) => column);

  GeneratedColumn<String> get logoPath =>
      $composableBuilder(column: $table.logoPath, builder: (column) => column);

  GeneratedColumn<bool> get isCurrent =>
      $composableBuilder(column: $table.isCurrent, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  Expression<T> photosRefs<T extends Object>(
    Expression<T> Function($$PhotosTableAnnotationComposer a) f,
  ) {
    final $$PhotosTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.photos,
      getReferencedColumn: (t) => t.projectId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PhotosTableAnnotationComposer(
            $db: $db,
            $table: $db.photos,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> quickPartsRefs<T extends Object>(
    Expression<T> Function($$QuickPartsTableAnnotationComposer a) f,
  ) {
    final $$QuickPartsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.quickParts,
      getReferencedColumn: (t) => t.projectId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$QuickPartsTableAnnotationComposer(
            $db: $db,
            $table: $db.quickParts,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$ProjectsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ProjectsTable,
          Project,
          $$ProjectsTableFilterComposer,
          $$ProjectsTableOrderingComposer,
          $$ProjectsTableAnnotationComposer,
          $$ProjectsTableCreateCompanionBuilder,
          $$ProjectsTableUpdateCompanionBuilder,
          (Project, $$ProjectsTableReferences),
          Project,
          PrefetchHooks Function({bool photosRefs, bool quickPartsRefs})
        > {
  $$ProjectsTableTableManager(_$AppDatabase db, $ProjectsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ProjectsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ProjectsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ProjectsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> address = const Value.absent(),
                Value<String> clientUnit = const Value.absent(),
                Value<String> contractorUnit = const Value.absent(),
                Value<String> supervisorUnit = const Value.absent(),
                Value<String> manager = const Value.absent(),
                Value<String?> logoPath = const Value.absent(),
                Value<bool> isCurrent = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ProjectsCompanion(
                id: id,
                name: name,
                address: address,
                clientUnit: clientUnit,
                contractorUnit: contractorUnit,
                supervisorUnit: supervisorUnit,
                manager: manager,
                logoPath: logoPath,
                isCurrent: isCurrent,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String name,
                Value<String> address = const Value.absent(),
                Value<String> clientUnit = const Value.absent(),
                Value<String> contractorUnit = const Value.absent(),
                Value<String> supervisorUnit = const Value.absent(),
                Value<String> manager = const Value.absent(),
                Value<String?> logoPath = const Value.absent(),
                Value<bool> isCurrent = const Value.absent(),
                required DateTime createdAt,
                required DateTime updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => ProjectsCompanion.insert(
                id: id,
                name: name,
                address: address,
                clientUnit: clientUnit,
                contractorUnit: contractorUnit,
                supervisorUnit: supervisorUnit,
                manager: manager,
                logoPath: logoPath,
                isCurrent: isCurrent,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ProjectsTable, Project>(table),
                  $$ProjectsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({photosRefs = false, quickPartsRefs = false}) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (photosRefs) db.photos,
                    if (quickPartsRefs) db.quickParts,
                  ],
                  addJoins: null,
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (photosRefs)
                        await $_getPrefetchedDataByColumns<
                          Project,
                          $ProjectsTable,
                          Photo,
                          $PhotosTable
                        >(
                          currentTable: table,
                          referencedTable: $$ProjectsTableReferences
                              ._photosRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$ProjectsTableReferences(
                                db,
                                table,
                                p0,
                              ).photosRefs,
                          currentColumn: 'id',
                          referencedColumn: 'project_id',
                          typedResults: items,
                        ),
                      if (quickPartsRefs)
                        await $_getPrefetchedDataByColumns<
                          Project,
                          $ProjectsTable,
                          QuickPart,
                          $QuickPartsTable
                        >(
                          currentTable: table,
                          referencedTable: $$ProjectsTableReferences
                              ._quickPartsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$ProjectsTableReferences(
                                db,
                                table,
                                p0,
                              ).quickPartsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'project_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$ProjectsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ProjectsTable,
      Project,
      $$ProjectsTableFilterComposer,
      $$ProjectsTableOrderingComposer,
      $$ProjectsTableAnnotationComposer,
      $$ProjectsTableCreateCompanionBuilder,
      $$ProjectsTableUpdateCompanionBuilder,
      (Project, $$ProjectsTableReferences),
      Project,
      PrefetchHooks Function({bool photosRefs, bool quickPartsRefs})
    >;
typedef $$PhotosTableCreateCompanionBuilder = PhotosCompanion Function({
  required String id,
  required String projectId,
  Value<String> partName,
  Value<String> remark,
  required DateTime shootTime,
  Value<double?> wgs84Lat,
  Value<double?> wgs84Lng,
  Value<String> addressText,
  Value<String> locationSource,
  Value<String> orientation,
  required String originalPath,
  Value<String> watermarkedPath,
  required String templateId,
  required String metadataJson,
  Value<bool> isImported,
  Value<bool> syncedToGallery,
  Value<int> rowid,
});
typedef $$PhotosTableUpdateCompanionBuilder = PhotosCompanion Function({
  Value<String> id,
  Value<String> projectId,
  Value<String> partName,
  Value<String> remark,
  Value<DateTime> shootTime,
  Value<double?> wgs84Lat,
  Value<double?> wgs84Lng,
  Value<String> addressText,
  Value<String> locationSource,
  Value<String> orientation,
  Value<String> originalPath,
  Value<String> watermarkedPath,
  Value<String> templateId,
  Value<String> metadataJson,
  Value<bool> isImported,
  Value<bool> syncedToGallery,
  Value<int> rowid,
});

final class $$PhotosTableReferences
    extends BaseReferences<_$AppDatabase, $PhotosTable, Photo> {
  $$PhotosTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $ProjectsTable _projectIdTable(_$AppDatabase db) =>
      db.projects.createAlias('photos__project_id__projects__id');

  $$ProjectsTableProcessedTableManager get projectId {
    final $_column = $_itemColumn<String>('project_id')!;

    final manager = $$ProjectsTableTableManager(
      $_db,
      $_db.projects,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_projectIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$PhotosTableFilterComposer
    extends Composer<_$AppDatabase, $PhotosTable> {
  $$PhotosTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get partName => $composableBuilder(
    column: $table.partName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get remark => $composableBuilder(
    column: $table.remark,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get shootTime => $composableBuilder(
    column: $table.shootTime,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get wgs84Lat => $composableBuilder(
    column: $table.wgs84Lat,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get wgs84Lng => $composableBuilder(
    column: $table.wgs84Lng,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get addressText => $composableBuilder(
    column: $table.addressText,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get locationSource => $composableBuilder(
    column: $table.locationSource,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get orientation => $composableBuilder(
    column: $table.orientation,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get originalPath => $composableBuilder(
    column: $table.originalPath,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get watermarkedPath => $composableBuilder(
    column: $table.watermarkedPath,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get templateId => $composableBuilder(
    column: $table.templateId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get metadataJson => $composableBuilder(
    column: $table.metadataJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isImported => $composableBuilder(
    column: $table.isImported,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get syncedToGallery => $composableBuilder(
    column: $table.syncedToGallery,
    builder: (column) => ColumnFilters(column),
  );

  $$ProjectsTableFilterComposer get projectId {
    final $$ProjectsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.projectId,
      referencedTable: $db.projects,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ProjectsTableFilterComposer(
            $db: $db,
            $table: $db.projects,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$PhotosTableOrderingComposer
    extends Composer<_$AppDatabase, $PhotosTable> {
  $$PhotosTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get partName => $composableBuilder(
    column: $table.partName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get remark => $composableBuilder(
    column: $table.remark,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get shootTime => $composableBuilder(
    column: $table.shootTime,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get wgs84Lat => $composableBuilder(
    column: $table.wgs84Lat,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get wgs84Lng => $composableBuilder(
    column: $table.wgs84Lng,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get addressText => $composableBuilder(
    column: $table.addressText,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get locationSource => $composableBuilder(
    column: $table.locationSource,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get orientation => $composableBuilder(
    column: $table.orientation,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get originalPath => $composableBuilder(
    column: $table.originalPath,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get watermarkedPath => $composableBuilder(
    column: $table.watermarkedPath,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get templateId => $composableBuilder(
    column: $table.templateId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get metadataJson => $composableBuilder(
    column: $table.metadataJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isImported => $composableBuilder(
    column: $table.isImported,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get syncedToGallery => $composableBuilder(
    column: $table.syncedToGallery,
    builder: (column) => ColumnOrderings(column),
  );

  $$ProjectsTableOrderingComposer get projectId {
    final $$ProjectsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.projectId,
      referencedTable: $db.projects,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ProjectsTableOrderingComposer(
            $db: $db,
            $table: $db.projects,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$PhotosTableAnnotationComposer
    extends Composer<_$AppDatabase, $PhotosTable> {
  $$PhotosTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get partName =>
      $composableBuilder(column: $table.partName, builder: (column) => column);

  GeneratedColumn<String> get remark =>
      $composableBuilder(column: $table.remark, builder: (column) => column);

  GeneratedColumn<DateTime> get shootTime =>
      $composableBuilder(column: $table.shootTime, builder: (column) => column);

  GeneratedColumn<double> get wgs84Lat =>
      $composableBuilder(column: $table.wgs84Lat, builder: (column) => column);

  GeneratedColumn<double> get wgs84Lng =>
      $composableBuilder(column: $table.wgs84Lng, builder: (column) => column);

  GeneratedColumn<String> get addressText => $composableBuilder(
    column: $table.addressText,
    builder: (column) => column,
  );

  GeneratedColumn<String> get locationSource => $composableBuilder(
    column: $table.locationSource,
    builder: (column) => column,
  );

  GeneratedColumn<String> get orientation => $composableBuilder(
    column: $table.orientation,
    builder: (column) => column,
  );

  GeneratedColumn<String> get originalPath => $composableBuilder(
    column: $table.originalPath,
    builder: (column) => column,
  );

  GeneratedColumn<String> get watermarkedPath => $composableBuilder(
    column: $table.watermarkedPath,
    builder: (column) => column,
  );

  GeneratedColumn<String> get templateId => $composableBuilder(
    column: $table.templateId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get metadataJson => $composableBuilder(
    column: $table.metadataJson,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get isImported => $composableBuilder(
    column: $table.isImported,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get syncedToGallery => $composableBuilder(
    column: $table.syncedToGallery,
    builder: (column) => column,
  );

  $$ProjectsTableAnnotationComposer get projectId {
    final $$ProjectsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.projectId,
      referencedTable: $db.projects,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ProjectsTableAnnotationComposer(
            $db: $db,
            $table: $db.projects,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$PhotosTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $PhotosTable,
          Photo,
          $$PhotosTableFilterComposer,
          $$PhotosTableOrderingComposer,
          $$PhotosTableAnnotationComposer,
          $$PhotosTableCreateCompanionBuilder,
          $$PhotosTableUpdateCompanionBuilder,
          (Photo, $$PhotosTableReferences),
          Photo,
          PrefetchHooks Function({bool projectId})
        > {
  $$PhotosTableTableManager(_$AppDatabase db, $PhotosTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PhotosTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PhotosTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PhotosTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> projectId = const Value.absent(),
                Value<String> partName = const Value.absent(),
                Value<String> remark = const Value.absent(),
                Value<DateTime> shootTime = const Value.absent(),
                Value<double?> wgs84Lat = const Value.absent(),
                Value<double?> wgs84Lng = const Value.absent(),
                Value<String> addressText = const Value.absent(),
                Value<String> locationSource = const Value.absent(),
                Value<String> orientation = const Value.absent(),
                Value<String> originalPath = const Value.absent(),
                Value<String> watermarkedPath = const Value.absent(),
                Value<String> templateId = const Value.absent(),
                Value<String> metadataJson = const Value.absent(),
                Value<bool> isImported = const Value.absent(),
                Value<bool> syncedToGallery = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PhotosCompanion(
                id: id,
                projectId: projectId,
                partName: partName,
                remark: remark,
                shootTime: shootTime,
                wgs84Lat: wgs84Lat,
                wgs84Lng: wgs84Lng,
                addressText: addressText,
                locationSource: locationSource,
                orientation: orientation,
                originalPath: originalPath,
                watermarkedPath: watermarkedPath,
                templateId: templateId,
                metadataJson: metadataJson,
                isImported: isImported,
                syncedToGallery: syncedToGallery,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String projectId,
                Value<String> partName = const Value.absent(),
                Value<String> remark = const Value.absent(),
                required DateTime shootTime,
                Value<double?> wgs84Lat = const Value.absent(),
                Value<double?> wgs84Lng = const Value.absent(),
                Value<String> addressText = const Value.absent(),
                Value<String> locationSource = const Value.absent(),
                Value<String> orientation = const Value.absent(),
                required String originalPath,
                Value<String> watermarkedPath = const Value.absent(),
                required String templateId,
                required String metadataJson,
                Value<bool> isImported = const Value.absent(),
                Value<bool> syncedToGallery = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PhotosCompanion.insert(
                id: id,
                projectId: projectId,
                partName: partName,
                remark: remark,
                shootTime: shootTime,
                wgs84Lat: wgs84Lat,
                wgs84Lng: wgs84Lng,
                addressText: addressText,
                locationSource: locationSource,
                orientation: orientation,
                originalPath: originalPath,
                watermarkedPath: watermarkedPath,
                templateId: templateId,
                metadataJson: metadataJson,
                isImported: isImported,
                syncedToGallery: syncedToGallery,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$PhotosTable, Photo>(table),
                  $$PhotosTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({projectId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (projectId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.projectId,
                        referencedTable: $$PhotosTableReferences
                            ._projectIdTable(db),
                        referencedColumn: $$PhotosTableReferences
                            ._projectIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$PhotosTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $PhotosTable,
      Photo,
      $$PhotosTableFilterComposer,
      $$PhotosTableOrderingComposer,
      $$PhotosTableAnnotationComposer,
      $$PhotosTableCreateCompanionBuilder,
      $$PhotosTableUpdateCompanionBuilder,
      (Photo, $$PhotosTableReferences),
      Photo,
      PrefetchHooks Function({bool projectId})
    >;
typedef $$TemplatesTableCreateCompanionBuilder = TemplatesCompanion Function({
  required String id,
  required String name,
  Value<int> schemaVersion,
  Value<bool> isDefault,
  Value<bool> isPreset,
  required String configJson,
  required DateTime createdAt,
  required DateTime updatedAt,
  Value<int> rowid,
});
typedef $$TemplatesTableUpdateCompanionBuilder = TemplatesCompanion Function({
  Value<String> id,
  Value<String> name,
  Value<int> schemaVersion,
  Value<bool> isDefault,
  Value<bool> isPreset,
  Value<String> configJson,
  Value<DateTime> createdAt,
  Value<DateTime> updatedAt,
  Value<int> rowid,
});

class $$TemplatesTableFilterComposer
    extends Composer<_$AppDatabase, $TemplatesTable> {
  $$TemplatesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get schemaVersion => $composableBuilder(
    column: $table.schemaVersion,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isDefault => $composableBuilder(
    column: $table.isDefault,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isPreset => $composableBuilder(
    column: $table.isPreset,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get configJson => $composableBuilder(
    column: $table.configJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$TemplatesTableOrderingComposer
    extends Composer<_$AppDatabase, $TemplatesTable> {
  $$TemplatesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get schemaVersion => $composableBuilder(
    column: $table.schemaVersion,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isDefault => $composableBuilder(
    column: $table.isDefault,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isPreset => $composableBuilder(
    column: $table.isPreset,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get configJson => $composableBuilder(
    column: $table.configJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$TemplatesTableAnnotationComposer
    extends Composer<_$AppDatabase, $TemplatesTable> {
  $$TemplatesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<int> get schemaVersion => $composableBuilder(
    column: $table.schemaVersion,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get isDefault =>
      $composableBuilder(column: $table.isDefault, builder: (column) => column);

  GeneratedColumn<bool> get isPreset =>
      $composableBuilder(column: $table.isPreset, builder: (column) => column);

  GeneratedColumn<String> get configJson => $composableBuilder(
    column: $table.configJson,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$TemplatesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $TemplatesTable,
          Template,
          $$TemplatesTableFilterComposer,
          $$TemplatesTableOrderingComposer,
          $$TemplatesTableAnnotationComposer,
          $$TemplatesTableCreateCompanionBuilder,
          $$TemplatesTableUpdateCompanionBuilder,
          (Template, BaseReferences<_$AppDatabase, $TemplatesTable, Template>),
          Template,
          PrefetchHooks Function()
        > {
  $$TemplatesTableTableManager(_$AppDatabase db, $TemplatesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$TemplatesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$TemplatesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$TemplatesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<int> schemaVersion = const Value.absent(),
                Value<bool> isDefault = const Value.absent(),
                Value<bool> isPreset = const Value.absent(),
                Value<String> configJson = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TemplatesCompanion(
                id: id,
                name: name,
                schemaVersion: schemaVersion,
                isDefault: isDefault,
                isPreset: isPreset,
                configJson: configJson,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String name,
                Value<int> schemaVersion = const Value.absent(),
                Value<bool> isDefault = const Value.absent(),
                Value<bool> isPreset = const Value.absent(),
                required String configJson,
                required DateTime createdAt,
                required DateTime updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => TemplatesCompanion.insert(
                id: id,
                name: name,
                schemaVersion: schemaVersion,
                isDefault: isDefault,
                isPreset: isPreset,
                configJson: configJson,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$TemplatesTable, Template>(table),
                  BaseReferences<_$AppDatabase, $TemplatesTable, Template>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$TemplatesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $TemplatesTable,
      Template,
      $$TemplatesTableFilterComposer,
      $$TemplatesTableOrderingComposer,
      $$TemplatesTableAnnotationComposer,
      $$TemplatesTableCreateCompanionBuilder,
      $$TemplatesTableUpdateCompanionBuilder,
      (Template, BaseReferences<_$AppDatabase, $TemplatesTable, Template>),
      Template,
      PrefetchHooks Function()
    >;
typedef $$QuickPartsTableCreateCompanionBuilder = QuickPartsCompanion Function({
  required String id,
  required String projectId,
  required String partName,
  Value<int> useCount,
  required DateTime lastUsedAt,
  Value<int> rowid,
});
typedef $$QuickPartsTableUpdateCompanionBuilder = QuickPartsCompanion Function({
  Value<String> id,
  Value<String> projectId,
  Value<String> partName,
  Value<int> useCount,
  Value<DateTime> lastUsedAt,
  Value<int> rowid,
});

final class $$QuickPartsTableReferences
    extends BaseReferences<_$AppDatabase, $QuickPartsTable, QuickPart> {
  $$QuickPartsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $ProjectsTable _projectIdTable(_$AppDatabase db) =>
      db.projects.createAlias('quick_parts__project_id__projects__id');

  $$ProjectsTableProcessedTableManager get projectId {
    final $_column = $_itemColumn<String>('project_id')!;

    final manager = $$ProjectsTableTableManager(
      $_db,
      $_db.projects,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_projectIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$QuickPartsTableFilterComposer
    extends Composer<_$AppDatabase, $QuickPartsTable> {
  $$QuickPartsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get partName => $composableBuilder(
    column: $table.partName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get useCount => $composableBuilder(
    column: $table.useCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get lastUsedAt => $composableBuilder(
    column: $table.lastUsedAt,
    builder: (column) => ColumnFilters(column),
  );

  $$ProjectsTableFilterComposer get projectId {
    final $$ProjectsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.projectId,
      referencedTable: $db.projects,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ProjectsTableFilterComposer(
            $db: $db,
            $table: $db.projects,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$QuickPartsTableOrderingComposer
    extends Composer<_$AppDatabase, $QuickPartsTable> {
  $$QuickPartsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get partName => $composableBuilder(
    column: $table.partName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get useCount => $composableBuilder(
    column: $table.useCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get lastUsedAt => $composableBuilder(
    column: $table.lastUsedAt,
    builder: (column) => ColumnOrderings(column),
  );

  $$ProjectsTableOrderingComposer get projectId {
    final $$ProjectsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.projectId,
      referencedTable: $db.projects,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ProjectsTableOrderingComposer(
            $db: $db,
            $table: $db.projects,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$QuickPartsTableAnnotationComposer
    extends Composer<_$AppDatabase, $QuickPartsTable> {
  $$QuickPartsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get partName =>
      $composableBuilder(column: $table.partName, builder: (column) => column);

  GeneratedColumn<int> get useCount =>
      $composableBuilder(column: $table.useCount, builder: (column) => column);

  GeneratedColumn<DateTime> get lastUsedAt => $composableBuilder(
    column: $table.lastUsedAt,
    builder: (column) => column,
  );

  $$ProjectsTableAnnotationComposer get projectId {
    final $$ProjectsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.projectId,
      referencedTable: $db.projects,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ProjectsTableAnnotationComposer(
            $db: $db,
            $table: $db.projects,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$QuickPartsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $QuickPartsTable,
          QuickPart,
          $$QuickPartsTableFilterComposer,
          $$QuickPartsTableOrderingComposer,
          $$QuickPartsTableAnnotationComposer,
          $$QuickPartsTableCreateCompanionBuilder,
          $$QuickPartsTableUpdateCompanionBuilder,
          (QuickPart, $$QuickPartsTableReferences),
          QuickPart,
          PrefetchHooks Function({bool projectId})
        > {
  $$QuickPartsTableTableManager(_$AppDatabase db, $QuickPartsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$QuickPartsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$QuickPartsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$QuickPartsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> projectId = const Value.absent(),
                Value<String> partName = const Value.absent(),
                Value<int> useCount = const Value.absent(),
                Value<DateTime> lastUsedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => QuickPartsCompanion(
                id: id,
                projectId: projectId,
                partName: partName,
                useCount: useCount,
                lastUsedAt: lastUsedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String projectId,
                required String partName,
                Value<int> useCount = const Value.absent(),
                required DateTime lastUsedAt,
                Value<int> rowid = const Value.absent(),
              }) => QuickPartsCompanion.insert(
                id: id,
                projectId: projectId,
                partName: partName,
                useCount: useCount,
                lastUsedAt: lastUsedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$QuickPartsTable, QuickPart>(table),
                  $$QuickPartsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({projectId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (projectId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.projectId,
                        referencedTable: $$QuickPartsTableReferences
                            ._projectIdTable(db),
                        referencedColumn: $$QuickPartsTableReferences
                            ._projectIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$QuickPartsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $QuickPartsTable,
      QuickPart,
      $$QuickPartsTableFilterComposer,
      $$QuickPartsTableOrderingComposer,
      $$QuickPartsTableAnnotationComposer,
      $$QuickPartsTableCreateCompanionBuilder,
      $$QuickPartsTableUpdateCompanionBuilder,
      (QuickPart, $$QuickPartsTableReferences),
      QuickPart,
      PrefetchHooks Function({bool projectId})
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$ProjectsTableTableManager get projects =>
      $$ProjectsTableTableManager(_db, _db.projects);
  $$PhotosTableTableManager get photos =>
      $$PhotosTableTableManager(_db, _db.photos);
  $$TemplatesTableTableManager get templates =>
      $$TemplatesTableTableManager(_db, _db.templates);
  $$QuickPartsTableTableManager get quickParts =>
      $$QuickPartsTableTableManager(_db, _db.quickParts);
}
