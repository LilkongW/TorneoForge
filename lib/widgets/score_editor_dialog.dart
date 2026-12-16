import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../engine/tournament_engine.dart';
import '../models/sport_config.dart';
import '../models/tournament_models.dart';

class ScoreEditResult {
  final double homeScore;
  final double awayScore;
  final List<SetScore> sets;
  final List<ScorerEntry> scorers;
  final bool forceDraw;
  final bool isWalkover;
  final bool partialLegOnly;
  final bool saveAndNext;
  final String? tiebreakWinnerId;
  final String? notes;
  final bool clearMatch;

  const ScoreEditResult({
    required this.homeScore,
    required this.awayScore,
    this.sets = const [],
    this.scorers = const [],
    this.forceDraw = false,
    this.isWalkover = false,
    this.partialLegOnly = false,
    this.saveAndNext = false,
    this.tiebreakWinnerId,
    this.notes,
    this.clearMatch = false,
  });

  const ScoreEditResult.clear()
      : homeScore = 0,
        awayScore = 0,
        sets = const [],
        scorers = const [],
        forceDraw = false,
        isWalkover = false,
        partialLegOnly = false,
        saveAndNext = false,
        tiebreakWinnerId = null,
        notes = null,
        clearMatch = true;
}

Future<ScoreEditResult?> showScoreEditorDialog({
  required BuildContext context,
  required Tournament tournament,
  required MatchRecord match,
  int walkoverWinScore = 3,
  bool hasNextPendingMatch = false,
}) {
  return showModalBottomSheet<ScoreEditResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => _ScoreEditorSheet(
      tournament: tournament,
      match: match,
      walkoverWinScore: walkoverWinScore,
      hasNextPendingMatch: hasNextPendingMatch,
    ),
  );
}

class _ScoreEditorSheet extends StatefulWidget {
  final Tournament tournament;
  final MatchRecord match;
  final int walkoverWinScore;
  final bool hasNextPendingMatch;

  const _ScoreEditorSheet({
    required this.tournament,
    required this.match,
    required this.walkoverWinScore,
    required this.hasNextPendingMatch,
  });

  @override
  State<_ScoreEditorSheet> createState() => _ScoreEditorSheetState();
}

class _ScoreEditorSheetState extends State<_ScoreEditorSheet> {
  late int _homeNumeric;
  late int _awayNumeric;
  late List<SetScore> _sets;
  late List<ScorerEntry> _scorers;
  bool _showScorersPanel = false;
  bool _partialLegOnly = false;
  bool _autoNextInChess = false;
  String? _tiebreakWinnerId;
  late TextEditingController _notesController;
  final _scorerNameController = TextEditingController();
  late String _scorerTeamId;
  int _scorerCount = 1;
  int _activeSetIdx = 0;
  bool _activeSetHome = true;

  bool get _isKnockout =>
      widget.match.stage == MatchStage.winners ||
      widget.match.stage == MatchStage.losers ||
      widget.match.stage == MatchStage.thirdPlace ||
      widget.match.stage == MatchStage.grandFinal ||
      widget.match.stage == MatchStage.grandFinalReset;

  @override
  void initState() {
    super.initState();
    final sport = widget.tournament.sport;
    _homeNumeric = (widget.match.homeScore ?? 0).round();
    _awayNumeric = (widget.match.awayScore ?? 0).round();

    if (widget.match.isTwoLegged &&
        sport.scoreInputMode == ScoreInputMode.numeric) {
      if (widget.match.sets.length >= 2) {
        _sets = List<SetScore>.from(widget.match.sets.take(2));
      } else if (widget.match.sets.length == 1) {
        _sets = [
          widget.match.sets.first,
          const SetScore(home: 0, away: 0),
        ];
      } else {
        _sets = [
          const SetScore(home: 0, away: 0),
          const SetScore(home: 0, away: 0),
        ];
      }
      _partialLegOnly = false;
    } else if (sport.scoreInputMode == ScoreInputMode.sets) {
      if (widget.match.sets.isNotEmpty) {
        _sets = List<SetScore>.from(widget.match.sets);
      } else {
        final minSets = ((sport.bestOfSets + 1) ~/ 2).clamp(1, 5);
        _sets = List.generate(
          minSets,
          (_) => const SetScore(home: 0, away: 0),
        );
      }
    } else {
      _sets = widget.match.sets.isNotEmpty
          ? List<SetScore>.from(widget.match.sets)
          : [const SetScore(home: 0, away: 0)];
    }

    _scorers = List<ScorerEntry>.from(widget.match.scorers);
    _showScorersPanel = _scorers.isNotEmpty;
    _scorerTeamId = widget.match.homeId ?? '';
    _tiebreakWinnerId = widget.match.winnerId;
    _notesController = TextEditingController(text: widget.match.notes ?? '');
  }

