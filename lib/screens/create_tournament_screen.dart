import 'package:flutter/material.dart';
import '../engine/tournament_engine.dart';
import '../models/sport_config.dart';
import '../models/tournament_models.dart';
import '../services/settings_service.dart';

class CreateTournamentScreen extends StatefulWidget {
  final SettingsController? settingsController;

  const CreateTournamentScreen({super.key, this.settingsController});

  @override
  State<CreateTournamentScreen> createState() => _CreateTournamentScreenState();
}

class _CreateTournamentScreenState extends State<CreateTournamentScreen> {
  int _step = 0;

  // Step 1: Name, Sport & Rules
  final _nameController = TextEditingController();
  final _descController = TextEditingController();
  late SportConfig _sport;
  bool _showCustomRules = false;

  // Step 2: Format & Options
  late TournamentFormat _format;
  bool _formatManuallyChosen = false;
  TournamentFormatConfig _formatConfig = const TournamentFormatConfig();

  // Step 3: Participants
  late bool _isTeamMode;
  final _participantInputController = TextEditingController();
  final List<String> _participants = [];

  // Step 4: Online Sync & Offline Copies
  late bool _enableOnlineSync;
  final _organizerPinController = TextEditingController();

  List<SportConfig> get _availableSports => [
        ...SportPresets.all,
        ...(widget.settingsController?.settings.customSports ?? const []),
      ];

