import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../controllers/career_controller.dart';
import '../../services/audio/audio_service.dart';
import '../../services/save/save_repository.dart';
import '../common/format.dart';
import '../match/live_match_screen.dart';
import '../match/match_report_dialog.dart';
import '../hub/hub_screen.dart';
import '../news/news_screen.dart';
import '../saves/save_slots_screen.dart';
import '../world/competition_screen.dart';
import '../world/world_screen.dart';
import 'player_contract_screen.dart';
import 'player_match_card_screen.dart';
import 'player_press_dialog.dart';
import 'player_profile_screen.dart';
import 'player_team_screen.dart';

import '../../l10n/arb_consts.dart';

/// Хаб карьеры игрока: персональная главная, матчевый поток и только
/// доступные в режиме игрока разделы.
class PlayerHubScreen extends StatefulWidget {
  const PlayerHubScreen({
    super.key,
    required this.data,
    required this.baseData,
    required this.initialCareer,
    required this.repository,
    this.autoAdvanceDelay = CareerController.defaultAutoAdvanceDelay,
  });

  final GameData data;
  final GameData baseData;
  final CareerState initialCareer;
  final SaveRepository repository;
  final Duration autoAdvanceDelay;

  @override
  State<PlayerHubScreen> createState() => _PlayerHubScreenState();
}

