import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../services/audio/audio_service.dart';
import '../common/widgets.dart';
import '../tactics/tactical_board.dart';
import 'match_flow_controller.dart';
import 'match_replay_screen.dart';
import 'match_report_dialog.dart';
import 'pitch_view.dart';

/// Результат нового живого матча.
class LiveMatchResult {
  const LiveMatchResult({
    required this.report,
    required this.finalPlan,
    this.saveTactics = false,
  });

  final MatchReport report;

  /// Итоговая тактика с учётом всех изменений по ходу матча.
  final TacticalPlan finalPlan;

  /// Сохранять ли эту тактику как основную в карьере.
  final bool saveTactics;
}

Future<LiveMatchResult?> showLiveMatchScreen(
  BuildContext context, {
  required GameData data,
  required CareerState career,
  required Fixture fixture,
  TacticalPlan? userPlan,
  PreMatchExpectation? expectation,
}) {
  return Navigator.of(context).push<LiveMatchResult>(
    MaterialPageRoute<LiveMatchResult>(
      builder: (_) => LiveMatchScreen(
        data: data,
        career: career,
        fixture: fixture,
        userPlan: userPlan,
        expectation: expectation,
      ),
    ),
  );
}

class LiveMatchScreen extends StatefulWidget {
  const LiveMatchScreen({
    super.key,
    required this.data,
    required this.career,
    required this.fixture,
    this.userPlan,
    this.expectation,
  });

  final GameData data;
  final CareerState career;
  final Fixture fixture;

  /// План на матч из предматчевого анализа (если игрок менял его без сохранения в карьеру).
  final TacticalPlan? userPlan;

  /// Предматчевый прогноз для сравнения с фактом в разборе.
  final PreMatchExpectation? expectation;

  @override
  State<LiveMatchScreen> createState() => _LiveMatchScreenState();
}

