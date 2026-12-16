import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../models/tournament_models.dart';

/// Listens for `.torneo` files and `torneoforge://join?code=...` deep links
/// opened from external apps (WhatsApp, Camera QR, Files, etc.) via Android `ACTION_VIEW`.
class FileIntentService {
  static const _methodChannel =
      MethodChannel('com.torneoforge.torneo_forge/file_intent');
  static const _eventChannel =
      EventChannel('com.torneoforge.torneo_forge/file_intent_stream');
  static const _joinEventChannel =
      EventChannel('com.torneoforge.torneo_forge/join_code_stream');

  static final _shareCodePattern = RegExp(
    r'TF-[A-Z0-9]{3}-[A-Z0-9]{3}',
    caseSensitive: false,
  );

  /// Extracts a normalized share code (`TF-XXX-YYY`) from plain input,
  /// WhatsApp invite messages, or `torneoforge://join?code=...` links.
  static String? extractShareCode(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    final match = _shareCodePattern.firstMatch(trimmed);
    if (match != null) {
      return match.group(0)!.toUpperCase();
    }

    final uri = Uri.tryParse(trimmed);
    if (uri != null && uri.scheme.isNotEmpty) {
      final q = uri.queryParameters['code']?.trim();
      if (q != null && q.isNotEmpty) return q.toUpperCase();
      if (uri.pathSegments.isNotEmpty) {
        final seg = uri.pathSegments.last.trim();
        if (seg.isNotEmpty) return seg.toUpperCase();
      }
    }

    return trimmed.toUpperCase();
  }

  static Future<TorneoPackage?> getInitialPackage() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return null;
    }
    try {
      final raw =
          await _methodChannel.invokeMethod<String>('getInitialFileContent');
      if (raw == null || raw.trim().isEmpty) return null;
      return _parsePackage(raw);
    } on MissingPluginException {
      return null;
    } catch (_) {
      return null;
    }
  }

  static Future<String?> getInitialJoinCode() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return null;
    }
    try {
      final raw =
          await _methodChannel.invokeMethod<String>('getInitialJoinCode');
      return extractShareCode(raw);
    } on MissingPluginException {
      return null;
    } catch (_) {
      return null;
    }
  }

  static Stream<TorneoPackage> get incomingPackages {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return const Stream.empty();
    }
    return _eventChannel.receiveBroadcastStream().asyncMap((event) {
      if (event is String && event.trim().isNotEmpty) {
        final pkg = _parsePackage(event);
        if (pkg != null) return pkg;
      }
      throw const FormatException('Contenido .torneo no válido');
    }).handleError((_) {});
  }

  static Stream<String> get incomingJoinCodes {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return const Stream.empty();
    }
    return _joinEventChannel
        .receiveBroadcastStream()
        .map((event) => extractShareCode(event?.toString()))
        .where((code) => code != null && code.isNotEmpty)
        .cast<String>()
        .handleError((_) {});
  }

  static TorneoPackage? _parsePackage(String raw) {
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return TorneoPackage.fromJson(decoded);
    } catch (_) {
      return null;
    }
  }
}
