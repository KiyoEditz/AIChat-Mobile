import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class DesktopDb {
  static Database? _db;

  static Future<Database> instance() async {
    if (_db != null) return _db!;
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = await getApplicationSupportDirectory();
    if (!await dir.exists()) await dir.create(recursive: true);
    final dbPath = '${dir.path}${Platform.pathSeparator}aichat_desktop.db';
    _db = await openDatabase(
      dbPath,
      version: 3,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE characters (
            id TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            gender TEXT,
            age TEXT,
            personality TEXT,
            scenario TEXT,
            firstMessage TEXT,
            exampleDialogue TEXT,
            systemPrompt TEXT,
            avatarBase64 TEXT,
            updatedAt INTEGER
          )
        ''');
        await db.execute('''
          CREATE TABLE personas (
            id TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            gender TEXT,
            age TEXT,
            height TEXT,
            weight TEXT,
            extraAttributesJson TEXT,
            updatedAt INTEGER
          )
        ''');
        await db.execute('''
          CREATE TABLE groups (
            id TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            scenario TEXT,
            memberIdsJson TEXT,
            updatedAt INTEGER
          )
        ''');
        await db.execute('''
          CREATE TABLE sessions (
            id TEXT PRIMARY KEY,
            targetId TEXT NOT NULL,
            isGroup INTEGER NOT NULL,
            title TEXT NOT NULL,
            updatedAt INTEGER
          )
        ''');
        await db.execute('''
          CREATE TABLE messages (
            id TEXT PRIMARY KEY,
            sessionId TEXT NOT NULL,
            isUser INTEGER NOT NULL,
            alternatesJson TEXT NOT NULL,
            activeIdx INTEGER NOT NULL,
            status TEXT NOT NULL,
            requestId TEXT,
            speakerName TEXT,
            createdAt INTEGER
          )
        ''');
        await db.execute('''
          CREATE TABLE memories (
            targetId TEXT PRIMARY KEY,
            factsJson TEXT,
            eventsJson TEXT,
            summary TEXT,
            activePersonaId TEXT
          )
        ''');
        await db.execute('''
          CREATE TABLE settings (
            key TEXT PRIMARY KEY,
            value TEXT
          )
        ''');
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          for (final sql in [
            'ALTER TABLE characters ADD COLUMN gender TEXT',
            'ALTER TABLE characters ADD COLUMN age TEXT',
            'ALTER TABLE characters ADD COLUMN scenario TEXT',
            'ALTER TABLE characters ADD COLUMN exampleDialogue TEXT',
            'ALTER TABLE memories ADD COLUMN factsJson TEXT',
            'ALTER TABLE memories ADD COLUMN eventsJson TEXT',
          ]) {
            try {
              await db.execute(sql);
            } catch (_) {}
          }
        }
        if (oldVersion < 3) {
          try {
            await db.execute('''
              CREATE TABLE IF NOT EXISTS personas (
                id TEXT PRIMARY KEY,
                name TEXT NOT NULL,
                gender TEXT,
                age TEXT,
                height TEXT,
                weight TEXT,
                extraAttributesJson TEXT,
                updatedAt INTEGER
              )
            ''');
          } catch (_) {}
        }
      },
    );
    return _db!;
  }

  static Future<void> setSetting(String key, String value) async {
    final db = await instance();
    await db.insert('settings', {'key': key, 'value': value}, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  static Future<Map<String, String>> getAllSettings() async {
    final db = await instance();
    final rows = await db.query('settings');
    return {for (final r in rows) r['key'] as String: (r['value'] ?? '') as String};
  }

  static Future<void> upsertCharacter({
    required String id,
    required String name,
    String gender = '',
    String age = '',
    required String personality,
    String scenario = '',
    required String firstMessage,
    String exampleDialogue = '',
    required String systemPrompt,
    String? avatarBase64,
  }) async {
    final db = await instance();
    await db.insert(
      'characters',
      {
        'id': id,
        'name': name,
        'gender': gender,
        'age': age,
        'personality': personality,
        'scenario': scenario,
        'firstMessage': firstMessage,
        'exampleDialogue': exampleDialogue,
        'systemPrompt': systemPrompt,
        'avatarBase64': avatarBase64 ?? '',
        'updatedAt': DateTime.now().millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  static Future<void> deleteCharacter(String id) async {
    final db = await instance();
    await db.delete('characters', where: 'id = ?', whereArgs: [id]);
  }

  static Future<List<Map<String, Object?>>> getCharacters() async {
    final db = await instance();
    return db.query('characters', orderBy: 'name ASC');
  }

  static Future<void> upsertSession({
    required String id,
    required String targetId,
    required bool isGroup,
    required String title,
  }) async {
    final db = await instance();
    await db.insert(
      'sessions',
      {
        'id': id,
        'targetId': targetId,
        'isGroup': isGroup ? 1 : 0,
        'title': title,
        'updatedAt': DateTime.now().millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  static Future<void> deleteSession(String id) async {
    final db = await instance();
    await db.delete('messages', where: 'sessionId = ?', whereArgs: [id]);
    await db.delete('sessions', where: 'id = ?', whereArgs: [id]);
  }

  static Future<List<Map<String, Object?>>> getSessions() async {
    final db = await instance();
    return db.query('sessions', orderBy: 'updatedAt DESC');
  }

  static Future<void> upsertMessage({
    required String id,
    required String sessionId,
    required bool isUser,
    required List<String> alternates,
    required int activeIdx,
    required String status,
    String? requestId,
    String? speakerName,
    int? createdAt,
  }) async {
    final db = await instance();
    await db.insert(
      'messages',
      {
        'id': id,
        'sessionId': sessionId,
        'isUser': isUser ? 1 : 0,
        'alternatesJson': jsonEncode(alternates),
        'activeIdx': activeIdx,
        'status': status,
        'requestId': requestId ?? '',
        'speakerName': speakerName ?? '',
        'createdAt': createdAt ?? DateTime.now().millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  static Future<void> deleteMessage(String id) async {
    final db = await instance();
    await db.delete('messages', where: 'id = ?', whereArgs: [id]);
  }

  static Future<List<Map<String, Object?>>> getMessages(String sessionId) async {
    final db = await instance();
    return db.query('messages', where: 'sessionId = ?', whereArgs: [sessionId], orderBy: 'createdAt ASC');
  }

  static Future<void> saveMemory({
    required String targetId,
    required List<String> facts,
    required List<String> events,
    required String summary,
    String? personaId,
  }) async {
    final db = await instance();
    await db.insert(
      'memories',
      {
        'targetId': targetId,
        'factsJson': jsonEncode(facts),
        'eventsJson': jsonEncode(events),
        'summary': summary,
        'activePersonaId': personaId ?? '',
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  static Future<List<Map<String, Object?>>> getMemories() async {
    final db = await instance();
    return db.query('memories');
  }

  static Future<void> upsertPersona({
    required String id,
    required String name,
    required String gender,
    required String age,
    required String height,
    required String weight,
    required Map<String, String> extraAttributes,
  }) async {
    final db = await instance();
    await db.insert(
      'personas',
      {
        'id': id,
        'name': name,
        'gender': gender,
        'age': age,
        'height': height,
        'weight': weight,
        'extraAttributesJson': jsonEncode(extraAttributes),
        'updatedAt': DateTime.now().millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  static Future<void> deletePersona(String id) async {
    final db = await instance();
    await db.delete('personas', where: 'id = ?', whereArgs: [id]);
  }

  static Future<List<Map<String, Object?>>> getPersonas() async {
    final db = await instance();
    return db.query('personas', orderBy: 'updatedAt ASC');
  }

  static Future<void> upsertGroup({
    required String id,
    required String name,
    required String scenario,
    required List<String> memberIds,
  }) async {
    final db = await instance();
    await db.insert(
      'groups',
      {
        'id': id,
        'name': name,
        'scenario': scenario,
        'memberIdsJson': jsonEncode(memberIds),
        'updatedAt': DateTime.now().millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  static Future<void> deleteGroup(String id) async {
    final db = await instance();
    await db.delete('groups', where: 'id = ?', whereArgs: [id]);
  }

  static Future<List<Map<String, Object?>>> getGroups() async {
    final db = await instance();
    return db.query('groups', orderBy: 'updatedAt DESC');
  }
}