class _LiveMatchScreenState extends State<LiveMatchScreen> with WidgetsBindingObserver {
  late final MatchFlowController _controller;
  final ScrollController _feedScroll = ScrollController();
  int _lastFeedCount = 0;
  int _tab = 0; // 0 — матч, 1 — анализ, 2 — состав, 3 — помощник
  bool _showZones = false;
  bool _saveTactics = false;
  bool _dialogOpen = false;
  String? _lastAutoAlertId;
  EvaluationMetric? _analysisHighlight;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AudioService.instance.playMusic('match');
    _controller = MatchFlowController(
      data: widget.data,
      career: widget.career,
      fixture: widget.fixture,
      userPlan: widget.userPlan,
      expectation: widget.expectation,
    );
    _controller.addListener(_onControllerChanged);
  }

  @override
  void dispose() {
    AudioService.instance.playMusic('menu');
    WidgetsBinding.instance.removeObserver(this);
    _controller.removeListener(_onControllerChanged);
    _controller.dispose();
    _feedScroll.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.inactive || state == AppLifecycleState.hidden) {
      _controller.pauseFromLifecycle();
    }
  }

  void _onControllerChanged() {
    if (!mounted) return;
    final count = _controller.feed.length;
    if (count != _lastFeedCount) {
      _lastFeedCount = count;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_feedScroll.hasClients) return;
        _feedScroll.jumpTo(_feedScroll.position.maxScrollExtent);
      });
    }
    final alert = _controller.activeAssistantAlert;
    if (alert != null &&
        alert.id != _lastAutoAlertId &&
        alert.severity == AssistantSeverity.urgent &&
        _controller.isPaused &&
        _controller.progress >= 1.0) {
      _lastAutoAlertId = alert.id;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (_controller.activeAssistantAlert?.id != alert.id) return;
        setState(() => _tab = 3);
        _controller.markAssistantRead();
      });
    }
  }

  void _selectTab(int index) {
    setState(() => _tab = index);
    if (index == 3) _controller.markAssistantRead();
  }

  void _showInAnalysis(AssistantAction action) {
    setState(() {
      _analysisHighlight = action.evaluation.metric;
      _tab = 1;
    });
  }

  Club get _homeClub => _controller.session.homeClub;
  Club get _awayClub => _controller.session.awayClub;

  String _phaseLabel(MatchPhase phase) {
    switch (phase) {
      case MatchPhase.firstHalf:
        return '1-й тайм';
      case MatchPhase.halfTime:
        return 'Перерыв';
      case MatchPhase.secondHalf:
        return '2-й тайм';
      case MatchPhase.finished:
        return 'Матч завершён';
    }
  }

  String _speedLabel(double speed) => speed == speed.roundToDouble() ? speed.toInt().toString() : speed.toString();

  @override
  Widget build(BuildContext context) {
    return PopScope<Object?>(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _confirmExit();
      },
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.space): () {
            if (_controller.pauseReason != null && !_controller.isWaitingForUser) {
              _controller.resume();
            } else {
              _controller.togglePause();
            }
          },
        },
        child: Focus(
          autofocus: true,
          child: Scaffold(
            backgroundColor: AppColors.bg,
            body: SafeArea(
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, _) => _buildBody(context),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    final c = _controller;
    final showTransport = !c.isWaitingForUser && c.phase != MatchPhase.halfTime && c.phase != MatchPhase.finished;
    final pauseReason = c.pauseReason;
    return Column(
      children: [
        _buildTopBar(c),
        Expanded(
          child: Row(
            children: [
              Expanded(flex: 60, child: _buildPitchPanel(c)),
              Expanded(flex: 40, child: _buildSidePanel(context, c)),
            ],
          ),
        ),
        if (showTransport && pauseReason != null) _buildPauseBanner(c, pauseReason),
        if (showTransport) _buildTransportBar(c),
      ],
    );
  }

  Widget _buildPauseBanner(MatchFlowController c, PauseReason reason) {
    return Container(
      key: const ValueKey('pause-reason-banner'),
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.14),
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          Icon(Icons.pause_circle_outline_rounded, size: 15, color: AppColors.warning),
          const SizedBox(width: 5),
          Expanded(
            child: Text(
              'Пауза: ${reason.label}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.text),
            ),
          ),
          SizedBox(
            height: 26,
            child: FilledButton(
              key: const ValueKey('pause-resume-button'),
              onPressed: c.resume,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                minimumSize: const Size(0, 26),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text('Продолжить', style: TextStyle(fontSize: 10.5)),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Верхняя строка: счёт, время, скорость
  // ---------------------------------------------------------------------------

  Widget _buildTopBar(MatchFlowController c) {
    return Container(
      height: 42,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          _TopIconButton(
            icon: Icons.arrow_back_rounded,
            tooltip: 'Выйти из матча',
            onTap: _confirmExit,
          ),
          Expanded(child: _buildScoreboard(c)),
          const SizedBox(width: 6),
          Container(
            constraints: const BoxConstraints(minWidth: 70),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: AppColors.surfaceHigh,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ValueListenableBuilder<double>(
                  valueListenable: c.progressListenable,
                  builder: (context, _, _) => Text(
                    c.clockLabel,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, height: 1.0),
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  _phaseLabel(c.phase),
                  style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: AppColors.textMuted, height: 1.0),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildScoreboard(MatchFlowController c) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Flexible(
          child: _TeamTag(
            club: _homeClub,
            isUser: c.userIsHome,
            alignEnd: true,
          ),
        ),
        const SizedBox(width: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          decoration: BoxDecoration(
            color: AppColors.bg,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: AppColors.border),
          ),
          child: Text(
            '${c.homeScore} : ${c.awayScore}',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, height: 1.05, letterSpacing: 0.4),
          ),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: _TeamTag(
            club: _awayClub,
            isUser: !c.userIsHome,
            alignEnd: false,
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Поле
  // ---------------------------------------------------------------------------

  Widget _buildPitchPanel(MatchFlowController c) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 6, 3, 6),
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFF0E1F16),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            LivePitchView(
              controller: c,
              homeClub: _homeClub,
              awayClub: _awayClub,
              showZones: _showZones,
            ),
            Positioned(
              right: 6,
              top: 6,
              child: Tooltip(
                message: 'Сетка зон',
                child: InkWell(
                  onTap: () => setState(() => _showZones = !_showZones),
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    width: 28,
                    height: 26,
                    decoration: BoxDecoration(
                      color: _showZones ? AppColors.accent : Colors.black.withValues(alpha: 0.36),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      Icons.grid_on_rounded,
                      size: 15,
                      color: _showZones ? AppColors.onAccent : Colors.white70,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Правая панель
  // ---------------------------------------------------------------------------

  Widget _buildSidePanel(BuildContext context, MatchFlowController c) {
    final snap = c.snapshot;
    final waitingHalf = c.phase == MatchPhase.halfTime && c.isWaitingForUser;
    final finished = c.phase == MatchPhase.finished;
    Widget content;
    if (waitingHalf) {
      content = _buildHalfTimePanel(c, snap);
    } else if (finished) {
      content = _buildFullTimePanel(c, snap);
    } else {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final buttonWidth = math.max(1.0, (constraints.maxWidth - 6) / 2);
              return Row(
                children: [
                  SizedBox(
                    width: buttonWidth,
                    child: _SideActionButton(
                      label: 'Тактика',
                      icon: Icons.tune_rounded,
                      onTap: _openTactics,
                    ),
                  ),
                  const SizedBox(width: 6),
                  SizedBox(
                    width: buttonWidth,
                    child: _SideActionButton(
                      label: 'Замена',
                      icon: Icons.swap_horiz_rounded,
                      onTap: snap.userSubsRemaining > 0 && (c.userIsHome ? snap.homeBench : snap.awayBench).isNotEmpty
                          ? _openSubstitutions
                          : null,
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 5),
          if (c.activeAssistantAlert != null && _tab != 3) ...[
            _buildAssistantBanner(c, c.activeAssistantAlert!),
            const SizedBox(height: 4),
          ],
          Row(
            children: [
              _SideTab(label: 'Матч', selected: _tab == 0, onTap: () => _selectTab(0)),
              _SideTab(label: 'Анализ', selected: _tab == 1, onTap: () => _selectTab(1)),
              _SideTab(label: 'Состав', selected: _tab == 2, onTap: () => _selectTab(2)),
              _SideTab(
                label: 'Помощник',
                selected: _tab == 3,
                onTap: () => _selectTab(3),
                badge: c.assistantUnreadCount,
              ),
            ],
          ),
          const SizedBox(height: 4),
          Expanded(
            child: switch (_tab) {
              0 => _buildFeed(c),
              1 => _buildLiveAnalysis(c),
              2 => _buildSquad(c, snap),
              _ => _buildAssistantTab(c),
            },
          ),
        ],
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(3, 6, 6, 6),
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: content,
      ),
    );
  }

  Widget _buildAssistantBanner(MatchFlowController c, AssistantRecommendation alert) {
    final accent = alert.severity == AssistantSeverity.urgent
        ? AppColors.danger
        : (alert.severity == AssistantSeverity.important ? AppColors.warning : AppColors.accent);
    return Container(
      key: const ValueKey('assistant-alert-banner'),
      padding: const EdgeInsets.fromLTRB(6, 4, 5, 4),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: accent.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          Icon(
            alert.severity == AssistantSeverity.urgent
                ? Icons.warning_amber_rounded
                : (alert.severity == AssistantSeverity.important ? Icons.lightbulb_rounded : Icons.info_outline_rounded),
            size: 15,
            color: accent,
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              alert.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: accent == AppColors.textMuted ? AppColors.text : accent),
            ),
          ),
          TextButton(
            key: const ValueKey('assistant-banner-open'),
            onPressed: () => _selectTab(3),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              minimumSize: const Size(0, 26),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text('Открыть', style: TextStyle(fontSize: 10)),
          ),
          if (alert.severity == AssistantSeverity.important || alert.severity == AssistantSeverity.urgent)
            SizedBox(
              height: 26,
              child: FilledButton(
                key: const ValueKey('assistant-banner-apply'),
                onPressed: () => _confirmAssistantAction(c, alert, alert.primary),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 26),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text('Применить', style: TextStyle(fontSize: 10)),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildFeed(MatchFlowController c) {
    final feed = c.feed;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'КОММЕНТАРИЙ',
          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 0.6, color: AppColors.textMuted),
        ),
        const SizedBox(height: 3),
        Expanded(
          child: feed.isEmpty
              ? Center(
                  child: Text('Матч начинается…', style: TextStyle(fontSize: 10.5, color: AppColors.textDim)),
                )
              : ListView.builder(
                  controller: _feedScroll,
                  padding: EdgeInsets.zero,
                  itemCount: feed.length,
                  itemBuilder: (context, index) => _FeedTile(entry: feed[index]),
                ),
        ),
      ],
    );
  }

  Widget _buildLiveAnalysis(MatchFlowController c) {
    final snap = c.snapshot;
    final home = snap.homeMetrics;
    final away = snap.awayMetrics;
    final rows = liveAnalysisRows(snap);
    final highlightCorridor = switch (_analysisHighlight) {
      EvaluationMetric.opponentCentralEntries || EvaluationMetric.ownCentralEntries => 1,
      EvaluationMetric.opponentLeftEntries || EvaluationMetric.ownLeftEntries => 0,
      EvaluationMetric.opponentRightEntries || EvaluationMetric.ownRightEntries => 2,
      _ => null,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'ДАННЫЕ ДВИЖКА · ${_homeClub.shortName} — ${_awayClub.shortName}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 0.3, color: AppColors.textMuted),
        ),
        const SizedBox(height: 3),
        Expanded(
          child: SingleChildScrollView(
            padding: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
              for (final row in rows)
                Container(
                  key: ValueKey('analysis-row-${row.key}'),
                  margin: const EdgeInsets.only(bottom: 2),
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2.5),
                  decoration: BoxDecoration(
                    color: _analysisRowHighlighted(row.key) ? AppColors.accent.withValues(alpha: 0.14) : null,
                    borderRadius: BorderRadius.circular(6),
                    border: _analysisRowHighlighted(row.key)
                        ? Border.all(color: AppColors.accent.withValues(alpha: 0.55))
                        : null,
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 36,
                        child: Text(row.home, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900)),
                      ),
                      Expanded(
                        child: Text(
                          row.label,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 10.5, color: AppColors.textMuted, height: 1.1),
                        ),
                      ),
                      SizedBox(
                        width: 36,
                        child: Text(
                          row.away,
                          textAlign: TextAlign.right,
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 4),
              _buildActivityMap(home, away, highlightCorridor),
              const SizedBox(height: 2),
              Text(
                'xG — ожидаемые голы (качество моментов). Цифры берутся из метрик движка после завершённых тактов.',
                style: TextStyle(fontSize: 9.5, color: AppColors.textDim, height: 1.2),
              ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  bool _analysisRowHighlighted(String key) {
    final m = _analysisHighlight;
    if (m == null) return false;
    return switch (key) {
      'xg' => m == EvaluationMetric.ownXg || m == EvaluationMetric.opponentXg,
      'shots' => m == EvaluationMetric.ownShots || m == EvaluationMetric.opponentShots,
      'entries_left' => m == EvaluationMetric.ownLeftEntries || m == EvaluationMetric.opponentLeftEntries,
      'entries_center' => m == EvaluationMetric.ownCentralEntries || m == EvaluationMetric.opponentCentralEntries,
      'entries_right' => m == EvaluationMetric.ownRightEntries || m == EvaluationMetric.opponentRightEntries,
      'turnovers' => m == EvaluationMetric.ownBuildUpTurnovers,
      'fouls' => m == EvaluationMetric.ownFouls,
      'energy' => m == EvaluationMetric.teamEnergy,
      _ => false,
    };
  }

  Widget _buildActivityMap(TeamLiveMetrics home, TeamLiveMetrics away, int? highlightCorridor) {
    const channels = [
      PitchChannel.leftFlank,
      PitchChannel.leftHalfSpace,
      PitchChannel.center,
      PitchChannel.rightHalfSpace,
      PitchChannel.rightFlank,
    ];
    const corridorOfChannel = [0, 0, 1, 2, 2];
    // Активность соперника по каналам в финальной трети; средняя и своя —
    // та же пропорция с ослаблением, чтобы сетка читалась как 5×3.
    final oppEntries = [
      for (final ch in channels) away.finalThirdEntriesByChannel[ch] ?? 0,
    ];
    final maxEntries = oppEntries.fold<int>(0, math.max);
    final homeEntries = [
      for (final ch in channels) home.finalThirdEntriesByChannel[ch] ?? 0,
    ];
    final homeMax = homeEntries.fold<int>(0, math.max);
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 5, 6, 5),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'КАРТА АКТИВНОСТИ · 5 КАНАЛОВ × 3 ТРЕТИ',
            style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: AppColors.textMuted),
          ),
          const SizedBox(height: 3),
          for (var third = 0; third < 3; third++)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Row(
                children: [
                  SizedBox(
                    width: 46,
                    child: Text(
                      third == 0 ? 'Чужая' : (third == 1 ? 'Средняя' : 'Своя'),
                      style: TextStyle(fontSize: 9, color: AppColors.textDim),
                    ),
                  ),
                  for (var ch = 0; ch < 5; ch++)
                    Expanded(
                      child: Container(
                        height: 13,
                        margin: const EdgeInsets.symmetric(horizontal: 1),
                        decoration: BoxDecoration(
                          color: _activityColor(third, ch, oppEntries[ch], maxEntries, highlightCorridor, corridorOfChannel),
                          borderRadius: BorderRadius.circular(3),
                          border: highlightCorridor != null && corridorOfChannel[ch] == highlightCorridor
                              ? Border.all(color: AppColors.accent, width: 1.2)
                              : null,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 2),
          Text(
            maxEntries > 0
                ? 'Соперник чаще входит в финальную треть через ${corridorLabelRu(oppEntries.indexOf(maxEntries))} (${oppEntries[maxEntries == 0 ? 0 : oppEntries.indexOf(maxEntries)]} раз).'
                : 'Соперник пока не входил в финальную треть.',
            style: TextStyle(fontSize: 9.5, color: AppColors.textMuted, height: 1.2),
          ),
          if (homeMax > 0)
            Text(
              'Мы чаще входим через ${corridorLabelRu(homeEntries.indexOf(homeMax))}.',
              style: TextStyle(fontSize: 9.5, color: AppColors.textMuted, height: 1.2),
            ),
        ],
      ),
    );
  }

  Color _activityColor(
    int third,
    int ch,
    int entries,
    int maxEntries,
    int? highlightCorridor,
    List<int> corridorOfChannel,
  ) {
    final base = maxEntries <= 0 ? 0.0 : entries / maxEntries;
    final strength = switch (third) {
      0 => base * 0.55,
      1 => base * 0.28,
      _ => base * 0.12,
    };
    final highlighted = highlightCorridor != null && corridorOfChannel[ch] == highlightCorridor;
    return AppColors.warning.withValues(alpha: (0.06 + strength * (highlighted ? 0.75 : 0.55)).clamp(0.0, 0.85));
  }

  Widget _buildSquad(MatchFlowController c, MatchSnapshot snap) {
    final isHome = c.userIsHome;
    final players = isHome ? snap.homePlayers : snap.awayPlayers;
    final formation = snap.userFormation;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'СОСТАВ · $formation · ЗАМЕНЫ ${5 - snap.userSubsRemaining}/5',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 0.3, color: AppColors.textMuted),
        ),
        const SizedBox(height: 3),
        Expanded(
          child: ListView.builder(
            padding: EdgeInsets.zero,
            itemCount: players.length,
            itemBuilder: (context, index) {
              final p = players[index];
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    Container(
                      width: 30,
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(vertical: 1.5),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceHigh,
                        borderRadius: BorderRadius.circular(5),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Text(
                        positionLabel(p.slot),
                        style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: AppColors.textMuted),
                      ),
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        p.shortName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                      ),
                    ),
                    if (p.yellowCards > 0) Padding(
                      padding: EdgeInsets.only(right: 3),
                      child: Icon(Icons.square_rounded, size: 7, color: AppColors.gold),
                    ),
                    SizedBox(
                      width: 42,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: LinearProgressIndicator(
                          value: (p.energy / 100.0).clamp(0.0, 1.0),
                          minHeight: 4,
                          backgroundColor: AppColors.surfaceHigh,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            p.energy < 35
                                ? AppColors.danger
                                : p.energy < 60
                                    ? AppColors.warning
                                    : AppColors.accent,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    SizedBox(
                      width: 26,
                      child: Text(
                        '${p.energy.round()}%',
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: p.energy < 60 ? AppColors.warning : AppColors.textMuted,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Помощник
  // ---------------------------------------------------------------------------

  Widget _buildAssistantTab(MatchFlowController c) {
    final messages = c.assistantMessages;
    final pending = c.pendingAssistantEvaluation;
    final canManual = c.isPaused || c.phase == MatchPhase.halfTime;
    final activeAlert = c.activeAssistantAlert;
    AssistantMessage? pinnedAlert;
    if (activeAlert != null) {
      for (final message in messages.reversed) {
        if (message.kind == AssistantMessageKind.alert && message.recommendation?.id == activeAlert.id) {
          pinnedAlert = message;
          break;
        }
      }
    }
    final listMessages = pinnedAlert == null
        ? messages
        : messages.where((m) => !identical(m, pinnedAlert)).toList(growable: false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 28,
                child: OutlinedButton(
                  key: const ValueKey('assistant-manual-review'),
                  onPressed: canManual ? () => _runManualReview(c) : null,
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    minimumSize: const Size(0, 28),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text('Разобрать', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10)),
                ),
              ),
            ),
            const SizedBox(width: 4),
            Flexible(
              child: InkWell(
                key: const ValueKey('auto-pause-important-toggle'),
                onTap: () => c.setAutoPauseOnImportant(!c.autoPauseOnImportant),
                borderRadius: BorderRadius.circular(7),
                child: Container(
                  height: 28,
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  decoration: BoxDecoration(
                    color: c.autoPauseOnImportant ? AppColors.accent.withValues(alpha: 0.16) : AppColors.surfaceHigh,
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(color: c.autoPauseOnImportant ? AppColors.accent : AppColors.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        c.autoPauseOnImportant ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
                        size: 14,
                        color: c.autoPauseOnImportant ? AppColors.accent : AppColors.textMuted,
                      ),
                      const SizedBox(width: 2),
                      const Flexible(
                        child: Text(
                          'Пауза на важных',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        if (pending != null)
          Container(
            margin: const EdgeInsets.only(bottom: 4),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.teal.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.teal.withValues(alpha: 0.3)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: EdgeInsets.only(top: 1),
                  child: Icon(Icons.hourglass_top_rounded, size: 13, color: AppColors.teal),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'ПРОВЕРЯЕМ ЭФФЕКТ · ${pending.startMinute}\'–${pending.endMinute}\'',
                        style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, letterSpacing: 0.3, color: AppColors.teal),
                      ),
                      Text(
                        '${pending.actionTitle} · ${pending.metricLabel}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 10, color: AppColors.text, height: 1.18),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        Expanded(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              if (pinnedAlert != null) _assistantCard(c, pinnedAlert),
              if (listMessages.isEmpty && pinnedAlert == null)
                Padding(
                  padding: EdgeInsets.all(10),
                  child: Text(
                    'Помощник пока не видит устойчивых проблем. Он сообщит, если заметит провал зоны, слабый фланг соперника, усталость или риск карточки.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 10.5, color: AppColors.textMuted, height: 1.3),
                  ),
                )
              else
                for (final message in listMessages.reversed) _assistantCard(c, message),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _runManualReview(MatchFlowController c) async {
    if (_dialogOpen) return;
    _dialogOpen = true;
    final review = c.manualAssistantReview();
    if (!mounted) {
      _dialogOpen = false;
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(review.title, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900)),
        content: SizedBox(
          width: 360,
          child: SingleChildScrollView(
            child: Text(review.body, style: TextStyle(fontSize: 11, height: 1.35, color: AppColors.text)),
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Понятно'),
          ),
        ],
      ),
    );
    _dialogOpen = false;
  }

  Widget _assistantCard(MatchFlowController c, AssistantMessage message) {
    final recommendation = message.recommendation;
    final active = recommendation != null && c.activeAssistantAlert?.id == recommendation.id;
    if (message.kind == AssistantMessageKind.alert) {
      final color = message.severity == AssistantSeverity.urgent
          ? AppColors.danger
          : (message.severity == AssistantSeverity.important ? AppColors.warning : AppColors.accent);
      return Container(
        key: ValueKey('assistant-message-${message.id}'),
        margin: const EdgeInsets.only(bottom: 5),
        padding: const EdgeInsets.fromLTRB(7, 5, 7, 5),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: active ? color.withValues(alpha: 0.5) : color.withValues(alpha: 0.22)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  message.severity == AssistantSeverity.urgent
                      ? Icons.warning_amber_rounded
                      : (message.severity == AssistantSeverity.important ? Icons.lightbulb_rounded : Icons.info_outline_rounded),
                  size: 14,
                  color: color,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    message.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10.2, fontWeight: FontWeight.w900, color: color == AppColors.textMuted ? AppColors.text : color),
                  ),
                ),
                _minuteChip(message.minute),
              ],
            ),
            if (message.evidence != null) ...[
              const SizedBox(height: 2),
              Text(
                'Основание (${message.minute}\'): ${message.evidence}',
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.textMuted, height: 1.2),
              ),
            ],
            const SizedBox(height: 2),
            Text(
              message.body,
              style: TextStyle(fontSize: 10.5, color: AppColors.text, height: 1.22),
            ),
            if (recommendation != null && active) ...[
              const SizedBox(height: 5),
              _assistantActionBlock(
                c,
                recommendation,
                recommendation.primary,
                primary: true,
              ),
              if (recommendation.alternative != null) ...[
                const SizedBox(height: 4),
                _assistantActionBlock(
                  c,
                  recommendation,
                  recommendation.alternative!,
                  primary: false,
                ),
              ],
              Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        key: const ValueKey('assistant-show-in-analysis'),
                        onPressed: () => _showInAnalysis(recommendation.primary),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          minimumSize: const Size(0, 26),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Text(
                          'Показать в анализе',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 10),
                        ),
                      ),
                    ),
                  ),
                  InkWell(
                    key: const ValueKey('assistant-dismiss'),
                    onTap: c.dismissAssistantAlert,
                    borderRadius: BorderRadius.circular(6),
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 7, vertical: 5),
                      child: Text('Позже', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: AppColors.textMuted)),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      );
    }

    // Вердикт или информационное сообщение.
    final verdict = message.verdict;
    final (icon, color) = switch (verdict) {
      AssistantVerdict.worked => (Icons.check_circle_rounded, AppColors.accent),
      AssistantVerdict.partial => (Icons.timelapse_rounded, AppColors.warning),
      AssistantVerdict.noEffect => (Icons.cancel_rounded, AppColors.warning),
      AssistantVerdict.worse => (Icons.trending_down_rounded, AppColors.danger),
      AssistantVerdict.reset => (Icons.restart_alt_rounded, AppColors.textMuted),
      AssistantVerdict.insufficient => (Icons.hourglass_empty_rounded, AppColors.teal),
      _ => (Icons.info_outline_rounded, AppColors.teal),
    };
    return Container(
      key: ValueKey('assistant-message-${message.id}'),
      margin: const EdgeInsets.only(bottom: 5),
      padding: const EdgeInsets.fromLTRB(7, 5, 7, 5),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: color),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  message.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: color == AppColors.textMuted ? AppColors.text : color, height: 1.12),
                ),
              ),
              _minuteChip(message.minute),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            message.body,
            style: TextStyle(fontSize: 10, color: AppColors.text, height: 1.22),
          ),
        ],
      ),
    );
  }

  Widget _minuteChip(int minute) {
    return Container(
      margin: const EdgeInsets.only(left: 4),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      decoration: BoxDecoration(
        color: AppColors.bg,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: AppColors.border),
      ),
      child: Text(
        '$minute\'',
        style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: AppColors.textMuted, height: 1.0),
      ),
    );
  }

  Widget _assistantActionBlock(
    MatchFlowController c,
    AssistantRecommendation recommendation,
    AssistantAction action, {
    required bool primary,
  }) {
    final button = SizedBox(
      height: 28,
      child: primary
          ? FilledButton(
              key: const ValueKey('assistant-apply-primary'),
              onPressed: () => _confirmAssistantAction(c, recommendation, action),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 9),
                minimumSize: const Size(0, 28),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text('Применить', style: TextStyle(fontSize: 10)),
            )
          : OutlinedButton(
              key: const ValueKey('assistant-apply-alternative'),
              onPressed: () => _confirmAssistantAction(c, recommendation, action),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.text,
                side: BorderSide(color: AppColors.border),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: const Size(0, 28),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text('Применить', style: TextStyle(fontSize: 10)),
            ),
    );
    // Альтернатива показывается одной компактной строкой, чтобы карточка
    // помещалась в боковой панели небольших телефонов; подробности — в подтверждении.
    if (!primary) {
      return Container(
        padding: const EdgeInsets.fromLTRB(6, 3, 5, 3),
        decoration: BoxDecoration(
          color: AppColors.bg.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'АЛЬТЕРНАТИВА · ${action.title}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, height: 1.15),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    action.expertEstimate
                        ? 'Экспертная оценка · ${action.changes.join(' · ')}'
                        : '${action.expectedEffect ?? ''} ${action.changes.join(' · ')}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700, color: AppColors.teal, height: 1.15),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            button,
          ],
        ),
      );
    }
    return Tooltip(
      message: '${action.rationale}\n\n${action.changes.join('\n')}',
      child: Container(
        padding: const EdgeInsets.fromLTRB(6, 3, 6, 4),
        decoration: BoxDecoration(
          color: AppColors.bg.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.accent.withValues(alpha: 0.3)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'ОСНОВНОЙ ВАРИАНТ',
                    style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, letterSpacing: 0.4, color: AppColors.accent),
                  ),
                ),
                button,
              ],
            ),
            const SizedBox(height: 1),
            Text(
              action.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, height: 1.15),
            ),
            const SizedBox(height: 1),
            Text(
              action.changes.join(' · '),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 9.8, fontWeight: FontWeight.w700, color: AppColors.accent, height: 1.16),
            ),
            if (action.expectedEffect != null) ...[
              const SizedBox(height: 2),
              Text(
                action.expectedEffect!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w600, color: AppColors.teal, height: 1.18),
              ),
            ],
            if (action.riskSummary != null) ...[
              const SizedBox(height: 1),
              Text(
                action.riskSummary!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 9.5, color: AppColors.warning, height: 1.18),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _confirmAssistantAction(
    MatchFlowController c,
    AssistantRecommendation recommendation,
    AssistantAction action,
  ) async {
    if (_dialogOpen) return;
    _dialogOpen = true;
    c.pushMenuPause();
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(action.title, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900, height: 1.15)),
        content: SizedBox(
          width: 350,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(action.rationale, style: TextStyle(fontSize: 12, color: AppColors.textMuted, height: 1.3)),
                const SizedBox(height: 7),
                Text(
                  'ЧТО ИЗМЕНИТСЯ',
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 0.5, color: AppColors.textMuted),
                ),
                const SizedBox(height: 3),
                for (final change in action.changes)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Text('• $change', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppColors.accent)),
                  ),
                if (action.expectedEffect != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    'ОЖИДАЕМЫЙ ЭФФЕКТ',
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 0.5, color: AppColors.textMuted),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    action.expertEstimate ? action.expectedEffect! : action.expectedEffect!,
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppColors.teal, height: 1.25),
                  ),
                ],
                if (action.riskSummary != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    'ЧЕМ РИСКУЕМ',
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 0.5, color: AppColors.textMuted),
                  ),
                  const SizedBox(height: 2),
                  Text(action.riskSummary!, style: TextStyle(fontSize: 11.5, color: AppColors.warning, height: 1.25)),
                ],
                const SizedBox(height: 6),
                Text(
                  'Изменение вступит в силу с ближайшего возобновления. Через ${action.evaluation.windowMinutes} минут помощник проверит эффект по метрике: ${action.evaluation.metricLabel}.',
                  style: TextStyle(fontSize: 10.5, color: AppColors.textDim, height: 1.25),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Отмена', style: TextStyle(fontSize: 12)),
          ),
          FilledButton(
            key: const ValueKey('confirm-assistant-action'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              minimumSize: const Size(0, 34),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text('Применить', style: TextStyle(fontSize: 12)),
          ),
        ],
      ),
    );
    c.popMenuPause();
    _dialogOpen = false;
    if (confirm == true && mounted) {
      c.applyAssistantAction(recommendation, action);
    }
  }

  // ---------------------------------------------------------------------------
  // Перерыв и финальный свисток
  // ---------------------------------------------------------------------------

  Widget _buildHalfTimePanel(MatchFlowController c, MatchSnapshot snap) {
    final summary = c.halfTimeSummary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'ПЕРЕРЫВ',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, letterSpacing: 1.0, color: AppColors.accent),
              ),
            ),
            Flexible(
              child: TextButton(
                key: const ValueKey('halftime-manual-review'),
                onPressed: () => _runManualReview(c),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  minimumSize: const Size(0, 26),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text('Разбор', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10)),
              ),
            ),
            const SizedBox(width: 2),
            Text(c.clockLabel, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.textMuted)),
          ],
        ),
        Center(
          child: Text(
            '${_homeClub.shortName}  ${c.homeScore} — ${c.awayScore}  ${_awayClub.shortName}',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900),
          ),
        ),
        const SizedBox(height: 3),
        Expanded(
          child: SingleChildScrollView(
            padding: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (summary != null) ...[
                  _halftimeLine(
                    'xG ${formatMetricNumber(summary.userXg)} — ${formatMetricNumber(summary.opponentXg)}, '
                    'удары ${summary.userShots} (в створ ${summary.userShotsOnTarget}) — '
                    '${summary.opponentShots} (в створ ${summary.opponentShotsOnTarget}), владение ${summary.userPossessionPct}%.',
                  ),
                  _halftimeLine(
                    'Входы соперника по коридорам (левый/центр/правый): '
                    '${summary.opponentEntriesByCorridor.join('/')}. '
                    'Наши потери в своей трети: ${summary.ownTurnoversOwnThird}.',
                  ),
                  if (summary.tiredPlayers.isNotEmpty)
                    _halftimeLine('Уставшие: ${summary.tiredPlayers.join(', ')}.'),
                  if (summary.bookedPlayers.isNotEmpty)
                    _halftimeLine('С жёлтой: ${summary.bookedPlayers.join(', ')}.'),
                  if (summary.workedNotes.isNotEmpty)
                    _halftimeLine('Уже сработало: ${summary.workedNotes.join('; ')}.'),
                  for (final line in summary.comparisonLines) _halftimeLine(line),
                  if (summary.suggestions.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      'ПРЕДЛОЖЕНИЯ НА ВТОРОЙ ТАЙМ',
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.textMuted),
                    ),
                    for (var i = 0; i < summary.suggestions.length; i++)
                      Container(
                        margin: const EdgeInsets.only(top: 3),
                        padding: const EdgeInsets.fromLTRB(6, 4, 6, 4),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceHigh,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AppColors.accent.withValues(alpha: 0.3)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              summary.suggestions[i].title,
                              style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              '${summary.suggestions[i].primary.title}: ${summary.suggestions[i].primary.changes.join(' · ')}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 10, color: AppColors.accent, fontWeight: FontWeight.w600),
                            ),
                            Align(
                              alignment: Alignment.centerRight,
                              child: SizedBox(
                                height: 26,
                                child: FilledButton(
                                  key: ValueKey('halftime-apply-$i'),
                                  onPressed: () => _confirmAssistantAction(
                                    c,
                                    summary.suggestions[i],
                                    summary.suggestions[i].primary,
                                  ),
                                  style: FilledButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(horizontal: 9),
                                    minimumSize: const Size(0, 26),
                                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  child: const Text('Применить', style: TextStyle(fontSize: 10)),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ] else
                  Text(
                    'Внесите коррективы в тактику или сделайте замены, затем начните второй тайм.',
                    style: TextStyle(fontSize: 10.5, color: AppColors.textMuted, height: 1.25),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(child: _SideActionButton(label: 'Тактика', icon: Icons.tune_rounded, onTap: _openTactics)),
            const SizedBox(width: 6),
            Expanded(
              child: _SideActionButton(
                label: 'Замена',
                icon: Icons.swap_horiz_rounded,
                onTap: snap.userSubsRemaining > 0 && (c.userIsHome ? snap.homeBench : snap.awayBench).isNotEmpty
                    ? _openSubstitutions
                    : null,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 36,
          child: FilledButton.icon(
            key: const ValueKey('start-second-half'),
            onPressed: c.startSecondHalf,
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              minimumSize: const Size(0, 36),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            icon: const Icon(Icons.play_arrow_rounded, size: 18),
            label: const Text('Начать второй тайм', style: TextStyle(fontSize: 12.5)),
          ),
        ),
      ],
    );
  }

  Widget _halftimeLine(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 2),
        child: Text(text, style: TextStyle(fontSize: 10.5, color: AppColors.text, height: 1.22)),
      );

  Widget _buildFullTimePanel(MatchFlowController c, MatchSnapshot snap) {
    final report = c.session.report;
    final changes = c.session.changes.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
        Text(
          'Матч завершён',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: AppColors.accent),
        ),
        const SizedBox(height: 5),
        Center(
          child: Text(
            '${_homeClub.shortName}  ${c.homeScore} — ${c.awayScore}  ${_awayClub.shortName}',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w900),
          ),
        ),
        const SizedBox(height: 5),
        Text(
          changes == 0
              ? 'Тактика по ходу матча не менялась.'
              : 'По ходу матча тактика менялась: $changes ${pluralRu(changes, 'раз', 'раза', 'раз')}.',
          style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 32,
          child: OutlinedButton.icon(
            key: const ValueKey('fulltime-review'),
            onPressed: report == null
                ? null
                : () => showMatchReportDialog(
                      context,
                      data: widget.data,
                      report: report,
                      userClubId: widget.career.clubId,
                    ),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              minimumSize: const Size(0, 32),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            icon: const Icon(Icons.insights_rounded, size: 15),
            label: const Text('Разбор матча', style: TextStyle(fontSize: 11.5)),
          ),
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 32,
          child: OutlinedButton.icon(
            key: const ValueKey('fulltime-replay'),
            onPressed: c.replayFrames.isEmpty ? null : _openReplay,
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              minimumSize: const Size(0, 32),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            icon: const Icon(Icons.replay_rounded, size: 15),
            label: const Text('Повтор матча', style: TextStyle(fontSize: 11.5)),
          ),
        ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 4),
        InkWell(
          key: const ValueKey('save-plan-toggle'),
          onTap: () => setState(() => _saveTactics = !_saveTactics),
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              children: [
                Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    color: _saveTactics ? AppColors.accent : AppColors.surfaceHigh,
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(color: _saveTactics ? AppColors.accent : AppColors.border),
                  ),
                  child: _saveTactics ? Icon(Icons.check_rounded, size: 14, color: AppColors.onAccent) : null,
                ),
                const SizedBox(width: 7),
                const Expanded(
                  child: Text(
                    'Сделать эту тактику основной',
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, height: 1.15),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 36,
          child: FilledButton.icon(
            key: const ValueKey('live-continue'),
            onPressed: report == null ? null : _finish,
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              minimumSize: const Size(0, 36),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            icon: const Icon(Icons.check_rounded, size: 17),
            label: const Text('Продолжить', style: TextStyle(fontSize: 12.5)),
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Нижняя панель управления
  // ---------------------------------------------------------------------------

  Widget _buildTransportBar(MatchFlowController c) {
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            _TransportButton(
              icon: c.isPaused ? Icons.play_arrow_rounded : Icons.pause_rounded,
              label: c.isPaused ? 'Продолжить' : 'Пауза',
              onTap: c.togglePause,
              highlight: true,
            ),
            const SizedBox(width: 4),
            _TransportButton(
              icon: Icons.skip_next_rounded,
              label: 'До события',
              onTap: c.skipToNextHighlight,
            ),
            const SizedBox(width: 4),
            _TransportButton(
              icon: Icons.fast_forward_rounded,
              label: 'Пропустить тайм',
              onTap: c.skipCurrentHalf,
            ),
            const SizedBox(width: 4),
            _TransportButton(
              icon: Icons.done_all_rounded,
              label: 'Пропустить матч',
              onTap: c.skipToEnd,
            ),
            const SizedBox(width: 8),
            for (final speed in MatchFlowController.availableSpeeds) ...[
              _SpeedChip(
                label: '${_speedLabel(speed)}×',
                selected: c.speed == speed,
                onTap: () => c.setSpeed(speed),
              ),
              const SizedBox(width: 3),
            ],
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Действия
  // ---------------------------------------------------------------------------

  Future<void> _openTactics() async {
    if (_dialogOpen || _controller.phase == MatchPhase.finished) return;
    _dialogOpen = true;
    _controller.pushMenuPause();
    final orders = await showDialog<CoachOrders>(
      context: context,
      builder: (_) => InMatchTacticsDialog(
        initial: _controller.snapshot,
        club: _controller.userClub,
        data: widget.data,
        career: widget.career,
        userIsHome: _controller.userIsHome,
      ),
    );
    _controller.popMenuPause();
    _dialogOpen = false;
    if (orders != null && mounted) _controller.applyOrders(orders);
  }

  Future<void> _openSubstitutions() async {
    if (_dialogOpen || _controller.phase == MatchPhase.finished) return;
    _dialogOpen = true;
    _controller.pushMenuPause();
    final orders = await showDialog<CoachOrders>(
      context: context,
      builder: (_) => InMatchSubstitutionDialog(
        initial: _controller.snapshot,
        userIsHome: _controller.userIsHome,
        club: _controller.userClub,
      ),
    );
    _controller.popMenuPause();
    _dialogOpen = false;
    if (orders != null && mounted) _controller.applyOrders(orders);
  }

  Future<void> _confirmExit() async {
    if (_dialogOpen) return;
    _dialogOpen = true;
    _controller.pushMenuPause();
    final leave = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('Выйти из матча?', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
        content: Text(
          'Матч не будет доигран, а результат не засчитается в карьере.',
          style: TextStyle(fontSize: 11, color: AppColors.textMuted, height: 1.3),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Остаться'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Выйти'),
          ),
        ],
      ),
    );
    _controller.popMenuPause();
    _dialogOpen = false;
    if (leave == true && mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _openReplay() async {
    if (_dialogOpen) return;
    final frames = _controller.replayFrames;
    if (frames.isEmpty) return;
    _dialogOpen = true;
    await showMatchReplayScreen(
      context,
      frames: frames,
      homeClub: _homeClub,
      awayClub: _awayClub,
      userClub: _controller.userClub,
      firstHalfEnd: 45 * 60 + _controller.session.firstHalfStoppageSeconds,
    );
    if (mounted) _dialogOpen = false;
  }

  void _finish() {
    final report = _controller.session.report;
    if (report == null) return;
    var finalPlan = _controller.session.userCurrentPlan;
    // Если команда заканчивала матч в меньшинстве, для сохранения основной
    // тактики не фиксируем неполный состав — при следующем матче его подберёт
    // резолвер с учётом доступных игроков.
    if (finalPlan.lineup.length != 11) {
      finalPlan = finalPlan.copyWith(lineup: const []);
    }
    Navigator.of(context).pop(LiveMatchResult(
      report: report,
      finalPlan: finalPlan,
      saveTactics: _saveTactics,
    ));
  }
}

// ---------------------------------------------------------------------------
// Вспомогательные виджеты экрана
// ---------------------------------------------------------------------------

class _TopIconButton extends StatelessWidget {
  const _TopIconButton({required this.icon, required this.tooltip, required this.onTap});

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: AppColors.surfaceHigh,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.border),
          ),
          child: Icon(icon, size: 17, color: AppColors.text),
        ),
      ),
    );
  }
}

