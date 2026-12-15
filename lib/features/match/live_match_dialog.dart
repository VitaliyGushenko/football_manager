import 'dart:async';

import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../common/widgets.dart';

class LiveMatchOutcome {
  const LiveMatchOutcome({required this.report, this.halfTime});

  final MatchReport report;
  final HalfTimeChanges? halfTime;
}

Future<LiveMatchOutcome?> showLiveMatchDialog(
  BuildContext context, {
  required GameData data,
  required CareerState career,
  required Fixture fixture,
}) {
  return showDialog<LiveMatchOutcome>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _LiveMatchDialog(data: data, career: career, fixture: fixture),
  );
}

enum _LivePhase { firstHalf, halfTime, secondHalf, fullTime }

class _LiveMatchDialog extends StatefulWidget {
  const _LiveMatchDialog({required this.data, required this.career, required this.fixture});

  final GameData data;
  final CareerState career;
  final Fixture fixture;

  @override
  State<_LiveMatchDialog> createState() => _LiveMatchDialogState();
}

class _LiveMatchDialogState extends State<_LiveMatchDialog> {
  static const List<int> _speeds = [1, 2, 4];
  static const Duration _tickInterval = Duration(milliseconds: 200);

  late final LiveMatch _match;
  final ScrollController _scroll = ScrollController();
  Timer? _timer;
  _LivePhase _phase = _LivePhase.firstHalf;
  int _minute = 0;
  int _speedIndex = 0;
  bool _paused = false;
  int _revealedCount = 0;

  late String _mentality;
  late int _pressing;
  late int _tempo;
  String? _subOutId;
  final List<PlayerSwap> _pendingSwaps = [];
  HalfTimeChanges? _halfTime;
  String? _message;

