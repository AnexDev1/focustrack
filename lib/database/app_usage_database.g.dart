// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_usage_database.dart';

// ignore_for_file: type=lint
class $AppUsageSessionsTable extends AppUsageSessions
    with TableInfo<$AppUsageSessionsTable, AppUsageSession> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AppUsageSessionsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _appNameMeta = const VerificationMeta(
    'appName',
  );
  @override
  late final GeneratedColumn<String> appName = GeneratedColumn<String>(
    'app_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _windowTitleMeta = const VerificationMeta(
    'windowTitle',
  );
  @override
  late final GeneratedColumn<String> windowTitle = GeneratedColumn<String>(
    'window_title',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _startTimeMeta = const VerificationMeta(
    'startTime',
  );
  @override
  late final GeneratedColumn<DateTime> startTime = GeneratedColumn<DateTime>(
    'start_time',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _endTimeMeta = const VerificationMeta(
    'endTime',
  );
  @override
  late final GeneratedColumn<DateTime> endTime = GeneratedColumn<DateTime>(
    'end_time',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _durationMsMeta = const VerificationMeta(
    'durationMs',
  );
  @override
  late final GeneratedColumn<int> durationMs = GeneratedColumn<int>(
    'duration_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _idleTimeMsMeta = const VerificationMeta(
    'idleTimeMs',
  );
  @override
  late final GeneratedColumn<int> idleTimeMs = GeneratedColumn<int>(
    'idle_time_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _isActiveMeta = const VerificationMeta(
    'isActive',
  );
  @override
  late final GeneratedColumn<bool> isActive = GeneratedColumn<bool>(
    'is_active',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_active" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _sourceMeta = const VerificationMeta('source');
  @override
  late final GeneratedColumn<String> source = GeneratedColumn<String>(
    'source',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('desktop'),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    appName,
    windowTitle,
    startTime,
    endTime,
    durationMs,
    idleTimeMs,
    isActive,
    source,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'app_usage_sessions';
  @override
  VerificationContext validateIntegrity(
    Insertable<AppUsageSession> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('app_name')) {
      context.handle(
        _appNameMeta,
        appName.isAcceptableOrUnknown(data['app_name']!, _appNameMeta),
      );
    } else if (isInserting) {
      context.missing(_appNameMeta);
    }
    if (data.containsKey('window_title')) {
      context.handle(
        _windowTitleMeta,
        windowTitle.isAcceptableOrUnknown(
          data['window_title']!,
          _windowTitleMeta,
        ),
      );
    }
    if (data.containsKey('start_time')) {
      context.handle(
        _startTimeMeta,
        startTime.isAcceptableOrUnknown(data['start_time']!, _startTimeMeta),
      );
    } else if (isInserting) {
      context.missing(_startTimeMeta);
    }
    if (data.containsKey('end_time')) {
      context.handle(
        _endTimeMeta,
        endTime.isAcceptableOrUnknown(data['end_time']!, _endTimeMeta),
      );
    }
    if (data.containsKey('duration_ms')) {
      context.handle(
        _durationMsMeta,
        durationMs.isAcceptableOrUnknown(data['duration_ms']!, _durationMsMeta),
      );
    } else if (isInserting) {
      context.missing(_durationMsMeta);
    }
    if (data.containsKey('idle_time_ms')) {
      context.handle(
        _idleTimeMsMeta,
        idleTimeMs.isAcceptableOrUnknown(
          data['idle_time_ms']!,
          _idleTimeMsMeta,
        ),
      );
    }
    if (data.containsKey('is_active')) {
      context.handle(
        _isActiveMeta,
        isActive.isAcceptableOrUnknown(data['is_active']!, _isActiveMeta),
      );
    }
    if (data.containsKey('source')) {
      context.handle(
        _sourceMeta,
        source.isAcceptableOrUnknown(data['source']!, _sourceMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  AppUsageSession map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AppUsageSession(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      appName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}app_name'],
      )!,
      windowTitle: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}window_title'],
      ),
      startTime: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}start_time'],
      )!,
      endTime: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}end_time'],
      ),
      durationMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}duration_ms'],
      )!,
      idleTimeMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}idle_time_ms'],
      )!,
      isActive: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_active'],
      )!,
      source: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source'],
      )!,
    );
  }

  @override
  $AppUsageSessionsTable createAlias(String alias) {
    return $AppUsageSessionsTable(attachedDatabase, alias);
  }
}

