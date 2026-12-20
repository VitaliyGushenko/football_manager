import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/debounce.dart';
import '../../app/theme.dart';
import '../common/format.dart';
import '../common/widgets.dart';
import '../news/news_opinions.dart';
import 'club_screen.dart';
import 'competition_screen.dart';
import 'match_centre_dialog.dart';
import 'player_screen.dart';
import 'world_helpers.dart';
import 'world_widgets.dart';

import '../../l10n/arb_consts.dart';
/// «Турниры и мир»: каталог всех лиг, кубков и еврокубков, глобальный поиск
/// клубов и игроков, лидеры и матчи дня.
class WorldScreen extends StatefulWidget {
  const WorldScreen({
    super.key,
    required this.data,
    required this.career,
    this.onChanged,
  });

  final GameData data;
  final CareerState career;
  final Future<void> Function()? onChanged;

  @override
  State<WorldScreen> createState() => _WorldScreenState();
}

class _WorldScreenState extends State<WorldScreen> {
  final TextEditingController _searchController = TextEditingController();
  final Debouncer _searchDebouncer = Debouncer(const Duration(milliseconds: 50));
  late final List<CompetitionRef> _allRefs;
  late final List<Player> _allPlayers;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _allRefs = allCompetitionRefs(widget.data);
    _allPlayers = widget.data.allPlayers;
  }

  @override
  void dispose() {
    _searchDebouncer.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _openClub(BuildContext context, String clubId) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ClubScreen(
          data: widget.data,
          career: widget.career,
          clubId: clubId,
          onChanged: widget.onChanged,
        ),
      ),
    );
  }

  void _openPlayer(BuildContext context, String playerId) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PlayerScreen(
          data: widget.data,
          career: widget.career,
          playerId: playerId,
          onChanged: widget.onChanged,
        ),
      ),
    );
  }

  void _openCompetition(BuildContext context, String competitionId, {int initialTab = 0}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CompetitionScreen(
          data: widget.data,
          career: widget.career,
          competitionId: competitionId,
          initialTab: initialTab,
          onChanged: widget.onChanged,
        ),
      ),
    );
  }

  void _openMatch(BuildContext context, String fixtureId) {
    showMatchCentreDialog(
      context,
      data: widget.data,
      career: widget.career,
      fixtureId: fixtureId,
      onChanged: widget.onChanged,
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final career = widget.career;
    return Scaffold(
      key: const ValueKey('world-screen'),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              WorldHeader(
                title: ArbStrings.ui_874,
                subtitle: ArbStrings.ui_1194((data.leagues.length), (cupCompetitions.length), (europeanCompetitions.length), (career.season)),
                icon: Icons.public_rounded,
              ),
              const SizedBox(height: 6),
              SizedBox(
                height: 34,
                child: TextField(
                  key: const ValueKey('world-search'),
                  controller: _searchController,
                  onChanged: (value) => _searchDebouncer.run(() {
                    if (mounted) setState(() => _query = value);
                  }),
                  style: const TextStyle(fontSize: 12.5),
                  decoration: InputDecoration(
                    hintText: ArbStrings.ui_875,
                    prefixIcon: Icon(Icons.search, size: 16, color: AppColors.textMuted),
                    prefixIconConstraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            tooltip: ArbStrings.ui_876,
                            icon: const Icon(Icons.close_rounded, size: 15),
                            onPressed: () {
                              _searchDebouncer.cancel();
                              _searchController.clear();
                              setState(() => _query = '');
                            },
                          ),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Expanded(
                child: AdaptiveRow(
                  breakpoint: 760,
                  children: [
                    Expanded(flex: 4, child: Panel(padding: const EdgeInsets.fromLTRB(10, 8, 10, 8), child: _buildDirectory(context))),
                    const SizedBox(width: 10),
                    Expanded(flex: 5, child: Panel(padding: const EdgeInsets.fromLTRB(10, 8, 10, 8), child: _buildRightPanel(context))),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDirectory(BuildContext context) {
    final refs = _allRefs;
    final euros = refs.where((ref) => ref.kind == CompetitionKind.euro).toList();
    final leagues = refs.where((ref) => ref.kind == CompetitionKind.league).toList();
    final cups = refs.where((ref) => ref.kind == CompetitionKind.cup).toList();
    return SingleChildScrollView(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionTitle(ArbStrings.ui_91, icon: Icons.public_rounded),
          const SizedBox(height: 4),
          for (final ref in euros) _competitionTile(context, ref),
          const SizedBox(height: 8),
          const SectionTitle(ArbStrings.statLeagues, icon: Icons.leaderboard_rounded),
          const SizedBox(height: 4),
          for (final ref in leagues) _competitionTile(context, ref),
          const SizedBox(height: 8),
          const SectionTitle(ArbStrings.ui_877, icon: Icons.emoji_events_outlined),
          const SizedBox(height: 4),
          for (final ref in cups) _competitionTile(context, ref),
        ],
      ),
    );
  }

  Widget _competitionTile(BuildContext context, CompetitionRef ref) {
    final icon = switch (ref.kind) {
      CompetitionKind.league => Icons.leaderboard_rounded,
      CompetitionKind.cup => Icons.emoji_events_rounded,
      CompetitionKind.euro => Icons.public_rounded,
    };
    final color = ref.kind == CompetitionKind.cup ? AppColors.gold : AppColors.accent;
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Material(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          key: ValueKey('world-competition-${ref.id}'),
          borderRadius: BorderRadius.circular(9),
          onTap: () => _openCompetition(context, ref.id),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                Icon(icon, size: 16, color: color),
                const SizedBox(width: 7),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        ref.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                      ),
                      Text(
                        competitionStatusLine(widget.data, widget.career, ref),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 9.5, color: AppColors.textMuted),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, size: 16, color: AppColors.textDim),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRightPanel(BuildContext context) {
    final query = _query.trim().toLowerCase();
    if (query.isNotEmpty) return _buildSearchResults(context, query);
    return _buildWorldPulse(context);
  }

  Widget _buildSearchResults(BuildContext context, String query) {
    final data = widget.data;
    final career = widget.career;
    final clubs = data.clubs
        .where((club) => club.name.toLowerCase().contains(query) || club.shortName.toLowerCase().contains(query))
        .take(15)
        .toList();
    final players = _allPlayers
        .where((player) => player.shortName.toLowerCase().contains(query) || player.name.toLowerCase().contains(query))
        .take(40)
        .toList();
    if (clubs.isEmpty && players.isEmpty) {
      return Center(
        child: Text(
          ArbStrings.ui_1195((_query.trim())),
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: AppColors.textMuted),
        ),
      );
    }
    return SingleChildScrollView(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (clubs.isNotEmpty) ...[
            SectionTitle(ArbStrings.ui_1196((clubs.length)), icon: Icons.shield_outlined),
            const SizedBox(height: 4),
            for (final club in clubs)
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Material(
                  color: AppColors.surfaceHigh,
                  borderRadius: BorderRadius.circular(9),
                  child: InkWell(
                    key: ValueKey('world-search-club-${club.id}'),
                    borderRadius: BorderRadius.circular(9),
                    onTap: () => _openClub(context, club.id),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Row(
                        children: [
                          ClubBadge(
                            asset: club.badgeAsset,
                            name: club.name,
                            primary: colorFromHex(club.colors.primary),
                            secondary: colorFromHex(club.colors.secondary),
                            size: 20,
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  club.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                                ),
                                Text(
                                  '${data.leagueById(club.leagueId)?.shortName ?? ''} · ${countryNameRu(club.country)}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 9.5, color: AppColors.textMuted),
                                ),
                              ],
                            ),
                          ),
                          Icon(Icons.chevron_right_rounded, size: 16, color: AppColors.textDim),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 8),
          ],
          if (players.isNotEmpty) ...[
            SectionTitle(ArbStrings.ui_1197((players.length)), icon: Icons.person_search_outlined),
            const SizedBox(height: 4),
            for (final player in players)
              WorldPlayerTile(
                key: ValueKey('world-search-player-${player.id}'),
                player: player,
                subtitle: '${_playerClubLabel(player, career)} · ${ageText(player.age)}',
                trailing: Text(
                  '${player.overall}',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, color: ratingColor(player.overall)),
                ),
                onTap: () => _openPlayer(context, player.id),
              ),
          ],
        ],
      ),
    );
  }

  String _playerClubLabel(Player player, CareerState career) {
    final ps = career.playerState(player.id);
    final clubId = ps?.clubId;
    if (clubId == null) return ArbStrings.ui_684;
    return widget.data.clubById(clubId)?.shortName ?? clubId;
  }

  Widget _buildWorldPulse(BuildContext context) {
    final data = widget.data;
    final career = widget.career;
    final dayFixtures = CareerEngine.fixturesOnDate(data, career.date);
    final userClub = data.clubById(career.clubId);
    final leagueRef = userClub == null ? null : resolveCompetition(data, userClub.leagueId);
    final scorers = leagueRef == null
        ? const <PlayerStatEntry>[]
        : StatisticsEngine.topScorers(data, career, competitionId: leagueRef.id, limit: 5);
    final assists = leagueRef == null
        ? const <PlayerStatEntry>[]
        : StatisticsEngine.topAssists(data, career, competitionId: leagueRef.id, limit: 5);
    return SingleChildScrollView(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionTitle(
            ArbStrings.ui_1198((formatDateRu(isoDate(career.date)))),
            icon: Icons.event_rounded,
          ),
          const SizedBox(height: 4),
          if (dayFixtures.isEmpty)
            Text(
              ArbStrings.ui_878,
              style: TextStyle(fontSize: 10.5, color: AppColors.textMuted, height: 1.3),
            )
          else
            for (final fixture in dayFixtures.take(8))
              WorldFixtureTile(
                data: data,
                career: career,
                fixture: fixture,
                showCompetition: true,
                onClubTap: (clubId) => _openClub(context, clubId),
                onMatchTap: () => _openMatch(context, fixture.id),
              ),
          if (leagueRef != null) ...[
            const SizedBox(height: 8),
            SectionTitle(
              ArbStrings.ui_1199((leagueRef.shortName)),
              icon: Icons.sports_soccer_rounded,
              trailing: TextButton(
                onPressed: () => _openCompetition(context, leagueRef.id, initialTab: 2),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.accent,
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 0),
                  minimumSize: const Size(0, 26),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text(ArbStrings.ui_879, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800)),
              ),
            ),
            const SizedBox(height: 3),
            if (scorers.isEmpty)
              Text(
                ArbStrings.ui_880,
                style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
              )
            else
              for (var i = 0; i < scorers.length; i++)
                if (data.playerById(scorers[i].playerId) != null)
                  WorldPlayerTile(
                    key: ValueKey('world-top-scorer-${scorers[i].playerId}'),
                    leadingNumber: i + 1,
                    player: data.playerById(scorers[i].playerId)!,
                    club: scorers[i].clubId == null ? null : data.clubById(scorers[i].clubId!),
                    onClubTap: scorers[i].clubId == null
                        ? null
                        : () => _openClub(context, scorers[i].clubId!),
                    subtitle: ArbStrings.ui_1200((scorers[i].appearances)),
                    trailing: Text(
                      '${scorers[i].goals}',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: AppColors.accent),
                    ),
                    onTap: () => _openPlayer(context, scorers[i].playerId),
                  ),
            const SizedBox(height: 8),
            SectionTitle(
              ArbStrings.ui_1201((leagueRef.shortName)),
              icon: Icons.assistant_rounded,
              trailing: TextButton(
                onPressed: () => _openCompetition(context, leagueRef.id, initialTab: 3),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.accent,
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 0),
                  minimumSize: const Size(0, 26),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text(ArbStrings.ui_879, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800)),
              ),
            ),
            const SizedBox(height: 3),
            if (assists.isEmpty)
              Text(
                ArbStrings.ui_881,
                style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
              )
            else
              for (var i = 0; i < assists.length; i++)
                if (data.playerById(assists[i].playerId) != null)
                  WorldPlayerTile(
                    key: ValueKey('world-top-assist-${assists[i].playerId}'),
                    leadingNumber: i + 1,
                    player: data.playerById(assists[i].playerId)!,
                    club: assists[i].clubId == null ? null : data.clubById(assists[i].clubId!),
                    onClubTap: assists[i].clubId == null
                        ? null
                        : () => _openClub(context, assists[i].clubId!),
                    subtitle: ArbStrings.ui_1200((assists[i].appearances)),
                    trailing: Text(
                      '${assists[i].assists}',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: AppColors.teal),
                    ),
                    onTap: () => _openPlayer(context, assists[i].playerId),
                  ),
          ],
          const SizedBox(height: 8),
          const SectionTitle(ArbStrings.ui_882, icon: Icons.sports_soccer_rounded),
          const SizedBox(height: 3),
          ..._buildEuropeScorers(context, data, career),
          const SizedBox(height: 8),
          const SectionTitle(ArbStrings.ui_883, icon: Icons.newspaper_rounded),
          const SizedBox(height: 3),
          ..._buildNewsPulse(context, data, career),
          const SizedBox(height: 8),
          SectionTitle(ArbStrings.ui_1202((career.seasonHistory.length)), icon: Icons.emoji_events_outlined),
          const SizedBox(height: 3),
          ..._buildHistoryPulse(career),
        ],
      ),
    );
  }

  List<Widget> _buildEuropeScorers(BuildContext context, GameData data, CareerState career) {
    final entries = StatisticsEngine.topScorers(data, career, limit: 5).where((entry) => entry.goals > 0).toList();
    if (entries.isEmpty) {
      return [
        Text(ArbStrings.ui_884, style: TextStyle(fontSize: 10.5, color: AppColors.textMuted)),
      ];
    }
    return [
      for (var i = 0; i < entries.length; i++)
        if (data.playerById(entries[i].playerId) != null)
          WorldPlayerTile(
            key: ValueKey('world-europe-scorer-${entries[i].playerId}'),
            leadingNumber: i + 1,
            player: data.playerById(entries[i].playerId)!,
            club: entries[i].clubId == null ? null : data.clubById(entries[i].clubId!),
            onClubTap: entries[i].clubId == null
                ? null
                : () => _openClub(context, entries[i].clubId!),
            subtitle: ArbStrings.ui_1203((entries[i].goals), (entries[i].appearances)),
            trailing: Text(
              '${entries[i].goals}',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: AppColors.accent),
            ),
            onTap: () => _openPlayer(context, entries[i].playerId),
          ),
    ];
  }

  List<Widget> _buildNewsPulse(BuildContext context, GameData data, CareerState career) {
    final articles = career.visibleNews(data).take(4).toList();
    if (articles.isEmpty) {
      return [Text(ArbStrings.ui_885, style: TextStyle(fontSize: 10.5, color: AppColors.textMuted))];
    }
    return [
      for (final article in articles)
        Padding(
          padding: const EdgeInsets.only(bottom: 3),
          child: Material(
            color: AppColors.surfaceHigh,
            borderRadius: BorderRadius.circular(8),
            child: InkWell(
              key: ValueKey('world-news-${article.id}'),
              borderRadius: BorderRadius.circular(8),
              onTap: () => _showArticleDialog(context, article),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: [
                    Icon(Icons.article_outlined, size: 14, color: AppColors.accent),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            article.headline,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, height: 1.2),
                          ),
                          Text(
                            '${NewsOutlets.resolve(article.outletId).name} · ${formatDateRu(article.date)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 8.8, color: AppColors.textMuted),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(Icons.chevron_right_rounded, size: 15, color: AppColors.textDim),
                  ],
                ),
              ),
            ),
          ),
        ),
    ];
  }

  Future<void> _showArticleDialog(BuildContext context, NewsArticle article) {
    final outlet = NewsOutlets.resolve(article.outletId);
    final paragraphs = article.body
        .split(RegExp(r'\n\s*\n'))
        .map((paragraph) => paragraph.trim())
        .where((paragraph) => paragraph.isNotEmpty)
        .toList();
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620, maxHeight: 470),
          child: Panel(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            color: AppColors.surface,
            radius: 16,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${outlet.name} · ${formatDateRu(article.date)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.accent),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      tooltip: ArbStrings.close,
                      icon: const Icon(Icons.close_rounded, size: 16),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
                Text(
                  article.headline,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, height: 1.15),
                ),
                if (article.lead.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text(
                    article.lead,
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, height: 1.3, color: AppColors.textMuted),
                  ),
                ],
                const SizedBox(height: 6),
                Expanded(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.zero,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final paragraph in paragraphs) ...[
                          Text(paragraph, style: const TextStyle(fontSize: 11.5, height: 1.4)),
                          const SizedBox(height: 6),
                        ],
                        if (article.opinions.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            ArbStrings.newsOpinionsTitle,
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textDim,
                              letterSpacing: 0.4,
                            ),
                          ),
                          const SizedBox(height: 6),
                          for (var index = 0; index < article.opinions.length; index++) ...[
                            NewsOpinionCard(opinion: article.opinions[index]),
                            if (index < article.opinions.length - 1) const SizedBox(height: 6),
                          ],
                        ],
                      ],
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton(
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    child: const Text(ArbStrings.close),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildHistoryPulse(CareerState career) {
    if (career.seasonHistory.isEmpty) {
      return [
        Text(
          ArbStrings.ui_886,
          style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
        ),
      ];
    }
    final archives = career.seasonHistory.reversed.take(3).toList();
    return [
      for (final archive in archives)
        Container(
          margin: const EdgeInsets.only(bottom: 4),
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
                archive.season,
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: AppColors.accent),
              ),
              ..._historyLine(ArbStrings.ui_887, archive, 'league'),
              ..._historyLine(ArbStrings.ui_90, archive, 'cup'),
              ..._historyLine(ArbStrings.ui_91, archive, 'euro'),
            ],
          ),
        ),
    ];
  }

  List<Widget> _historyLine(String title, SeasonArchive archive, String kind) {
    final parts = <String>[];
    for (final comp in archive.competitions.values) {
      if (comp.kind != kind || comp.winnerClubName.isEmpty) continue;
      parts.add('${comp.name}: ${comp.winnerClubName}');
    }
    if (parts.isEmpty) return const [];
    return [
      Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Text(
          '$title: ${parts.join('; ')}',
          style: TextStyle(fontSize: 9.8, height: 1.25, color: AppColors.text),
        ),
      ),
    ];
  }
}
