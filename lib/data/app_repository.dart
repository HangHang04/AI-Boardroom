import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../game/models.dart';

class AppRepository {
  AppRepository({FlutterSecureStorage? secureStorage})
    : _secure =
          secureStorage ??
          const FlutterSecureStorage(
            aOptions: AndroidOptions(encryptedSharedPreferences: true),
          );

  final FlutterSecureStorage _secure;
  Database? _database;

  Future<Database> get database async {
    if (_database != null) return _database!;
    final path = p.join(await getDatabasesPath(), 'ai_boardroom.db');
    _database = await openDatabase(
      path,
      version: 1,
      onCreate: (db, _) async {
        await db.execute(
          'CREATE TABLE profiles(id TEXT PRIMARY KEY, data TEXT NOT NULL, updated_at INTEGER NOT NULL)',
        );
        await db.execute(
          'CREATE TABLE games(id TEXT PRIMARY KEY, data TEXT NOT NULL, status TEXT NOT NULL, updated_at INTEGER NOT NULL)',
        );
      },
    );
    return _database!;
  }

  Future<List<ApiProfile>> loadProfiles() async {
    final rows = await (await database).query(
      'profiles',
      orderBy: 'updated_at DESC',
    );
    return rows
        .map((row) => ApiProfile.fromJson(_decodeMap(row['data']! as String)))
        .toList();
  }

  Future<void> saveProfile(ApiProfile profile, String apiKey) async {
    final db = await database;
    await db.insert('profiles', {
      'id': profile.id,
      'data': _encodeMap(profile.toJson()),
      'updated_at': DateTime.now().millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    if (apiKey.isNotEmpty) {
      await _secure.write(key: 'api_key_${profile.id}', value: apiKey);
    }
  }

  Future<String> readApiKey(String profileId) async =>
      await _secure.read(key: 'api_key_$profileId') ?? '';

  Future<void> deleteProfile(String id) async {
    await (await database).delete('profiles', where: 'id = ?', whereArgs: [id]);
    await _secure.delete(key: 'api_key_$id');
  }

  Future<void> saveGame(GameState game) async {
    await (await database).insert('games', {
      'id': game.id,
      'data': game.encode(),
      'status': game.phase.name,
      'updated_at': game.updatedAt.millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<GameState>> loadGames() async {
    final rows = await (await database).query(
      'games',
      orderBy: 'updated_at DESC',
    );
    return rows.map((row) => GameState.decode(row['data']! as String)).toList();
  }

  Future<void> deleteGame(String id) async =>
      (await database).delete('games', where: 'id = ?', whereArgs: [id]);

  Map<String, Object?> _decodeMap(String source) =>
      Map<String, Object?>.from(jsonDecode(source) as Map);
  String _encodeMap(Map<String, Object?> data) => jsonEncode(data);
}