class AppUsageSession extends DataClass implements Insertable<AppUsageSession> {
  final int id;
  final String appName;
  final String? windowTitle;
  final DateTime startTime;
  final DateTime? endTime;
  final int durationMs;
  final int idleTimeMs;
  final bool isActive;
  final String source;
  const AppUsageSession({
    required this.id,
    required this.appName,
    this.windowTitle,
    required this.startTime,
    this.endTime,
    required this.durationMs,
    required this.idleTimeMs,
    required this.isActive,
    required this.source,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['app_name'] = Variable<String>(appName);
    if (!nullToAbsent || windowTitle != null) {
      map['window_title'] = Variable<String>(windowTitle);
    }
    map['start_time'] = Variable<DateTime>(startTime);
    if (!nullToAbsent || endTime != null) {
      map['end_time'] = Variable<DateTime>(endTime);
    }
    map['duration_ms'] = Variable<int>(durationMs);
    map['idle_time_ms'] = Variable<int>(idleTimeMs);
    map['is_active'] = Variable<bool>(isActive);
    map['source'] = Variable<String>(source);
    return map;
  }

  AppUsageSessionsCompanion toCompanion(bool nullToAbsent) {
    return AppUsageSessionsCompanion(
      id: Value(id),
      appName: Value(appName),
      windowTitle: windowTitle == null && nullToAbsent
          ? const Value.absent()
          : Value(windowTitle),
      startTime: Value(startTime),
      endTime: endTime == null && nullToAbsent
          ? const Value.absent()
          : Value(endTime),
      durationMs: Value(durationMs),
      idleTimeMs: Value(idleTimeMs),
      isActive: Value(isActive),
      source: Value(source),
    );
  }

  factory AppUsageSession.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AppUsageSession(
      id: serializer.fromJson<int>(json['id']),
      appName: serializer.fromJson<String>(json['appName']),
      windowTitle: serializer.fromJson<String?>(json['windowTitle']),
      startTime: serializer.fromJson<DateTime>(json['startTime']),
      endTime: serializer.fromJson<DateTime?>(json['endTime']),
      durationMs: serializer.fromJson<int>(json['durationMs']),
      idleTimeMs: serializer.fromJson<int>(json['idleTimeMs']),
      isActive: serializer.fromJson<bool>(json['isActive']),
      source: serializer.fromJson<String>(json['source']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'appName': serializer.toJson<String>(appName),
      'windowTitle': serializer.toJson<String?>(windowTitle),
      'startTime': serializer.toJson<DateTime>(startTime),
      'endTime': serializer.toJson<DateTime?>(endTime),
      'durationMs': serializer.toJson<int>(durationMs),
      'idleTimeMs': serializer.toJson<int>(idleTimeMs),
      'isActive': serializer.toJson<bool>(isActive),
      'source': serializer.toJson<String>(source),
    };
  }

  AppUsageSession copyWith({
    int? id,
    String? appName,
    Value<String?> windowTitle = const Value.absent(),
    DateTime? startTime,
    Value<DateTime?> endTime = const Value.absent(),
    int? durationMs,
    int? idleTimeMs,
    bool? isActive,
    String? source,
  }) => AppUsageSession(
    id: id ?? this.id,
    appName: appName ?? this.appName,
    windowTitle: windowTitle.present ? windowTitle.value : this.windowTitle,
    startTime: startTime ?? this.startTime,
    endTime: endTime.present ? endTime.value : this.endTime,
    durationMs: durationMs ?? this.durationMs,
    idleTimeMs: idleTimeMs ?? this.idleTimeMs,
    isActive: isActive ?? this.isActive,
    source: source ?? this.source,
  );
  AppUsageSession copyWithCompanion(AppUsageSessionsCompanion data) {
    return AppUsageSession(
      id: data.id.present ? data.id.value : this.id,
      appName: data.appName.present ? data.appName.value : this.appName,
      windowTitle: data.windowTitle.present
          ? data.windowTitle.value
          : this.windowTitle,
      startTime: data.startTime.present ? data.startTime.value : this.startTime,
      endTime: data.endTime.present ? data.endTime.value : this.endTime,
      durationMs: data.durationMs.present
          ? data.durationMs.value
          : this.durationMs,
      idleTimeMs: data.idleTimeMs.present
          ? data.idleTimeMs.value
          : this.idleTimeMs,
      isActive: data.isActive.present ? data.isActive.value : this.isActive,
      source: data.source.present ? data.source.value : this.source,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AppUsageSession(')
          ..write('id: $id, ')
          ..write('appName: $appName, ')
          ..write('windowTitle: $windowTitle, ')
          ..write('startTime: $startTime, ')
          ..write('endTime: $endTime, ')
          ..write('durationMs: $durationMs, ')
          ..write('idleTimeMs: $idleTimeMs, ')
          ..write('isActive: $isActive, ')
          ..write('source: $source')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    appName,
    windowTitle,
    startTime,
    endTime,
    durationMs,
    idleTimeMs,
    isActive,
    source,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AppUsageSession &&
          other.id == this.id &&
          other.appName == this.appName &&
          other.windowTitle == this.windowTitle &&
          other.startTime == this.startTime &&
          other.endTime == this.endTime &&
          other.durationMs == this.durationMs &&
          other.idleTimeMs == this.idleTimeMs &&
          other.isActive == this.isActive &&
          other.source == this.source);
}

class AppUsageSessionsCompanion extends UpdateCompanion<AppUsageSession> {
  final Value<int> id;
  final Value<String> appName;
  final Value<String?> windowTitle;
  final Value<DateTime> startTime;
  final Value<DateTime?> endTime;
  final Value<int> durationMs;
  final Value<int> idleTimeMs;
  final Value<bool> isActive;
  final Value<String> source;
  const AppUsageSessionsCompanion({
    this.id = const Value.absent(),
    this.appName = const Value.absent(),
    this.windowTitle = const Value.absent(),
    this.startTime = const Value.absent(),
    this.endTime = const Value.absent(),
    this.durationMs = const Value.absent(),
    this.idleTimeMs = const Value.absent(),
    this.isActive = const Value.absent(),
    this.source = const Value.absent(),
  });
  AppUsageSessionsCompanion.insert({
    this.id = const Value.absent(),
    required String appName,
    this.windowTitle = const Value.absent(),
    required DateTime startTime,
    this.endTime = const Value.absent(),
    required int durationMs,
    this.idleTimeMs = const Value.absent(),
    this.isActive = const Value.absent(),
    this.source = const Value.absent(),
  }) : appName = Value(appName),
       startTime = Value(startTime),
       durationMs = Value(durationMs);
  static Insertable<AppUsageSession> custom({
    Expression<int>? id,
    Expression<String>? appName,
    Expression<String>? windowTitle,
    Expression<DateTime>? startTime,
    Expression<DateTime>? endTime,
    Expression<int>? durationMs,
    Expression<int>? idleTimeMs,
    Expression<bool>? isActive,
    Expression<String>? source,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (appName != null) 'app_name': appName,
      if (windowTitle != null) 'window_title': windowTitle,
      if (startTime != null) 'start_time': startTime,
      if (endTime != null) 'end_time': endTime,
      if (durationMs != null) 'duration_ms': durationMs,
      if (idleTimeMs != null) 'idle_time_ms': idleTimeMs,
      if (isActive != null) 'is_active': isActive,
      if (source != null) 'source': source,
    });
  }

  AppUsageSessionsCompanion copyWith({
    Value<int>? id,
    Value<String>? appName,
    Value<String?>? windowTitle,
    Value<DateTime>? startTime,
    Value<DateTime?>? endTime,
    Value<int>? durationMs,
    Value<int>? idleTimeMs,
    Value<bool>? isActive,
    Value<String>? source,
  }) {
    return AppUsageSessionsCompanion(
      id: id ?? this.id,
      appName: appName ?? this.appName,
      windowTitle: windowTitle ?? this.windowTitle,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      durationMs: durationMs ?? this.durationMs,
      idleTimeMs: idleTimeMs ?? this.idleTimeMs,
      isActive: isActive ?? this.isActive,
      source: source ?? this.source,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (appName.present) {
      map['app_name'] = Variable<String>(appName.value);
    }
    if (windowTitle.present) {
      map['window_title'] = Variable<String>(windowTitle.value);
    }
    if (startTime.present) {
      map['start_time'] = Variable<DateTime>(startTime.value);
    }
    if (endTime.present) {
      map['end_time'] = Variable<DateTime>(endTime.value);
    }
    if (durationMs.present) {
      map['duration_ms'] = Variable<int>(durationMs.value);
    }
    if (idleTimeMs.present) {
      map['idle_time_ms'] = Variable<int>(idleTimeMs.value);
    }
    if (isActive.present) {
      map['is_active'] = Variable<bool>(isActive.value);
    }
    if (source.present) {
      map['source'] = Variable<String>(source.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AppUsageSessionsCompanion(')
          ..write('id: $id, ')
          ..write('appName: $appName, ')
          ..write('windowTitle: $windowTitle, ')
          ..write('startTime: $startTime, ')
          ..write('endTime: $endTime, ')
          ..write('durationMs: $durationMs, ')
          ..write('idleTimeMs: $idleTimeMs, ')
          ..write('isActive: $isActive, ')
          ..write('source: $source')
          ..write(')'))
        .toString();
  }
}

class $HealthDaysTable extends HealthDays
    with TableInfo<$HealthDaysTable, HealthDayRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $HealthDaysTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _dayMeta = const VerificationMeta('day');
  @override
  late final GeneratedColumn<DateTime> day = GeneratedColumn<DateTime>(
    'day',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _dataMeta = const VerificationMeta('data');
  @override
  late final GeneratedColumn<String> data = GeneratedColumn<String>(
    'data',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [day, data];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'health_days';
  @override
  VerificationContext validateIntegrity(
    Insertable<HealthDayRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('day')) {
      context.handle(
        _dayMeta,
        day.isAcceptableOrUnknown(data['day']!, _dayMeta),
      );
    } else if (isInserting) {
      context.missing(_dayMeta);
    }
    if (data.containsKey('data')) {
      context.handle(
        _dataMeta,
        this.data.isAcceptableOrUnknown(data['data']!, _dataMeta),
      );
    } else if (isInserting) {
      context.missing(_dataMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {day};
  @override
  HealthDayRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return HealthDayRow(
      day: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}day'],
      )!,
      data: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}data'],
      )!,
    );
  }

  @override
  $HealthDaysTable createAlias(String alias) {
    return $HealthDaysTable(attachedDatabase, alias);
  }
}

class HealthDayRow extends DataClass implements Insertable<HealthDayRow> {
  /// Midnight, in the phone's time zone.
  final DateTime day;
  final String data;
  const HealthDayRow({required this.day, required this.data});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['day'] = Variable<DateTime>(day);
    map['data'] = Variable<String>(data);
    return map;
  }

  HealthDaysCompanion toCompanion(bool nullToAbsent) {
    return HealthDaysCompanion(day: Value(day), data: Value(data));
  }

  factory HealthDayRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return HealthDayRow(
      day: serializer.fromJson<DateTime>(json['day']),
      data: serializer.fromJson<String>(json['data']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'day': serializer.toJson<DateTime>(day),
      'data': serializer.toJson<String>(data),
    };
  }

  HealthDayRow copyWith({DateTime? day, String? data}) =>
      HealthDayRow(day: day ?? this.day, data: data ?? this.data);
  HealthDayRow copyWithCompanion(HealthDaysCompanion data) {
    return HealthDayRow(
      day: data.day.present ? data.day.value : this.day,
      data: data.data.present ? data.data.value : this.data,
    );
  }

  @override
  String toString() {
    return (StringBuffer('HealthDayRow(')
          ..write('day: $day, ')
          ..write('data: $data')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(day, data);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is HealthDayRow &&
          other.day == this.day &&
          other.data == this.data);
}

class HealthDaysCompanion extends UpdateCompanion<HealthDayRow> {
  final Value<DateTime> day;
  final Value<String> data;
  final Value<int> rowid;
  const HealthDaysCompanion({
    this.day = const Value.absent(),
    this.data = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  HealthDaysCompanion.insert({
    required DateTime day,
    required String data,
    this.rowid = const Value.absent(),
  }) : day = Value(day),
       data = Value(data);
  static Insertable<HealthDayRow> custom({
    Expression<DateTime>? day,
    Expression<String>? data,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (day != null) 'day': day,
      if (data != null) 'data': data,
      if (rowid != null) 'rowid': rowid,
    });
  }

  HealthDaysCompanion copyWith({
    Value<DateTime>? day,
    Value<String>? data,
    Value<int>? rowid,
  }) {
    return HealthDaysCompanion(
      day: day ?? this.day,
      data: data ?? this.data,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (day.present) {
      map['day'] = Variable<DateTime>(day.value);
    }
    if (data.present) {
      map['data'] = Variable<String>(data.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('HealthDaysCompanion(')
          ..write('day: $day, ')
          ..write('data: $data, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppUsageDatabase extends GeneratedDatabase {
  _$AppUsageDatabase(QueryExecutor e) : super(e);
  $AppUsageDatabaseManager get managers => $AppUsageDatabaseManager(this);
  late final $AppUsageSessionsTable appUsageSessions = $AppUsageSessionsTable(
    this,
  );
  late final $HealthDaysTable healthDays = $HealthDaysTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    appUsageSessions,
    healthDays,
  ];
}

typedef $$AppUsageSessionsTableCreateCompanionBuilder =
    AppUsageSessionsCompanion Function({
      Value<int> id,
      required String appName,
      Value<String?> windowTitle,
      required DateTime startTime,
      Value<DateTime?> endTime,
      required int durationMs,
      Value<int> idleTimeMs,
      Value<bool> isActive,
      Value<String> source,
    });
typedef $$AppUsageSessionsTableUpdateCompanionBuilder =
    AppUsageSessionsCompanion Function({
      Value<int> id,
      Value<String> appName,
      Value<String?> windowTitle,
      Value<DateTime> startTime,
      Value<DateTime?> endTime,
      Value<int> durationMs,
      Value<int> idleTimeMs,
      Value<bool> isActive,
      Value<String> source,
    });

class $$AppUsageSessionsTableFilterComposer
    extends Composer<_$AppUsageDatabase, $AppUsageSessionsTable> {
  $$AppUsageSessionsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get appName => $composableBuilder(
    column: $table.appName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get windowTitle => $composableBuilder(
    column: $table.windowTitle,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get startTime => $composableBuilder(
    column: $table.startTime,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get endTime => $composableBuilder(
    column: $table.endTime,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get durationMs => $composableBuilder(
    column: $table.durationMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get idleTimeMs => $composableBuilder(
    column: $table.idleTimeMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isActive => $composableBuilder(
    column: $table.isActive,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnFilters(column),
  );
}

class $$AppUsageSessionsTableOrderingComposer
    extends Composer<_$AppUsageDatabase, $AppUsageSessionsTable> {
  $$AppUsageSessionsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get appName => $composableBuilder(
    column: $table.appName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get windowTitle => $composableBuilder(
    column: $table.windowTitle,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get startTime => $composableBuilder(
    column: $table.startTime,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get endTime => $composableBuilder(
    column: $table.endTime,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get durationMs => $composableBuilder(
    column: $table.durationMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get idleTimeMs => $composableBuilder(
    column: $table.idleTimeMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isActive => $composableBuilder(
    column: $table.isActive,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AppUsageSessionsTableAnnotationComposer
    extends Composer<_$AppUsageDatabase, $AppUsageSessionsTable> {
  $$AppUsageSessionsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get appName =>
      $composableBuilder(column: $table.appName, builder: (column) => column);

  GeneratedColumn<String> get windowTitle => $composableBuilder(
    column: $table.windowTitle,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get startTime =>
      $composableBuilder(column: $table.startTime, builder: (column) => column);

  GeneratedColumn<DateTime> get endTime =>
      $composableBuilder(column: $table.endTime, builder: (column) => column);

  GeneratedColumn<int> get durationMs => $composableBuilder(
    column: $table.durationMs,
    builder: (column) => column,
  );

  GeneratedColumn<int> get idleTimeMs => $composableBuilder(
    column: $table.idleTimeMs,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get isActive =>
      $composableBuilder(column: $table.isActive, builder: (column) => column);

  GeneratedColumn<String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => column);
}

class $$AppUsageSessionsTableTableManager
    extends
        RootTableManager<
          _$AppUsageDatabase,
          $AppUsageSessionsTable,
          AppUsageSession,
          $$AppUsageSessionsTableFilterComposer,
          $$AppUsageSessionsTableOrderingComposer,
          $$AppUsageSessionsTableAnnotationComposer,
          $$AppUsageSessionsTableCreateCompanionBuilder,
          $$AppUsageSessionsTableUpdateCompanionBuilder,
          (
            AppUsageSession,
            BaseReferences<
              _$AppUsageDatabase,
              $AppUsageSessionsTable,
              AppUsageSession
            >,
          ),
          AppUsageSession,
          PrefetchHooks Function()
        > {
  $$AppUsageSessionsTableTableManager(
    _$AppUsageDatabase db,
    $AppUsageSessionsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AppUsageSessionsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AppUsageSessionsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AppUsageSessionsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> appName = const Value.absent(),
                Value<String?> windowTitle = const Value.absent(),
                Value<DateTime> startTime = const Value.absent(),
                Value<DateTime?> endTime = const Value.absent(),
                Value<int> durationMs = const Value.absent(),
                Value<int> idleTimeMs = const Value.absent(),
                Value<bool> isActive = const Value.absent(),
                Value<String> source = const Value.absent(),
              }) => AppUsageSessionsCompanion(
                id: id,
                appName: appName,
                windowTitle: windowTitle,
                startTime: startTime,
                endTime: endTime,
                durationMs: durationMs,
                idleTimeMs: idleTimeMs,
                isActive: isActive,
                source: source,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String appName,
                Value<String?> windowTitle = const Value.absent(),
                required DateTime startTime,
                Value<DateTime?> endTime = const Value.absent(),
                required int durationMs,
                Value<int> idleTimeMs = const Value.absent(),
                Value<bool> isActive = const Value.absent(),
                Value<String> source = const Value.absent(),
              }) => AppUsageSessionsCompanion.insert(
                id: id,
                appName: appName,
                windowTitle: windowTitle,
                startTime: startTime,
                endTime: endTime,
                durationMs: durationMs,
                idleTimeMs: idleTimeMs,
                isActive: isActive,
                source: source,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$AppUsageSessionsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppUsageDatabase,
      $AppUsageSessionsTable,
      AppUsageSession,
      $$AppUsageSessionsTableFilterComposer,
      $$AppUsageSessionsTableOrderingComposer,
      $$AppUsageSessionsTableAnnotationComposer,
      $$AppUsageSessionsTableCreateCompanionBuilder,
      $$AppUsageSessionsTableUpdateCompanionBuilder,
      (
        AppUsageSession,
        BaseReferences<
          _$AppUsageDatabase,
          $AppUsageSessionsTable,
          AppUsageSession
        >,
      ),
      AppUsageSession,
      PrefetchHooks Function()
    >;
typedef $$HealthDaysTableCreateCompanionBuilder =
    HealthDaysCompanion Function({
      required DateTime day,
      required String data,
      Value<int> rowid,
    });
typedef $$HealthDaysTableUpdateCompanionBuilder =
    HealthDaysCompanion Function({
      Value<DateTime> day,
      Value<String> data,
      Value<int> rowid,
    });

class $$HealthDaysTableFilterComposer
    extends Composer<_$AppUsageDatabase, $HealthDaysTable> {
  $$HealthDaysTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<DateTime> get day => $composableBuilder(
    column: $table.day,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get data => $composableBuilder(
    column: $table.data,
    builder: (column) => ColumnFilters(column),
  );
}

class $$HealthDaysTableOrderingComposer
    extends Composer<_$AppUsageDatabase, $HealthDaysTable> {
  $$HealthDaysTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<DateTime> get day => $composableBuilder(
    column: $table.day,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get data => $composableBuilder(
    column: $table.data,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$HealthDaysTableAnnotationComposer
    extends Composer<_$AppUsageDatabase, $HealthDaysTable> {
  $$HealthDaysTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<DateTime> get day =>
      $composableBuilder(column: $table.day, builder: (column) => column);

  GeneratedColumn<String> get data =>
      $composableBuilder(column: $table.data, builder: (column) => column);
}

class $$HealthDaysTableTableManager
    extends
        RootTableManager<
          _$AppUsageDatabase,
          $HealthDaysTable,
          HealthDayRow,
          $$HealthDaysTableFilterComposer,
          $$HealthDaysTableOrderingComposer,
          $$HealthDaysTableAnnotationComposer,
          $$HealthDaysTableCreateCompanionBuilder,
          $$HealthDaysTableUpdateCompanionBuilder,
          (
            HealthDayRow,
            BaseReferences<_$AppUsageDatabase, $HealthDaysTable, HealthDayRow>,
          ),
          HealthDayRow,
          PrefetchHooks Function()
        > {
  $$HealthDaysTableTableManager(_$AppUsageDatabase db, $HealthDaysTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$HealthDaysTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$HealthDaysTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$HealthDaysTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<DateTime> day = const Value.absent(),
                Value<String> data = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => HealthDaysCompanion(day: day, data: data, rowid: rowid),
          createCompanionCallback:
              ({
                required DateTime day,
                required String data,
                Value<int> rowid = const Value.absent(),
              }) => HealthDaysCompanion.insert(
                day: day,
                data: data,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$HealthDaysTableProcessedTableManager =
    ProcessedTableManager<
      _$AppUsageDatabase,
      $HealthDaysTable,
      HealthDayRow,
      $$HealthDaysTableFilterComposer,
      $$HealthDaysTableOrderingComposer,
      $$HealthDaysTableAnnotationComposer,
      $$HealthDaysTableCreateCompanionBuilder,
      $$HealthDaysTableUpdateCompanionBuilder,
      (
        HealthDayRow,
        BaseReferences<_$AppUsageDatabase, $HealthDaysTable, HealthDayRow>,
      ),
      HealthDayRow,
      PrefetchHooks Function()
    >;

class $AppUsageDatabaseManager {
  final _$AppUsageDatabase _db;
  $AppUsageDatabaseManager(this._db);
  $$AppUsageSessionsTableTableManager get appUsageSessions =>
      $$AppUsageSessionsTableTableManager(_db, _db.appUsageSessions);
  $$HealthDaysTableTableManager get healthDays =>
      $$HealthDaysTableTableManager(_db, _db.healthDays);
}