  @override
  void initState() {
    super.initState();
    final s = widget.settingsController?.settings;
    final all = _availableSports;
    _sport = all.firstWhere(
      (sp) => sp.id == (s?.defaultSportId ?? 'football'),
      orElse: () => SportPresets.all.first,
    );
    _format = s?.defaultFormat ?? TournamentFormat.league;
    _isTeamMode = s?.defaultIsTeamMode ?? true;
    _enableOnlineSync = s?.defaultOnlineSync ?? true;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    _participantInputController.dispose();
    _organizerPinController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final stepsLabels = ['Deporte', 'Formato', 'Equipos', 'Crear'];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Nuevo Torneo'),
      ),
      body: Column(
        children: [
          // Progress Stepper Header
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Row(
              children: [
                for (var i = 0; i < stepsLabels.length; i++) ...[
                  Expanded(
                    child: InkWell(
                      onTap: i < _step ? () => setState(() => _step = i) : null,
                      borderRadius: BorderRadius.circular(10),
                      child: Column(
                        children: [
                          Container(
                            height: 5,
                            decoration: BoxDecoration(
                              color: i <= _step
                                  ? _sport.accentColor
                                  : Colors.grey.withValues(alpha: 0.25),
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '${i + 1}. ${stepsLabels[i]}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: i == _step
                                  ? FontWeight.w800
                                  : FontWeight.w500,
                              color: i <= _step
                                  ? Theme.of(context).colorScheme.onSurface
                                  : Colors.grey,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (i < stepsLabels.length - 1) const SizedBox(width: 8),
                ],
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              child: _buildCurrentStep(),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
          child: Row(
            children: [
              if (_step > 0) ...[
                OutlinedButton(
                  onPressed: () => setState(() => _step--),
                  child: const Text('Atrás'),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: FilledButton.icon(
                  onPressed: _onNextOrCreate,
                  icon: Icon(_step == 3 ? Icons.emoji_events : Icons.arrow_forward),
                  label: Text(_step == 3 ? '¡Crear Torneo!' : 'Siguiente'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCurrentStep() {
    switch (_step) {
      case 0:
        return _buildStepSport();
      case 1:
        return _buildStepFormat();
      case 2:
        return _buildStepParticipants();
      case 3:
      default:
        return _buildStepSummary();
    }
  }

  Widget _buildStepSport() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _nameController,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Nombre del torneo *',
            hintText: 'Ej. Copa de Verano 2026, Liga del Barrio...',
            prefixIcon: Icon(Icons.emoji_events_outlined),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _descController,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Descripción o sede (opcional)',
            hintText: 'Ej. Cancha Central · Sábados 18:00',
            prefixIcon: Icon(Icons.place_outlined),
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'Elige el deporte o plantilla',
          style: Theme.of(context)
              .textTheme
              .titleMedium
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        Text(
          'Cada deporte trae reglas listas, pero puedes personalizar absolutamente todo.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 12),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 2.2,
          ),
          itemCount: _availableSports.length,
          itemBuilder: (ctx, i) {
            final preset = _availableSports[i];
            final selected = _sport.id == preset.id;
            return InkWell(
              onTap: () {
                setState(() {
                  _sport = preset;
                  if (preset.id == 'chess' ||
                      preset.id == 'tennis' ||
                      preset.id == 'pingpong') {
                    _isTeamMode = false;
                  } else {
                    _isTeamMode = true;
                  }
                  if (!_formatManuallyChosen) {
                    if (preset.id == 'chess') {
                      _format = TournamentFormat.swiss;
                    } else if (preset.id == 'esports') {
                      _format = TournamentFormat.doubleElimination;
                    }
                  }
                  if (preset.id == 'custom') _showCustomRules = true;
                });
              },
              borderRadius: BorderRadius.circular(14),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: selected
                      ? preset.accentColor.withValues(alpha: 0.18)
                      : Theme.of(context).cardTheme.color,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: selected
                        ? preset.accentColor
                        : Colors.grey.withValues(alpha: 0.25),
                    width: selected ? 2 : 1,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(preset.icon, color: preset.accentColor, size: 26),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            preset.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                          Text(
                            preset.scoreUnitLabel,
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.grey.shade400,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 16),
        Card(
          child: Column(
            children: [
              SwitchListTile(
                title: const Text(
                  'Personalizar reglas de puntuación y desempates',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                ),
                subtitle: Text(
                  'V: ${_fmtNum(_sport.winPoints)} · E: ${_fmtNum(_sport.drawPoints)} · D: ${_fmtNum(_sport.lossPoints)} · ${_sport.allowDraws ? "Con empate" : "Sin empate"}',
                ),
                value: _showCustomRules,
                onChanged: (v) => setState(() => _showCustomRules = v),
              ),
              if (_showCustomRules) _buildCustomRulesPanel(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCustomRulesPanel() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Divider(),
          const SizedBox(height: 8),
          TextFormField(
            initialValue: _sport.name,
            decoration: const InputDecoration(labelText: 'Nombre del deporte'),
            onChanged: (v) => setState(() {
              _sport = _sport.copyWith(name: v.trim().isEmpty ? 'Deporte' : v);
            }),
          ),
          const SizedBox(height: 10),
          TextFormField(
            initialValue: _sport.scoreUnitLabel,
            decoration: const InputDecoration(
              labelText: 'Unidad de marcador (Ej. Goles, Puntos, Sets, Mapas)',
            ),
            onChanged: (v) => setState(() {
              _sport = _sport.copyWith(
                scoreUnitLabel: v.trim().isEmpty ? 'Puntos' : v,
              );
            }),
          ),
          const SizedBox(height: 12),
          const Text(
            'Modo de carga de marcador',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
          ),
          const SizedBox(height: 6),
          SegmentedButton<ScoreInputMode>(
            segments: const [
              ButtonSegment(
                value: ScoreInputMode.numeric,
                label: Text('Numérico'),
              ),
              ButtonSegment(
                value: ScoreInputMode.sets,
                label: Text('Por Sets'),
              ),
              ButtonSegment(
                value: ScoreInputMode.chessOutcome,
                label: Text('1 / ½ / 0'),
              ),
            ],
            selected: {_sport.scoreInputMode},
            onSelectionChanged: (sel) {
              setState(() {
                _sport = _sport.copyWith(scoreInputMode: sel.first);
              });
            },
          ),
          if (_sport.scoreInputMode == ScoreInputMode.sets) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                const Text('Al mejor de:'),
                const SizedBox(width: 12),
                ChoiceChip(
                  label: const Text('3 sets'),
                  selected: _sport.bestOfSets == 3,
                  onSelected: (_) => setState(
                    () => _sport = _sport.copyWith(bestOfSets: 3),
                  ),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('5 sets'),
                  selected: _sport.bestOfSets == 5,
                  onSelected: (_) => setState(
                    () => _sport = _sport.copyWith(bestOfSets: 5),
                  ),
                ),
              ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Puntuación Vóley (3-2 reparte 2/1 pts)'),
              value: _sport.volleyballPointRule,
              onChanged: (v) => setState(
                () => _sport = _sport.copyWith(volleyballPointRule: v),
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Super Tiebreak en set decisivo (10 pts)'),
              value: _sport.supportSuperTiebreak,
              onChanged: (v) => setState(
                () => _sport = _sport.copyWith(supportSuperTiebreak: v),
              ),
            ),
          ],
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Permitir empates en fase de puntos'),
            value: _sport.allowDraws,
            onChanged: (v) => setState(() {
              _sport = _sport.copyWith(allowDraws: v);
            }),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: _NumberRuleField(
                  label: 'Pts Victoria',
                  value: _sport.winPoints,
                  onChanged: (v) =>
                      setState(() => _sport = _sport.copyWith(winPoints: v)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _NumberRuleField(
                  label: 'Pts Empate',
                  value: _sport.drawPoints,
                  onChanged: (v) =>
                      setState(() => _sport = _sport.copyWith(drawPoints: v)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _NumberRuleField(
                  label: 'Pts Derrota',
                  value: _sport.lossPoints,
                  onChanged: (v) =>
                      setState(() => _sport = _sport.copyWith(lossPoints: v)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Text(
            'Prioridad de desempate en tabla (usa ↑↓ para ordenar):',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
          ),
          const SizedBox(height: 8),
          for (var idx = 0; idx < _sport.tiebreakers.length; idx++)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 11,
                    backgroundColor: _sport.accentColor.withValues(alpha: 0.2),
                    child: Text(
                      '${idx + 1}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: _sport.accentColor,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _sport.tiebreakers[idx].label,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.arrow_upward, size: 17),
                    onPressed: idx > 1
                        ? () {
                            final list = List<TiebreakerType>.from(_sport.tiebreakers);
                            final item = list.removeAt(idx);
                            list.insert(idx - 1, item);
                            setState(() => _sport = _sport.copyWith(tiebreakers: list));
                          }
                        : null,
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.arrow_downward, size: 17),
                    onPressed: idx > 0 && idx < _sport.tiebreakers.length - 1
                        ? () {
                            final list = List<TiebreakerType>.from(_sport.tiebreakers);
                            final item = list.removeAt(idx);
                            list.insert(idx + 1, item);
                            setState(() => _sport = _sport.copyWith(tiebreakers: list));
                          }
                        : null,
                  ),
                  if (_sport.tiebreakers[idx] != TiebreakerType.points)
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.close, size: 17),
                      onPressed: () {
                        final list = List<TiebreakerType>.from(_sport.tiebreakers)
                          ..removeAt(idx);
                        setState(() => _sport = _sport.copyWith(tiebreakers: list));
                      },
                    ),
                ],
              ),
            ),
          if (TiebreakerType.values.any((tb) => !_sport.tiebreakers.contains(tb))) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: TiebreakerType.values
                  .where((tb) => !_sport.tiebreakers.contains(tb))
                  .map(
                    (tb) => ActionChip(
                      visualDensity: VisualDensity.compact,
                      avatar: const Icon(Icons.add, size: 14),
                      label: Text(tb.label),
                      onPressed: () {
                        final list = List<TiebreakerType>.from(_sport.tiebreakers)
                          ..add(tb);
                        setState(() => _sport = _sport.copyWith(tiebreakers: list));
                      },
                    ),
                  )
                  .toList(),
            ),
          ],
          if (widget.settingsController != null) ...[
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: () async {
                await widget.settingsController!.saveCustomSport(_sport);
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      '"${_sport.name}" guardado en Mis Deportes para futuros torneos.',
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.bookmark_add_outlined),
              label: const Text('Guardar como plantilla propia'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildStepFormat() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Elige el formato del torneo',
          style: Theme.of(context)
              .textTheme
              .titleMedium
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 10),
        for (final fmt in TournamentFormat.values)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: InkWell(
              onTap: () => setState(() {
                _format = fmt;
                _formatManuallyChosen = true;
                if (fmt != TournamentFormat.groupsAndPlayoffs &&
                    _formatConfig.seedingMode == SeedingMode.snake) {
                  _formatConfig =
                      _formatConfig.copyWith(seedingMode: SeedingMode.random);
                }
              }),
              borderRadius: BorderRadius.circular(16),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: _format == fmt
                      ? _sport.accentColor.withValues(alpha: 0.14)
                      : Theme.of(context).cardTheme.color,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: _format == fmt
                        ? _sport.accentColor
                        : Colors.grey.withValues(alpha: 0.25),
                    width: _format == fmt ? 2 : 1,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      _formatIcon(fmt),
                      color: _format == fmt ? _sport.accentColor : Colors.grey,
                      size: 28,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            fmt.label,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            fmt.description,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    if (_format == fmt)
                      Icon(Icons.check_circle, color: _sport.accentColor),
                  ],
                ),
              ),
            ),
          ),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Opciones del formato',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                ),
                const SizedBox(height: 12),
                if (_format == TournamentFormat.league ||
                    _format == TournamentFormat.groupsAndPlayoffs)
                  _OptionStepper(
                    title: 'Vueltas (Ida / Vuelta)',
                    subtitle: _formatConfig.leagueRounds == 1
                        ? '1 vuelta (todos contra todos una vez)'
                        : '${_formatConfig.leagueRounds} vueltas (ida y vuelta)',
                    value: _formatConfig.leagueRounds,
                    min: 1,
                    max: 4,
                    onChanged: (v) => setState(
                      () => _formatConfig =
                          _formatConfig.copyWith(leagueRounds: v),
                    ),
                  ),
                if (_format == TournamentFormat.singleElimination ||
                    _format == TournamentFormat.groupsAndPlayoffs) ...[
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Partido por el 3er puesto'),
                    value: _formatConfig.thirdPlaceMatch,
                    onChanged: (v) => setState(
                      () => _formatConfig =
                          _formatConfig.copyWith(thirdPlaceMatch: v),
                    ),
                  ),
                  if (_sport.scoreInputMode == ScoreInputMode.numeric)
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Eliminatorias a Ida y Vuelta'),
                      subtitle: const Text(
                        'Se suman los marcadores de Ida y Vuelta hasta Semifinales (Final a partido único)',
                      ),
                      value: _formatConfig.twoLeggedKnockout,
                      onChanged: (v) => setState(
                        () => _formatConfig =
                            _formatConfig.copyWith(twoLeggedKnockout: v),
                      ),
                    ),
                ],
                if (_format == TournamentFormat.doubleElimination)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Gran Final con Desempate (Bracket Reset)'),
                    subtitle: const Text(
                      'Si el ganador de Perdedores vence al invicto en la Final, juegan un partido decisivo.',
                    ),
                    value: _formatConfig.grandFinalReset,
                    onChanged: (v) => setState(
                      () => _formatConfig =
                          _formatConfig.copyWith(grandFinalReset: v),
                    ),
                  ),
                if (_format == TournamentFormat.groupsAndPlayoffs) ...[
                  _OptionStepper(
                    title: 'Cantidad de grupos',
                    subtitle: '${_formatConfig.groupCount} grupos (A, B...)',
                    value: _formatConfig.groupCount,
                    min: 2,
                    max: 8,
                    onChanged: (v) => setState(
                      () =>
                          _formatConfig = _formatConfig.copyWith(groupCount: v),
                    ),
                  ),
                  _OptionStepper(
                    title: 'Clasifican por grupo',
                    subtitle:
                        'Los mejores ${_formatConfig.advancePerGroup} de cada grupo pasan a llaves',
                    value: _formatConfig.advancePerGroup,
                    min: 1,
                    max: 4,
                    onChanged: (v) => setState(
                      () => _formatConfig =
                          _formatConfig.copyWith(advancePerGroup: v),
                    ),
                  ),
                ],
                if (_format == TournamentFormat.swiss)
                  _OptionStepper(
                    title: 'Cantidad de rondas suizas',
                    subtitle: '${_formatConfig.swissRounds} rondas totales',
                    value: _formatConfig.swissRounds,
                    min: 2,
                    max: 12,
                    onChanged: (v) => setState(
                      () => _formatConfig =
                          _formatConfig.copyWith(swissRounds: v),
                    ),
                  ),
                const Divider(),
                const SizedBox(height: 6),
                const Text(
                  'Ordenamiento / Sorteo inicial',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: SeedingMode.values
                      .where(
                        (mode) =>
                            mode != SeedingMode.snake ||
                            _format == TournamentFormat.groupsAndPlayoffs,
                      )
                      .map((mode) {
                    return ChoiceChip(
                      label: Text(mode.label),
                      selected: _formatConfig.seedingMode == mode,
                      onSelected: (_) => setState(
                        () => _formatConfig =
                            _formatConfig.copyWith(seedingMode: mode),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStepParticipants() {
    final unit = _isTeamMode ? 'Equipos' : 'Jugadores';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Participantes (${_participants.length})',
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: true, label: Text('Equipos')),
                ButtonSegment(value: false, label: Text('Individual')),
              ],
              selected: {_isTeamMode},
              onSelectionChanged: (s) => setState(() => _isTeamMode = s.first),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _participantInputController,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: 'Agregar $unit',
                  hintText: _isTeamMode
                      ? 'Ej. Los Tigres FC'
                      : 'Ej. Juan Pérez',
                ),
                onSubmitted: (_) => _addSingleParticipant(),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: _addSingleParticipant,
              child: const Icon(Icons.add),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: _showBulkImportDialog,
              icon: const Icon(Icons.playlist_add),
              label: const Text('Pegar lista'),
            ),
            OutlinedButton.icon(
              onPressed: _addSampleParticipants,
              icon: const Icon(Icons.auto_awesome),
              label: const Text('Generar 8 de ejemplo'),
            ),
            if (_participants.length > 1)
              OutlinedButton.icon(
                onPressed: () {
                  setState(() => _participants.shuffle());
                },
                icon: const Icon(Icons.shuffle),
                label: const Text('Mezclar'),
              ),
          ],
        ),
        const SizedBox(height: 14),
        if (_participants.isNotEmpty) _buildFormatValidationBanner(),
        if (_participants.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: Text(
                  'Agrega al menos 2 ${_isTeamMode ? "equipos" : "jugadores"} para iniciar el torneo.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
            ),
          )
        else
          ReorderableListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _participants.length,
            onReorder: (oldIndex, newIndex) {
              setState(() {
                if (newIndex > oldIndex) newIndex--;
                final item = _participants.removeAt(oldIndex);
                _participants.insert(newIndex, item);
              });
            },
            itemBuilder: (ctx, i) {
              return Card(
                key: ValueKey('p_${i}_${_participants[i]}'),
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: _sport.accentColor.withValues(alpha: 0.2),
                    child: Text(
                      '${i + 1}',
                      style: TextStyle(
                        color: _sport.accentColor,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  title: Text(_participants[i]),
                  subtitle: Text('Cabeza de serie #${i + 1}'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.drag_handle, color: Colors.grey),
                      IconButton(
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () {
                          setState(() => _participants.removeAt(i));
                        },
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _buildStepSummary() {
    final title = _nameController.text.trim().isEmpty
        ? 'Torneo de ${_sport.name}'
        : _nameController.text.trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 24,
                      backgroundColor:
                          _sport.accentColor.withValues(alpha: 0.2),
                      child: Icon(_sport.icon, color: _sport.accentColor),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: Theme.of(context)
                                .textTheme
                                .titleLarge
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          Text(
                            '${_sport.name} · ${_format.label}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const Divider(height: 24),
                _SummaryRow('Participantes', '${_participants.length} (${_isTeamMode ? "Equipos" : "Individual"})'),
                _SummaryRow('Marcador', _sport.scoreInputMode == ScoreInputMode.sets
                    ? 'Por sets (al mejor de ${_sport.bestOfSets})'
                    : (_sport.scoreInputMode == ScoreInputMode.chessOutcome
                        ? '1 - 0 / ½ - ½ / 0 - 1'
                        : 'Numérico (${_sport.scoreUnitLabel})')),
                _SummaryRow(
                  'Puntuación',
                  'V: ${_fmtNum(_sport.winPoints)} | E: ${_fmtNum(_sport.drawPoints)} | D: ${_fmtNum(_sport.lossPoints)}',
                ),
                _SummaryRow('Sorteo', _formatConfig.seedingMode.label),
                _SummaryRow(
                  'Desempates',
                  _sport.tiebreakers.map((t) => t.shortCode).join(' → '),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  secondary: Icon(
                    _enableOnlineSync
                        ? Icons.cloud_done_outlined
                        : Icons.cloud_off_outlined,
                    color: _enableOnlineSync ? _sport.accentColor : Colors.amber,
                  ),
                  title: const Text(
                    'Publicar online en vivo (Supabase)',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  subtitle: Text(
                    _enableOnlineSync
                        ? 'Se guarda una copia offline en tu teléfono y se sincroniza en tiempo real con código único. Solo tú (o con PIN) pueden editar.'
                        : 'Solo se guardará offline en este dispositivo. Podrás exportarlo en .torneo o publicarlo después.',
                    style: const TextStyle(fontSize: 12.5),
                  ),
                  value: _enableOnlineSync,
                  onChanged: (v) => setState(() => _enableOnlineSync = v),
                ),
                if (_enableOnlineSync) ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: _organizerPinController,
                    keyboardType: TextInputType.number,
                    maxLength: 8,
                    decoration: const InputDecoration(
                      labelText: 'PIN de co-administradores (opcional)',
                      hintText: 'Ej. 1234 para dar edición a otro árbitro',
                      helperText:
                          'Déjalo vacío si solo editarás desde este teléfono.',
                      prefixIcon: Icon(Icons.pin_outlined),
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Row(
                  children: [
                    Icon(
                      Icons.save_alt,
                      size: 18,
                      color: _sport.accentColor,
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Siempre conservarás una copia offline (.torneo) en tu dispositivo para seguir cargando resultados aunque estés sin internet.',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFormatValidationBanner() {
    final n = _participants.length;
    String msg;
    bool isWarn = false;

    switch (_format) {
      case TournamentFormat.groupsAndPlayoffs:
        final effectiveGroups = n < 4 ? 1 : (_formatConfig.groupCount.clamp(2, n ~/ 2));
        final totalQualifiers = effectiveGroups * _formatConfig.advancePerGroup;
        if (n < _formatConfig.groupCount * 2) {
          isWarn = true;
          msg =
              'Con $n participantes solo se podrán armar $effectiveGroups grupos (mín. 2 por grupo).';
        } else if (totalQualifiers >= n) {
          isWarn = true;
          msg =
              'Clasificarían $totalQualifiers de $n (nadie quedaría eliminado en grupos). Ajusta los grupos o clasificados.';
        } else {
          msg =
              'Vista previa: $effectiveGroups grupos · clasifican $totalQualifiers a llaves finales.';
        }
        break;
      case TournamentFormat.swiss:
        if (_formatConfig.swissRounds >= n && n > 2) {
          isWarn = true;
          msg =
              'Con $n participantes, ${_formatConfig.swissRounds} rondas suizas equivalen casi a Todos contra Todos.';
        } else {
          msg = 'Vista previa: ${_formatConfig.swissRounds} rondas dinámicas para $n participantes.';
        }
        break;
      case TournamentFormat.singleElimination:
        final matchesCount = n > 1 ? n - 1 : 0;
        msg = 'Vista previa: $matchesCount partidos eliminatorios${_formatConfig.thirdPlaceMatch && n >= 4 ? " + 3er puesto" : ""}.';
        break;
      case TournamentFormat.doubleElimination:
        msg = 'Vista previa: cuadro de Ganadores + Perdedores + Gran Final para $n participantes.';
        break;
      case TournamentFormat.league:
        final totalMatches = n * (n - 1) ~/ 2 * _formatConfig.leagueRounds;
        msg = 'Vista previa: $totalMatches partidos totales en ${_formatConfig.leagueRounds} vuelta(s).';
        break;
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: (isWarn ? Colors.amber : _sport.accentColor).withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: (isWarn ? Colors.amber : _sport.accentColor).withValues(alpha: 0.45),
          ),
        ),
        child: Row(
          children: [
            Icon(
              isWarn ? Icons.warning_amber_rounded : Icons.info_outline,
              size: 18,
              color: isWarn ? Colors.amber : _sport.accentColor,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                msg,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _addSingleParticipant() {
    final text = _participantInputController.text.trim();
    if (text.isEmpty) return;
    final exists = _participants.any(
      (p) => p.trim().toLowerCase() == text.toLowerCase(),
    );
    if (exists) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('"$text" ya está en la lista.')),
      );
      return;
    }
    setState(() {
      _participants.add(text);
      _participantInputController.clear();
    });
  }

  void _addSampleParticipants() {
    final samples = _isTeamMode
        ? [
            'Atlético Norte',
            'Halcones FC',
            'Real Centro',
            'Dragones',
            'Unión Sur',
            'Leones',
            'Fénix Club',
            'Titanes',
          ]
        : [
            'Sofía M.',
            'Mateo R.',
            'Valentina G.',
            'Lucas P.',
            'Camila D.',
            'Nicolás V.',
            'Elena T.',
            'Diego S.',
          ];
    setState(() {
      for (final s in samples) {
        if (!_participants.contains(s)) {
          _participants.add(s);
        }
      }
    });
  }

  Future<void> _showBulkImportDialog() async {
    final bulkController = TextEditingController();
    final res = await showDialog<List<String>>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Pegar lista de participantes'),
        content: TextField(
          controller: bulkController,
          maxLines: 8,
          decoration: const InputDecoration(
            hintText: 'Escribe o pega un nombre por línea (o separados por coma)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              final items = bulkController.text
                  .split(RegExp(r'[\n,;]+'))
                  .map((e) => e.trim())
                  .where((e) => e.isNotEmpty)
                  .toList();
              Navigator.pop(ctx, items);
            },
            child: const Text('Agregar'),
          ),
        ],
      ),
    );
    bulkController.dispose();
    if (res != null && res.isNotEmpty) {
      setState(() {
        final existing = _participants.map((e) => e.trim().toLowerCase()).toSet();
        for (final item in res) {
          if (existing.add(item.toLowerCase())) {
            _participants.add(item);
          }
        }
      });
    }
  }

  void _onNextOrCreate() {
    if (_step == 0) {
      if (_nameController.text.trim().isEmpty) {
        _nameController.text = 'Torneo de ${_sport.name}';
      }
      setState(() => _step = 1);
      return;
    }

    if (_step == 1) {
      setState(() => _step = 2);
      return;
    }

    if (_step == 2) {
      final minRequired =
          _format == TournamentFormat.groupsAndPlayoffs ? 4 : 2;
      if (_participants.length < minRequired) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Necesitas al menos $minRequired participantes para ${_format.shortLabel}.',
            ),
          ),
        );
        return;
      }
      setState(() => _step = 3);
      return;
    }

    final tournament = TournamentEngine.createTournament(
      name: _nameController.text.trim().isEmpty
          ? 'Torneo de ${_sport.name}'
          : _nameController.text.trim(),
      description: _descController.text,
      isTeamMode: _isTeamMode,
      sport: _sport,
      format: _format,
      formatConfig: _formatConfig,
      participantNames: _participants,
      enableOnlineSync: _enableOnlineSync,
      organizerPin: _enableOnlineSync ? _organizerPinController.text : null,
    );

    Navigator.pop(context, tournament);
  }

  IconData _formatIcon(TournamentFormat fmt) {
    switch (fmt) {
      case TournamentFormat.league:
        return Icons.table_chart_outlined;
      case TournamentFormat.singleElimination:
        return Icons.account_tree_outlined;
      case TournamentFormat.doubleElimination:
        return Icons.call_split;
      case TournamentFormat.groupsAndPlayoffs:
        return Icons.grid_view_rounded;
      case TournamentFormat.swiss:
        return Icons.compare_arrows;
    }
  }

  String _fmtNum(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toString();
}

class _NumberRuleField extends StatelessWidget {
  final String label;
  final double value;
  final ValueChanged<double> onChanged;

  const _NumberRuleField({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      initialValue: value == value.roundToDouble()
          ? value.toInt().toString()
          : value.toString(),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(labelText: label),
      onChanged: (v) {
        final parsed = double.tryParse(v.replaceAll(',', '.'));
        if (parsed != null) onChanged(parsed);
      },
    );
  }
}

class _OptionStepper extends StatelessWidget {
  final String title;
  final String subtitle;
  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;

  const _OptionStepper({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
                Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
          IconButton.filledTonal(
            onPressed: value > min ? () => onChanged(value - 1) : null,
            icon: const Icon(Icons.remove, size: 18),
          ),
          SizedBox(
            width: 34,
            child: Text(
              '$value',
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
          ),
          IconButton.filledTonal(
            onPressed: value < max ? () => onChanged(value + 1) : null,
            icon: const Icon(Icons.add, size: 18),
          ),
        ],
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  final String label;
  final String value;

  const _SummaryRow(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 115,
            child: Text(
              label,
              style: const TextStyle(color: Colors.grey, fontSize: 13),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}
