import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../engine/tournament_engine.dart';
import '../models/sport_config.dart';
import '../models/tournament_models.dart';

class ShareService {
  static String buildJoinDeepLink(String shareCode) {
    final clean = shareCode.trim().toUpperCase();
    return 'torneoforge://join?code=${Uri.encodeQueryComponent(clean)}';
  }

  /// Shares a quick live invitation (code + deep link) without exposing any organizer PIN.
  static Future<void> shareLiveInvite(Tournament tournament) async {
    final code = tournament.shareCode.trim().toUpperCase();
    final link = buildJoinDeepLink(code);
    final buffer = StringBuffer()
      ..writeln('🏆 *${tournament.name}*')
      ..writeln('${tournament.sport.name} · ${tournament.format.label}')
      ..writeln('')
      ..writeln(
        tournament.cloudSync.onlineSyncEnabled
            ? '📡 Sigue los resultados en vivo en TorneoForge:'
            : '🔑 Código del torneo en TorneoForge:',
      )
      ..writeln('Código: *$code*')
      ..writeln('Abrir directo en la app: $link');

    await SharePlus.instance.share(
      ShareParams(
        text: buffer.toString().trim(),
        subject: 'Invitación: ${tournament.name} ($code)',
      ),
    );
  }

  /// Exports the tournament as a portable `.torneo` file and opens the OS Share Sheet
  /// (WhatsApp, Telegram, Nearby Share, Drive, etc.).
  static Future<void> shareTorneoFile(Tournament tournament) async {
    final pkg = TorneoPackage(
      exportedAt: DateTime.now(),
      tournament: tournament.toPublicShareCopy(),
    );
    const encoder = JsonEncoder.withIndent('  ');
    final jsonContent = encoder.convert(pkg.toJson());
    final safeName = _sanitizeFileName(tournament.name);

    if (kIsWeb) {
      await SharePlus.instance.share(
        ShareParams(
          text: jsonContent,
          subject: '${tournament.name}.torneo',
        ),
      );
      return;
    }

    final tempDir = await getTemporaryDirectory();
    final exportFile =
        File('${tempDir.path}${Platform.pathSeparator}$safeName.torneo');
    await exportFile.writeAsString(jsonContent);

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(exportFile.path, mimeType: 'application/json')],
        text:
            '🏆 Te comparto el torneo "${tournament.name}" (Código: ${tournament.shareCode} · ${tournament.sport.name}). Ábrelo con TorneoForge.',
        subject: '$safeName.torneo',
      ),
    );
  }

  /// Shares a quick human-readable text summary (perfect for WhatsApp groups).
  static Future<void> shareSummaryText(Tournament tournament) async {
    final buffer = StringBuffer();
    buffer.writeln('🏆 *${tournament.name}*');
    buffer.writeln('🔑 Código: `${tournament.shareCode}`');
    buffer.writeln(
        '${tournament.sport.name} · ${tournament.format.label}');
    final champ = TournamentEngine.detectChampion(tournament);
    if (champ != null) {
      buffer.writeln('🥇 Campeón: *${champ.name}*');
    }
    buffer.writeln('');

    if (tournament.format == TournamentFormat.league ||
        tournament.format == TournamentFormat.swiss ||
        tournament.format == TournamentFormat.groupsAndPlayoffs) {
      final standings = TournamentEngine.calculateStandings(
        participants: tournament.participants,
        matches: tournament.matches,
        sport: tournament.sport,
      );
      buffer.writeln('📊 *Tabla de posiciones:*');
      for (var i = 0; i < standings.length && i < 10; i++) {
        final s = standings[i];
        final ptsStr = s.points == s.points.roundToDouble()
            ? s.points.toInt().toString()
            : s.points.toStringAsFixed(1);
        buffer.writeln(
            '${i + 1}. ${s.participant.name} — $ptsStr pts (${s.wins}G ${s.draws}E ${s.losses}P)');
      }
      buffer.writeln('');
    }

    final pending = tournament.matches
        .where((m) => !m.isCompleted && m.isPlayable)
        .take(5)
        .toList();
    if (pending.isNotEmpty) {
      buffer.writeln('📅 *Próximos partidos:*');
      for (final m in pending) {
        final h = tournament.participantById(m.homeId)?.name ?? 'TBD';
        final a = tournament.participantById(m.awayId)?.name ?? 'TBD';
        buffer.writeln('• ${m.roundLabel ?? ''}: $h vs $a');
      }
    }

    await SharePlus.instance.share(
      ShareParams(text: buffer.toString().trim()),
    );
  }

  /// Opens the device file picker to import a `.torneo` (or `.json`) tournament file.
  static Future<TorneoPackage?> pickTorneoFile() async {
    final picked = await FilePicker.pickFile(
      dialogTitle: 'Seleccionar archivo .torneo',
      type: FileType.any,
    );
    if (picked == null) return null;

    final bytes = await picked.readAsBytes();
    final rawContent = utf8.decode(bytes);
    final decoded = jsonDecode(rawContent) as Map<String, dynamic>;
    return TorneoPackage.fromJson(decoded);
  }

  /// Captures a [RepaintBoundary] widget (standings or bracket) as a crisp PNG
  /// image and opens the OS share sheet (WhatsApp, Instagram, etc.).
  static Future<bool> shareWidgetAsPng({
    required GlobalKey repaintKey,
    required String fileName,
    required String shareText,
  }) async {
    final boundary =
        repaintKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) return false;

    final image = await boundary.toImage(pixelRatio: 2.5);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) return false;

    final pngBytes = byteData.buffer.asUint8List();
    final safeName = _sanitizeFileName(fileName);

    if (kIsWeb) {
      await SharePlus.instance.share(ShareParams(text: shareText));
      return true;
    }

    final tempDir = await getTemporaryDirectory();
    final pngFile =
        File('${tempDir.path}${Platform.pathSeparator}$safeName.png');
    await pngFile.writeAsBytes(pngBytes);

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(pngFile.path, mimeType: 'image/png')],
        text: shareText,
      ),
    );
    return true;
  }

  static String _sanitizeFileName(String input) {
    final cleaned = input
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9áéíóúñü_-]+', caseSensitive: false), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_|_$'), '');
    return cleaned.isEmpty ? 'torneo' : cleaned;
  }
}