class _TeamTag extends StatelessWidget {
  const _TeamTag({required this.club, required this.isUser, required this.alignEnd});

  final Club club;
  final bool isUser;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    final color = colorFromHex(club.colors.primary);
    final dot = Container(
      width: 9,
      height: 9,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: colorFromHex(club.colors.secondary), width: 1.2),
      ),
    );
    final name = Flexible(
      child: Text(
        club.shortName,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: isUser ? FontWeight.w900 : FontWeight.w600,
          color: isUser ? AppColors.text : AppColors.textMuted,
        ),
      ),
    );
    final userBadge = isUser
        ? Container(
            margin: const EdgeInsets.symmetric(horizontal: 4),
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            decoration: BoxDecoration(
              color: AppColors.accent,
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              'ВЫ',
              style: TextStyle(fontSize: 7, fontWeight: FontWeight.w900, color: AppColors.onAccent, height: 1.0),
            ),
          )
        : const SizedBox.shrink();
    final children = alignEnd ? [name, userBadge, dot] : [dot, userBadge, name];
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: alignEnd ? MainAxisAlignment.end : MainAxisAlignment.start,
      children: children,
    );
  }
}

class _SideActionButton extends StatelessWidget {
  const _SideActionButton({required this.label, required this.icon, required this.onTap});