class _PlayerHubScreenState extends State<PlayerHubScreen> with WidgetsBindingObserver {
  late final CareerController _controller;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AudioService.instance.playMusic('menu');
    _controller = CareerController(
      data: widget.data,
      initialState: widget.initialCareer,
      repository: widget.repository,
      autoAdvanceDelay: widget.autoAdvanceDelay,
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      _controller.pauseAutoAdvance();
      if (state == AppLifecycleState.paused ||
          state == AppLifecycleState.hidden ||
          state == AppLifecycleState.detached) {
        _controller.commitExternalChange();
      }
    }
  }

  void _pauseAuto() {
    if (_controller.autoRunning) _controller.pauseAutoAdvance();
  }

  Future<void> _returnToMainMenu() async {
    await _controller.commitExternalChange();
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  Future<void> _confirmExit() async {
    _pauseAuto();
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        key: const ValueKey('hub-exit-dialog'),
        backgroundColor: AppColors.surface,
        title: const Text(
          ArbStrings.hubExitTitle,
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
        ),
        content: Text(
          ArbStrings.hubExitBody,
          style: TextStyle(fontSize: 12.5, color: AppColors.textMuted),
        ),
        actions: [
          TextButton(
            key: const ValueKey('hub-exit-cancel'),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text(ArbStrings.cancel),
          ),
          FilledButton(
            key: const ValueKey('hub-exit-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text(ArbStrings.hubExitConfirm),
          ),
        ],
      ),
    );
    if (leave == true && mounted) await _returnToMainMenu();
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _showReport(MatchReport report) async {
    _pauseAuto();
    await showMatchReportDialog(
      context,
      data: _controller.data,
      report: report,
      userClubId: _controller.state.clubId,
      attendance: MatchdayEngine.attendanceFor(
        data: _controller.data,
        state: _controller.state,
        homeClubId: report.homeClubId,
        fixtureId: report.fixtureId,
      ),
    );
  }

  Future<void> _simulateNext() async {
    _pauseAuto();
    if (_controller.busy || _controller.autoRunning) return;
    final report = await _controller.simulateNextMatch();
    if (!mounted) return;
    if (report == null) {
      _snack(_controller.error ?? ArbStrings.ui_21);
      return;
    }
    setState(() {});
    await _showReport(report);
    if (!mounted) return;
    await _maybeOfferPlayerPress(report.fixtureId, autoOnly: true);
    if (mounted) setState(() {});
  }

  Future<void> _openLastPlayerPress() async {
    final last = _controller.state.playerCareer?.lastMatch;
    if (last == null) return;
    _pauseAuto();
    final conference = PlayerPressEngine.buildConference(
      _controller.data,
      _controller.state,
      last.fixtureId,
    );
    if (conference == null) return;
    await showPlayerPressConferenceDialog(
      context,
      data: _controller.data,
      career: _controller.state,
      conference: conference,
    );
    if (!mounted) return;
    await _controller.commitExternalChange();
    if (mounted) setState(() {});
  }

  Future<void> _maybeOfferPlayerPress(String fixtureId, {required bool autoOnly}) async {
    if (!PlayerPressEngine.canInterview(_controller.state, fixtureId)) return;
    if (autoOnly && !PlayerPressEngine.autoOffer(_controller.state, fixtureId)) return;
    _pauseAuto();
    final conference = PlayerPressEngine.buildConference(
      _controller.data,
      _controller.state,
      fixtureId,
    );
    if (conference == null) return;
    await showPlayerPressConferenceDialog(
      context,
      data: _controller.data,
      career: _controller.state,
      conference: conference,
    );
    if (!mounted) return;
    await _controller.commitExternalChange();
  }

  Future<void> _playNext() async {
    _pauseAuto();
    if (_controller.busy) return;
    var fixture = _controller.nextFixture;
    if (fixture == null) {
      _snack(ArbStrings.playerMatchSeasonOver);
      return;
    }
    final today = isoDate(_controller.state.date);
    if (fixture.date.compareTo(today) > 0) {
      final current = _controller.state.date;
      final tomorrow = isoDate(DateTime(current.year, current.month, current.day).add(const Duration(days: 1)));
      if (fixture.date == tomorrow) {
        final prepared = await _controller.prepareMatchDay();
        if (!mounted) return;
        if (prepared == null) {
          _snack(_controller.error ?? ArbStrings.ui_21);
          return;
        }
        if (prepared.seasonFinished) {
          _snack(ArbStrings.playerMatchSeasonOver);
          return;
        }
        fixture = _controller.nextFixture;
      } else {
        _controller.startAutoAdvance();
        return;
      }
    }
    if (fixture == null) return;
    final matchFixture = fixture;
    final plan = PlayerCareerEngine.coachPlan(_controller.data, _controller.state, matchFixture);
    final ps = _controller.state.players[_controller.state.careerPlayerId ?? ''];
    if (plan.decision == PlayerCoachDecision.outOfSquad || ps == null || !ps.isAvailable) {
      _snack(ArbStrings.playerMatchOutOfSquad);
      await _controller.commitExternalChange();
      await _simulateNext();
      return;
    }
    final action = await Navigator.of(context).push<PlayerMatchCardAction>(
      MaterialPageRoute<PlayerMatchCardAction>(
        builder: (_) => PlayerMatchCardScreen(
          data: _controller.data,
          career: _controller.state,
          fixture: matchFixture,
          coachPlan: plan,
        ),
      ),
    );
    if (!mounted || action == null) return;
    if (action == PlayerMatchCardAction.simulate) {
      await _simulateNext();
      return;
    }
    final outcome = await showLiveMatchScreen(
      context,
      data: _controller.data,
      career: _controller.state,
      fixture: matchFixture,
      userPlan: plan.plan,
    );
    if (!mounted || outcome == null) return;
    final report = await _controller.completeLiveMatch(outcome.report);
    if (!mounted) return;
    if (report == null) {
      _snack(_controller.error ?? ArbStrings.ui_21);
      return;
    }
    await _controller.commitExternalChange();
    if (!mounted) return;
    setState(() {});
    await _showReport(report);
    if (!mounted) return;
    await _maybeOfferPlayerPress(report.fixtureId, autoOnly: true);
    if (mounted) setState(() {});
  }

  Future<void> _openProfile() async {
    _pauseAuto();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PlayerProfileScreen(
          data: _controller.data,
          career: _controller.state,
          onChanged: _controller.commitExternalChange,
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _openTeam() async {
    _pauseAuto();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PlayerTeamScreen(data: _controller.data, career: _controller.state),
      ),
    );
  }

  Future<void> _openContract() async {
    _pauseAuto();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PlayerContractScreen(
          data: _controller.data,
          career: _controller.state,
          onChanged: _controller.commitExternalChange,
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _waitForOffers() async {
    _pauseAuto();
    if (_controller.busy) return;
    final pc = _controller.state.playerCareer;
    if (pc == null) return;
    for (var i = 0; i < 20 && pc.offers.isEmpty; i++) {
      final summary = await _controller.advanceDay();
      if (summary == null) break;
      if (pc.offers.isNotEmpty) break;
    }
    await _controller.commitExternalChange();
    if (mounted) setState(() {});
  }

  Future<void> _openWorld() async {
    _pauseAuto();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => WorldScreen(
          data: _controller.data,
          career: _controller.state,
          onChanged: _controller.commitExternalChange,
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _openCompetition() async {
    _pauseAuto();
    final club = _controller.club;
    if (club == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CompetitionScreen(
          data: _controller.data,
          career: _controller.state,
          competitionId: club.leagueId,
        ),
      ),
    );
  }

  Future<void> _openNews() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => NewsScreen(controller: _controller)),
    );
  }

  Future<void> _openSaves() async {
    _pauseAuto();
    final loaded = await Navigator.of(context).push<CareerState>(
      MaterialPageRoute<CareerState>(
        builder: (_) => SaveSlotsScreen(
          repository: widget.repository,
          mode: SaveSlotsMode.save,
          currentState: _controller.state,
        ),
      ),
    );
    if (!mounted || loaded == null) return;
    final freshData = widget.baseData.cloneForCareer();
    SeasonEngine.applyLoadedState(freshData, loaded);
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => loaded.mode == CareerMode.player
            ? PlayerHubScreen(
                data: freshData,
                baseData: widget.baseData,
                initialCareer: loaded,
                repository: widget.repository,
              )
            : HubScreen(
                data: freshData,
                baseData: widget.baseData,
                initialCareer: loaded,
                repository: widget.repository,
              ),
      ),
    );
  }

  Future<void> _onFinishSeason() async {
    _pauseAuto();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text(ArbStrings.ui_209, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        content: Text(ArbStrings.ui_210, style: TextStyle(fontSize: 12.5, color: AppColors.textMuted)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text(ArbStrings.cancel)),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text(ArbStrings.continueGame)),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final result = await _controller.finishSeason();
    if (!mounted) return;
    if (result == null) {
      _snack(_controller.error ?? ArbStrings.ui_21);
      return;
    }
    setState(() {});
    _snack(ArbStrings.ui_208);
  }

  Future<void> _onStartNextSeason() async {
    _pauseAuto();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text(ArbStrings.ui_209, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        content: Text(ArbStrings.ui_210, style: TextStyle(fontSize: 12.5, color: AppColors.textMuted)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text(ArbStrings.cancel)),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text(ArbStrings.continueGame)),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final result = await _controller.startNextSeason();
    if (!mounted) return;
    if (result == null) {
      _snack(_controller.error ?? ArbStrings.ui_21);
      return;
    }
    if (!result.success) {
      _snack(result.message);
      return;
    }
    setState(() {});
  }

  Future<void> _endCareer() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text(ArbStrings.playerCareerEnd, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        content: Text(ArbStrings.playerCareerEndConfirm, style: TextStyle(fontSize: 12.5, color: AppColors.textMuted)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text(ArbStrings.cancel)),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text(ArbStrings.playerCareerEnd)),
        ],
      ),
    );
    if (ok != true) return;
    final pc = _controller.state.playerCareer;
    if (pc != null) {
      pc.careerEnded = true;
      pc.careerEndReason = ArbStrings.playerCareerEndReasonRetired;
    }
    _controller.state.careerOver = true;
    _controller.state.careerOverReason = ArbStrings.playerCareerEndReasonRetired;
    await _controller.commitExternalChange();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final state = _controller.state;
        final data = _controller.data;
        final policy = CareerModePolicy.of(state);
        final pc = state.playerCareer;
        final playerId = pc?.playerId ?? '';
        final player = data.playerById(playerId);
        final ps = state.players[playerId];
        final club = data.clubById(state.clubId);
        final next = _controller.nextFixture;
        final lastLog = pc?.lastMatch;
        if (state.careerOver) {
          return _buildCareerEnded(context, state, pc);
        }
        return Scaffold(
          key: const ValueKey('player-hub-screen'),
          backgroundColor: AppColors.bg,
          body: SafeArea(
            child: Column(
              children: [
                _buildHeader(context, state, club),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 20),
                    children: [
                      _buildPlayerCard(player, ps, pc, club),
                      const SizedBox(height: 10),
                      if (state.clubId.isEmpty)
                        _buildFreeAgentCard(state, pc)
                      else ...[
                        _buildNextMatchCard(state, data, next, pc),
                        const SizedBox(height: 10),
                      ],
                      _buildLastMatch(lastLog, data),
                      const SizedBox(height: 10),
                      _buildSeasonStats(ps),
                      const SizedBox(height: 10),
                      if (pc != null && ps != null && state.clubId.isNotEmpty) ...[
                        _buildContractCard(pc, ps),
                        const SizedBox(height: 10),
                      ],
                      if (_playerPressAvailable(state)) ...[
                        _buildPressCard(),
                        const SizedBox(height: 10),
                      ],
                      if (player != null && player.age >= 38 && state.clubId.isNotEmpty) ...[
                        _card(
                          key: const ValueKey('player-career-age-offer'),
                          child: Text(
                            ArbStrings.playerCareerAgeOffer,
                            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                      if (state.clubId.isEmpty)
                        _buildFreeAgentActions()
                      else
                        _buildActions(state, next),
                      const SizedBox(height: 10),
                      if (policy.canOpenPlayerProfile) _buildQuickLinks(),
                      const SizedBox(height: 10),
                      _buildNews(state),
                      const SizedBox(height: 10),
                      if (player == null || player.age >= 30 || state.clubId.isEmpty)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            key: const ValueKey('player-career-end'),
                            onPressed: (_controller.busy || _controller.autoRunning) ? null : _endCareer,
                            icon: const Icon(Icons.flag_outlined, size: 16),
                            label: const Text(ArbStrings.playerCareerEnd),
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
    );
  }

  Widget _buildHeader(BuildContext context, CareerState state, Club? club) {
    return Container(
      height: 46,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          IconButton(
            key: const ValueKey('hub-exit-back'),
            onPressed: _confirmExit,
            tooltip: ArbStrings.back,
            icon: const Icon(Icons.arrow_back_rounded, size: 20),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '${ArbStrings.playerModePlayerTitle} · ${club?.name ?? ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900),
                ),
                Text(
                  '${state.season} · ${formatDateRu(isoDate(state.date))}',
                  style: TextStyle(fontSize: 10, color: AppColors.textMuted),
                ),
              ],
            ),
          ),
          IconButton(
            key: const ValueKey('player-hub-saves'),
            onPressed: _controller.busy ? null : _openSaves,
            tooltip: ArbStrings.ui_66,
            icon: const Icon(Icons.save_outlined, size: 20),
          ),
          IconButton(
            key: const ValueKey('player-hub-news'),
            onPressed: _openNews,
            tooltip: ArbStrings.playerHubNews,
            icon: const Icon(Icons.newspaper_rounded, size: 20),
          ),
        ],
      ),
    );
  }

  Widget _card({Key? key, required Widget child, EdgeInsets? padding}) {
    return Container(
      key: key,
      width: double.infinity,
      padding: padding ?? const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: child,
    );
  }

  Widget _buildPlayerCard(Player? player, PlayerState? ps, PlayerCareerState? pc, Club? club) {
    if (player == null || ps == null || pc == null) {
      return _card(child: const Text(ArbStrings.playerProfileNoHistory));
    }
    return _card(
      key: const ValueKey('player-hub-card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 52,
                height: 52,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.accent.withValues(alpha: 0.45)),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '${player.overall}',
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, height: 1.0),
                    ),
                    Text(
                      positionLabel(player.primaryPosition),
                      style: TextStyle(fontSize: 9, color: AppColors.textMuted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      player.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
                    ),
                    Text(
                      '${club?.name ?? ''} · #${player.squadNumber ?? '—'} · ${ageText(player.age)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                    ),
                  ],
                ),
              ),
              IconButton(
                key: const ValueKey('player-hub-profile'),
                onPressed: _openProfile,
                tooltip: ArbStrings.playerHubProfile,
                icon: const Icon(Icons.person_rounded, size: 21),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: _metric(ArbStrings.playerHubForm, ps.form.toStringAsFixed(2))),
              const SizedBox(width: 8),
              Expanded(child: _metric(ArbStrings.playerProfileFans, '${pc.fanAffinity}')),
              const SizedBox(width: 8),
              Expanded(child: _metric(ArbStrings.playerProfileMedia, '${pc.mediaReputation}')),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: (ps.fitness / 100).clamp(0.0, 1.0),
                    minHeight: 6,
                    backgroundColor: AppColors.surfaceHigh,
                    color: ps.fitness >= 70 ? AppColors.accent : AppColors.warning,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${ArbStrings.playerProfileTrust}: ${pc.coachTrust}',
                style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _metric(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 9.5, color: AppColors.textMuted)),
          Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900)),
        ],
      ),
    );
  }

  Widget _buildNextMatchCard(CareerState state, GameData data, Fixture? next, PlayerCareerState? pc) {
    if (next == null) {
      return _card(
        child: Text(ArbStrings.playerHubNoNextMatch, style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
      );
    }
    final home = next.homeClubId == state.clubId;
    final opponent = data.clubById(home ? next.awayClubId : next.homeClubId);
    final decision = pc != null && pc.lastDecisionFixtureId == next.id
        ? pc.decisionFor(next.id)
        : null;
    final decisionText = switch (decision) {
      PlayerCoachDecision.starter => ArbStrings.playerHubDecisionStarter,
      PlayerCoachDecision.bench => ArbStrings.playerHubDecisionBench,
      PlayerCoachDecision.outOfSquad => ArbStrings.playerHubDecisionOut,
      _ => ArbStrings.playerHubNoDecision,
    };
    final reason = pc != null && pc.lastDecisionFixtureId == next.id ? pc.lastDecisionReason : '';
    return _card(
      key: const ValueKey('player-hub-next-match'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(ArbStrings.playerHubNextMatch, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900)),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${home ? ArbStrings.playerMatchHome : ArbStrings.playerMatchAway} · ${opponent?.name ?? ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                ),
              ),
              Text(
                formatDateRu(next.date),
                style: TextStyle(fontSize: 11, color: AppColors.textMuted),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.surfaceHigh,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${ArbStrings.playerHubCoachDecision}: $decisionText',
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                ),
                if (reason.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(reason, style: TextStyle(fontSize: 10.5, color: AppColors.textMuted)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLastMatch(PlayerMatchLog? log, GameData data) {
    if (log == null) {
      return _card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(ArbStrings.playerHubLastMatch, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900)),
            const SizedBox(height: 4),
            Text(ArbStrings.playerHubNoLastMatch, style: TextStyle(fontSize: 11.5, color: AppColors.textMuted)),
          ],
        ),
      );
    }
    final opponent = data.clubById(log.opponentClubId);
    return _card(
      key: const ValueKey('player-hub-last-match'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(ArbStrings.playerHubLastMatch, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900)),
          const SizedBox(height: 5),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${log.home ? ArbStrings.playerMatchHome : ArbStrings.playerMatchAway} · ${opponent?.name ?? ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                ),
              ),
              Text(
                '${log.homeScore}:${log.awayScore}',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${log.minutes}′ · ${ArbStrings.ui_133}: ${log.rating > 0 ? log.rating.toStringAsFixed(1) : '—'}'
            '${log.goals > 0 ? ' · ${ArbStrings.playerProfileGoals}: ${log.goals}' : ''}'
            '${log.assists > 0 ? ' · ${ArbStrings.playerProfileAssists}: ${log.assists}' : ''}'
            '${log.motm ? ' · MOTM' : ''}',
            style: TextStyle(fontSize: 11, color: AppColors.textMuted),
          ),
        ],
      ),
    );
  }

  Widget _buildSeasonStats(PlayerState? ps) {
    if (ps == null) return const SizedBox.shrink();
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(ArbStrings.playerHubSeasonStats, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: _metric(ArbStrings.playerProfileAppearances, '${ps.appearances}')),
              const SizedBox(width: 6),
              Expanded(child: _metric(ArbStrings.playerProfileGoals, '${ps.goals}')),
              const SizedBox(width: 6),
              Expanded(child: _metric(ArbStrings.playerProfileAssists, '${ps.assists}')),
              const SizedBox(width: 6),
              Expanded(
                child: _metric(
                  ArbStrings.playerProfileAverageRating,
                  ps.averageRating > 0 ? ps.averageRating.toStringAsFixed(2) : '—',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildActions(CareerState state, Fixture? next) {
    final seasonFinished = _controller.seasonFinished;
    final block = _controller.autoBlockReason;
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_controller.autoRunning) ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    ArbStrings.playerHubAutoAdvance,
                    style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                  ),
                ),
                FilledButton(
                  key: const ValueKey('auto-stop'),
                  onPressed: _controller.stopAutoAdvance,
                  child: const Text(ArbStrings.ui_335),
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          if (!seasonFinished && !state.careerOver) ...[
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    key: const ValueKey('player-hub-play'),
                    onPressed: _controller.busy || _controller.autoRunning ? null : _playNext,
                    icon: const Icon(Icons.play_arrow_rounded, size: 18),
                    label: const Text(ArbStrings.playerHubPlay),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    key: const ValueKey('player-hub-simulate'),
                    onPressed: _controller.busy || _controller.autoRunning ? null : _simulateNext,
                    icon: const Icon(Icons.fast_forward_rounded, size: 18),
                    label: const Text(ArbStrings.playerHubSimulate),
                  ),
                ),
              ],
            ),
            if (block == AutoAdvanceStopReason.matchDay && !_controller.matchPendingToday) ...[
              const SizedBox(height: 6),
              OutlinedButton(
                key: const ValueKey('player-hub-advance'),
                onPressed: _controller.busy ? null : _controller.startAutoAdvance,
                child: const Text(ArbStrings.ui_580),
              ),
            ],
          ],
          if (seasonFinished) ...[
            if (!state.careerOver)
              FilledButton(
                key: const ValueKey('player-hub-next-season'),
                onPressed: _controller.busy ? null : _onStartNextSeason,
                child: const Text(ArbStrings.playerHubStartNextSeason),
              )
            else
              FilledButton(
                key: const ValueKey('player-hub-main-menu'),
                onPressed: _returnToMainMenu,
                child: const Text(ArbStrings.ui_23),
              ),
          ] else ...[
            const SizedBox(height: 6),
            OutlinedButton(
              key: const ValueKey('player-hub-finish-season'),
              onPressed: _controller.busy ? null : _onFinishSeason,
              child: const Text(ArbStrings.playerHubEndSeason),
            ),
          ],
        ],
      ),
    );
  }

  bool _playerPressAvailable(CareerState state) {
    final last = state.playerCareer?.lastMatch;
    if (last == null) return false;
    return PlayerPressEngine.canInterview(state, last.fixtureId);
  }

  Widget _buildPressCard() {
    return _card(
      key: const ValueKey('player-hub-press-card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            ArbStrings.playerPressOfferTitle,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 3),
          Text(
            ArbStrings.playerPressOfferBody,
            style: TextStyle(fontSize: 11, color: AppColors.textMuted),
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            key: const ValueKey('player-hub-press'),
            onPressed: _openLastPlayerPress,
            icon: const Icon(Icons.mic_rounded, size: 17),
            label: const Text(ArbStrings.playerPressGiveInterview),
          ),
        ],
      ),
    );
  }

  Widget _buildContractCard(PlayerCareerState pc, PlayerState ps) {
    final offers = pc.offers.length;
    return _card(
      key: const ValueKey('player-hub-contract-card'),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ArbStrings.playerContractTitle,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 3),
                Text(
                  '${ArbStrings.playerProfileContractUntil}: ${formatDateRu(ps.contractUntil)}'
                  '${offers > 0 ? ' · ${ArbStrings.playerContractOffers}: $offers' : ''}',
                  style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          OutlinedButton(
            key: const ValueKey('player-hub-contract'),
            onPressed: _openContract,
            child: const Text(ArbStrings.playerContractTitle),
          ),
        ],
      ),
    );
  }

  Widget _buildFreeAgentCard(CareerState state, PlayerCareerState? pc) {
    return _card(
      key: const ValueKey('player-hub-free-agent'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            ArbStrings.playerContractFreeAgent,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 4),
          Text(
            pc == null
                ? ''
                : '${ArbStrings.playerContractOffers}: ${pc.offers.length}',
            style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  key: const ValueKey('player-hub-contract'),
                  onPressed: _openContract,
                  child: const Text(ArbStrings.playerContractOffers),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  key: const ValueKey('player-hub-wait-offers'),
                  onPressed: _controller.busy ? null : _waitForOffers,
                  child: const Text(ArbStrings.playerContractWait),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFreeAgentActions() {
    return _card(
      child: Text(
        ArbStrings.playerContractNoOffers,
        style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
      ),
    );
  }

  Widget _buildQuickLinks() {
    Widget link(Key key, IconData icon, String label, VoidCallback onTap) {
      return Expanded(
        child: InkWell(
          key: key,
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              children: [
                Icon(icon, size: 19, color: AppColors.accent),
                const SizedBox(height: 3),
                Text(label, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700)),
              ],
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        link(const ValueKey('player-hub-team'), Icons.groups_rounded, ArbStrings.playerHubTeam, _openTeam),
        const SizedBox(width: 6),
        link(const ValueKey('player-hub-calendar'), Icons.emoji_events_rounded, ArbStrings.playerHubCalendar, _openCompetition),
        const SizedBox(width: 6),
        link(const ValueKey('player-hub-world'), Icons.public_rounded, ArbStrings.playerHubCalendar, _openWorld),
      ],
    );
  }

  Widget _buildNews(CareerState state) {
    final feed = state.newsFeed.take(4).toList(growable: false);
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(ArbStrings.playerHubNews, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900)),
              ),
              TextButton(
                key: const ValueKey('player-hub-all-news'),
                onPressed: _openNews,
                child: const Text(ArbStrings.ui_580),
              ),
            ],
          ),
          if (feed.isEmpty)
            Text(ArbStrings.ui_579, style: TextStyle(fontSize: 11.5, color: AppColors.textMuted))
          else
            for (final article in feed)
              Padding(
                padding: const EdgeInsets.only(bottom: 5),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      article.headline,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                    ),
                    Text(
                      '${formatDateRu(article.date)} · ${article.lead}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 10, color: AppColors.textMuted),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }

  Widget _buildCareerEnded(BuildContext context, CareerState state, PlayerCareerState? pc) {
    final logs = pc?.matchLog ?? const <PlayerMatchLog>[];
    final goals = logs.fold<int>(0, (s, l) => s + l.goals);
    final assists = logs.fold<int>(0, (s, l) => s + l.assists);
    final clubs = <String>{
      for (final log in logs) log.clubId,
      if (state.clubId.isNotEmpty) state.clubId,
    };
    final seasonGoals = <String, int>{};
    final seasonApps = <String, int>{};
    for (final log in logs) {
      if (!log.played) continue;
      seasonApps[log.season] = (seasonApps[log.season] ?? 0) + 1;
      seasonGoals[log.season] = (seasonGoals[log.season] ?? 0) + log.goals + log.assists;
    }
    String? bestSeason;
    var bestScore = -1;
    for (final entry in seasonGoals.entries) {
      if (entry.value > bestScore) {
        bestScore = entry.value;
        bestSeason = entry.key;
      }
    }
    return Scaffold(
      key: const ValueKey('player-career-ended'),
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              ArbStrings.playerCareerSummary,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 6),
            Text(
              state.careerOverReason.isNotEmpty ? state.careerOverReason : ArbStrings.playerCareerEnded,
              style: TextStyle(fontSize: 12.5, color: AppColors.textMuted),
            ),
            const SizedBox(height: 14),
            _card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${ArbStrings.playerCareerClubs}: ${clubs.length}'),
                  Text('${ArbStrings.playerProfileAppearances}: ${logs.where((l) => l.played).length}'),
                  Text('${ArbStrings.playerProfileGoals}: $goals'),
                  Text('${ArbStrings.playerProfileAssists}: $assists'),
                  if (bestSeason != null)
                    Text(
                      '${ArbStrings.playerCareerBestSeason}: $bestSeason '
                      '(${seasonGoals[bestSeason]} ${ArbStrings.playerProfileGoals.toLowerCase()}/${ArbStrings.playerProfileAssists.toLowerCase()}, '
                      '${seasonApps[bestSeason]} ${ArbStrings.playerProfileAppearances.toLowerCase()})',
                    ),
                  Text('${ArbStrings.playerCareerTrophies}: ${pc?.achievements.length ?? 0}'),
                  if (pc != null)
                    Text('${ArbStrings.playerProfileAchievements}: ${pc.achievements.length}'),
                ],
              ),
            ),
            const SizedBox(height: 14),
            FilledButton(
              key: const ValueKey('player-hub-main-menu'),
              onPressed: _returnToMainMenu,
              child: const Text(ArbStrings.ui_23),
            ),
          ],
        ),
      ),
    );
  }
}
