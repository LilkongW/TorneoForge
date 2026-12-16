import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';
import '../engine/tournament_engine.dart';
import '../models/sport_config.dart';
import '../models/tournament_models.dart';

class PdfExportService {
  static Future<void> shareTournamentPdf(Tournament tournament) async {
    final doc = pw.Document();
    final champ = TournamentEngine.detectChampion(tournament);
    final topScorers = TournamentEngine.calculateTopScorers(tournament);

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        build: (context) => [
          pw.Container(
            padding: const pw.EdgeInsets.all(14),
            decoration: pw.BoxDecoration(
              color: PdfColors.blueGrey900,
              borderRadius: pw.BorderRadius.circular(8),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  tournament.name,
                  style: pw.TextStyle(
                    fontSize: 20,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.white,
                  ),
                ),
                pw.SizedBox(height: 4),
                pw.Text(
                  '${tournament.sport.name} · ${tournament.format.label} · Código: ${tournament.shareCode}',
                  style: const pw.TextStyle(
                    fontSize: 10,
                    color: PdfColors.grey300,
                  ),
                ),
                if (tournament.description != null) ...[
                  pw.SizedBox(height: 2),
                  pw.Text(
                    tournament.description!,
                    style: const pw.TextStyle(
                      fontSize: 10,
                      color: PdfColors.grey300,
                    ),
                  ),
                ],
                if (champ != null) ...[
                  pw.SizedBox(height: 8),
                  pw.Text(
                    'CAMPEÓN: ${champ.name}',
                    style: pw.TextStyle(
                      fontSize: 12,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.amber,
                    ),
                  ),
                ],
              ],
            ),
          ),
          pw.SizedBox(height: 16),
          if (tournament.format == TournamentFormat.groupsAndPlayoffs) ...[
            for (final gid in _sortedGroupIds(tournament)) ...[
              pw.Text(
                'Tabla · Grupo $gid',
                style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
              ),
              pw.SizedBox(height: 6),
              _buildStandingsPdfTable(
                standings: TournamentEngine.calculateStandings(
                  participants: tournament.participants
                      .where((p) => (p.groupId ?? 'A') == gid)
                      .toList(),
                  matches: tournament.matches
                      .where((m) => m.stage == MatchStage.group && m.groupId == gid)
                      .toList(),
                  sport: tournament.sport,
                ),
                sport: tournament.sport,
              ),
              pw.SizedBox(height: 12),
            ],
          ] else if (tournament.format != TournamentFormat.singleElimination &&
              tournament.format != TournamentFormat.doubleElimination) ...[
            pw.Text(
              'Tabla de Posiciones',
              style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 6),
            _buildStandingsPdfTable(
              standings: TournamentEngine.calculateStandings(
                participants: tournament.participants,
                matches: tournament.matches,
                sport: tournament.sport,
              ),
              sport: tournament.sport,
            ),
            pw.SizedBox(height: 16),
          ],
          if (topScorers.isNotEmpty) ...[
            pw.Text(
              'Tabla de ${tournament.sport.scorerRoleLabel}',
              style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 6),
            pw.TableHelper.fromTextArray(
              headerStyle: pw.TextStyle(
                fontWeight: pw.FontWeight.bold,
                fontSize: 9,
                color: PdfColors.white,
              ),
              headerDecoration: const pw.BoxDecoration(
                color: PdfColors.blueGrey700,
              ),
              cellStyle: const pw.TextStyle(fontSize: 9),
              headers: ['#', 'Jugador', 'Equipo', tournament.sport.scoreUnitLabel],
              data: [
                for (var i = 0; i < topScorers.length && i < 15; i++)
                  [
                    '${i + 1}',
                    topScorers[i].playerName,
                    tournament.participantById(topScorers[i].participantId)?.name ?? '-',
                    '${topScorers[i].count}',
                  ],
              ],
            ),
            pw.SizedBox(height: 16),
          ],
          pw.Text(
            'Calendario y Resultados',
            style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            headerStyle: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              fontSize: 9,
              color: PdfColors.white,
            ),
            headerDecoration: const pw.BoxDecoration(
              color: PdfColors.blueGrey800,
            ),
            cellStyle: const pw.TextStyle(fontSize: 9),
            headers: const ['Ronda', 'Local', 'Marcador', 'Visitante', 'Horario'],
            data: [
              for (final m in tournament.matches.where((m) => !m.isBye))
                [
                  m.roundLabel ?? 'Ronda ${m.round}',
                  tournament.participantById(m.homeId)?.name ?? 'Por definir',
                  _formatMatchScore(tournament.sport, m),
                  tournament.participantById(m.awayId)?.name ?? 'Por definir',
                  _formatSchedule(m),
                ],
            ],
          ),
          pw.SizedBox(height: 12),
          pw.Text(
            'Generado con TorneoForge',
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
          ),
        ],
      ),
    );

    final bytes = await doc.save();
    final safeName = tournament.name
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9_-]+'), '_')
        .replaceAll(RegExp(r'^_|_$'), '');
    final fileName = safeName.isEmpty ? 'torneo_reporte.pdf' : '${safeName}_reporte.pdf';

    if (kIsWeb) {
      await SharePlus.instance.share(
        ShareParams(text: 'Reporte PDF de ${tournament.name}'),
      );
      return;
    }

    final tempDir = await getTemporaryDirectory();
    final pdfFile = File('${tempDir.path}${Platform.pathSeparator}$fileName');
    await pdfFile.writeAsBytes(bytes);

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(pdfFile.path, mimeType: 'application/pdf')],
        text: '📄 Reporte oficial de "${tournament.name}" (${tournament.shareCode})',
        subject: fileName,
      ),
    );
  }

  static List<String> _sortedGroupIds(Tournament t) {
    final ids = t.participants.map((p) => p.groupId ?? 'A').toSet().toList()
      ..sort();
    return ids;
  }

  static pw.Widget _buildStandingsPdfTable({
    required List<StandingEntry> standings,
    required SportConfig sport,
  }) {
    final showSets = sport.scoreInputMode == ScoreInputMode.sets;
    final showBhz = sport.tiebreakers.contains(TiebreakerType.buchholz);
    final showSb = sport.tiebreakers.contains(TiebreakerType.sonnebornBerger);
    final isChess = sport.scoreInputMode == ScoreInputMode.chessOutcome;

    final headers = <String>[
      '#',
      'Participante',
      'PJ',
      'G',
      if (sport.allowDraws) 'E',
      'P',
      if (showSets) 'DS',
      if (!isChess) ...['GF', 'GC', 'DIF'],
      if (showBhz) 'BHZ',
      if (showSb) 'SB',
      'PTS',
    ];

    final data = [
      for (var i = 0; i < standings.length; i++)
        [
          '${i + 1}',
          standings[i].participant.name +
              (standings[i].participant.isDropped ? ' (Ret.)' : ''),
          '${standings[i].played}',
          '${standings[i].wins}',
          if (sport.allowDraws) '${standings[i].draws}',
          '${standings[i].losses}',
          if (showSets) '${standings[i].setsDiff}',
          if (!isChess) ...[
            _fmtNum(standings[i].scoreFor),
            _fmtNum(standings[i].scoreAgainst),
            _fmtNum(standings[i].scoreDiff),
          ],
          if (showBhz) _fmtNum(standings[i].buchholz),
          if (showSb) _fmtNum(standings[i].sonnebornBerger),
          _fmtNum(standings[i].points),
        ],
    ];

    return pw.TableHelper.fromTextArray(
      headerStyle: pw.TextStyle(
        fontWeight: pw.FontWeight.bold,
        fontSize: 9,
        color: PdfColors.white,
      ),
      headerDecoration: const pw.BoxDecoration(color: PdfColors.teal700),
      cellStyle: const pw.TextStyle(fontSize: 9),
      headers: headers,
      data: data,
    );
  }

  static String _fmtNum(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);

  static String _formatMatchScore(SportConfig sport, MatchRecord m) {
    if (m.hasFirstLegOnly) {
      return 'Ida: ${m.sets.first.home}-${m.sets.first.away}';
    }
    if (!m.isCompleted) return 'vs';
    final woTag = m.isWalkover ? ' (W.O.)' : '';
    if (sport.scoreInputMode == ScoreInputMode.chessOutcome) {
      if (m.isDraw) return '1/2 - 1/2';
      return (m.winnerId == m.homeId ? '1 - 0' : '0 - 1') + woTag;
    }
    if (sport.scoreInputMode == ScoreInputMode.sets && m.sets.isNotEmpty) {
      return m.sets.map((s) => '${s.home}-${s.away}').join(', ') + woTag;
    }
    if (m.isTwoLegged && m.sets.length >= 2) {
      return '${_fmtNum(m.homeScore ?? 0)} - ${_fmtNum(m.awayScore ?? 0)} '
          '(${m.sets[0].home}-${m.sets[0].away} / ${m.sets[1].home}-${m.sets[1].away})$woTag';
    }
    return '${_fmtNum(m.homeScore ?? 0)} - ${_fmtNum(m.awayScore ?? 0)}$woTag';
  }

  static String _formatSchedule(MatchRecord m) {
    if (m.scheduledAt == null) return '-';
    final dt = m.scheduledAt!;
    final dd = dt.day.toString().padLeft(2, '0');
    final mo = dt.month.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final mi = dt.minute.toString().padLeft(2, '0');
    final venue = (m.venue != null && m.venue!.isNotEmpty) ? ' (${m.venue})' : '';
    return '$dd/$mo $hh:$mi$venue';
  }
}