  final String label;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        height: 32,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.border),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 14, color: enabled ? AppColors.accent : AppColors.textDim),
              const SizedBox(width: 3),
              Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  color: enabled ? AppColors.text : AppColors.textDim,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SideTab extends StatelessWidget {
  const _SideTab({required this.label, required this.selected, required this.onTap, this.badge = 0});

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int badge;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(7),
        child: Container(
          height: 28,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? AppColors.accent.withValues(alpha: 0.16) : Colors.transparent,
            borderRadius: BorderRadius.circular(7),
            border: Border.all(color: selected ? AppColors.accent.withValues(alpha: 0.55) : AppColors.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: selected ? FontWeight.w900 : FontWeight.w600,
                    color: selected ? AppColors.accent : AppColors.textMuted,
                  ),
                ),
              ),
              if (badge > 0) ...[
                const SizedBox(width: 2),
                Container(
                  constraints: const BoxConstraints(minWidth: 11),
                  height: 11,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  decoration: BoxDecoration(
                    color: AppColors.warning,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    badge > 9 ? '9+' : '$badge',
                    style: TextStyle(fontSize: 6.8, fontWeight: FontWeight.w900, color: AppColors.onAccent, height: 1.0),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _TransportButton extends StatelessWidget {
  const _TransportButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.highlight = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        height: 32,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: highlight ? AppColors.accent : AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: highlight ? AppColors.accent : AppColors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: highlight ? AppColors.onAccent : AppColors.textMuted),
            const SizedBox(width: 3),
            Text(
              label,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                color: highlight ? AppColors.onAccent : AppColors.text,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SpeedChip extends StatelessWidget {
  const _SpeedChip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(7),
      child: Container(
        height: 30,
        constraints: const BoxConstraints(minWidth: 34),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 5),
        decoration: BoxDecoration(
          color: selected ? AppColors.accent.withValues(alpha: 0.18) : Colors.transparent,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: selected ? AppColors.accent.withValues(alpha: 0.6) : AppColors.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: selected ? FontWeight.w900 : FontWeight.w600,
            color: selected ? AppColors.accent : AppColors.textMuted,
          ),
        ),
      ),
    );
  }
}

