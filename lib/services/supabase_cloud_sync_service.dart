import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../config/supabase_config.dart';
import '../engine/tournament_engine.dart';
import '../models/tournament_models.dart';
import 'storage_service.dart';

/// Supabase-backed implementation of [CloudSyncService].
///
/// Uses public read snapshots + Supabase Realtime streams for spectators, and
/// SECURITY DEFINER RPC calls verified with SHA-256 of the local creatorToken
/// or organizer PIN so no direct anonymous writes are allowed.
class SupabaseCloudSyncService implements CloudSyncService {
  static const _table = 'online_tournaments';
  static const _uuid = Uuid();

  static bool _initialized = false;

  const SupabaseCloudSyncService();

  /// Initializes Supabase safely on startup; returns false if offline/misconfigured
  /// without blocking local-first app launch.
  static Future<bool> initializeSafely() async {
    if (_initialized) return true;
    if (!SupabaseConfig.isConfigured) return false;
    try {
      await Supabase.initialize(
        url: SupabaseConfig.projectUrl,
        publishableKey: SupabaseConfig.publishableKey,
      );
      _initialized = true;
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  bool get isAvailable => _initialized;

  SupabaseClient get _client => Supabase.instance.client;

  static String normalizeShareCode(String raw) => raw.trim().toUpperCase();

  @override
  Future<Tournament> pushTournament(
    Tournament tournament, {
    String? newPin,
    Tournament? baseBeforeEdit,
  }) async {
    if (!isAvailable) {
      throw StateError('Supabase no está inicializado en este momento.');
    }
    if (!tournament.cloudSync.isCreator) {
      throw StateError(
        'Solo el creador o un organizador con PIN puede publicar cambios online.',
      );
    }

    final code = normalizeShareCode(tournament.shareCode);
    var toPush = tournament;
    if (toPush.cloudSync.onlineSyncEnabled &&
        baseBeforeEdit != null &&
        newPin == null) {
      try {
        final remote = await fetchByShareCode(code);
        final lastSynced = toPush.cloudSync.lastSyncedAt;
        if (remote != null &&
            (lastSynced == null || remote.updatedAt.isAfter(lastSynced))) {
          toPush = TournamentEngine.mergeConcurrentUpdates(
            base: baseBeforeEdit,
            local: toPush,
            remote: remote,
          );
        }
      } catch (_) {
        // Proceed with local snapshot if pre-fetch check fails transiently.
      }
    }

    final effectiveToken =
        (toPush.cloudSync.creatorToken != null &&
            toPush.cloudSync.creatorToken!.trim().isNotEmpty)
        ? toPush.cloudSync.creatorToken!.trim()
        : (toPush.cloudSync.organizerPin == null ? _uuid.v4() : null);

    final effectivePin = toPush.cloudSync.organizerPin;
    final cleanNewPin = newPin?.trim();
    final resultingPin = cleanNewPin == null
        ? effectivePin
        : (cleanNewPin.isEmpty ? null : cleanNewPin);
    final resultingHasPin =
        resultingPin != null ||
        (cleanNewPin == null && toPush.cloudSync.hasRemotePin);

    final now = DateTime.now();
    final publicCopy = toPush
        .copyWith(
          shareCode: code,
          updatedAt: toPush.updatedAt,
          cloudSync: toPush.cloudSync
              .copyWith(
                onlineSyncEnabled: true,
                cloudTournamentId: code,
                hasRemotePin: resultingHasPin,
                lastSyncedAt: now,
                pendingCloudSync: false,
              )
              .forPublicSharing(),
        )
        .toPublicShareCopy();

    final response = await _client.rpc(
      'upsert_online_tournament',
      params: <String, dynamic>{
        'p_share_code': code,
        'p_tournament_id': toPush.id,
        'p_name': toPush.name,
        'p_sport_name': toPush.sport.name,
        'p_format': toPush.format.name,
        'p_payload': publicCopy.toJson(),
        'p_creator_token': effectiveToken,
        'p_pin': effectivePin,
        'p_new_pin': ?cleanNewPin,
      },
    );

    final resultMap = response is Map<String, dynamic>
        ? response
        : (response is Map
              ? Map<String, dynamic>.from(response)
              : const <String, dynamic>{});
    final hasPin = resultMap['has_pin'] as bool? ?? resultingHasPin;
    final syncedAt =
        DateTime.tryParse(resultMap['updated_at'] as String? ?? '') ?? now;

    return toPush.copyWith(
      shareCode: code,
      cloudSync: toPush.cloudSync.copyWith(
        onlineSyncEnabled: true,
        cloudTournamentId: code,
        isCreator: true,
        creatorToken: effectiveToken,
        organizerPin: resultingPin,
        clearOrganizerPin: cleanNewPin != null && cleanNewPin.isEmpty,
        hasRemotePin: hasPin,
        lastSyncedAt: syncedAt,
        pendingCloudSync: false,
        syncMode: effectiveToken != null
            ? 'online_creator'
            : 'online_organizer_pin',
      ),
    );
  }

  @override
  Future<Tournament?> fetchByShareCode(String shareCode) async {
    if (!isAvailable) return null;
    final code = normalizeShareCode(shareCode);
    if (code.isEmpty) return null;

    final row = await _client
        .from(_table)
        .select('share_code, has_pin, payload, updated_at')
        .eq('share_code', code)
        .maybeSingle();

    if (row == null) return null;
    return _rowToTournament(row);
  }

  @override
  Stream<Tournament> watchByShareCode(String shareCode) {
    if (!isAvailable) return const Stream.empty();
    final code = normalizeShareCode(shareCode);
    if (code.isEmpty) return const Stream.empty();

    return _client
        .from(_table)
        .stream(primaryKey: ['share_code'])
        .eq('share_code', code)
        .where((rows) => rows.isNotEmpty)
        .map((rows) => _rowToTournament(rows.first));
  }

  @override
  Future<bool> verifyOrganizerPin({
    required String shareCode,
    required String pin,
  }) async {
    if (!isAvailable) return false;
    final code = normalizeShareCode(shareCode);
    final cleanPin = pin.trim();
    if (code.isEmpty || cleanPin.isEmpty) return false;

    final result = await _client.rpc(
      'verify_organizer_pin',
      params: <String, dynamic>{
        'p_share_code': code,
        'p_pin': cleanPin,
      },
    );
    return result == true;
  }

  @override
  Future<void> unpublishTournament(Tournament tournament) async {
    if (!isAvailable) return;
    final code = normalizeShareCode(tournament.shareCode);
    await _client.rpc(
      'delete_online_tournament',
      params: <String, dynamic>{
        'p_share_code': code,
        'p_creator_token': tournament.cloudSync.creatorToken,
        'p_pin': tournament.cloudSync.organizerPin,
      },
    );
  }

  static Tournament _rowToTournament(Map<String, dynamic> row) {
    final rawPayload = row['payload'];
    final payloadMap = rawPayload is Map<String, dynamic>
        ? rawPayload
        : Map<String, dynamic>.from(rawPayload as Map);
    final parsed = Tournament.fromJson(payloadMap);
    final code = normalizeShareCode(
      row['share_code'] as String? ?? parsed.shareCode,
    );
    final hasPin = row['has_pin'] as bool? ?? parsed.cloudSync.hasRemotePin;
    final remoteUpdatedAt =
        DateTime.tryParse(row['updated_at'] as String? ?? '') ??
        parsed.updatedAt;

    return parsed.copyWith(
      shareCode: code,
      updatedAt: remoteUpdatedAt,
      cloudSync: parsed.cloudSync.forPublicSharing().copyWith(
        onlineSyncEnabled: true,
        cloudTournamentId: code,
        hasRemotePin: hasPin,
        lastSyncedAt: DateTime.now(),
        syncMode: 'online_follower',
      ),
    );
  }
}