/// Embedded local HTTP server for instant LAN / Wi-Fi / Hotspot sharing.
/// Any friend on the same network can open the URL to view live standings/results
/// in their browser OR download the `.torneo` file directly.
class LanShareServer {
  HttpServer? _server;
  Tournament _currentTournament;
  List<String> _urls = const [];

  LanShareServer(this._currentTournament);

  bool get isRunning => _server != null;
  int? get port => _server?.port;
  List<String> get urls => _urls;
  String? get primaryUrl => _urls.isNotEmpty ? _urls.first : null;

  void updateTournament(Tournament tournament) {
    _currentTournament = tournament;
  }

  Future<List<String>> start() async {
    if (_server != null) return _urls;
    if (kIsWeb) {
      throw UnsupportedError('El servidor LAN requiere la app nativa (Android/Desktop).');
    }

    _server = await HttpServer.bind(InternetAddress.anyIPv4, 0, shared: true);
    final serverPort = _server!.port;

    _server!.listen((HttpRequest request) async {
      try {
        final path = request.uri.path;
        if (path == '/download.torneo') {
          final pkg = TorneoPackage(
            exportedAt: DateTime.now(),
            tournament: _currentTournament.toPublicShareCopy(),
          );
          final body = const JsonEncoder.withIndent('  ').convert(pkg.toJson());
          final safeName = ShareService._sanitizeFileName(_currentTournament.name);
          request.response.statusCode = HttpStatus.ok;
          request.response.headers.contentType = ContentType.json;
          request.response.headers.set(
            'Content-Disposition',
            'attachment; filename="$safeName.torneo"',
          );
          request.response.write(body);
        } else if (path == '/api/tournament') {
          final pkg = TorneoPackage(
            exportedAt: DateTime.now(),
            tournament: _currentTournament.toPublicShareCopy(),
          );
          request.response.statusCode = HttpStatus.ok;
          request.response.headers.contentType = ContentType.json;
          request.response.write(jsonEncode(pkg.toJson()));
        } else {
          request.response.statusCode = HttpStatus.ok;
          request.response.headers.contentType = ContentType.html;
          request.response.write(_renderLiveHtml(_currentTournament));
        }
      } catch (_) {
        request.response.statusCode = HttpStatus.internalServerError;
      } finally {
        await request.response.close();
      }
    });

    final ips = await _getLocalIpv4Addresses();
    _urls = ips.map((ip) => 'http://$ip:$serverPort').toList();
    if (_urls.isEmpty) {
      _urls = ['http://127.0.0.1:$serverPort'];
    }
    return _urls;
  }

