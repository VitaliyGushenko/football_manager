import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../common/widgets.dart';

class _Selection {
  const _Selection({required this.bench, required this.index});

  final bool bench;
  final int index;
}

class TacticsScreen extends StatefulWidget {
  const TacticsScreen({super.key, required this.data, required this.career});

  final GameData data;
  final CareerState career;

  @override
  State<TacticsScreen> createState() => _TacticsScreenState();
}

class _TacticsScreenState extends State<TacticsScreen> {
  late String _formation;
  late String _mentality;
  late int _pressing;
  late int _tempo;
  late int _width;
  late int _passingStyle;

  late List<String?> _lineup;
  late List<String?> _bench;
  _Selection? _selected;
  String? _message;
  int _tab = 0;
  String _filter = 'ALL';

  @override
  void initState() {
    super.initState();
    final career = widget.career;
    _formation = formationSlots.containsKey(career.formation) ? career.formation : '4-3-3';
    _mentality = mentalityKeys.contains(career.mentality) ? career.mentality : 'balanced';
    _pressing = career.pressing.clamp(0, 2);
    _tempo = career.tempo.clamp(0, 2);
    _width = career.width.clamp(0, 2);
    _passingStyle = career.passingStyle.clamp(0, 2);
    _initializeSquad();
  }

  Club? get _club => widget.data.clubById(widget.career.clubId);

  List<Player> get _squad {
    final result = <Player>[];
    for (final entry in widget.career.players.entries) {
      if (entry.value.clubId != widget.career.clubId) continue;
      final player = widget.data.playerById(entry.key);
      if (player != null) result.add(player);
    }
    result.sort((a, b) => b.overall.compareTo(a.overall));
    return result;
  }

  bool _isAvailable(Player player) => widget.career.playerState(player.id)?.isAvailable ?? true;

  Player? _playerById(String? id) => id == null ? null : widget.data.playerById(id);

  Player? _firstPlayer(Iterable<Player> players) {
    for (final player in players) {
      return player;
    }
    return null;
  }

  bool _fitsSlot(Player player, String slot) {
    if (slot == 'LM' || slot == 'RM') {
      return player.positionGroup == 'MID' || player.primaryPosition == 'LW' || player.primaryPosition == 'RW';
    }
    return player.positionGroup == slotGroup(slot);
  }

  void _initializeSquad() {
    _lineup = List<String?>.filled(11, null);
    _bench = List<String?>.filled(7, null);
    final career = widget.career;
    final squad = _squad;
    final byId = {for (final p in squad) p.id: p};

    var validLineup = career.lineup.length == 11 && career.lineup.toSet().length == 11;
    if (validLineup) {
      for (final id in career.lineup) {
        final player = byId[id];
        if (player == null || !_isAvailable(player)) {
          validLineup = false;
          break;
        }
      }
    }
    if (!validLineup) {
      _autoPick(notify: false);
      return;
    }
    for (var i = 0; i < 11; i++) {
      _lineup[i] = career.lineup[i];
    }
    final used = _lineup.whereType<String>().toSet();
    var benchIndex = 0;
    for (final id in career.bench) {
      if (benchIndex >= 7) break;
      final player = byId[id];
      if (player == null || used.contains(id) || !_isAvailable(player)) continue;
      _bench[benchIndex++] = id;
      used.add(id);
    }
    final rest = squad.where((p) => !used.contains(p.id) && _isAvailable(p)).toList();
    for (final player in rest) {
      if (benchIndex >= 7) break;
      _bench[benchIndex++] = player.id;
      used.add(player.id);
    }
  }

  void _autoPick({bool notify = true}) {
    final squad = _squad;
    final slots = formationSlots[_formation] ?? formationSlots['4-3-3']!;
    final available = squad.where(_isAvailable).toList()..sort((a, b) => b.overall.compareTo(a.overall));
    final pool = available.length >= 11 ? available : ([...squad]..sort((a, b) => b.overall.compareTo(a.overall)));
    final used = <String>{};
    final lineup = List<String?>.filled(11, null);
    for (var i = 0; i < 11; i++) {
      final slot = slots[i];
      final candidates = pool.where((p) => !used.contains(p.id) && _fitsSlot(p, slot)).toList()
        ..sort((a, b) {
          final aExact = a.positions.contains(slot) ? 1 : 0;
          final bExact = b.positions.contains(slot) ? 1 : 0;
          if (aExact != bExact) return bExact.compareTo(aExact);
          return b.overall.compareTo(a.overall);
        });
      Player? pick = _firstPlayer(candidates);
      pick ??= _firstPlayer(pool.where((p) => !used.contains(p.id)));
      if (pick != null) {
        lineup[i] = pick.id;
        used.add(pick.id);
      }
    }
    final bench = List<String?>.filled(7, null);
    final remaining = pool.where((p) => !used.contains(p.id)).toList()..sort((a, b) => b.overall.compareTo(a.overall));
    for (var i = 0; i < 7 && i < remaining.length; i++) {
      bench[i] = remaining[i].id;
    }
    void apply() {
      _lineup = lineup;
      _bench = bench;
      _selected = null;
      _message = null;
    }

    if (notify) {
      setState(apply);
    } else {
      apply();
    }
  }

