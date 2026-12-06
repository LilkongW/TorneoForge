import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:uuid/uuid.dart';
import '../models/app_settings.dart';
import '../models/sport_config.dart';
import '../models/tournament_models.dart';
import 'storage_service.dart';

class SettingsController extends ChangeNotifier {
  static const _fileName = 'app_settings.json';
  static const _uuid = Uuid();

  AppSettings _settings = const AppSettings();
  bool _loaded = false;

  AppSettings get settings => _settings;
  bool get isLoaded => _loaded;

  Future<File?> _getSettingsFile() async {
    if (kIsWeb) return null;
    final docs = await getApplicationDocumentsDirectory();
    return File('${docs.path}${Platform.pathSeparator}$_fileName');
  }

  Future<void> load() async {
    try {
      final file = await _getSettingsFile();
      if (file != null && await file.exists()) {
        final raw = await file.readAsString();
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        _settings = AppSettings.fromJson(decoded);
      }
    } catch (_) {
      // Fallback to default settings
    }
    _loaded = true;
    notifyListeners();
  }

  Future<void> update(AppSettings next) async {
    _settings = next;
    notifyListeners();
    try {
      final file = await _getSettingsFile();
      if (file != null) {
        const encoder = JsonEncoder.withIndent('  ');
        await file.writeAsString(encoder.convert(next.toJson()));
      }
    } catch (_) {}
  }

  Future<void> saveCustomSport(SportConfig sport) async {
    final existingIdx =
        _settings.customSports.indexWhere((s) => s.id == sport.id);
    final normalized = sport.copyWith(
      id: (sport.id == 'custom' || existingIdx == -1 && !sport.isCustom)
          ? 'custom_${_uuid.v4().substring(0, 8)}'
          : sport.id,
      isCustom: true,
    );

    final updatedList = List<SportConfig>.from(_settings.customSports);
    if (existingIdx != -1) {
      updatedList[existingIdx] = normalized;
    } else {
      updatedList.add(normalized);
    }
    await update(_settings.copyWith(customSports: updatedList));
  }

  Future<void> deleteCustomSport(String id) async {
    final updatedList =
        _settings.customSports.where((s) => s.id != id).toList();
    await update(_settings.copyWith(customSports: updatedList));
  }

  /// Exports all tournaments + custom sports into a single `.torneobackup` JSON file.
  Future<int> exportFullBackup(LocalTournamentRepository repository) async {
    final tournaments = await repository.loadAll();
    final payload = {
      'magic': 'TORNEO_FORGE_BACKUP',
      'schemaVersion': 1,
      'exportedAt': DateTime.now().toIso8601String(),
      'settings': _settings.toJson(),
      'tournaments': tournaments.map((t) => t.toJson()).toList(),
    };

    const encoder = JsonEncoder.withIndent('  ');
    final jsonContent = encoder.convert(payload);

    if (kIsWeb) {
      await SharePlus.instance.share(
        ShareParams(text: jsonContent, subject: 'respaldo_torneoforge.torneobackup'),
      );
      return tournaments.length;
    }

    final tempDir = await getTemporaryDirectory();
    final dateTag = DateTime.now().toIso8601String().split('T').first;
    final file = File(
      '${tempDir.path}${Platform.pathSeparator}torneoforge_backup_$dateTag.torneobackup',
    );
    await file.writeAsString(jsonContent);

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'application/json')],
        text: 'Respaldo TorneoForge (${tournaments.length} torneos)',
        subject: 'torneoforge_backup_$dateTag.torneobackup',
      ),
    );
    return tournaments.length;
  }

  /// Restores tournaments and custom sports from a `.torneobackup` file.
  Future<int> importFullBackup(LocalTournamentRepository repository) async {
    final picked = await FilePicker.pickFile(
      dialogTitle: 'Seleccionar respaldo .torneobackup',
      type: FileType.any,
    );
    if (picked == null) return 0;

    final bytes = await picked.readAsBytes();
    final decoded = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
    if (decoded['magic'] != 'TORNEO_FORGE_BACKUP') {
      throw const FormatException('El archivo no es un respaldo válido de TorneoForge.');
    }

    final rawList = decoded['tournaments'] as List<dynamic>? ?? const [];
    var importedCount = 0;
    for (final item in rawList) {
      final t = Tournament.fromJson(item as Map<String, dynamic>);
      await repository.save(t);
      importedCount++;
    }

    if (decoded['settings'] is Map<String, dynamic>) {
      final restoredSettings =
          AppSettings.fromJson(decoded['settings'] as Map<String, dynamic>);
      final mergedSports = List<SportConfig>.from(_settings.customSports);
      for (final cs in restoredSettings.customSports) {
        if (!mergedSports.any((e) => e.id == cs.id)) {
          mergedSports.add(cs);
        }
      }
      await update(_settings.copyWith(customSports: mergedSports));
    }

    return importedCount;
  }
}