  Future<void> stop() async {
    await _server?.close(force: true);
    _server = null;
    _urls = const [];
  }

  static Future<List<String>> _getLocalIpv4Addresses() async {
    final result = <String>[];
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
      includeLoopback: false,
    );
    for (final iface in interfaces) {
      for (final addr in iface.addresses) {
        if (!addr.isLoopback) {
          result.add(addr.address);
        }
      }
    }
    // Prefer standard Wi-Fi/Hotspot subnets (192.168.x.x, 10.x.x.x) first
    result.sort((a, b) {
      final aPref = a.startsWith('192.168.') ? 0 : (a.startsWith('10.') ? 1 : 2);
      final bPref = b.startsWith('192.168.') ? 0 : (b.startsWith('10.') ? 1 : 2);
      return aPref.compareTo(bPref);
    });
    return result;
  }

  static String _renderLiveHtml(Tournament t) {
    final esc = const HtmlEscape();
    final champ = TournamentEngine.detectChampion(t);
    final showDraws = t.sport.allowDraws;
    final showSets = t.sport.scoreInputMode == ScoreInputMode.sets;
    final showBhz = t.sport.tiebreakers.contains(TiebreakerType.buchholz);
    final showSb = t.sport.tiebreakers.contains(TiebreakerType.sonnebornBerger);

    String fmtVal(double v) =>
        v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);

    String renderStandingsTable(String title, List<StandingEntry> standings) {
      final rowsBuffer = StringBuffer();
      for (var i = 0; i < standings.length; i++) {
        final s = standings[i];
        rowsBuffer.writeln(
          '<tr><td>${i + 1}</td><td>${esc.convert(s.participant.name)}</td><td>${s.played}</td><td>${s.wins}</td>'
          '${showDraws ? '<td>${s.draws}</td>' : ''}'
          '<td>${s.losses}</td>'
          '${showSets ? '<td>${s.setsDiff}</td>' : ''}'
          '${showBhz ? '<td>${fmtVal(s.buchholz)}</td>' : ''}'
          '${showSb ? '<td>${fmtVal(s.sonnebornBerger)}</td>' : ''}'
          '${!showBhz ? '<td>${fmtVal(s.scoreDiff)}</td>' : ''}'
          '<td><b>${fmtVal(s.points)}</b></td></tr>',
        );
      }
      return '''
    <div class="card">
      <h2>${esc.convert(title)}</h2>
      <table>
        <thead><tr><th>#</th><th>Participante</th><th>PJ</th><th>G</th>${showDraws ? '<th>E</th>' : ''}<th>P</th>${showSets ? '<th>DS</th>' : ''}${showBhz ? '<th>BHZ</th>' : ''}${showSb ? '<th>SB</th>' : ''}${!showBhz ? '<th>DIF</th>' : ''}<th>PTS</th></tr></thead>
        <tbody>$rowsBuffer</tbody>
      </table>
    </div>''';
    }

    final tablesBuffer = StringBuffer();
    if (t.format == TournamentFormat.groupsAndPlayoffs) {
      final groupIds = t.participants.map((p) => p.groupId ?? 'A').toSet().toList()
        ..sort();
      for (final gid in groupIds) {
        final groupStandings = TournamentEngine.calculateStandings(
          participants: t.participants.where((p) => (p.groupId ?? 'A') == gid).toList(),
          matches: t.matches.where((m) => m.stage == MatchStage.group && m.groupId == gid).toList(),
          sport: t.sport,
        );
        tablesBuffer.writeln(renderStandingsTable('📊 Grupo $gid', groupStandings));
      }
    } else if (t.format != TournamentFormat.singleElimination &&
        t.format != TournamentFormat.doubleElimination) {
      final standings = TournamentEngine.calculateStandings(
        participants: t.participants,
        matches: t.matches,
        sport: t.sport,
      );
      tablesBuffer.writeln(renderStandingsTable('📊 Posiciones', standings));
    }

    final matchesBuffer = StringBuffer();
    for (final m in t.matches.where((m) => !m.isBye)) {
      final home = t.participantById(m.homeId)?.name ?? 'Por definir';
      final away = t.participantById(m.awayId)?.name ?? 'Por definir';
      String scoreStr = 'vs';
      if (m.hasFirstLegOnly) {
        scoreStr = 'Ida ${m.sets.first.home}-${m.sets.first.away}';
      } else if (m.isCompleted) {
        if (t.sport.scoreInputMode == ScoreInputMode.sets && m.sets.isNotEmpty) {
          scoreStr = m.sets.map((s) => '${s.home}-${s.away}').join(', ');
        } else if (t.sport.scoreInputMode == ScoreInputMode.chessOutcome) {
          scoreStr = m.isDraw
              ? '½ - ½'
              : (m.winnerId == m.homeId ? '1 - 0' : '0 - 1');
        } else {
          final h = (m.homeScore ?? 0);
          final a = (m.awayScore ?? 0);
          scoreStr =
              '${h == h.roundToDouble() ? h.toInt() : h} - ${a == a.roundToDouble() ? a.toInt() : a}';
        }
        if (m.isWalkover) scoreStr = '$scoreStr (W.O.)';
      }
      matchesBuffer.writeln(
        '<div class="match"><span class="round">${esc.convert(m.roundLabel ?? 'Ronda ${m.round}')}</span><div class="teams"><span>${esc.convert(home)}</span><strong>$scoreStr</strong><span>${esc.convert(away)}</span></div></div>',
      );
    }

    return '''
<!DOCTYPE html>
<html lang="es">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <meta http-equiv="refresh" content="15" />
  <title>${esc.convert(t.name)} · TorneoForge LAN</title>
  <style>
    body { font-family: system-ui, -apple-system, sans-serif; background: #0f172a; color: #f8fafc; margin: 0; padding: 16px; }
    .container { max-width: 720px; margin: 0 auto; }
    .card { background: #1e293b; border-radius: 16px; padding: 16px; margin-bottom: 16px; border: 1px solid #334155; overflow-x: auto; }
    h1 { margin: 0 0 6px; font-size: 1.5rem; }
    .meta { color: #94a3b8; font-size: 0.9rem; margin-bottom: 12px; }
    .btn { display: inline-block; background: #10b981; color: #052e16; font-weight: 700; text-decoration: none; padding: 12px 18px; border-radius: 12px; }
    .champ { background: #422006; border: 1px solid #eab308; color: #fef08a; padding: 10px 14px; border-radius: 12px; margin-bottom: 14px; font-weight: 700; }
    table { width: 100%; border-collapse: collapse; font-size: 0.9rem; }
    th, td { padding: 8px 6px; text-align: left; border-bottom: 1px solid #334155; }
    th { color: #94a3b8; font-size: 0.78rem; text-transform: uppercase; }
    .match { padding: 10px 0; border-bottom: 1px solid #334155; }
    .round { font-size: 0.75rem; color: #38bdf8; display: block; margin-bottom: 4px; }
    .teams { display: flex; justify-content: space-between; align-items: center; gap: 8px; }
    .teams strong { background: #0f172a; padding: 4px 10px; border-radius: 8px; }
  </style>
</head>
<body>
  <div class="container">
    <div class="card">
      <h1>🏆 ${esc.convert(t.name)}</h1>
      <div class="meta">Código: <b>${esc.convert(t.shareCode)}</b> · ${esc.convert(t.sport.name)} · ${esc.convert(t.format.label)}</div>
      ${champ != null ? '<div class="champ">🥇 Campeón: ${esc.convert(champ.name)}</div>' : ''}
      <a class="btn" href="/download.torneo">⬇ Descargar archivo .torneo</a>
    </div>
    $tablesBuffer
    <div class="card">
      <h2>📅 Partidos</h2>
      $matchesBuffer
    </div>
  </div>
</body>
</html>
''';
  }
}