  void _assign(String playerId) {
    final target = _selected;
    if (target == null) {
      setState(() => _message = 'Сначала выберите слот в составе или на скамейке.');
      return;
    }
    final player = widget.data.playerById(playerId);
    if (player == null || !_isAvailable(player)) {
      setState(() => _message = 'Игрок недоступен: травма или дисквалификация.');
      return;
    }
    final lineup = List<String?>.from(_lineup);
    final bench = List<String?>.from(_bench);
    final oldLineupIndex = lineup.indexOf(playerId);
    final oldBenchIndex = bench.indexOf(playerId);

    if (!target.bench) {
      final index = target.index;
      final previous = lineup[index];
      if (oldLineupIndex >= 0) {
        lineup[oldLineupIndex] = previous;
        lineup[index] = playerId;
      } else {
        lineup[index] = playerId;
        if (oldBenchIndex >= 0) {
          bench[oldBenchIndex] = previous;
        } else if (previous != null) {
          final emptyBench = bench.indexOf(null);
          if (emptyBench >= 0) {
            bench[emptyBench] = previous;
          } else {
            bench[6] = previous;
          }
        }
      }
    } else {
      final index = target.index;
      final previous = bench[index];
      if (oldLineupIndex >= 0) {
        if (previous == null) {
          setState(() => _message = 'Игрок в стартовом составе. Сначала займите пустое место на скамейке другим игроком.');
          return;
        }
        bench[index] = playerId;
        lineup[oldLineupIndex] = previous;
      } else if (oldBenchIndex >= 0) {
        bench[oldBenchIndex] = previous;
        bench[index] = playerId;
      } else {
        bench[index] = playerId;
      }
    }

    setState(() {
      _lineup = lineup;
      _bench = bench;
      _message = null;
    });
  }

  void _save() {
    if (_lineup.any((id) => id == null)) {
      setState(() => _message = 'Заполните стартовый состав: нужно 11 игроков.');
      return;
    }
    final lineupIds = _lineup.whereType<String>().toList();
    final benchIds = _bench.whereType<String>().toList();
    if (lineupIds.toSet().length != 11 || benchIds.toSet().length != benchIds.length) {
      setState(() => _message = 'В составе и на скамейке есть дубли игроков.');
      return;
    }
    if (benchIds.any(lineupIds.contains)) {
      setState(() => _message = 'Игрок не может быть одновременно в составе и на скамейке.');
      return;
    }
    for (final id in [...lineupIds, ...benchIds]) {
      final player = widget.data.playerById(id);
      if (player == null || !_isAvailable(player)) {
        setState(() => _message = 'Уберите травмированных или дисквалифицированных игроков.');
        return;
      }
    }
    final career = widget.career;
    career.formation = _formation;
    career.mentality = _mentality;
    career.pressing = _pressing;
    career.tempo = _tempo;
    career.width = _width;
    career.passingStyle = _passingStyle;
    career.lineup = lineupIds;
    career.bench = benchIds;
    Navigator.of(context).pop(true);
  }

  List<Player> get _filteredSquad {
    final squad = _squad;
    if (_filter == 'ALL') return squad;
    return squad.where((p) => p.positionGroup == _filter).toList();
  }

  String get _selectionLabel {
    final target = _selected;
    if (target == null) return 'Выберите слот слева';
    if (target.bench) return 'Скамейка · слот ${target.index + 1}';
    final slot = (formationSlots[_formation] ?? formationSlots['4-3-3']!)[target.index];
    return 'Позиция ${positionLabel(slot)} ($slot)';
  }

