import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/sport_config.dart';
import '../models/tournament_models.dart';

class ScoreEditResult {
  final double homeScore;
  final double awayScore;
  final List<SetScore> sets;
  final List<ScorerEntry> scorers;
  final bool forceDraw;
  final String? tiebreakWinnerId;
  final String? notes;
  final bool clearMatch;

  const ScoreEditResult({
    required this.homeScore,
    required this.awayScore,
    this.sets = const [],
    this.scorers = const [],
    this.forceDraw = false,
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
        tiebreakWinnerId = null,
        notes = null,
        clearMatch = true;
}

Future<ScoreEditResult?> showScoreEditorDialog({
  required BuildContext context,
  required Tournament tournament,
  required MatchRecord match,
  int walkoverWinScore = 3,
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
    ),
  );
}

class _ScoreEditorSheet extends StatefulWidget {
  final Tournament tournament;
  final MatchRecord match;
  final int walkoverWinScore;

  const _ScoreEditorSheet({
    required this.tournament,
    required this.match,
    required this.walkoverWinScore,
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
  String? _tiebreakWinnerId;
  late TextEditingController _notesController;
  final _scorerNameController = TextEditingController();
  late String _scorerTeamId;
  int _scorerCount = 1;

  bool get _isKnockout =>
      widget.match.stage == MatchStage.winners ||
      widget.match.stage == MatchStage.losers ||
      widget.match.stage == MatchStage.thirdPlace ||
      widget.match.stage == MatchStage.grandFinal ||
      widget.match.stage == MatchStage.grandFinalReset;

  @override
  void initState() {
    super.initState();
    _homeNumeric = (widget.match.homeScore ?? 0).round();
    _awayNumeric = (widget.match.awayScore ?? 0).round();
    if (widget.match.isTwoLegged &&
        widget.tournament.sport.scoreInputMode == ScoreInputMode.numeric) {
      _sets = widget.match.sets.length >= 2
          ? List<SetScore>.from(widget.match.sets.take(2))
          : [
              const SetScore(home: 0, away: 0),
              const SetScore(home: 0, away: 0),
            ];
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
        maxHeight: screenHeight * 0.9,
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
                  margin: const EdgeInsets.only(bottom: 18),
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
              const SizedBox(height: 8),
              Text(
                '$homeName vs $awayName',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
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
              const SizedBox(height: 22),
              if (sport.scoreInputMode != ScoreInputMode.chessOutcome)
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  onPressed: _submitScore,
                  icon: const Icon(Icons.check_circle_outline),
                  label: const Text('Guardar Resultado'),
                ),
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
              if (widget.match.isCompleted) ...[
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
    final winScore = sport.scoreInputMode == ScoreInputMode.chessOutcome
        ? 1.0
        : (sport.scoreInputMode == ScoreInputMode.sets
            ? ((sport.bestOfSets + 1) ~/ 2).toDouble()
            : widget.walkoverWinScore.toDouble());
    final sets = sport.scoreInputMode == ScoreInputMode.sets
        ? List.generate(
            (sport.bestOfSets + 1) ~/ 2,
            (_) => SetScore(home: homeWins ? 6 : 0, away: homeWins ? 0 : 6),
          )
        : const <SetScore>[];
    final customNote = _notesController.text.trim();
    Navigator.pop(
      context,
      ScoreEditResult(
        homeScore: homeWins ? winScore : 0.0,
        awayScore: homeWins ? 0.0 : winScore,
        sets: sets,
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
                notes: _notesController.text.trim().isEmpty
                    ? null
                    : _notesController.text.trim(),
              ),
            );
          },
          icon: const Icon(Icons.looks_one),
          label: Text('1 - 0  ·  Gana $homeName'),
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
                notes: _notesController.text.trim().isEmpty
                    ? null
                    : _notesController.text.trim(),
              ),
            );
          },
          icon: const Icon(Icons.looks_two),
          label: Text('0 - 1  ·  Gana $awayName'),
        ),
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

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _StepperBox(
                label: homeName,
                unit: sport.scoreUnitLabel,
                value: _homeNumeric,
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
                onChanged: (v) => setState(() => _awayNumeric = v),
              ),
            ),
          ],
        ),
        if (needsTiebreakWinner) ...[
          const SizedBox(height: 18),
          Container(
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
                  _isKnockout
                      ? 'Empate en eliminatoria: elige ganador por desempate / penales'
                      : 'Este deporte no permite empates: elige ganador en desempate / prórroga',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ChoiceChip(
                      label: Text(homeName),
                      selected: _tiebreakWinnerId == widget.match.homeId,
                      onSelected: (_) => setState(
                        () => _tiebreakWinnerId = widget.match.homeId,
                      ),
                    ),
                    ChoiceChip(
                      label: Text(awayName),
                      selected: _tiebreakWinnerId == widget.match.awayId,
                      onSelected: (_) => setState(
                        () => _tiebreakWinnerId = widget.match.awayId,
                      ),
                    ),
                  ],
                ),
              ],
            ),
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
        const SizedBox(height: 14),
        for (var i = 0; i < _sets.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: [
                SizedBox(
                  width: 50,
                  child: Text(
                    'Set ${i + 1}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                Expanded(
                  child: _MiniSetStepper(
                    value: _sets[i].home,
                    onChanged: (v) {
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
                      setState(() {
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
                      setState(() => _sets.removeAt(i));
                    },
                  ),
              ],
            ),
          ),
        if (_sets.length < sport.bestOfSets)
          TextButton.icon(
            onPressed: () {
              setState(() => _sets.add(const SetScore(home: 0, away: 0)));
            },
            icon: const Icon(Icons.add),
            label: const Text('Agregar Set'),
          ),
      ],
    );
  }

  void _submitScore() {
    final sport = widget.tournament.sport;
    final notes = _notesController.text.trim().isEmpty
        ? null
        : _notesController.text.trim();

    if (sport.scoreInputMode == ScoreInputMode.sets) {
      var homeSets = 0;
      var awaySets = 0;
      for (final s in _sets) {
        if (s.home > s.away) homeSets++;
        if (s.away > s.home) awaySets++;
      }
      if (homeSets == awaySets) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Debe haber un ganador en sets (no pueden empatar en sets).',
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
          sets: _sets,
          scorers: _scorers,
          notes: notes,
        ),
      );
      return;
    }

    if (widget.match.isTwoLegged && sport.scoreInputMode == ScoreInputMode.numeric) {
      final aggHome = _sets[0].home + _sets[1].home;
      final aggAway = _sets[0].away + _sets[1].away;
      final needsTiebreak = aggHome == aggAway;
      if (needsTiebreak && _tiebreakWinnerId == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Empate global: elige quién pasa por penales / desempate.'),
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
    final aggHome = _sets[0].home + _sets[1].home;
    final aggAway = _sets[0].away + _sets[1].away;
    final needsTiebreakWinner = aggHome == aggAway;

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
                  'Global: $aggHome - $aggAway',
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
        const SizedBox(height: 14),
        for (var i = 0; i < 2; i++)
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
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.amber.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.amber.withValues(alpha: 0.5)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Empate en el global: elige ganador por penales / desempate',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ChoiceChip(
                      label: Text(homeName),
                      selected: _tiebreakWinnerId == widget.match.homeId,
                      onSelected: (_) => setState(
                        () => _tiebreakWinnerId = widget.match.homeId,
                      ),
                    ),
                    ChoiceChip(
                      label: Text(awayName),
                      selected: _tiebreakWinnerId == widget.match.awayId,
                      onSelected: (_) => setState(
                        () => _tiebreakWinnerId = widget.match.awayId,
                      ),
                    ),
                  ],
                ),
              ],
            ),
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
    return Card(
      margin: EdgeInsets.zero,
      child: Column(
        children: [
          SwitchListTile(
            dense: true,
            title: Text(
              'Goleadores / Anotadores (${_scorers.length})',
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

class _StepperBox extends StatelessWidget {
  final String label;
  final String unit;
  final int value;
  final ValueChanged<int> onChanged;

  const _StepperBox({
    required this.label,
    required this.unit,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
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
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          Text(
            unit,
            style: Theme.of(context).textTheme.labelSmall,
          ),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton.filledTonal(
                  visualDensity: VisualDensity.compact,
                  constraints:
                      const BoxConstraints(minWidth: 36, minHeight: 36),
                  onPressed: value > 0
                      ? () {
                          HapticFeedback.selectionClick();
                          onChanged(value - 1);
                        }
                      : null,
                  icon: const Icon(Icons.remove, size: 18),
                ),
                SizedBox(
                  width: 38,
                  child: Text(
                    '$value',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton.filledTonal(
                  visualDensity: VisualDensity.compact,
                  constraints:
                      const BoxConstraints(minWidth: 36, minHeight: 36),
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    onChanged(value + 1);
                  },
                  icon: const Icon(Icons.add, size: 18),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniSetStepper extends StatelessWidget {
  final int value;
  final ValueChanged<int> onChanged;

  const _MiniSetStepper({
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context)
            .colorScheme
            .surfaceContainerHighest
            .withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          IconButton(
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            padding: EdgeInsets.zero,
            onPressed: value > 0 ? () => onChanged(value - 1) : null,
            icon: const Icon(Icons.remove, size: 18),
          ),
          Text(
            '$value',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            padding: EdgeInsets.zero,
            onPressed: () => onChanged(value + 1),
            icon: const Icon(Icons.add, size: 18),
          ),
        ],
      ),
    );
  }
}
