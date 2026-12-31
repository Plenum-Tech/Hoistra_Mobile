import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';

part 'db.g.dart';

/// What the server sent: one line for each record. [mark] is the server's own sign of this version.
@DataClassName('RecRow')
class Records extends Table {
  TextColumn get kind => text()();
  TextColumn get id => text()();
  TextColumn get mark => text().withDefault(const Constant(''))();
  TextColumn get data => text()();
  @override
  Set<Column> get primaryKey => {kind, id};
}

/// What this person did and the server has not confirmed yet, in the order it happened.
@DataClassName('ActRow')
class Outbox extends Table {
  IntColumn get n => integer().autoIncrement()();
  TextColumn get id => text().unique()();
  TextColumn get kind => text()();

  /// The moment of the press, by this phone's clock. The server compares clocks when it arrives.
  TextColumn get at => text()();
  TextColumn get data => text()();

  /// wait: not sent. done: the server has it, and the next update from the server replaces it. refused: needs a look.
  TextColumn get state => text().withDefault(const Constant('wait'))();
  TextColumn get said => text().withDefault(const Constant(''))();
  TextColumn get facts => text().withDefault(const Constant(''))();
}

/// Photos, voice and papers made on this phone, and copies of others that were opened.
@DataClassName('FileRow')
class Files extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get path => text()();
  IntColumn get bytes => integer().withDefault(const Constant(0))();

  /// wait: not sent. sent: the server has it. copy: came from the server. kept: the person asked to keep it here.
  TextColumn get state => text()();
  TextColumn get said => text().withDefault(const Constant(''))();
  TextColumn get at => text()();
  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('KvRow')
class Kv extends Table {
  TextColumn get k => text()();
  TextColumn get v => text()();
  @override
  Set<Column> get primaryKey => {k};
}

@DriftDatabase(tables: [Records, Outbox, Files, Kv])
class Db extends _$Db {
  Db(super.e);

  /// One file for each person on a shared phone, locked with that person's own key.
  factory Db.open(File file, String key) => Db(
    NativeDatabase.createInBackground(
      file,
      setup: (raw) {
        raw.execute("PRAGMA key = '${key.replaceAll("'", "''")}'");
        raw.execute('SELECT count(*) FROM sqlite_master'); // fails here, not later, when the key is wrong
        raw.execute('PRAGMA journal_mode = WAL');
      },
    ),
  );

  factory Db.memory() => Db(NativeDatabase.memory());

  @override
  int get schemaVersion => 1;

  Future<String?> get(String k) async => (await (select(kv)..where((t) => t.k.equals(k))).getSingleOrNull())?.v;
  Future<void> put(String k, String v) => into(kv).insertOnConflictUpdate(KvRow(k: k, v: v));
}