class _FeedTile extends StatelessWidget {
  const _FeedTile({required this.entry});

  final FeedEntry entry;

  @override
  Widget build(BuildContext context) {
    final e = entry.event;
    Color? background;
    Color textColor = AppColors.text;
    FontWeight weight = FontWeight.w500;
    switch (e.type) {
      case BeatEventType.goal:
        background = AppColors.accent.withValues(alpha: 0.14);
        textColor = AppColors.accent;
        weight = FontWeight.w900;
        break;
      case BeatEventType.redCard:
        background = AppColors.danger.withValues(alpha: 0.14);
        textColor = AppColors.danger;
        weight = FontWeight.w800;
        break;
      case BeatEventType.yellowCard:
        textColor = AppColors.gold;
        weight = FontWeight.w700;
        break;
      case BeatEventType.substitution:
      case BeatEventType.tactical:
        background = AppColors.teal.withValues(alpha: 0.09);
        textColor = AppColors.teal;
        weight = FontWeight.w700;
        break;
      case BeatEventType.kickoff:
      case BeatEventType.halftime:
      case BeatEventType.fulltime:
        textColor = AppColors.textMuted;
        weight = FontWeight.w700;
        break;
      case BeatEventType.save:
      case BeatEventType.miss:
      case BeatEventType.block:
        weight = FontWeight.w700;
        break;
      default:
        break;
    }
    return Container(
      margin: const EdgeInsets.only(bottom: 3),
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 40,
            child: Text(
              entry.clockLabel,
              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.textDim, height: 1.35),
            ),
          ),
          Expanded(
            child: Text(
              e.text,
              style: TextStyle(fontSize: 11, height: 1.25, color: textColor, fontWeight: weight),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Вспомогательные типы экрана
// ---------------------------------------------------------------------------

T? _firstOrNull<T>(Iterable<T> items) {
  for (final item in items) {
    return item;
  }
  return null;
}

class LiveAnalysisRow {
  const LiveAnalysisRow(this.key, this.label, this.home, this.away);

  final String key;
  final String label;
  final String home;
  final String away;
}

/// Строки вкладки «Анализ» строятся только из [MatchSnapshot] и его
/// [TeamLiveMetrics] — единого источника истины движка.
List<LiveAnalysisRow> liveAnalysisRows(MatchSnapshot snap) {
  final home = snap.homeMetrics;
  final away = snap.awayMetrics;
  final totalPossession = home.possessionSeconds + away.possessionSeconds;
  final homePoss = totalPossession <= 0 ? 0 : ((home.possessionSeconds / totalPossession) * 100).round();
  final awayPoss = totalPossession <= 0 ? 0 : 100 - homePoss;
  double avgEnergy(List<MatchPlayerInfo> players) {
    final outfield = players.where((p) => p.slot != 'GK').toList();
    if (outfield.isEmpty) return 0;
    return outfield.fold<double>(0, (s, p) => s + p.energy) / outfield.length;
  }

  return [
    LiveAnalysisRow('goals', 'Голы', '${home.goals}', '${away.goals}'),
    LiveAnalysisRow('xg', 'xG', formatMetricNumber(home.xg), formatMetricNumber(away.xg)),
    LiveAnalysisRow('shots', 'Удары', '${home.shots}', '${away.shots}'),
    LiveAnalysisRow('on_target', 'В створ', '${home.shotsOnTarget}', '${away.shotsOnTarget}'),
    LiveAnalysisRow('possession', 'Владение', '$homePoss%', '$awayPoss%'),
    LiveAnalysisRow('entries_left', 'Входы в финальную треть: левый',
        '${home.corridorEntries(0)}', '${away.corridorEntries(0)}'),
    LiveAnalysisRow('entries_center', 'Входы в финальную треть: центр',
        '${home.corridorEntries(1)}', '${away.corridorEntries(1)}'),
    LiveAnalysisRow('entries_right', 'Входы в финальную треть: правый',
        '${home.corridorEntries(2)}', '${away.corridorEntries(2)}'),
    LiveAnalysisRow('turnovers', 'Потери в своей трети', '${home.turnoversOwnThird}', '${away.turnoversOwnThird}'),
    LiveAnalysisRow('fouls', 'Фолы', '${home.fouls}', '${away.fouls}'),
    LiveAnalysisRow('yellow', 'Жёлтые', '${home.yellowCards}', '${away.yellowCards}'),
    LiveAnalysisRow('red', 'Красные', '${home.redCards}', '${away.redCards}'),
    LiveAnalysisRow('corners', 'Угловые', '${home.corners}', '${away.corners}'),
    LiveAnalysisRow('energy', 'Запас сил', '${avgEnergy(snap.homePlayers).round()}%', '${avgEnergy(snap.awayPlayers).round()}%'),
  ];
}

// ---------------------------------------------------------------------------
// Диалог тактики по ходу матча
// ---------------------------------------------------------------------------

class InMatchTacticsDialog extends StatefulWidget {
  const InMatchTacticsDialog({
    super.key,
    required this.initial,
    required this.club,
    required this.data,
    required this.career,
    required this.userIsHome,
  });

  final MatchSnapshot initial;
  final Club club;
  final GameData data;
  final CareerState career;
  final bool userIsHome;

  @override
  State<InMatchTacticsDialog> createState() => _InMatchTacticsDialogState();
}

class _InMatchTacticsDialogState extends State<InMatchTacticsDialog> {
  late String _formation;
  late String _mentality;
  late int _pressing;
  late int _tempo;
  late int _width;
  late int _passingStyle;
  late int _defensiveLine;
  late String _attackFocus;
  bool _showArrows = true;
  bool _showLinks = true;
  String? _comparisonKey;
  TacticalComparison? _comparisonResult;

  String _planSignature(TacticalPlan plan) {
    final duties = plan.playerDuties.entries.map((entry) => '${entry.key}=${entry.value.key}').toList()..sort();
    return '${plan.formation}|${plan.mentality}|${plan.pressing}|${plan.tempo}|${plan.width}|'
        '${plan.passingStyle}|${plan.defensiveLine}|${plan.attackFocus}|${duties.join(';')}';
  }

  List<MatchPlayerInfo> get _userPlayers =>
      widget.userIsHome ? widget.initial.homePlayers : widget.initial.awayPlayers;

  @override
  void initState() {
    super.initState();
    final s = widget.initial;
    _formation = formationSlots.containsKey(s.userFormation) ? s.userFormation : '4-3-3';
    _mentality = mentalityKeys.contains(s.userMentality) ? s.userMentality : 'balanced';
    _pressing = s.userPressing.clamp(0, 2);
    _tempo = s.userTempo.clamp(0, 2);
    _width = s.userWidth.clamp(0, 2);
    _passingStyle = s.userPassingStyle.clamp(0, 2);
    _defensiveLine = s.userDefensiveLine.clamp(0, 2);
    _attackFocus = attackFocusKeys.contains(s.userAttackFocus) ? s.userAttackFocus : 'balanced';
  }

  TacticalPlan _basePlan() {
    final s = widget.initial;
    return _plan(
      formation: formationSlots.containsKey(s.userFormation) ? s.userFormation : '4-3-3',
      mentality: mentalityKeys.contains(s.userMentality) ? s.userMentality : 'balanced',
      pressing: s.userPressing.clamp(0, 2),
      tempo: s.userTempo.clamp(0, 2),
      width: s.userWidth.clamp(0, 2),
      passingStyle: s.userPassingStyle.clamp(0, 2),
      defensiveLine: s.userDefensiveLine.clamp(0, 2),
      attackFocus: attackFocusKeys.contains(s.userAttackFocus) ? s.userAttackFocus : 'balanced',
    );
  }

  TacticalPlan _candidatePlan() => _plan(
        formation: _formation,
        mentality: _mentality,
        pressing: _pressing,
        tempo: _tempo,
        width: _width,
        passingStyle: _passingStyle,
        defensiveLine: _defensiveLine,
        attackFocus: _attackFocus,
      );

  TacticalPlan _plan({
    required String formation,
    required String mentality,
    required int pressing,
    required int tempo,
    required int width,
    required int passingStyle,
    required int defensiveLine,
    required String attackFocus,
  }) {
    return TacticalPlan(
      formation: formation,
      mentality: mentality,
      pressing: pressing,
      tempo: tempo,
      width: width,
      passingStyle: passingStyle,
      defensiveLine: defensiveLine,
      attackFocus: attackFocus,
      playerDuties: {for (final p in _userPlayers) p.playerId: p.duty},
    );
  }

  List<String?> _lineupFor(String formation) {
    final players = [..._userPlayers]..sort((a, b) => a.slotIndex.compareTo(b.slotIndex));
    final lineup = List<String?>.filled(11, null);
    for (var i = 0; i < players.length && i < 11; i++) {
      lineup[i] = players[i].playerId;
    }
    return lineup;
  }

  TacticalBoardData _boardFor(TacticalPlan plan) {
    final players = _userPlayers;
    return TacticalBoardData.buildFromLineup(
      data: widget.data,
      state: widget.career,
      plan: plan,
      lineup: _lineupFor(plan.formation),
      energyOverride: {for (final p in players) p.playerId: (p.energy / 100.0).clamp(0.0, 1.0)},
      yellowOverride: {for (final p in players) p.playerId: p.yellowCards},
    );
  }

  @override
  Widget build(BuildContext context) {
    final height = math.min(MediaQuery.sizeOf(context).height * 0.92, 560.0);
    final width = math.min(MediaQuery.sizeOf(context).width - 20, 920.0);
    final basePlan = _basePlan();
    final candidatePlan = _candidatePlan();
    final board = _boardFor(candidatePlan);
    final comparisonKey = '${widget.career.season}|${widget.career.isoDateValue}|'
        '${widget.career.results.length}|${_planSignature(basePlan)}|${_planSignature(candidatePlan)}';
    if (_comparisonResult == null || _comparisonKey != comparisonKey) {
      _comparisonResult = TacticalComparison.compare(
        widget.data,
        widget.career,
        base: basePlan,
        candidate: candidatePlan,
      );
      _comparisonKey = comparisonKey;
    }
    final comparison = _comparisonResult!;
    final verdictColor = comparison.improves
        ? AppColors.teal
        : (comparison.worsens ? AppColors.danger : AppColors.warning);
    return Dialog(
      backgroundColor: AppColors.surface,
      insetPadding: const EdgeInsets.all(8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: AppColors.border),
      ),
      child: SizedBox(
        width: width,
        height: height,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.tune_rounded, size: 16, color: AppColors.accent),
                  const SizedBox(width: 6),
                  const Expanded(
                    child: Text('Тактика на матч', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900)),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      '${widget.club.shortName} · ${comparison.baseLabel}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.right,
                      style: TextStyle(fontSize: 9.5, color: AppColors.textMuted, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      flex: 5,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(
                            height: 22,
                            child: Row(
                              children: [
                                Text(
                                  'АТАКА ↑',
                                  style: TextStyle(
                                    fontSize: 8,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 0.4,
                                    color: AppColors.accent,
                                  ),
                                ),
                                const Spacer(),
                                _layerToggle('Стрелки', _showArrows, () => setState(() => _showArrows = !_showArrows)),
                                const SizedBox(width: 4),
                                _layerToggle('Связи', _showLinks, () => setState(() => _showLinks = !_showLinks)),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    'Сыгранность ${(board.averageCohesion * 100).round()}%',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 8.2, fontWeight: FontWeight.w800, color: AppColors.teal),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 2),
                          Expanded(
                            child: TacticalBoardPitch(
                              data: board,
                              showArrows: _showArrows,
                              showLinks: _showLinks,
                              showEmptySlots: false,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 6,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ExplainCard(
                            title: comparison.improves
                                ? 'Модель: новое лучше'
                                : (comparison.worsens ? 'Модель: новое хуже' : 'Модель: без заметной разницы'),
                            icon: Icons.compare_arrows_rounded,
                            color: verdictColor,
                            evidence: [
                              'xG: ${formatMetricNumber(comparison.baseXg)} → ${formatMetricNumber(comparison.candidateXg)} '
                                  '(${comparison.deltaXg >= 0 ? '+' : ''}${formatMetricNumber(comparison.deltaXg)})',
                              'xG соперника: ${formatMetricNumber(comparison.baseOpponentXg)} → '
                                  '${formatMetricNumber(comparison.candidateOpponentXg)}',
                              'Владение: ${(comparison.basePossession * 100).round()}% → '
                                  '${(comparison.candidatePossession * 100).round()}% · победа: '
                                  '${(comparison.baseWinProbability * 100).round()}% → '
                                  '${(comparison.candidateWinProbability * 100).round()}%',
                              for (final warning in comparison.warnings.take(2)) warning,
                            ],
                          ),
                          const SizedBox(height: 4),
                          Expanded(
                            child: SingleChildScrollView(
                              padding: EdgeInsets.zero,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _group('СХЕМА', [
                                    for (final f in formationNames)
                                      _chip(f, _formation == f, () => setState(() => _formation = f)),
                                  ]),
                                  _group('МЕНТАЛЬНОСТЬ', [
                                    for (final key in mentalityKeys)
                                      _chip(mentalityLabelsRu[key] ?? key, _mentality == key, () => setState(() => _mentality = key)),
                                  ]),
                                  _group('ЛИНИЯ ОБОРОНЫ', [
                                    for (var i = 0; i < defensiveLineLabelsRu.length; i++)
                                      _chip(defensiveLineLabelsRu[i], _defensiveLine == i, () => setState(() => _defensiveLine = i)),
                                  ]),
                                  _group('АКЦЕНТ АТАКИ', [
                                    for (final key in attackFocusKeys)
                                      _chip(attackFocusLabelsRu[key] ?? key, _attackFocus == key, () => setState(() => _attackFocus = key)),
                                  ]),
                                  _group('ПРЕССИНГ', [
                                    for (var i = 0; i < pressingLabelsRu.length; i++)
                                      _chip(pressingLabelsRu[i], _pressing == i, () => setState(() => _pressing = i)),
                                  ]),
                                  _group('ТЕМП', [
                                    for (var i = 0; i < tempoLabelsRu.length; i++)
                                      _chip(tempoLabelsRu[i], _tempo == i, () => setState(() => _tempo = i)),
                                  ]),
                                  _group('ШИРИНА', [
                                    for (var i = 0; i < widthLabelsRu.length; i++)
                                      _chip(widthLabelsRu[i], _width == i, () => setState(() => _width = i)),
                                  ]),
                                  _group('СТИЛЬ ПАСА', [
                                    for (var i = 0; i < passingStyleLabelsRu.length; i++)
                                      _chip(passingStyleLabelsRu[i], _passingStyle == i, () => setState(() => _passingStyle = i)),
                                  ]),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Изменения вступят в силу с ближайшего возобновления.',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 8.5, color: AppColors.textDim, height: 1.2),
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      minimumSize: const Size(0, 32),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text('Отмена', style: TextStyle(fontSize: 11)),
                  ),
                  const SizedBox(width: 4),
                  FilledButton(
                    key: const ValueKey('apply-tactics'),
                    onPressed: _apply,
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      minimumSize: const Size(0, 32),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text('Применить', style: TextStyle(fontSize: 11.5)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _layerToggle(String label, bool active, VoidCallback onTap) {
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
        decoration: BoxDecoration(
          color: active ? AppColors.accent.withValues(alpha: 0.16) : AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: active ? AppColors.accent.withValues(alpha: 0.55) : AppColors.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 8.2,
            fontWeight: active ? FontWeight.w800 : FontWeight.w600,
            color: active ? AppColors.accent : AppColors.textMuted,
          ),
        ),
      ),
    );
  }

  Widget _group(String title, List<Widget> chips) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(fontSize: 8.1, fontWeight: FontWeight.w800, letterSpacing: 0.6, color: AppColors.textMuted),
          ),
          const SizedBox(height: 3),
          Wrap(spacing: 4, runSpacing: 4, children: chips),
        ],
      ),
    );
  }

  Widget _chip(String label, bool selected, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(7),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: selected ? AppColors.accent.withValues(alpha: 0.16) : AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: selected ? AppColors.accent.withValues(alpha: 0.7) : AppColors.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
            color: selected ? AppColors.accent : AppColors.text,
          ),
        ),
      ),
    );
  }

  void _apply() {
    final base = _basePlan();
    final orders = CoachOrders(
      formation: _formation != base.formation ? _formation : null,
      mentality: _mentality != base.mentality ? _mentality : null,
      pressing: _pressing != base.pressing ? _pressing : null,
      tempo: _tempo != base.tempo ? _tempo : null,
      width: _width != base.width ? _width : null,
      passingStyle: _passingStyle != base.passingStyle ? _passingStyle : null,
      defensiveLine: _defensiveLine != base.defensiveLine ? _defensiveLine : null,
      attackFocus: _attackFocus != base.attackFocus ? _attackFocus : null,
    );
    Navigator.of(context).pop(orders.isEmpty ? null : orders);
  }
}

