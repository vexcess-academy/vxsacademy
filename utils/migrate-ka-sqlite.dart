import 'dart:io';

import 'package:mongo_dart/mongo_dart.dart';
import 'package:sqlite3/sqlite3.dart';

import '../backend/lib/ka-program.dart';
import '../secrets/secrets.dart';

const String _collectionKaUsers = "ka_users";
const String _collectionKaPrograms = "ka_programs";

void printUsage() {
    print("""
Usage: dart run utils/migrate-ka-sqlite.dart [options]

Options:
  --sqlite <path>     SQLite archive path (default: ./database.sqlite)
  --batch-size <n>    Programs per batch (default: 500)
  --help              Show this help
""");
}

Map<String, Object?> _sqliteRowToMap(ResultSet result, Row row) {
    final map = <String, Object?>{};
    for (var i = 0; i < result.columnNames.length; i++) {
        map[result.columnNames[i]] = row.columnAt(i);
    }
    return map;
}

Future<Db> _connectMongo() async {
    final Db db;
    if (secrets.MONGO_PASSWORD != null) {
        db = Db(
            "mongodb://vxsacademyuser:${secrets.MONGO_PASSWORD}@${secrets.MONGO_IP}:${secrets.MONGO_PORT}/vxsacademy?authSource=vxsacademy",
        );
    } else {
        print("WARNING: MongoDB is running without authentication");
        db = Db("mongodb://${secrets.MONGO_IP}:${secrets.MONGO_PORT}/vxsacademy");
    }
    await db.open();
    return db;
}

Future<void> _ensureKaIndexes(Db db) async {
    await db.collection(_collectionKaUsers).createIndex(keys: {"id": 1}, unique: true);
    await db.collection(_collectionKaPrograms).createIndex(keys: {"id": 1}, unique: true);
    await db.collection(_collectionKaPrograms).createIndex(keys: {"author.id": 1});
}

Future<void> _migrateKaUsers(Database sqlite, Db db) async {
    final collection = db.collection(_collectionKaUsers);

    final authorRows = sqlite.select("""
        SELECT author__id, author__nick, author__name, author__profile_access
        FROM programs
        WHERE author__id IS NOT NULL AND author__id != ''
        GROUP BY author__id
    """);

    var upserted = 0;
    for (final row in authorRows) {
        final map = _sqliteRowToMap(authorRows, row);
        final id = map["author__id"]?.toString() ?? "";
        if (id.isEmpty) continue;
        final userDoc = {
            "id": id,
            "nickname": map["author__nick"]?.toString() ?? "",
            "username": map["author__name"]?.toString() ?? "",
            "profileAccess": map["author__profile_access"]?.toString() ?? "",
        };
        await collection.replaceOne({"id": id}, userDoc, upsert: true);
        upserted++;
    }

    print("ka_users: upserted $upserted authors from programs");
}

Future<void> _migrateKaPrograms(Database sqlite, Db db, int batchSize) async {
    final collection = db.collection(_collectionKaPrograms);
    final countResult = sqlite.select("SELECT COUNT(*) AS c FROM programs");
    final total = (countResult.first.columnAt(0) as num).toInt();
    print("ka_programs: importing $total programs...");

    var offset = 0;
    var imported = 0;

    while (offset < total) {
        final rows = sqlite.select(
            """
            SELECT id, title, type, code, folds, thumbnail, votes, spinoffs,
                   created, updated, width, height, origin_scratchpad,
                   author__id, author__nick, author__name, author__profile_access
            FROM programs
            ORDER BY rowid
            LIMIT ? OFFSET ?
            """,
            [batchSize, offset],
        );

        if (rows.isEmpty) break;

        for (final row in rows) {
            final doc = kaProgramFromSqliteRow(_sqliteRowToMap(rows, row));
            await collection.replaceOne({"id": doc["id"]}, doc, upsert: true);
        }

        imported += rows.length;
        offset += rows.length;
        print("ka_programs: $imported / $total");
    }

    print("ka_programs: done ($imported documents)");
}

Future<void> _runMigration(String sqlitePath, int batchSize) async {
    final sqlite = sqlite3.open(sqlitePath);
    final db = await _connectMongo();

    try {
        await _ensureKaIndexes(db);
        await _migrateKaUsers(sqlite, db);
        await _migrateKaPrograms(sqlite, db, batchSize);
        print("KA SQLite migration complete");
    } finally {
        sqlite.dispose();
        await db.close();
    }
}

Future<void> main(List<String> args) async {
    var sqlitePath = "./database.sqlite";
    var batchSize = 500;

    for (var i = 0; i < args.length; i++) {
        switch (args[i]) {
            case "--help":
            case "-h":
                printUsage();
                exit(0);
            case "--sqlite":
                i++;
                if (i >= args.length) {
                    print("error: --sqlite requires a path");
                    exit(1);
                }
                sqlitePath = args[i];
                break;
            case "--batch-size":
                i++;
                if (i >= args.length) {
                    print("error: --batch-size requires a number");
                    exit(1);
                }
                batchSize = int.tryParse(args[i]) ?? 0;
                if (batchSize < 1) {
                    print("error: invalid --batch-size");
                    exit(1);
                }
                break;
            default:
                print("error: unknown argument ${args[i]}");
                printUsage();
                exit(1);
        }
    }

    final file = File(sqlitePath);
    if (!file.existsSync()) {
        print("error: SQLite file not found: ${file.absolute.path}");
        exit(1);
    }

    try {
        await _runMigration(file.absolute.path, batchSize);
    } catch (e, st) {
        print("Migration failed: $e");
        print(st);
        exit(1);
    }
}