import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../models/tournament_models.dart';

/// Listens for `.torneo` files opened directly from external apps (WhatsApp, Files, etc.)
/// via Android `ACTION_VIEW` intents.
class FileIntentService {
  static const _methodChannel =
      MethodChannel('com.torneoforge.torneo_forge/file_intent');
  static const _eventChannel =
      EventChannel('com.torneoforge.torneo_forge/file_intent_stream');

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

  static TorneoPackage? _parsePackage(String raw) {
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return TorneoPackage.fromJson(decoded);
    } catch (_) {
      return null;
    }
  }
}