  @override
  Widget build(BuildContext context) {
    final club = _club;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHeader(club),
              const SizedBox(height: 6),
              Row(
                children: [
                  _tabChip('Состав', 0),
                  const SizedBox(width: 6),
                  _tabChip('Установки', 1),
                  const SizedBox(width: 8),
                  if (_message != null)
                    Expanded(
                      child: Text(
                        _message!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.warning),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Expanded(child: _tab == 0 ? _buildLineupTab() : _buildSettingsTab()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(Club? club) {
    return Row(
      children: [
        IconButton(
          onPressed: () => Navigator.of(context).maybePop(),
          tooltip: 'Назад',
          style: IconButton.styleFrom(
            backgroundColor: AppColors.surfaceHigh,
            side: const BorderSide(color: AppColors.border),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            minimumSize: const Size(38, 38),
            maximumSize: const Size(38, 38),
            padding: EdgeInsets.zero,
          ),
          icon: const Icon(Icons.arrow_back_rounded, size: 18),
        ),
        const SizedBox(width: 8),
        if (club != null) ...[
          ClubBadge(
            asset: club.badgeAsset,
            name: club.name,
            primary: colorFromHex(club.colors.primary),
            secondary: colorFromHex(club.colors.secondary),
            size: 38,
          ),
          const SizedBox(width: 8),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Тактика', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, height: 1.05)),
              Text(
                club?.name ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted),
              ),
            ],
          ),
        ),
        Container(
          width: 102,
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: AppColors.surfaceHigh,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.border),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: _formation,
              isDense: true,
              isExpanded: true,
              dropdownColor: AppColors.surfaceHigh,
              icon: const Icon(Icons.expand_more, size: 15, color: AppColors.textMuted),
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.text),
              items: [
                for (final formation in formationNames)
                  DropdownMenuItem(value: formation, child: Text(formation)),
              ],
              onChanged: (value) {
                if (value == null) return;
                setState(() {
                  _formation = value;
                  _autoPick();
                });
              },
            ),
          ),
        ),
        const SizedBox(width: 6),
        IconButton(
          onPressed: _autoPick,
          tooltip: 'Автосостав',
          style: IconButton.styleFrom(
            backgroundColor: AppColors.surfaceHigh,
            side: const BorderSide(color: AppColors.border),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            minimumSize: const Size(38, 38),
            maximumSize: const Size(38, 38),
            padding: EdgeInsets.zero,
          ),
          icon: const Icon(Icons.auto_fix_high_rounded, size: 17, color: AppColors.accent),
        ),
        const SizedBox(width: 6),
        SizedBox(
          height: 36,
          child: FilledButton.icon(
            onPressed: _save,
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              minimumSize: const Size(0, 36),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            icon: const Icon(Icons.check_rounded, size: 16),
            label: const Text('Сохранить', style: TextStyle(fontSize: 12.5)),
          ),
        ),
      ],
    );
  }

  Widget _tabChip(String label, int index) {
    final selected = _tab == index;
    return ChoiceChip(
      selected: selected,
      showCheckmark: false,
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      labelPadding: const EdgeInsets.symmetric(horizontal: 2),
      selectedColor: AppColors.accent.withValues(alpha: 0.15),
      backgroundColor: AppColors.surfaceHigh,
      side: BorderSide(color: selected ? AppColors.accent.withValues(alpha: 0.65) : AppColors.border),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
      label: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
          color: selected ? AppColors.accent : AppColors.textMuted,
        ),
      ),
      onSelected: (_) => setState(() => _tab = index),
    );
  }

  Widget _buildLineupTab() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(flex: 6, child: _buildLineupPanel()),
        const SizedBox(width: 10),
        Expanded(flex: 5, child: _buildPickerPanel()),
      ],
    );
  }

  Widget _buildLineupPanel() {
    final slots = formationSlots[_formation] ?? formationSlots['4-3-3']!;
    const lineOrder = ['FWD', 'MID', 'DEF', 'GK'];
    return Panel(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
      child: SingleChildScrollView(
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionTitle('Стартовый состав · $_formation', icon: Icons.dashboard_customize_outlined),
            const SizedBox(height: 5),
            for (final group in lineOrder) ...[
              Builder(
                builder: (context) {
                  final indices = [
                    for (var i = 0; i < slots.length; i++)
                      if (slotGroup(slots[i]) == group) i,
                  ];
                  if (indices.isEmpty) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      children: [
                        for (final i in indices)
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 2),
                              child: _slotChip(selection: _Selection(bench: false, index: i), slot: slots[i]),
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ],
            const SizedBox(height: 4),
            SectionTitle('Скамейка · ${_bench.whereType<String>().length}/7', icon: Icons.chair_outlined),
            const SizedBox(height: 5),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (var i = 0; i < 7; i++)
                  SizedBox(
                    width: 64,
                    child: _slotChip(selection: _Selection(bench: true, index: i), slot: 'SUB'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _slotChip({required _Selection selection, required String slot}) {
    final isBench = selection.bench;
    final id = isBench ? _bench[selection.index] : _lineup[selection.index];
    final player = _playerById(id);
    final selected = _selected != null && _selected!.bench == selection.bench && _selected!.index == selection.index;
    final available = player == null || _isAvailable(player);
    final posText = slot == 'SUB' ? 'ЗАП' : positionLabel(slot);
    final posColor = slot == 'SUB' ? AppColors.textMuted : positionColor(slot);
    final rating = player?.overall;

    return Material(
      color: selected
          ? AppColors.accent.withValues(alpha: 0.14)
          : (player == null ? AppColors.surfaceHigh.withValues(alpha: 0.5) : AppColors.surfaceHigh),
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => setState(() {
          _selected = selection;
          _message = null;
        }),
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: selected
                  ? AppColors.accent
                  : (available ? AppColors.border : AppColors.danger.withValues(alpha: 0.7)),
              width: selected ? 1.4 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      posText,
                      maxLines: 1,
                      overflow: TextOverflow.clip,
                      style: TextStyle(fontSize: 8, fontWeight: FontWeight.w800, color: posColor),
                    ),
                  ),
                  if (rating != null)
                    Text(
                      '$rating',
                      style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: ratingColor(rating), height: 1),
                    ),
                ],
              ),
              const SizedBox(height: 1),
              Text(
                player?.shortName ?? '—',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w700,
                  color: !available ? AppColors.danger : (player == null ? AppColors.textDim : (selected ? AppColors.accent : AppColors.text)),
                  height: 1.05,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPickerPanel() {
    final players = _filteredSquad;
    final lineupIds = _lineup.whereType<String>().toSet();
    final benchIds = _bench.whereType<String>().toSet();
    return Panel(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionTitle(_selectionLabel, icon: Icons.touch_app_outlined),
          const SizedBox(height: 5),
          SizedBox(
            height: 26,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _filterChip('ALL', 'Все'),
                const SizedBox(width: 4),
                _filterChip('GK', 'Вратари'),
                const SizedBox(width: 4),
                _filterChip('DEF', 'Защита'),
                const SizedBox(width: 4),
                _filterChip('MID', 'Полузащита'),
                const SizedBox(width: 4),
                _filterChip('FWD', 'Атака'),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Expanded(
            child: players.isEmpty
                ? const Center(
                    child: Text('Нет игроков', style: TextStyle(fontSize: 11.5, color: AppColors.textMuted)),
                  )
                : ListView.builder(
                    padding: EdgeInsets.zero,
                    itemCount: players.length,
                    itemBuilder: (context, index) {
                      final player = players[index];
                      return _PickRow(
                        player: player,
                        morale: widget.career.playerState(player.id)?.morale ?? player.morale,
                        status: _statusFor(player, lineupIds, benchIds),
                        selectedTarget: _selected,
                        onTap: () => _assign(player.id),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  String _statusFor(Player player, Set<String> lineupIds, Set<String> benchIds) {
    final ps = widget.career.playerState(player.id);
    if (ps != null && ps.injuryWeeks > 0) return 'Травма ${ps.injuryWeeks} нед.';
    if (ps != null && ps.suspensionMatches > 0) return 'Дискв. ${ps.suspensionMatches}';
    if (lineupIds.contains(player.id)) return 'В составе';
    if (benchIds.contains(player.id)) return 'На скамейке';
    return '';
  }

  Widget _filterChip(String key, String label) {
    final selected = _filter == key;
    return ChoiceChip(
      selected: selected,
      showCheckmark: false,
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      padding: const EdgeInsets.symmetric(horizontal: 3),
      labelPadding: const EdgeInsets.symmetric(horizontal: 1),
      selectedColor: AppColors.accent.withValues(alpha: 0.15),
      backgroundColor: AppColors.surfaceHigh,
      side: BorderSide(color: selected ? AppColors.accent.withValues(alpha: 0.65) : AppColors.border),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      label: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
          color: selected ? AppColors.accent : AppColors.textMuted,
        ),
      ),
      onSelected: (_) => setState(() => _filter = key),
    );
  }

  Widget _buildSettingsTab() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          flex: 5,
          child: Panel(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
            child: SingleChildScrollView(
              padding: EdgeInsets.zero,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SectionTitle('Ментальность', icon: Icons.psychology_alt_outlined),
                  const SizedBox(height: 5),
                  for (final key in mentalityKeys)
                    _OptionTile(
                      label: mentalityLabelsRu[key] ?? key,
                      selected: _mentality == key,
                      onTap: () => setState(() => _mentality = key),
                    ),
                  const SizedBox(height: 8),
                  const SectionTitle('Стиль паса', icon: Icons.swap_horiz_rounded),
                  const SizedBox(height: 5),
                  _Segmented(
                    labels: passingStyleLabelsRu,
                    selected: _passingStyle,
                    onChanged: (value) => setState(() => _passingStyle = value),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          flex: 6,
          child: Panel(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
            child: SingleChildScrollView(
              padding: EdgeInsets.zero,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SectionTitle('Прессинг', icon: Icons.local_fire_department_outlined),
                  const SizedBox(height: 5),
                  _Segmented(
                    labels: pressingLabelsRu,
                    selected: _pressing,
                    onChanged: (value) => setState(() => _pressing = value),
                  ),
                  const SizedBox(height: 8),
                  const SectionTitle('Темп', icon: Icons.speed_rounded),
                  const SizedBox(height: 5),
                  _Segmented(
                    labels: tempoLabelsRu,
                    selected: _tempo,
                    onChanged: (value) => setState(() => _tempo = value),
                  ),
                  const SizedBox(height: 8),
                  const SectionTitle('Ширина', icon: Icons.swap_horiz_rounded),
                  const SizedBox(height: 5),
                  _Segmented(
                    labels: widthLabelsRu,
                    selected: _width,
                    onChanged: (value) => setState(() => _width = value),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Атакующая ментальность усиливает атаку, но ослабляет оборону. '
                    'Высокий прессинг добавляет энергии в центре поля, но создаёт риски у своих ворот.',
                    style: TextStyle(fontSize: 10.5, color: AppColors.textDim, height: 1.3),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _PickRow extends StatelessWidget {
  const _PickRow({
    required this.player,
    required this.morale,
    required this.status,
    required this.selectedTarget,
    required this.onTap,
  });

  final Player player;
  final double morale;
  final String status;
  final _Selection? selectedTarget;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final unavailable = status.startsWith('Травма') || status.startsWith('Дискв.');
    final posColor = positionColor(player.primaryPosition);
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: unavailable ? null : onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.surfaceHigh.withValues(alpha: unavailable ? 0.35 : 1),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: unavailable ? AppColors.danger.withValues(alpha: 0.35) : AppColors.border),
            ),
            child: Row(
              children: [
                Container(
                  width: 30,
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: posColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    positionLabel(player.primaryPosition),
                    style: TextStyle(fontSize: 8, fontWeight: FontWeight.w800, color: posColor),
                  ),
                ),
                const SizedBox(width: 5),
                Container(
                  width: 6,
                  height: 6,
                  margin: const EdgeInsets.only(right: 5),
                  decoration: BoxDecoration(shape: BoxShape.circle, color: moraleColor(morale)),
                ),
                Expanded(
                  child: Text(
                    player.shortName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: unavailable ? AppColors.textDim : AppColors.text,
                    ),
                  ),
                ),
                if (status.isNotEmpty) ...[
                  const SizedBox(width: 4),
                  Text(
                    status,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                      color: unavailable ? AppColors.danger : AppColors.teal,
                    ),
                  ),
                  const SizedBox(width: 4),
                ],
                RatingBadge(value: player.overall, size: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _OptionTile extends StatelessWidget {
  const _OptionTile({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: selected ? AppColors.accent.withValues(alpha: 0.14) : AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          borderRadius: BorderRadius.circular(9),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: selected ? AppColors.accent.withValues(alpha: 0.7) : AppColors.border),
            ),
            child: Row(
              children: [
                Icon(
                  selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                  size: 14,
                  color: selected ? AppColors.accent : AppColors.textDim,
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                      color: selected ? AppColors.accent : AppColors.text,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Segmented extends StatelessWidget {
  const _Segmented({required this.labels, required this.selected, required this.onChanged});

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < labels.length; i++) ...[
          if (i > 0) const SizedBox(width: 4),
          Expanded(
            child: ChoiceChip(
              selected: selected == i,
              showCheckmark: false,
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              padding: const EdgeInsets.symmetric(horizontal: 2),
              labelPadding: const EdgeInsets.symmetric(horizontal: 0),
              selectedColor: AppColors.accent.withValues(alpha: 0.15),
              backgroundColor: AppColors.surfaceHigh,
              side: BorderSide(color: selected == i ? AppColors.accent.withValues(alpha: 0.65) : AppColors.border),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
              label: SizedBox(
                width: double.infinity,
                child: Text(
                  labels[i],
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: selected == i ? FontWeight.w800 : FontWeight.w500,
                    color: selected == i ? AppColors.accent : AppColors.textMuted,
                  ),
                ),
              ),
              onSelected: (_) => onChanged(i),
            ),
          ),
        ],
      ],
    );
  }
}