  @override
  void initState() {
    super.initState();
    _mentality = widget.career.mentality;
    _pressing = widget.career.pressing;
    _tempo = widget.career.tempo;
    _match = LiveMatch(data: widget.data, state: widget.career, fixture: widget.fixture);
    _match.playFirstHalf();
    _startTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  void _startTimer() {
    _timer?.cancel();
    if (_paused) return;
    _timer = Timer.periodic(_tickInterval, (_) => _tick());
  }

  void _stopTimer() {
    _timer?.cancel();
    _timer = null;
  }

  int get _revealMinute {
    switch (_phase) {
      case _LivePhase.firstHalf:
        return _minute;
      case _LivePhase.halfTime:
        return 45;
      case _LivePhase.secondHalf:
        return _minute;
      case _LivePhase.fullTime:
        return 90;
    }
  }

  void _tick() {
    if (!mounted) return;
    final step = _speeds[_speedIndex];
    if (_phase == _LivePhase.firstHalf) {
      if (_minute + step >= 45) {
        _stopTimer();
        setState(() {
          _minute = 45;
          _phase = _LivePhase.halfTime;
          _subOutId = null;
          _message = null;
        });
      } else {
        setState(() => _minute += step);
      }
    } else if (_phase == _LivePhase.secondHalf) {
      if (_minute + step >= 90) {
        _stopTimer();
        setState(() {
          _minute = 90;
          _phase = _LivePhase.fullTime;
        });
      } else {
        setState(() => _minute += step);
      }
    }
  }

  void _skipFirstHalf() {
    _stopTimer();
    setState(() {
      _minute = 45;
      _phase = _LivePhase.halfTime;
      _subOutId = null;
      _message = null;
    });
  }

  void _startSecondHalf() {
    final changes = HalfTimeChanges(
      mentality: _mentality,
      pressing: _pressing,
      tempo: _tempo,
      substitutions: List<PlayerSwap>.of(_pendingSwaps),
    );
    _match.applyHalfTimeChanges(changes);
    _match.playSecondHalf();
    _stopTimer();
    setState(() {
      _halfTime = changes;
      _phase = _LivePhase.secondHalf;
      _minute = 45;
      _paused = false;
      _pendingSwaps.clear();
      _subOutId = null;
      _message = null;
    });
    _startTimer();
  }

  void _skipSecondHalf() {
    _stopTimer();
    setState(() {
      _minute = 90;
      _phase = _LivePhase.fullTime;
    });
  }

  void _skipWholeMatch() {
    _stopTimer();
    if (!_match.secondHalfPlayed) {
      _match.playSecondHalf();
    }
    setState(() {
      _phase = _LivePhase.fullTime;
      _minute = 90;
      _halfTime = null;
      _pendingSwaps.clear();
      _subOutId = null;
      _message = null;
    });
  }

  void _togglePause() {
    setState(() => _paused = !_paused);
    if (_paused) {
      _stopTimer();
    } else {
      _startTimer();
    }
  }

  void _cycleSpeed() {
    setState(() => _speedIndex = (_speedIndex + 1) % _speeds.length);
  }

  List<MatchEvent> _revealedEvents() {
    final limit = _revealMinute;
    return _match.events.where((event) => event.minute <= limit).toList(growable: false);
  }

  (int, int) _scoreFromEvents(List<MatchEvent> events) {
    var home = 0;
    var away = 0;
    for (final event in events) {
      if (event.type != MatchEventType.goal) continue;
      if (event.clubId == _match.homeClub.id) {
        home++;
      } else if (event.clubId == _match.awayClub.id) {
        away++;
      }
    }
    return (home, away);
  }

  void _scheduleScroll() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  void _addSwap(String inPlayerId) {
    final outId = _subOutId;
    if (outId == null) {
      setState(() => _message = 'Сначала выберите игрока на поле, которого нужно заменить.');
      return;
    }
    if (_match.userSubsMade + _pendingSwaps.length >= 5) {
      setState(() => _message = 'Лимит замен (5) исчерпан.');
      return;
    }
    setState(() {
      _pendingSwaps.add(PlayerSwap(outPlayerId: outId, inPlayerId: inPlayerId));
      _subOutId = null;
      _message = null;
    });
  }

  String _statusText() {
    switch (_phase) {
      case _LivePhase.firstHalf:
        return "1-й тайм · $_minute'";
      case _LivePhase.halfTime:
        return 'Перерыв';
      case _LivePhase.secondHalf:
        return "2-й тайм · $_minute'";
      case _LivePhase.fullTime:
        return 'Матч завершён';
    }
  }

  @override
  Widget build(BuildContext context) {
    final revealed = _revealedEvents();
    if (revealed.length != _revealedCount) {
      _revealedCount = revealed.length;
      _scheduleScroll();
    }
    final (homeGoals, awayGoals) = _scoreFromEvents(revealed);
    final home = widget.data.clubById(_match.homeClub.id);
    final away = widget.data.clubById(_match.awayClub.id);

    return PopScope(
      canPop: false,
      child: Dialog(
        insetPadding: const EdgeInsets.all(10),
        backgroundColor: Colors.transparent,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 800, maxHeight: 460),
          child: Panel(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            color: AppColors.surface,
            radius: 18,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildHeader(homeGoals, awayGoals, home, away),
                const SizedBox(height: 6),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(flex: 5, child: _buildCommentary(revealed)),
                      const SizedBox(width: 10),
                      Expanded(flex: 4, child: _buildSidePanel()),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                _buildFooter(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(int homeGoals, int awayGoals, Club? home, Club? away) {
    final live = _phase == _LivePhase.firstHalf || _phase == _LivePhase.secondHalf;
    return Row(
      children: [
        Expanded(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Flexible(
                child: Text(
                  _match.homeClub.name,
                  textAlign: TextAlign.right,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(width: 8),
              ClubBadge(
                asset: home?.badgeAsset ?? '',
                name: _match.homeClub.name,
                primary: colorFromHex(home?.colors.primary ?? '#1B5E20'),
                secondary: colorFromHex(home?.colors.secondary ?? '#FFFFFF'),
                size: 34,
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
              decoration: BoxDecoration(
                color: AppColors.surfaceHigh,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: live ? AppColors.accent.withValues(alpha: 0.6) : AppColors.border),
              ),
              child: Text(
                '$homeGoals : $awayGoals',
                style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, height: 1.1),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              _statusText(),
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                color: live ? AppColors.accent : AppColors.textMuted,
              ),
            ),
          ],
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Row(
            children: [
              ClubBadge(
                asset: away?.badgeAsset ?? '',
                name: _match.awayClub.name,
                primary: colorFromHex(away?.colors.primary ?? '#1B5E20'),
                secondary: colorFromHex(away?.colors.secondary ?? '#FFFFFF'),
                size: 34,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  _match.awayClub.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCommentary(List<MatchEvent> revealed) {
    return Panel(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionTitle('Комментарий', icon: Icons.mic_none_rounded),
          const SizedBox(height: 3),
          Expanded(
            child: revealed.isEmpty
                ? Center(
                    child: Text(
                      _phase == _LivePhase.fullTime ? 'Матч завершён' : 'Матч начинается…',
                      style: const TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                    ),
                  )
                : ListView.builder(
                    controller: _scroll,
                    padding: EdgeInsets.zero,
                    itemCount: revealed.length,
                    itemBuilder: (context, index) => _LiveEventRow(event: revealed[index]),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildSidePanel() {
    if (_phase == _LivePhase.halfTime) {
      return _buildHalfTimePanel();
    }
    final note = switch (_phase) {
      _LivePhase.firstHalf => 'Матч идёт. В перерыве можно изменить тактику и сделать замены.',
      _LivePhase.secondHalf => 'Идёт второй тайм. Замены, сделанные в перерыве, уже в игре.',
      _ => 'Статистика, оценки и лучший игрок — в отчёте после матча.',
    };
    return Panel(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
      child: SingleChildScrollView(
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SectionTitle('Матч', icon: Icons.sports_soccer_rounded),
            const SizedBox(height: 5),
            Text(
              'Ваша команда: ${_match.userClubName}',
              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 3),
            Text(
              'Тактика: ${mentalityLabelsRu[_mentality] ?? _mentality} · прессинг: ${pressingLabelsRu[_pressing]} · темп: ${tempoLabelsRu[_tempo]}',
              style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted, height: 1.3),
            ),
            const SizedBox(height: 2),
            Text(
              'Замены: ${_match.userSubsMade} из 5',
              style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted),
            ),
            const SizedBox(height: 6),
            Text(
              note,
              style: const TextStyle(fontSize: 10.5, color: AppColors.textDim, height: 1.3),
            ),
          ],
        ),
      ),
    );
  }

  Widget _miniLabel(String text) => Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 3),
        child: Text(
          text,
          style: const TextStyle(fontSize: 8.5, fontWeight: FontWeight.w800, letterSpacing: 0.4, color: AppColors.textMuted),
        ),
      );

  Widget _choiceChip({
    Key? key,
    required String label,
    required bool selected,
    required VoidCallback? onTap,
    String? tooltip,
  }) {
    final chip = ChoiceChip(
      key: key,
      selected: selected,
      showCheckmark: false,
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      labelPadding: const EdgeInsets.symmetric(horizontal: 1),
      selectedColor: AppColors.accent.withValues(alpha: 0.16),
      backgroundColor: AppColors.surfaceHigh,
      disabledColor: AppColors.surfaceHigh.withValues(alpha: 0.4),
      side: BorderSide(color: selected ? AppColors.accent.withValues(alpha: 0.7) : AppColors.border),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      label: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
          color: onTap == null ? AppColors.textDim : (selected ? AppColors.accent : AppColors.text),
        ),
      ),
      onSelected: onTap == null ? null : (_) => onTap(),
    );
    return tooltip == null ? chip : Tooltip(message: tooltip, child: chip);
  }

  Widget _buildHalfTimePanel() {
    final onPitch = _match.userOnPitch;
    final pendingOut = _pendingSwaps.map((swap) => swap.outPlayerId).toSet();
    final pendingIn = _pendingSwaps.map((swap) => swap.inPlayerId).toSet();
    final bench = _match.userBenchAvailable.where((player) => !pendingIn.contains(player.id)).toList();
    final remaining = _match.userSubsRemaining - _pendingSwaps.length;
    String playerName(String id) => widget.data.playerById(id)?.shortName ?? id;

    return Panel(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionTitle('Перерыв', icon: Icons.pause_circle_outline_rounded),
          const SizedBox(height: 4),
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.zero,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    _match.homeScore == _match.awayScore
                        ? 'Ничья после первого тайма — второй тайм решит всё.'
                        : 'Внесите коррективы в игру во втором тайме.',
                    style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                  ),
                  _miniLabel('МЕНТАЛЬНОСТЬ'),
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      for (final key in mentalityKeys)
                        _choiceChip(
                          label: mentalityLabelsRu[key] ?? key,
                          selected: _mentality == key,
                          onTap: () => setState(() => _mentality = key),
                        ),
                    ],
                  ),
                  _miniLabel('ПРЕССИНГ'),
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      for (var i = 0; i < pressingLabelsRu.length; i++)
                        _choiceChip(
                          label: pressingLabelsRu[i],
                          selected: _pressing == i,
                          onTap: () => setState(() => _pressing = i),
                        ),
                    ],
                  ),
                  _miniLabel('ТЕМП'),
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      for (var i = 0; i < tempoLabelsRu.length; i++)
                        _choiceChip(
                          label: tempoLabelsRu[i],
                          selected: _tempo == i,
                          onTap: () => setState(() => _tempo = i),
                        ),
                    ],
                  ),
                  _miniLabel('ЗАМЕНЫ · ОСТАЛОСЬ $remaining'),
                  for (var i = 0; i < _pendingSwaps.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${playerName(_pendingSwaps[i].outPlayerId)} → ${playerName(_pendingSwaps[i].inPlayerId)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.teal),
                            ),
                          ),
                          InkWell(
                            onTap: () => setState(() => _pendingSwaps.removeAt(i)),
                            borderRadius: BorderRadius.circular(6),
                            child: const Padding(
                              padding: EdgeInsets.all(3),
                              child: Icon(Icons.close_rounded, size: 14, color: AppColors.textMuted),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (_message != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      _message!,
                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.warning),
                    ),
                  ],
                  _miniLabel('НА ПОЛЕ — КОГО ЗАМЕНИТЬ'),
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      for (final player in onPitch)
                        if (!pendingOut.contains(player.id))
                          _choiceChip(
                            key: ValueKey('half-out-${player.id}'),
                            label: '${player.shortName} · ${positionLabel(player.primaryPosition)}',
                            selected: _subOutId == player.id,
                            onTap: () => setState(() {
                              _subOutId = _subOutId == player.id ? null : player.id;
                              _message = null;
                            }),
                          ),
                    ],
                  ),
                  _miniLabel(_subOutId == null
                      ? 'СКАМЕЙКА — СНАЧАЛА ВЫБЕРИТЕ ИГРОКА НА ПОЛЕ'
                      : 'СКАМЕЙКА — КТО ВЫЙДЕТ ВМЕСТО ${playerName(_subOutId!)}'),
                  if (bench.isEmpty)
                    const Text('На скамейке нет доступных игроков', style: TextStyle(fontSize: 10.5, color: AppColors.textMuted))
                  else
                    Wrap(
                      spacing: 4,
                      runSpacing: 4,
                      children: [
                        for (final player in bench)
                          _choiceChip(
                            key: ValueKey('half-in-${player.id}'),
                            label: '${player.shortName} · ${positionLabel(player.primaryPosition)}',
                            selected: false,
                            onTap: _subOutId == null || _match.userSubsMade + _pendingSwaps.length >= 5
                                ? null
                                : () => _addSwap(player.id),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 5),
          SizedBox(
            height: 34,
            child: FilledButton.icon(
              onPressed: _startSecondHalf,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                minimumSize: const Size(0, 34),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              icon: const Icon(Icons.play_arrow_rounded, size: 17),
              label: const Text('Начать второй тайм', style: TextStyle(fontSize: 12.5)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFooter() {
    switch (_phase) {
      case _LivePhase.firstHalf:
      case _LivePhase.secondHalf:
        return Wrap(
          spacing: 6,
          runSpacing: 4,
          alignment: WrapAlignment.end,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            IconButton(
              onPressed: _togglePause,
              tooltip: _paused ? 'Продолжить' : 'Пауза',
              style: IconButton.styleFrom(
                backgroundColor: AppColors.surfaceHigh,
                side: const BorderSide(color: AppColors.border),
                minimumSize: const Size(34, 34),
                maximumSize: const Size(34, 34),
                padding: EdgeInsets.zero,
              ),
              icon: Icon(_paused ? Icons.play_arrow_rounded : Icons.pause_rounded, size: 17),
            ),
            OutlinedButton.icon(
              onPressed: _cycleSpeed,
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 9),
                minimumSize: const Size(0, 34),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              icon: const Icon(Icons.fast_forward_rounded, size: 15),
              label: Text('Скорость ${_speeds[_speedIndex]}×', style: const TextStyle(fontSize: 11.5)),
            ),
            if (_phase == _LivePhase.firstHalf) ...[
              OutlinedButton(
                onPressed: _skipFirstHalf,
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  minimumSize: const Size(0, 34),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text('Пропустить тайм', style: TextStyle(fontSize: 11.5)),
              ),
              TextButton(
                onPressed: _skipWholeMatch,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 34),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text('Пропустить матч', style: TextStyle(fontSize: 11.5)),
              ),
            ] else
              OutlinedButton(
                onPressed: _skipSecondHalf,
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  minimumSize: const Size(0, 34),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text('Пропустить тайм', style: TextStyle(fontSize: 11.5)),
              ),
          ],
        );
      case _LivePhase.halfTime:
        return const Text(
          'Перерыв: измените тактику и сделайте замены, затем начните второй тайм.',
          textAlign: TextAlign.right,
          style: TextStyle(fontSize: 10.5, color: AppColors.textDim),
        );
      case _LivePhase.fullTime:
        return Row(
          children: [
            const Expanded(
              child: Text(
                'Матч завершён. Далее — отчёт и послематчевая пресс-конференция.',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 10.5, color: AppColors.textDim),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              height: 34,
              child: FilledButton.icon(
                onPressed: () {
                  final report = _match.report;
                  if (report == null) return;
                  Navigator.of(context).pop(LiveMatchOutcome(report: report, halfTime: _halfTime));
                },
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  minimumSize: const Size(0, 34),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: const Icon(Icons.check_rounded, size: 16),
                label: const Text('Продолжить', style: TextStyle(fontSize: 12.5)),
              ),
            ),
          ],
        );
    }
  }
}

class _LiveEventRow extends StatelessWidget {
  const _LiveEventRow({required this.event});

  final MatchEvent event;

  @override
  Widget build(BuildContext context) {
    final isGoal = event.type == MatchEventType.goal;
    final isInfo = event.type == MatchEventType.halftime || event.type == MatchEventType.fulltime;
    final color = switch (event.type) {
      MatchEventType.goal => AppColors.accent,
      MatchEventType.yellowCard => AppColors.warning,
      MatchEventType.redCard => AppColors.danger,
      MatchEventType.injury => AppColors.info,
      MatchEventType.substitution => AppColors.teal,
      MatchEventType.halftime || MatchEventType.fulltime => AppColors.textMuted,
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 2),
      padding: EdgeInsets.symmetric(horizontal: isGoal ? 5 : 0, vertical: 2),
      decoration: isGoal
          ? BoxDecoration(
              color: AppColors.accent.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(6),
            )
          : null,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 26,
            child: Text(
              "${event.minute}'",
              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: isGoal ? AppColors.accent : AppColors.textMuted),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(
              switch (event.type) {
                MatchEventType.goal => Icons.sports_soccer,
                MatchEventType.yellowCard || MatchEventType.redCard => Icons.square,
                MatchEventType.injury => Icons.medical_services_outlined,
                MatchEventType.substitution => Icons.swap_horiz_rounded,
                MatchEventType.halftime || MatchEventType.fulltime => Icons.flag_outlined,
              },
              size: 11,
              color: color,
            ),
          ),
          const SizedBox(width: 5),
          Expanded(
            child: Text(
              event.text.replaceFirst(RegExp(r"^\d+' "), ''),
              style: TextStyle(
                fontSize: 11,
                fontWeight: isGoal || event.type == MatchEventType.substitution ? FontWeight.w800 : FontWeight.w500,
                color: isGoal
                    ? AppColors.text
                    : (event.type == MatchEventType.substitution
                        ? AppColors.teal
                        : (isInfo ? AppColors.textMuted : AppColors.text)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