  @override
  void dispose() {
    _notesController.dispose();
    _scorerNameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final homeName =
        widget.tournament.participantById(widget.match.homeId)?.name ?? 'Local';
    final awayName =
        widget.tournament.participantById(widget.match.awayId)?.name ??
            'Visitante';
    final sport = widget.tournament.sport;
    final screenHeight = MediaQuery.of(context).size.height;
    final keyboardInset = MediaQuery.of(context).viewInsets.bottom;

    return ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: screenHeight * 0.56,
        maxHeight: screenHeight * 0.92,
      ),
      child: Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 14,
          bottom: keyboardInset + 24,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 5,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: Colors.grey.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
              Text(
                widget.match.roundLabel ?? 'Registrar resultado',
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: sport.accentColor,
                      fontWeight: FontWeight.w700,
                    ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                sport.scoreInputMode == ScoreInputMode.chessOutcome
                    ? '⬜ $homeName  vs  ⬛ $awayName'
                    : '$homeName vs $awayName',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              if (sport.scoreInputMode == ScoreInputMode.chessOutcome)
                _buildChessControls(homeName, awayName)
              else if (sport.scoreInputMode == ScoreInputMode.sets)
                _buildSetsControls(homeName, awayName, sport)
              else if (widget.match.isTwoLegged)
                _buildTwoLeggedNumericControls(homeName, awayName, sport)
              else
                _buildNumericControls(homeName, awayName, sport),
              const SizedBox(height: 16),
              if (widget.tournament.isTeamMode &&
                  sport.scoreInputMode != ScoreInputMode.chessOutcome)
                _buildScorersSection(homeName, awayName, sport),
              const SizedBox(height: 12),
              TextField(
                controller: _notesController,
                decoration: const InputDecoration(
                  labelText: 'Nota opcional (ej. cancha, horario, penales)',
                  prefixIcon: Icon(Icons.notes_outlined),
                ),
              ),
              const SizedBox(height: 20),
              if (sport.scoreInputMode != ScoreInputMode.chessOutcome) ...[
                if (widget.hasNextPendingMatch)
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 15),
                          ),
                          onPressed: () => _submitScore(),
                          icon: const Icon(Icons.check_circle_outline),
                          label: const Text('Guardar'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton.tonalIcon(
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 15),
                          ),
                          onPressed: () => _submitScore(saveAndNext: true),
                          icon: const Icon(Icons.skip_next_rounded),
                          label: const Text('Guardar y sig.'),
                        ),
                      ),
                    ],
                  )
                else
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                    onPressed: () => _submitScore(),
                    icon: const Icon(Icons.check_circle_outline),
                    label: Text(
                      _partialLegOnly && widget.match.isTwoLegged
                          ? 'Guardar solo Ida'
                          : 'Guardar Resultado',
                    ),
                  ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _submitWalkover(true, sport),
                      icon: const Icon(Icons.flag_outlined, size: 18),
                      label: Text(
                        'W.O. $homeName',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _submitWalkover(false, sport),
                      icon: const Icon(Icons.flag_outlined, size: 18),
                      label: Text(
                        'W.O. $awayName',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
              ),
              if (widget.match.isCompleted || widget.match.hasFirstLegOnly) ...[
                const SizedBox(height: 10),
                TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
                  onPressed: () =>
                      Navigator.pop(context, const ScoreEditResult.clear()),
                  icon: const Icon(Icons.restart_alt),
                  label: const Text('Limpiar / Reabrir partido'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _submitWalkover(bool homeWins, SportConfig sport) {
    final winScore =
        sport.effectiveWalkoverScore(widget.walkoverWinScore).toDouble();
    final sets = sport.scoreInputMode == ScoreInputMode.sets
        ? List.generate(
            (sport.bestOfSets + 1) ~/ 2,
            (_) => SetScore(
              home: homeWins ? winScore.toInt() : 0,
              away: homeWins ? 0 : winScore.toInt(),
            ),
          )
        : (widget.match.isTwoLegged
            ? [
                SetScore(
                  home: homeWins ? winScore.toInt() : 0,
                  away: homeWins ? 0 : winScore.toInt(),
                ),
                const SetScore(home: 0, away: 0),
              ]
            : const <SetScore>[]);
    final customNote = _notesController.text.trim();
    Navigator.pop(
      context,
      ScoreEditResult(
        homeScore: homeWins ? winScore : 0.0,
        awayScore: homeWins ? 0.0 : winScore,
        sets: sets,
        isWalkover: true,
        saveAndNext: widget.hasNextPendingMatch && _autoNextInChess,
        notes: customNote.isEmpty ? 'Victoria por W.O.' : customNote,
      ),
    );
  }

  Widget _buildChessControls(String homeName, String awayName) {
    final allowDraw = widget.tournament.sport.allowDraws && !_isKnockout;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(padding: const EdgeInsets.all(18)),
          onPressed: () {
            Navigator.pop(
              context,
              ScoreEditResult(
                homeScore: 1.0,
                awayScore: 0.0,
                saveAndNext: _autoNextInChess,
                notes: _notesController.text.trim().isEmpty
                    ? null
                    : _notesController.text.trim(),
              ),
            );
          },
          icon: const Icon(Icons.looks_one),
          label: Text('1 - 0  ·  Ganan Blancas ($homeName)'),
        ),
        if (allowDraw) ...[
          const SizedBox(height: 12),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(padding: const EdgeInsets.all(18)),
            onPressed: () {
              Navigator.pop(
                context,
                ScoreEditResult(
                  homeScore: 0.5,
                  awayScore: 0.5,
                  forceDraw: true,
                  saveAndNext: _autoNextInChess,
                  notes: _notesController.text.trim().isEmpty
                      ? null
                      : _notesController.text.trim(),
                ),
              );
            },
            icon: const Icon(Icons.handshake_outlined),
            label: const Text('½ - ½  ·  Tablas (Empate)'),
          ),
        ],
        const SizedBox(height: 12),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(padding: const EdgeInsets.all(18)),
          onPressed: () {
            Navigator.pop(
              context,
              ScoreEditResult(
                homeScore: 0.0,
                awayScore: 1.0,
                saveAndNext: _autoNextInChess,
                notes: _notesController.text.trim().isEmpty
                    ? null
                    : _notesController.text.trim(),
              ),
            );
          },
          icon: const Icon(Icons.looks_two),
          label: Text('0 - 1  ·  Ganan Negras ($awayName)'),
        ),
        if (widget.hasNextPendingMatch) ...[
          const SizedBox(height: 10),
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'Abrir siguiente partida pendiente automáticamente',
              style: TextStyle(fontSize: 13),
            ),
            value: _autoNextInChess,
            onChanged: (v) => setState(() => _autoNextInChess = v),
          ),
        ],
      ],
    );
  }

  Widget _buildNumericControls(
    String homeName,
    String awayName,
    SportConfig sport,
  ) {
    final needsTiebreakWinner = _homeNumeric == _awayNumeric &&
        (_isKnockout || !sport.allowDraws);
    final quickSteps = sport.quickScoreIncrements;

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _StepperBox(
                label: homeName,
                unit: sport.scoreUnitLabel,
                value: _homeNumeric,
                quickIncrements: quickSteps,
                onChanged: (v) => setState(() => _homeNumeric = v),
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 6),
              child: Text(
                ':',
                style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
              ),
            ),
            Expanded(
              child: _StepperBox(
                label: awayName,
                unit: sport.scoreUnitLabel,
                value: _awayNumeric,
                quickIncrements: quickSteps,
                onChanged: (v) => setState(() => _awayNumeric = v),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'Toca el número para escribir directo con el teclado',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        if (needsTiebreakWinner) ...[
          const SizedBox(height: 16),
          _TiebreakWinnerBox(
            homeName: homeName,
            awayName: awayName,
            homeId: widget.match.homeId,
            awayId: widget.match.awayId,
            selectedId: _tiebreakWinnerId,
            message: _isKnockout
                ? 'Empate en eliminatoria: elige ganador por desempate / penales'
                : 'Este deporte no permite empates: elige ganador en prórroga / desempate',
            onSelect: (id) => setState(() => _tiebreakWinnerId = id),
          ),
        ],
      ],
    );
  }

  Widget _buildSetsControls(
    String homeName,
    String awayName,
    SportConfig sport,
  ) {
    var homeSetsWon = 0;
    var awaySetsWon = 0;
    for (final s in _sets) {
      if (s.home > s.away) homeSetsWon++;
      if (s.away > s.home) awaySetsWon++;
    }
    final presets = sport.quickSetPresets;
    final setsNeeded = (sport.bestOfSets + 1) ~/ 2;
    final needsDecider =
        homeSetsWon == awaySetsWon && _sets.length < sport.bestOfSets;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
          decoration: BoxDecoration(
            color: sport.accentColor.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  homeName,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  '$homeSetsWon  -  $awaySetsWon',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  awayName,
                  textAlign: TextAlign.end,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Text(
          sport.volleyballPointRule
              ? 'Al mejor de ${sport.bestOfSets} sets · 3-0/3-1 = 3 pts · 3-2 = 2 pts / 1 pt'
              : (sport.supportSuperTiebreak
                  ? 'Al mejor de ${sport.bestOfSets} sets (acepta Super Tiebreak a 10 pts)'
                  : 'Al mejor de ${sport.bestOfSets} sets · gana quien llegue a $setsNeeded'),
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall,
        ),
        if (presets.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            alignment: WrapAlignment.center,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Atajo Set ${_activeSetIdx + 1} (${_activeSetHome ? homeName : awayName}):',
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ),
              for (final p in presets)
                ActionChip(
                  visualDensity: VisualDensity.compact,
                  label: Text('$p'),
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    setState(() {
                      if (_activeSetIdx < _sets.length) {
                        final cur = _sets[_activeSetIdx];
                        _sets[_activeSetIdx] = _activeSetHome
                            ? SetScore(home: p, away: cur.away)
                            : SetScore(home: cur.home, away: p);
                      }
                    });
                  },
                ),
            ],
          ),
        ],
        const SizedBox(height: 12),
        for (var i = 0; i < _sets.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: [
                SizedBox(
                  width: 54,
                  child: Text(
                    sport.supportSuperTiebreak &&
                            i == sport.bestOfSets - 1
                        ? 'STB ${i + 1}'
                        : 'Set ${i + 1}',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: i == _activeSetIdx ? sport.accentColor : null,
                    ),
                  ),
                ),
                Expanded(
                  child: _MiniSetStepper(
                    value: _sets[i].home,
                    isFocused: i == _activeSetIdx && _activeSetHome,
                    onFocus: () => setState(() {
                      _activeSetIdx = i;
                      _activeSetHome = true;
                    }),
                    onChanged: (v) {
                      setState(() {
                        _activeSetIdx = i;
                        _activeSetHome = true;
                        _sets[i] = SetScore(home: v, away: _sets[i].away);
                      });
                    },
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6),
                  child: Text('-'),
                ),
                Expanded(
                  child: _MiniSetStepper(
                    value: _sets[i].away,
                    isFocused: i == _activeSetIdx && !_activeSetHome,
                    onFocus: () => setState(() {
                      _activeSetIdx = i;
                      _activeSetHome = false;
                    }),
                    onChanged: (v) {
                      setState(() {
                        _activeSetIdx = i;
                        _activeSetHome = false;
                        _sets[i] = SetScore(home: _sets[i].home, away: v);
                      });
                    },
                  ),
                ),
                if (_sets.length > 1)
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    constraints:
                        const BoxConstraints(minWidth: 32, minHeight: 32),
                    padding: EdgeInsets.zero,
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () {
                      setState(() {
                        _sets.removeAt(i);
                        if (_activeSetIdx >= _sets.length) {
                          _activeSetIdx = _sets.length - 1;
                        }
                      });
                    },
                  ),
              ],
            ),
          ),
        if (_sets.length < sport.bestOfSets)
          TextButton.icon(
            onPressed: () {
              setState(() {
                _sets.add(const SetScore(home: 0, away: 0));
                _activeSetIdx = _sets.length - 1;
              });
            },
            icon: const Icon(Icons.add),
            label: Text(
              needsDecider
                  ? 'Agregar Set ${_sets.length + 1} (decisivo)'
                  : 'Agregar Set',
            ),
          ),
      ],
    );
  }

  void _submitScore({bool saveAndNext = false}) {
    final sport = widget.tournament.sport;
    final notes = _notesController.text.trim().isEmpty
        ? null
        : _notesController.text.trim();

    if (sport.scoreInputMode == ScoreInputMode.sets) {
      final nonEmptySets =
          _sets.where((s) => s.home > 0 || s.away > 0).toList();
      if (nonEmptySets.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Ingresa el marcador de al menos un set.')),
        );
        return;
      }
      var homeSets = 0;
      var awaySets = 0;
      for (final s in nonEmptySets) {
        if (s.home > s.away) {
          homeSets++;
        } else if (s.away > s.home) {
          awaySets++;
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Un set individual no puede terminar empatado.'),
            ),
          );
          return;
        }
      }
      if (homeSets == awaySets) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Debe haber un ganador en sets (agrega el set decisivo).',
            ),
          ),
        );
        return;
      }
      HapticFeedback.mediumImpact();
      Navigator.pop(
        context,
        ScoreEditResult(
          homeScore: homeSets.toDouble(),
          awayScore: awaySets.toDouble(),
          sets: nonEmptySets,
          scorers: _scorers,
          saveAndNext: saveAndNext,
          notes: notes,
        ),
      );
      return;
    }

    if (widget.match.isTwoLegged && sport.scoreInputMode == ScoreInputMode.numeric) {
      if (_partialLegOnly) {
        HapticFeedback.mediumImpact();
        Navigator.pop(
          context,
          ScoreEditResult(
            homeScore: _sets[0].home.toDouble(),
            awayScore: _sets[0].away.toDouble(),
            sets: [_sets[0]],
            scorers: _scorers,
            partialLegOnly: true,
            saveAndNext: saveAndNext,
            notes: notes,
          ),
        );
        return;
      }
      final aggHome = _sets[0].home + _sets[1].home;
      final aggAway = _sets[0].away + _sets[1].away;
      final needsTiebreak = aggHome == aggAway;
      if (needsTiebreak && _tiebreakWinnerId == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content:
                Text('Empate global: elige quién pasa por penales / desempate.'),
          ),
        );
        return;
      }
      HapticFeedback.mediumImpact();
      Navigator.pop(
        context,
        ScoreEditResult(
          homeScore: aggHome.toDouble(),
          awayScore: aggAway.toDouble(),
          sets: _sets.take(2).toList(),
          scorers: _scorers,
          saveAndNext: saveAndNext,
          tiebreakWinnerId: needsTiebreak ? _tiebreakWinnerId : null,
          notes: notes,
        ),
      );
      return;
    }

    final needsTiebreak =
        _homeNumeric == _awayNumeric && (_isKnockout || !sport.allowDraws);
    if (needsTiebreak && _tiebreakWinnerId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Selecciona quién ganó el desempate / penales.'),
        ),
      );
      return;
    }

    HapticFeedback.mediumImpact();
    Navigator.pop(
      context,
      ScoreEditResult(
        homeScore: _homeNumeric.toDouble(),
        awayScore: _awayNumeric.toDouble(),
        scorers: _scorers,
        forceDraw: _homeNumeric == _awayNumeric && !needsTiebreak,
        saveAndNext: saveAndNext,
        tiebreakWinnerId: needsTiebreak ? _tiebreakWinnerId : null,
        notes: notes,
      ),
    );
  }

  Widget _buildTwoLeggedNumericControls(
    String homeName,
    String awayName,
    SportConfig sport,
  ) {
    final aggHome = _partialLegOnly ? _sets[0].home : (_sets[0].home + _sets[1].home);
    final aggAway = _partialLegOnly ? _sets[0].away : (_sets[0].away + _sets[1].away);
    final needsTiebreakWinner = !_partialLegOnly && aggHome == aggAway;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
          decoration: BoxDecoration(
            color: sport.accentColor.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  homeName,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  _partialLegOnly
                      ? 'Ida: ${_sets[0].home} - ${_sets[0].away}'
                      : 'Global: $aggHome - $aggAway',
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 16,
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  awayName,
                  textAlign: TextAlign.end,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: const Text(
            'Solo se jugó la Ida (no cerrar llave todavía)',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          value: _partialLegOnly,
          onChanged: (v) => setState(() => _partialLegOnly = v),
        ),
        const SizedBox(height: 6),
        for (var i = 0; i < (_partialLegOnly ? 1 : 2); i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: [
                SizedBox(
                  width: 56,
                  child: Text(
                    i == 0 ? 'Ida' : 'Vuelta',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                Expanded(
                  child: _MiniSetStepper(
                    value: _sets[i].home,
                    onChanged: (v) {
                      HapticFeedback.selectionClick();
                      setState(() {
                        _sets[i] = SetScore(home: v, away: _sets[i].away);
                      });
                    },
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6),
                  child: Text('-'),
                ),
                Expanded(
                  child: _MiniSetStepper(
                    value: _sets[i].away,
                    onChanged: (v) {
                      HapticFeedback.selectionClick();
                      setState(() {
                        _sets[i] = SetScore(home: _sets[i].home, away: v);
                      });
                    },
                  ),
                ),
              ],
            ),
          ),
        if (needsTiebreakWinner) ...[
          const SizedBox(height: 10),
          _TiebreakWinnerBox(
            homeName: homeName,
            awayName: awayName,
            homeId: widget.match.homeId,
            awayId: widget.match.awayId,
            selectedId: _tiebreakWinnerId,
            message: 'Empate en el global: elige ganador por penales / desempate',
            onSelect: (id) => setState(() => _tiebreakWinnerId = id),
          ),
        ],
      ],
    );
  }

  Widget _buildScorersSection(
    String homeName,
    String awayName,
    SportConfig sport,
  ) {
    final knownForSelected = _scorerTeamId.isEmpty
        ? const <String>[]
        : TournamentEngine.knownScorersForParticipant(
            widget.tournament,
            _scorerTeamId,
          );
    final homeEntered = _scorers
        .where((s) => s.participantId == widget.match.homeId)
        .fold<int>(0, (sum, s) => sum + s.count);
    final awayEntered = _scorers
        .where((s) => s.participantId == widget.match.awayId)
        .fold<int>(0, (sum, s) => sum + s.count);

    final bool exceedsScore;
    if (sport.scoreInputMode == ScoreInputMode.numeric &&
        !widget.match.isTwoLegged) {
      exceedsScore = homeEntered > _homeNumeric || awayEntered > _awayNumeric;
    } else if (widget.match.isTwoLegged) {
      final hAgg = _partialLegOnly ? _sets[0].home : (_sets[0].home + _sets[1].home);
      final aAgg = _partialLegOnly ? _sets[0].away : (_sets[0].away + _sets[1].away);
      exceedsScore = homeEntered > hAgg || awayEntered > aAgg;
    } else {
      exceedsScore = false;
    }

    return Card(
      margin: EdgeInsets.zero,
      child: Column(
        children: [
          SwitchListTile(
            dense: true,
            title: Text(
              '${sport.scorerRoleLabel} (${_scorers.length})',
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            ),
            value: _showScorersPanel,
            onChanged: (v) => setState(() => _showScorersPanel = v),
          ),
          if (_showScorersPanel)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: Text(homeName),
                        selected: _scorerTeamId == widget.match.homeId,
                        onSelected: (_) => setState(
                          () => _scorerTeamId = widget.match.homeId ?? '',
                        ),
                      ),
                      ChoiceChip(
                        label: Text(awayName),
                        selected: _scorerTeamId == widget.match.awayId,
                        onSelected: (_) => setState(
                          () => _scorerTeamId = widget.match.awayId ?? '',
                        ),
                      ),
                    ],
                  ),
                  if (knownForSelected.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        for (final known in knownForSelected.take(8))
                          ActionChip(
                            visualDensity: VisualDensity.compact,
                            label: Text('+ $known'),
                            onPressed: () {
                              setState(() {
                                _scorers.add(
                                  ScorerEntry(
                                    playerName: known,
                                    participantId: _scorerTeamId,
                                    count: _scorerCount,
                                  ),
                                );
                                _scorerCount = 1;
                              });
                            },
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _scorerNameController,
                          textCapitalization: TextCapitalization.words,
                          decoration: const InputDecoration(
                            labelText: 'Jugador',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filledTonal(
                        visualDensity: VisualDensity.compact,
                        onPressed: _scorerCount > 1
                            ? () => setState(() => _scorerCount--)
                            : null,
                        icon: const Icon(Icons.remove, size: 16),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Text(
                          '$_scorerCount',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                      IconButton.filledTonal(
                        visualDensity: VisualDensity.compact,
                        onPressed: () => setState(() => _scorerCount++),
                        icon: const Icon(Icons.add, size: 16),
                      ),
                      const SizedBox(width: 4),
                      IconButton.filled(
                        visualDensity: VisualDensity.compact,
                        onPressed: () {
                          final name = _scorerNameController.text.trim();
                          if (name.isEmpty || _scorerTeamId.isEmpty) return;
                          setState(() {
                            _scorers.add(
                              ScorerEntry(
                                playerName: name,
                                participantId: _scorerTeamId,
                                count: _scorerCount,
                              ),
                            );
                            _scorerNameController.clear();
                            _scorerCount = 1;
                          });
                        },
                        icon: const Icon(Icons.add_task, size: 18),
                      ),
                    ],
                  ),
                  if (exceedsScore) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Aviso: los ${sport.scoreUnitLabel.toLowerCase()} asignados superan el marcador del partido.',
                      style: const TextStyle(
                        color: Colors.amber,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  if (_scorers.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (var i = 0; i < _scorers.length; i++)
                          InputChip(
                            label: Text(
                              '${_scorers[i].playerName} (${_scorers[i].count})',
                            ),
                            onDeleted: () {
                              setState(() => _scorers.removeAt(i));
                            },
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _TiebreakWinnerBox extends StatelessWidget {
  final String homeName;
  final String awayName;
  final String? homeId;
  final String? awayId;
  final String? selectedId;
  final String message;
  final ValueChanged<String?> onSelect;

  const _TiebreakWinnerBox({
    required this.homeName,
    required this.awayName,
    required this.homeId,
    required this.awayId,
    required this.selectedId,
    required this.message,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.amber.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.amber.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            message,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(
                label: Text(homeName),
                selected: selectedId == homeId,
                onSelected: (_) => onSelect(homeId),
              ),
              ChoiceChip(
                label: Text(awayName),
                selected: selectedId == awayId,
                onSelected: (_) => onSelect(awayId),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StepperBox extends StatefulWidget {
  final String label;
  final String unit;
  final int value;
  final List<int> quickIncrements;
  final ValueChanged<int> onChanged;

  const _StepperBox({
    required this.label,
    required this.unit,
    required this.value,
    this.quickIncrements = const [],
    required this.onChanged,
  });

  @override
  State<_StepperBox> createState() => _StepperBoxState();
}

class _StepperBoxState extends State<_StepperBox> {
  late TextEditingController _ctrl;
  final _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: '${widget.value}');
    _focusNode.addListener(() {
      if (_focusNode.hasFocus) {
        _ctrl.selection = TextSelection(
          baseOffset: 0,
          extentOffset: _ctrl.text.length,
        );
      } else if (_ctrl.text.trim().isEmpty) {
        _ctrl.text = '${widget.value}';
      }
    });
  }

  @override
  void didUpdateWidget(covariant _StepperBox oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value && !_focusNode.hasFocus) {
      _ctrl.text = '${widget.value}';
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
      decoration: BoxDecoration(
        color: Theme.of(context)
            .colorScheme
            .surfaceContainerHighest
            .withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Text(
            widget.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          Text(
            widget.unit,
            style: Theme.of(context).textTheme.labelSmall,
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton.filledTonal(
                  visualDensity: VisualDensity.compact,
                  constraints:
                      const BoxConstraints(minWidth: 36, minHeight: 36),
                  onPressed: widget.value > 0
                      ? () {
                          HapticFeedback.selectionClick();
                          _focusNode.unfocus();
                          widget.onChanged(widget.value - 1);
                        }
                      : null,
                  icon: const Icon(Icons.remove, size: 18),
                ),
                SizedBox(
                  width: 54,
                  child: TextField(
                    controller: _ctrl,
                    focusNode: _focusNode,
                    textAlign: TextAlign.center,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(4),
                    ],
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                    ),
                    decoration: const InputDecoration(
                      isDense: true,
                      border: InputBorder.none,
                      filled: false,
                      contentPadding: EdgeInsets.symmetric(vertical: 4),
                    ),
                    onChanged: (raw) {
                      final parsed = int.tryParse(raw);
                      if (parsed != null) widget.onChanged(parsed);
                    },
                  ),
                ),
                IconButton.filledTonal(
                  visualDensity: VisualDensity.compact,
                  constraints:
                      const BoxConstraints(minWidth: 36, minHeight: 36),
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    _focusNode.unfocus();
                    widget.onChanged(widget.value + 1);
                  },
                  icon: const Icon(Icons.add, size: 18),
                ),
              ],
            ),
          ),
          if (widget.quickIncrements.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 4,
              alignment: WrapAlignment.center,
              children: [
                for (final step in widget.quickIncrements)
                  ActionChip(
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    label: Text(
                      '+$step',
                      style: const TextStyle(fontSize: 11),
                    ),
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      _focusNode.unfocus();
                      widget.onChanged(widget.value + step);
                    },
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _MiniSetStepper extends StatefulWidget {
  final int value;
  final bool isFocused;
  final VoidCallback? onFocus;
  final ValueChanged<int> onChanged;

  const _MiniSetStepper({
    required this.value,
    this.isFocused = false,
    this.onFocus,
    required this.onChanged,
  });

  @override
  State<_MiniSetStepper> createState() => _MiniSetStepperState();
}

class _MiniSetStepperState extends State<_MiniSetStepper> {
  late TextEditingController _ctrl;
  final _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: '${widget.value}');
    _focusNode.addListener(() {
      if (_focusNode.hasFocus) {
        widget.onFocus?.call();
        _ctrl.selection = TextSelection(
          baseOffset: 0,
          extentOffset: _ctrl.text.length,
        );
      } else if (_ctrl.text.trim().isEmpty) {
        _ctrl.text = '${widget.value}';
      }
    });
  }

  @override
  void didUpdateWidget(covariant _MiniSetStepper oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value && !_focusNode.hasFocus) {
      _ctrl.text = '${widget.value}';
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context)
            .colorScheme
            .surfaceContainerHighest
            .withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(10),
        border: widget.isFocused
            ? Border.all(
                color: Theme.of(context)
                    .colorScheme
                    .primary
                    .withValues(alpha: 0.6),
              )
            : null,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          IconButton(
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints(minWidth: 30, minHeight: 32),
            padding: EdgeInsets.zero,
            onPressed: widget.value > 0
                ? () {
                    _focusNode.unfocus();
                    widget.onFocus?.call();
                    widget.onChanged(widget.value - 1);
                  }
                : null,
            icon: const Icon(Icons.remove, size: 17),
          ),
          Expanded(
            child: TextField(
              controller: _ctrl,
              focusNode: _focusNode,
              textAlign: TextAlign.center,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(3),
              ],
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              decoration: const InputDecoration(
                isDense: true,
                border: InputBorder.none,
                filled: false,
                contentPadding: EdgeInsets.symmetric(vertical: 4),
              ),
              onChanged: (raw) {
                final parsed = int.tryParse(raw);
                if (parsed != null) widget.onChanged(parsed);
              },
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints(minWidth: 30, minHeight: 32),
            padding: EdgeInsets.zero,
            onPressed: () {
              _focusNode.unfocus();
              widget.onFocus?.call();
              widget.onChanged(widget.value + 1);
            },
            icon: const Icon(Icons.add, size: 17),
          ),
        ],
      ),
    );
  }
}
