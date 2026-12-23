import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart' hide TableRow;

import '../../app/theme.dart';
import '../../controllers/career_controller.dart';
import '../../services/audio/audio_service.dart';
import '../../services/save/save_repository.dart';
import '../common/format.dart';
import '../common/widgets.dart';
import '../match/live_match_screen.dart';
import '../match/match_report_dialog.dart';
import '../hub/hub_screen.dart';
import '../news/news_screen.dart';
import '../saves/save_slots_screen.dart';
import '../world/club_screen.dart';
import '../world/competition_screen.dart';
import '../world/world_screen.dart';
import 'player_contract_screen.dart';
import 'player_press_dialog.dart';
import 'player_profile_screen.dart';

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
      // Одна кнопка «Играть» доводит до дня матча. В режиме игрока
      // тренерские входящие не блокируют этот путь.
      final prepared = await _controller.advanceToPlayerMatchDay();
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
      if (fixture == null) {
        _snack(ArbStrings.playerMatchSeasonOver);
        return;
      }
    }
    final matchFixture = fixture;
    final plan = PlayerCareerEngine.coachPlan(
      _controller.data,
      _controller.state,
      matchFixture,
    );
    if (!mounted) return;
    setState(() {});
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
    final club = _controller.club;
    if (club == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CompetitionScreen(
          data: _controller.data,
          career: _controller.state,
          competitionId: club.leagueId,
          onChanged: _controller.commitExternalChange,
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _openClub(String clubId, {String? initialTab}) async {
    _pauseAuto();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ClubScreen(
          data: _controller.data,
          career: _controller.state,
          clubId: clubId,
          initialTab: initialTab,
          onChanged: _controller.commitExternalChange,
        ),
      ),
    );
    if (mounted) setState(() {});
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

  Future<void> _openCompetition({int initialTab = 0}) async {
    _pauseAuto();
    final club = _controller.club;
    if (club == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CompetitionScreen(
          data: _controller.data,
          career: _controller.state,
          competitionId: club.leagueId,
          initialTab: initialTab,
          onChanged: _controller.commitExternalChange,
        ),
      ),
    );
    if (mounted) setState(() {});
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
        final phone = usePhoneLayout(context);
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, result) {
            if (!didPop) _confirmExit();
          },
          child: Scaffold(
            key: const ValueKey('player-hub-screen'),
            backgroundColor: AppColors.bg,
            body: SafeArea(
              child: Stack(
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      phone ? 8 : 12,
                      phone ? 4 : 8,
                      phone ? 8 : 12,
                      phone ? 5 : 10,
                    ),
                    child: Column(
                      children: [
                        _buildHeader(context, state, club, player),
                        SizedBox(height: phone ? 5 : 8),
                        Expanded(
                          child: AdaptiveRow(
                            breakpoint: 760,
                            spacing: phone ? 6 : 10,
                            children: [
                              Expanded(
                                flex: 5,
                                child: _buildOverviewPanel(
                                  context,
                                  state,
                                  data,
                                  player,
                                  ps,
                                  pc,
                                  club,
                                  next,
                                  lastLog,
                                ),
                              ),
                              SizedBox(width: phone ? 6 : 10),
                              Expanded(
                                flex: 6,
                                child: _buildStandingsPanel(
                                  context,
                                  state,
                                  data,
                                  club,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_controller.busy && !_controller.autoRunning)
                    Positioned.fill(
                      child: AbsorbPointer(
                        child: ColoredBox(
                          color: const Color(0x99000000),
                          child: Center(
                            child: Container(
                              padding: const EdgeInsets.all(18),
                              decoration: BoxDecoration(
                                color: AppColors.surface,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: AppColors.border),
                              ),
                              child: const SizedBox(
                                width: 28,
                                height: 28,
                                child: CircularProgressIndicator(strokeWidth: 2.5),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _headerAction({
    required Key key,
    required IconData icon,
    required String label,
    required VoidCallback? onTap,
  }) {
    return InkWell(
      key: key,
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 15, color: AppColors.accent),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(
    BuildContext context,
    CareerState state,
    Club? club,
    Player? player,
  ) {
    final league = club == null ? null : _controller.data.leagueById(club.leagueId);
    final narrow = MediaQuery.sizeOf(context).width < 700;
    final backButton = IconButton(
      key: const ValueKey('hub-exit-back'),
      onPressed: _confirmExit,
      tooltip: ArbStrings.back,
      icon: const Icon(Icons.arrow_back_rounded, size: 20),
    );
    final badge = club == null
        ? Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.surfaceHigh,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.border),
            ),
            child: Icon(Icons.person_rounded, size: 20, color: AppColors.accent),
          )
        : ClubBadge(
            asset: club.badgeAsset,
            name: club.name,
            primary: colorFromHex(club.colors.primary),
            secondary: colorFromHex(club.colors.secondary),
            size: narrow ? 36 : 40,
          );
    final title = InkWell(
      key: const ValueKey('player-hub-profile'),
      borderRadius: BorderRadius.circular(8),
      onTap: _openProfile,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              club?.name ?? ArbStrings.playerContractFreeAgent,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: narrow ? 14 : 16,
                fontWeight: FontWeight.w900,
                height: 1.05,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              '${league?.name ?? ''} · ${player?.name ?? ''}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
            ),
          ],
        ),
      ),
    );
    final dateChip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.calendar_today_rounded, size: 12, color: AppColors.teal),
          const SizedBox(width: 5),
          Text(
            narrow ? formatShortDate(state.date) : formatDateLongRu(state.date),
            style: TextStyle(
              fontSize: narrow ? 10 : 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
    final actions = <Widget>[
      _headerAction(
        key: const ValueKey('player-hub-team'),
        icon: Icons.groups_rounded,
        label: ArbStrings.playerHubTeam,
        onTap: _openTeam,
      ),
      _headerAction(
        key: const ValueKey('player-hub-calendar'),
        icon: Icons.emoji_events_rounded,
        label: ArbStrings.playerHubCalendar,
        onTap: () => _openCompetition(initialTab: 1),
      ),
      _headerAction(
        key: const ValueKey('player-hub-world'),
        icon: Icons.public_rounded,
        label: ArbStrings.ui_874,
        onTap: _openWorld,
      ),
      _headerAction(
        key: const ValueKey('player-hub-saves'),
        icon: Icons.save_outlined,
        label: ArbStrings.savesTitle,
        onTap: _controller.busy ? null : _openSaves,
      ),
      _headerAction(
        key: const ValueKey('player-hub-news'),
        icon: Icons.newspaper_rounded,
        label: ArbStrings.playerHubNews,
        onTap: _openNews,
      ),
    ];
    if (narrow) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              backButton,
              const SizedBox(width: 6),
              badge,
              const SizedBox(width: 7),
              Expanded(child: title),
              const SizedBox(width: 5),
              dateChip,
            ],
          ),
          const SizedBox(height: 5),
          Row(
            children: [
              for (var i = 0; i < actions.length; i++) ...[
                if (i > 0) const SizedBox(width: 5),
                Expanded(child: Center(child: actions[i])),
              ],
            ],
          ),
        ],
      );
    }
    return Row(
      children: [
        backButton,
        const SizedBox(width: 8),
        badge,
        const SizedBox(width: 9),
        Expanded(child: title),
        const SizedBox(width: 6),
        dateChip,
        const SizedBox(width: 8),
        for (var i = 0; i < actions.length; i++) ...[
          if (i > 0) const SizedBox(width: 5),
          actions[i],
        ],
      ],
    );
  }

  Widget _buildOverviewPanel(
    BuildContext context,
    CareerState state,
    GameData data,
    Player? player,
    PlayerState? ps,
    PlayerCareerState? pc,
    Club? club,
    Fixture? next,
    PlayerMatchLog? lastLog,
  ) {
    final compact = usePhoneLayout(context) || useShortLayout(context);
    return Panel(
      padding: EdgeInsets.fromLTRB(
        compact ? 8 : 12,
        compact ? 7 : 10,
        compact ? 8 : 12,
        compact ? 7 : 10,
      ),
      child: SingleChildScrollView(
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SectionTitle(
              ArbStrings.playerHubNextMatch,
              icon: Icons.event_rounded,
            ),
            SizedBox(height: compact ? 4 : 6),
            _buildPlayerCard(player, ps, pc, club),
            const SizedBox(height: 8),
            if (state.clubId.isEmpty)
              _buildFreeAgentCard(state, pc)
            else
              _buildNextMatchCard(state, data, next, pc),
            const SizedBox(height: 8),
            _buildActions(state, next),
            const SizedBox(height: 8),
            _buildLastMatch(lastLog, data),
            const SizedBox(height: 8),
            _buildSeasonStats(ps),
            const SizedBox(height: 8),
            if (pc != null && ps != null && state.clubId.isNotEmpty) ...[
              _buildContractCard(pc, ps),
              const SizedBox(height: 8),
            ],
            if (_playerPressAvailable(state)) ...[
              _buildPressCard(),
              const SizedBox(height: 8),
            ],
            if (player != null && player.age >= 38 && state.clubId.isNotEmpty) ...[
              _card(
                key: const ValueKey('player-career-age-offer'),
                child: Text(
                  ArbStrings.playerCareerAgeOffer,
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(height: 8),
            ],
            if (state.clubId.isEmpty) ...[
              _buildFreeAgentActions(),
              const SizedBox(height: 8),
            ],
            _buildNews(state),
            if (player == null || player.age >= 30 || state.clubId.isEmpty) ...[
              const SizedBox(height: 6),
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
          ],
        ),
      ),
    );
  }

  Widget _buildStandingsPanel(
    BuildContext context,
    CareerState state,
    GameData data,
    Club? club,
  ) {
    if (club == null) {
      return Panel(
        child: Center(
          child: Text(
            ArbStrings.playerContractFreeAgent,
            style: TextStyle(fontSize: 12, color: AppColors.textMuted),
          ),
        ),
      );
    }
    final league = data.leagueById(club.leagueId);
    final table = league == null
        ? const <TableRow>[]
        : LeagueTable.compute(data, state, league.id);
    final compact = usePhoneLayout(context) || useShortLayout(context);
    return Panel(
      padding: EdgeInsets.fromLTRB(
        compact ? 8 : 10,
        compact ? 7 : 9,
        compact ? 8 : 10,
        compact ? 7 : 9,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionTitle(
            '${ArbStrings.playerTeamTable}${league == null ? '' : ' · ${league.name}'}',
            icon: Icons.leaderboard_rounded,
          ),
          SizedBox(height: compact ? 4 : 6),
          Expanded(
            child: table.isEmpty
                ? Center(
                    child: Text(
                      ArbStrings.ui_579,
                      style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                    ),
                  )
                : ListView.builder(
                    padding: EdgeInsets.zero,
                    itemCount: table.length,
                    itemBuilder: (context, index) => _buildStandingsRow(
                      context,
                      data,
                      table[index],
                      index,
                      club.id,
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildStandingsRow(
    BuildContext context,
    GameData data,
    TableRow row,
    int index,
    String ownClubId,
  ) {
    final club = data.clubById(row.clubId);
    final isUser = row.clubId == ownClubId;
    final gd = row.goalDifference;
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Material(
        color: isUser
            ? AppColors.accent.withValues(alpha: 0.10)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          key: ValueKey('player-hub-standing-${row.clubId}'),
          borderRadius: BorderRadius.circular(8),
          onTap: () => _openClub(row.clubId),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: isUser
                    ? AppColors.accent.withValues(alpha: 0.4)
                    : AppColors.border.withValues(alpha: 0.5),
              ),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 22,
                  child: Text(
                    '${index + 1}',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: isUser ? AppColors.accent : AppColors.textMuted,
                    ),
                  ),
                ),
                if (club != null) ...[
                  ClubBadge(
                    asset: club.badgeAsset,
                    name: club.name,
                    primary: colorFromHex(club.colors.primary),
                    secondary: colorFromHex(club.colors.secondary),
                    size: 18,
                  ),
                  const SizedBox(width: 6),
                ],
                Expanded(
                  child: Text(
                    club?.shortName ?? row.clubId,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: isUser ? FontWeight.w800 : FontWeight.w700,
                      color: isUser ? AppColors.accent : AppColors.text,
                    ),
                  ),
                ),
                SizedBox(
                  width: 24,
                  child: _standingCell('${row.played}'),
                ),
                SizedBox(
                  width: 30,
                  child: _standingCell(gd > 0 ? '+$gd' : '$gd'),
                ),
                SizedBox(
                  width: 28,
                  child: Text(
                    '${row.points}',
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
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

  Widget _standingCell(String text) => Text(
        text,
        textAlign: TextAlign.center,
        maxLines: 1,
        style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
      );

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
                key: const ValueKey('player-hub-profile-card'),
                onPressed: _openProfile,
                tooltip: ArbStrings.playerHubProfile,
                icon: const Icon(Icons.person_rounded, size: 21),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _metric(
                  ArbStrings.playerHubForm,
                  formText(ps.form),
                  color: formColor(ps.form),
                ),
              ),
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

  Widget _metric(String label, String value, {Color? color}) {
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
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: color),
          ),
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
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!seasonFinished && !state.careerOver) ...[
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    key: const ValueKey('player-hub-play'),
                    onPressed: _controller.busy ? null : _playNext,
                    icon: const Icon(Icons.play_arrow_rounded, size: 18),
                    label: const Text(ArbStrings.playerHubPlay),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    key: const ValueKey('player-hub-simulate'),
                    onPressed: _controller.busy ? null : _simulateNext,
                    icon: const Icon(Icons.fast_forward_rounded, size: 18),
                    label: const Text(ArbStrings.playerHubSimulate),
                  ),
                ),
              ],
            ),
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
          ] else if (!state.careerOver) ...[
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
                child: const Text(ArbStrings.ui_242),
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