// ---------------------------------------------------------------------------
// Диалог замены
// ---------------------------------------------------------------------------

class InMatchSubstitutionDialog extends StatefulWidget {
  const InMatchSubstitutionDialog({
    super.key,
    required this.initial,
    required this.userIsHome,
    required this.club,
  });

  final MatchSnapshot initial;
  final bool userIsHome;
  final Club club;

  @override
  State<InMatchSubstitutionDialog> createState() => _InMatchSubstitutionDialogState();
}

class _InMatchSubstitutionDialogState extends State<InMatchSubstitutionDialog> {
  String? _outId;
  String? _inId;

  @override
  Widget build(BuildContext context) {
    final s = widget.initial;
    final onPitch = widget.userIsHome ? s.homePlayers : s.awayPlayers;
    final bench = widget.userIsHome ? s.homeBench : s.awayBench;
    final remaining = s.userSubsRemaining;
    final out = _outId == null ? null : _firstOrNull(onPitch.where((p) => p.playerId == _outId));
    final incoming = _inId == null ? null : _firstOrNull(bench.where((p) => p.playerId == _inId));
    final height = math.min(MediaQuery.sizeOf(context).height * 0.88, 330.0);
    final width = math.min(MediaQuery.sizeOf(context).width - 24, 580.0);

    return Dialog(
      backgroundColor: AppColors.surface,
      insetPadding: const EdgeInsets.all(10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: AppColors.border),
      ),
      child: SizedBox(
        width: width,
        height: height,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.swap_horiz_rounded, size: 16, color: AppColors.accent),
                  const SizedBox(width: 6),
                  const Expanded(
                    child: Text('Замена', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900)),
                  ),
                  Text(
                    'Осталось замен: $remaining · ${widget.club.shortName}',
                    style: TextStyle(fontSize: 9.5, color: AppColors.textMuted, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              if (remaining <= 0 || bench.isEmpty)
                Expanded(
                  child: Center(
                    child: Text(
                      'Замены недоступны: лимит исчерпан или скамейка пуста.',
                      style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                    ),
                  ),
                )
              else
                Expanded(
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'НА ПОЛЕ — КОГО ЗАМЕНИТЬ',
                              style: TextStyle(fontSize: 8, fontWeight: FontWeight.w800, letterSpacing: 0.4, color: AppColors.textMuted),
                            ),
                            const SizedBox(height: 3),
                            Expanded(
                              child: ListView.builder(
                                padding: EdgeInsets.zero,
                                itemCount: onPitch.length,
                                itemBuilder: (context, index) {
                                  final p = onPitch[index];
                                  final selected = _outId == p.playerId;
                                  return _playerRow(
                                    key: ValueKey('half-out-${p.playerId}'),
                                    title: p.shortName,
                                    subtitle: '${positionLabel(p.slot)} · силы ${p.energy.round()}%${p.yellowCards > 0 ? ' · ЖК' : ''}',
                                    selected: selected,
                                    onTap: () => setState(() {
                                      _outId = selected ? null : p.playerId;
                                      if (_outId == p.playerId && _inId != null) {
                                        // оставляем выбранного на скамейке
                                      }
                                    }),
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'СКАМЕЙКА — КТО ВЫЙДЕТ',
                              style: TextStyle(fontSize: 8, fontWeight: FontWeight.w800, letterSpacing: 0.4, color: AppColors.textMuted),
                            ),
                            const SizedBox(height: 3),
                            Expanded(
                              child: ListView.builder(
                                padding: EdgeInsets.zero,
                                itemCount: bench.length,
                                itemBuilder: (context, index) {
                                  final p = bench[index];
                                  final selected = _inId == p.playerId;
                                  return _playerRow(
                                    key: ValueKey('half-in-${p.playerId}'),
                                    title: p.shortName,
                                    subtitle: positionLabel(p.primaryPosition),
                                    selected: selected,
                                    onTap: () => setState(() => _inId = selected ? null : p.playerId),
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      out == null
                          ? 'Выберите игрока на поле и игрока со скамейки.'
                          : incoming == null
                              ? '${out.shortName} уступит место…'
                              : '${out.shortName} → ${incoming.shortName}. Замена вступит в силу при возобновлении.',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 9, color: AppColors.textMuted, height: 1.2),
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      minimumSize: const Size(0, 32),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text('Отмена', style: TextStyle(fontSize: 11)),
                  ),
                  const SizedBox(width: 4),
                  FilledButton(
                    key: const ValueKey('confirm-substitution'),
                    onPressed: out != null && incoming != null && remaining > 0
                        ? () => Navigator.of(context).pop(CoachOrders(substitutions: [
                              MatchSubstitution(outPlayerId: out.playerId, inPlayerId: incoming.playerId),
                            ]))
                        : null,
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      minimumSize: const Size(0, 32),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text('Сделать замену', style: TextStyle(fontSize: 11.5)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _playerRow({
    required Key key,
    required String title,
    required String subtitle,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      key: key,
      onTap: onTap,
      borderRadius: BorderRadius.circular(7),
      child: Container(
        margin: const EdgeInsets.only(bottom: 3),
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
        decoration: BoxDecoration(
          color: selected ? AppColors.accent.withValues(alpha: 0.16) : AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: selected ? AppColors.accent.withValues(alpha: 0.7) : AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: selected ? AppColors.accent : AppColors.text),
            ),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 8.5, color: AppColors.textMuted, height: 1.15),
            ),
          ],
        ),
      ),
    );
  }
}
