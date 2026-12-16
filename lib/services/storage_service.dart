import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';
import '../engine/tournament_engine.dart';
import '../models/tournament_models.dart';

/// Abstraction for tournament persistence so a future paid Cloud DB adapter
/// can plug in alongside local device storage.
abstract class TournamentRepository {
  Future<List<Tournament>> loadAll();
  Future<void> save(Tournament tournament);
  Future<void> delete(String id);
  Future<File?> getTournamentFile(String id);
}

/// Saves each tournament individually on-device as `<id>.torneo` (TorneoForge format).
class LocalTournamentRepository implements TournamentRepository {
  static const _folderName = 'torneos';
  static const _uuid = Uuid();

  // In-memory fallback for Web preview if needed
  final Map<String, Tournament> _webFallback = {};

  Future<Directory?> _getTournamentsDir() async {
    if (kIsWeb) return null;
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}${Platform.pathSeparator}$_folderName');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  @override
  Future<File?> getTournamentFile(String id) async {
    final dir = await _getTournamentsDir();
    if (dir == null) return null;
    return File('${dir.path}${Platform.pathSeparator}$id.torneo');
  }

  @override
  Future<List<Tournament>> loadAll() async {
    if (kIsWeb) {
      final list = _webFallback.values.toList();
      list.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      return list;
    }

    final dir = await _getTournamentsDir();
    if (dir == null) return const [];

    final files = await dir
        .list()
        .where((e) => e is File && e.path.endsWith('.torneo'))
        .cast<File>()
        .toList();

    final tournaments = <Tournament>[];
    for (final f in files) {
      try {
        final raw = await f.readAsString();
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        final pkg = TorneoPackage.fromJson(decoded);
        tournaments.add(pkg.tournament);
      } catch (_) {
        // Ignore corrupted or unrecognized files
      }
    }

    tournaments.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return tournaments;
  }

  @override
  Future<void> save(Tournament tournament) async {
    if (kIsWeb) {
      _webFallback[tournament.id] = tournament;
      return;
    }

    final file = await getTournamentFile(tournament.id);
    if (file == null) return;

    final pkg = TorneoPackage(
      exportedAt: DateTime.now(),
      tournament: tournament,
    );
    const encoder = JsonEncoder.withIndent('  ');
    await file.writeAsString(encoder.convert(pkg.toJson()));
  }

  @override
  Future<void> delete(String id) async {
    if (kIsWeb) {
      _webFallback.remove(id);
      return;
    }

    final file = await getTournamentFile(id);
    if (file != null && await file.exists()) {
      await file.delete();
    }
  }

  /// Imports a [Tournament] parsed from a `.torneo` package.
  /// If an identical ID already exists, [replaceExisting] updates it while
  /// preserving local creator credentials if already owned on this device.
  Future<Tournament> importTournament(
    Tournament incoming, {
    bool replaceExisting = false,
  }) async {
    final existing = await loadAll();
    Tournament? match;
    for (final t in existing) {
      if (t.id == incoming.id) {
        match = t;
        break;
      }
    }

    final Tournament toSave;
    if (match != null && !replaceExisting) {
      toSave = incoming.copyWith(
        id: _uuid.v4(),
        shareCode: TournamentEngine.generateShareCode(),
        name: '${incoming.name} (Copia)',
        updatedAt: DateTime.now(),
        cloudSync: CloudSyncMetadata(
          isCreator: true,
          creatorToken: _uuid.v4(),
        ),
      );
    } else if (match != null && replaceExisting) {
      toSave = incoming.copyWith(
        updatedAt: DateTime.now(),
        cloudSync: match.cloudSync.isCreator
            ? match.cloudSync.copyWith(
                hasRemotePin:
                    match.cloudSync.hasRemotePin || incoming.cloudSync.hasRemotePin,
              )
            : incoming.cloudSync.copyWith(
                isCreator: false,
                syncMode: incoming.cloudSync.onlineSyncEnabled
                    ? 'online_follower'
                    : incoming.cloudSync.syncMode,
              ),
      );
    } else {
      toSave = incoming.copyWith(
        updatedAt: DateTime.now(),
        cloudSync: incoming.cloudSync.copyWith(
          isCreator: false,
          syncMode: incoming.cloudSync.onlineSyncEnabled
              ? 'online_follower'
              : incoming.cloudSync.syncMode,
        ),
      );
    }

    await save(toSave);
    return toSave;
  }
}

/// Cloud Sync contract implemented by [SupabaseCloudSyncService].
/// Only the creator (holding [CloudSyncMetadata.creatorToken]) or a co-organizer
/// holding the organizer PIN can push updates; spectators follow by [Tournament.shareCode].
abstract class CloudSyncService {
  bool get isAvailable;

  Future<Tournament> pushTournament(
    Tournament tournament, {
    String? newPin,
    Tournament? baseBeforeEdit,
  });

  Future<Tournament?> fetchByShareCode(String shareCode);

  Stream<Tournament> watchByShareCode(String shareCode);

  Future<bool> verifyOrganizerPin({
    required String shareCode,
    required String pin,
  });

  Future<void> unpublishTournament(Tournament tournament);
}

class CloudSyncPlaceholder implements CloudSyncService {
  const CloudSyncPlaceholder();

  @override
  bool get isAvailable => false;

  @override
  Future<Tournament> pushTournament(
    Tournament tournament, {
    String? newPin,
    Tournament? baseBeforeEdit,
  }) async {
    if (!tournament.cloudSync.isCreator ||
        (tournament.cloudSync.creatorToken == null &&
            tournament.cloudSync.organizerPin == null)) {
      throw StateError('Solo el creador o un organizador autorizado puede publicar online.');
    }
    throw UnimplementedError(
      'La sincronización online no está disponible en este entorno.',
    );
  }

  @override
  Future<Tournament?> fetchByShareCode(String shareCode) async {
    return null;
  }

  @override
  Stream<Tournament> watchByShareCode(String shareCode) => const Stream.empty();

  @override
  Future<bool> verifyOrganizerPin({
    required String shareCode,
    required String pin,
  }) async {
    return false;
  }

  @override
  Future<void> unpublishTournament(Tournament tournament) async {}
}
