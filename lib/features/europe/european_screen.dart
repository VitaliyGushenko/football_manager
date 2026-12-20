import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../common/format.dart';
import '../common/tournament_bracket.dart';
import '../common/widgets.dart';
import '../world/competition_screen.dart';

import '../../l10n/arb_consts.dart';
/// Экран еврокубков: Лига чемпионов, Лига Европы и Лига конференций.
class EuropeanScreen extends StatefulWidget {
  const EuropeanScreen({super.key, required this.data, required this.career});

  final GameData data;
  final CareerState career;

  @override
  State<EuropeanScreen> createState() => _EuropeanScreenState();
}

class _EuropeanScreenState extends State<EuropeanScreen> {
  late int _competitionIndex;
  bool _showTable = true;

  @override
  void initState() {
    super.initState();
    _competitionIndex = _initialCompetitionIndex();
    final comp = europeanCompetitions[_competitionIndex];
    final fixtures = _fixturesFor(comp);
    _showTable = !fixtures.any((f) => f.stage != null && f.stage != 'league') ||
        !fixtures.any((f) => f.stage == 'league');
  }

  int _initialCompetitionIndex() {
    for (var i = 0; i < europeanCompetitions.length; i++) {
      final comp = europeanCompetitions[i];
      final participates = _fixturesFor(comp).any(
        (f) => f.homeClubId == widget.career.clubId || f.awayClubId == widget.career.clubId,
      );
      if (participates) return i;
    }
    return 0;
  }

  List<Fixture> _fixturesFor(EuropeanCompetition comp) {
    final list = widget.data
        .fixturesOfLeague(comp.id)
        .where((f) => f.season == widget.career.season)
        .toList()
      ..sort((a, b) {
        final byRound = a.round.compareTo(b.round);
        if (byRound != 0) return byRound;
        final byDate = a.date.compareTo(b.date);
        if (byDate != 0) return byDate;
        return a.id.compareTo(b.id);
      });
    return list;
  }

  void _openCompetition(BuildContext context, String competitionId) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CompetitionScreen(
          data: widget.data,
          career: widget.career,
          competitionId: competitionId,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final comp = europeanCompetitions[_competitionIndex];
    final club = widget.data.clubById(widget.career.clubId);
    final fixtures = _fixturesFor(comp);
    final userFixtures = fixtures
        .where((f) => f.homeClubId == widget.career.clubId || f.awayClubId == widget.career.clubId)
        .toList(growable: false);
    final status = _status(comp, fixtures, userFixtures);

    final phone = usePhoneLayout(context);
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(phone ? 8 : 12, phone ? 5 : 8, phone ? 8 : 12, phone ? 6 : 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final compact = constraints.maxWidth < 820;
                  final back = IconButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    tooltip: ArbStrings.back,
                    style: IconButton.styleFrom(
                      backgroundColor: AppColors.surfaceHigh,
                      side: BorderSide(color: AppColors.border),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      minimumSize: const Size(38, 38),
                      maximumSize: const Size(38, 38),
                      padding: EdgeInsets.zero,
                    ),
                    icon: const Icon(Icons.arrow_back_rounded, size: 18),
                  );
                  final emblem = Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: AppColors.info.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.info.withValues(alpha: 0.4)),
                    ),
                    child: Icon(Icons.public_rounded, size: 20, color: AppColors.info),
                  );
                  final title = Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          ArbStrings.ui_171,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, height: 1.05),
                        ),
                        Text(
                          '${club?.name ?? ''} · ${widget.career.season}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                        ),
                      ],
                    ),
                  );
                  final tabs = <Widget>[
                    for (var i = 0; i < europeanCompetitions.length; i++)
                      _CompetitionTab(
                        competition: europeanCompetitions[i],
                        selected: i == _competitionIndex,
                        userIn: _fixturesFor(europeanCompetitions[i]).any(
                          (f) =>
                              f.homeClubId == widget.career.clubId ||
                              f.awayClubId == widget.career.clubId,
                        ),
                        onTap: () {
                          final next = europeanCompetitions[i];
                          final nextFixtures = _fixturesFor(next);
                          setState(() {
                            _competitionIndex = i;
                            _showTable = !nextFixtures.any((f) => f.stage == 'league') ||
                                !nextFixtures.any((f) => f.stage != null && f.stage != 'league');
                          });
                        },
                      ),
                  ];
                  if (compact) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(children: [
                          back,
                          const SizedBox(width: 8),
                          emblem,
                          const SizedBox(width: 8),
                          title,
                          const SizedBox(width: 4),
                          IconButton(
                            key: const ValueKey('euro-open-competition'),
                            tooltip: ArbStrings.ui_172,
                            onPressed: () => _openCompetition(context, comp.id),
                            style: IconButton.styleFrom(
                              backgroundColor: AppColors.surfaceHigh,
                              side: BorderSide(color: AppColors.border),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              minimumSize: const Size(34, 34),
                              maximumSize: const Size(34, 34),
                              padding: EdgeInsets.zero,
                            ),
                            icon: Icon(Icons.public_rounded, size: 17, color: AppColors.accent),
                          ),
                        ]),
                        const SizedBox(height: 6),
                        SizedBox(
                          height: 32,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: tabs.length,
                            separatorBuilder: (_, _) => const SizedBox(width: 6),
                            itemBuilder: (_, index) => tabs[index],
                          ),
                        ),
                      ],
                    );
                  }
                  return Row(
                    children: [
                      back,
                      const SizedBox(width: 8),
                      emblem,
                      const SizedBox(width: 8),
                      title,
                      const SizedBox(width: 6),
                      TextButton.icon(
                        key: const ValueKey('euro-open-competition'),
                        onPressed: () => _openCompetition(context, comp.id),
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.accent,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: const Size(0, 30),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          textStyle: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800),
                        ),
                        icon: const Icon(Icons.public_rounded, size: 14),
                        label: const Text(ArbStrings.ui_159),
                      ),
                      for (final tab in tabs) ...[const SizedBox(width: 6), tab],
                    ],
                  );
                },
              ),
              SizedBox(height: phone ? 6 : 8),
              Expanded(
                child: AdaptiveRow(
                  breakpoint: 760,
                  children: [
                    Expanded(
                      flex: 5,
                      child: Panel(
                        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SectionTitle(ArbStrings.ui_945((comp.shortName)), icon: Icons.route_outlined),
                            const SizedBox(height: 6),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: (status.color ?? AppColors.textMuted).withValues(alpha: 0.10),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: (status.color ?? AppColors.textMuted).withValues(alpha: 0.38),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    status.title,
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w900,
                                      color: status.color ?? AppColors.textMuted,
                                    ),
                                  ),
                                  if (status.subtitle != null) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      status.subtitle!,
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        color: AppColors.textMuted,
                                        height: 1.3,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(height: 8),
                            Expanded(
                              child: fixtures.isEmpty
                                  ? Center(
                                      child: Text(
                                        ArbStrings.ui_949((comp.name)),
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: AppColors.textMuted,
                                        ),
                                      ),
                                    )
                                  : userFixtures.isEmpty
                                      ? Center(
                                          child: Text(
                                            ArbStrings.ui_950((club?.name ?? ArbStrings.ui_1220), (comp.shortName), (widget.career.season)),
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              color: AppColors.textMuted,
                                            ),
                                          ),
                                        )
                                      : ListView.builder(
                                          padding: EdgeInsets.zero,
                                          itemCount: userFixtures.length,
                                          itemBuilder: (context, index) => _EuroFixtureRow(
                                            data: widget.data,
                                            career: widget.career,
                                            fixture: userFixtures[index],
                                            highlightUser: true,
                                          ),
                                        ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 6,
                      child: Panel(
                        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: SectionTitle(
                                    ArbStrings.ui_1263(
                                      (_showTable ? ArbStrings.ui_841 : ArbStrings.ui_174),
                                      (comp.shortName),
                                    ),
                                    icon: _showTable
                                        ? Icons.table_chart_outlined
                                        : Icons.account_tree_outlined,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                _ViewToggle(
                                  label: ArbStrings.ui_173,
                                  selected: _showTable,
                                  onTap: () => setState(() => _showTable = true),
                                ),
                                const SizedBox(width: 4),
                                _ViewToggle(
                                  label: ArbStrings.ui_174,
                                  selected: !_showTable,
                                  onTap: () => setState(() => _showTable = false),
                                ),
                              ],
                            ),
                            const SizedBox(height: 5),
                            Expanded(
                              child: _showTable
                                  ? _buildStandings(comp, fixtures)
                                  : _buildKnockout(comp, fixtures),
                            ),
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
      ),
    );
  }

  Widget _buildStandings(EuropeanCompetition comp, List<Fixture> fixtures) {
    final table = EuropeanCupEngine.standings(widget.data, widget.career, comp.id);
    if (table.isEmpty) {
      return Center(
        child: Text(
          fixtures.isEmpty ? ArbStrings.ui_175 : ArbStrings.ui_176,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: AppColors.textMuted),
        ),
      );
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          child: Row(
            children: [
              SizedBox(width: 24, child: Text('#', style: _headerStyle)),
              Expanded(child: Text(ArbStrings.ui_177, style: _headerStyle)),
              SizedBox(width: 24, child: Text(ArbStrings.ui_178, textAlign: TextAlign.center, style: _headerStyle)),
              SizedBox(width: 26, child: Text('+/-', textAlign: TextAlign.center, style: _headerStyle)),
              SizedBox(width: 26, child: Text(ArbStrings.ui_179, textAlign: TextAlign.center, style: _headerStyle)),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: EdgeInsets.zero,
            itemCount: table.length,
            itemBuilder: (context, index) {
              final row = table[index];
              final place = index + 1;
              final isUser = row.clubId == widget.career.clubId;
              final club = widget.data.clubById(row.clubId);
              final Color zoneColor;
              if (place <= 8) {
                zoneColor = AppColors.teal;
              } else if (place <= 24) {
                zoneColor = AppColors.gold;
              } else {
                zoneColor = AppColors.textMuted;
              }
              return Container(
                height: 25,
                margin: const EdgeInsets.only(bottom: 2),
                padding: const EdgeInsets.symmetric(horizontal: 6),
                decoration: BoxDecoration(
                  color: isUser
                      ? AppColors.accent.withValues(alpha: 0.10)
                      : AppColors.surfaceHigh,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: isUser ? AppColors.accent.withValues(alpha: 0.45) : AppColors.border,
                  ),
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 24,
                      child: Text(
                        '$place',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                          color: zoneColor,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        club?.shortName ?? row.clubId,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: isUser ? FontWeight.w900 : FontWeight.w600,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 24,
                      child: Text(
                        '${row.played}',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 10, color: AppColors.textMuted),
                      ),
                    ),
                    SizedBox(
                      width: 26,
                      child: Text(
                        row.goalDifference > 0
                            ? '+${row.goalDifference}'
                            : '${row.goalDifference}',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 10, color: AppColors.textMuted),
                      ),
                    ),
                    SizedBox(
                      width: 26,
                      child: Text(
                        '${row.points}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 3),
        Text(
          ArbStrings.ui_180,
          style: TextStyle(fontSize: 9, color: AppColors.textMuted),
        ),
      ],
    );
  }

  Widget _buildKnockout(EuropeanCompetition comp, List<Fixture> fixtures) {
    final knockout = fixtures
        .where((f) => f.stage != null && f.stage != 'league')
        .toList(growable: false);
    if (knockout.isEmpty) {
      return Center(
        child: Text(
          ArbStrings.ui_181,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: AppColors.textMuted),
        ),
      );
    }
    return TournamentBracketView(
      data: widget.data,
      career: widget.career,
      rounds: buildEuropeanBracketRounds(
        data: widget.data,
        career: widget.career,
        fixtures: fixtures,
      ),
    );
  }

  _EuroStatus _status(EuropeanCompetition comp, List<Fixture> fixtures, List<Fixture> userFixtures) {
    if (fixtures.isEmpty) {
      return _EuroStatus(
        title: ArbStrings.ui_182,
        subtitle: ArbStrings.ui_947((comp.name)),
      );
    }
    if (userFixtures.isEmpty) {
      return const _EuroStatus(
        title: ArbStrings.ui_183,
        subtitle: ArbStrings.ui_184,
      );
    }
    final finalFixture = fixtures.where((f) => f.stage == 'final').toList();
    if (finalFixture.isNotEmpty) {
      final result = widget.career.results[finalFixture.first.id];
      if (result != null) {
        final winner = EuropeanCupEngine.tieWinner(widget.data, widget.career, finalFixture.first);
        if (winner == widget.career.clubId) {
          return _EuroStatus(
            title: ArbStrings.ui_951((comp.shortName)),
            subtitle:
                ArbStrings.ui_952(((comp.finalPrizeEur / 1000000).toStringAsFixed(2))),
            color: AppColors.gold,
          );
        }
      }
    }
    final lastFixture = userFixtures.last;
    final result = widget.career.results[lastFixture.id];
    if (result != null && (lastFixture.stage == 'final' || lastFixture.leg == 2)) {
      final winner = EuropeanCupEngine.tieWinner(widget.data, widget.career, lastFixture);
      if (winner != null && winner != widget.career.clubId) {
        return _EuroStatus(
          title: ArbStrings.ui_168,
          subtitle: '${lastFixture.roundLabel} · ${_scoreText(lastFixture, result)}',
          color: AppColors.danger,
        );
      }
    }
    // Проверяем вылет по итогам общего этапа (если турнир уже в плей-офф).
    final hasKnockout = fixtures.any((f) => f.stage != null && f.stage != 'league');
    if (hasKnockout) {
      final userStillIn = userFixtures.any((f) =>
          f.stage != null &&
          f.stage != 'league' &&
          !widget.career.results.containsKey(f.id));
      if (!userStillIn && !userFixtures.any((f) => f.stage != null && f.stage != 'league')) {
        final table = EuropeanCupEngine.standings(widget.data, widget.career, comp.id);
        final rank = table.indexWhere((row) => row.clubId == widget.career.clubId);
        if (rank >= 24) {
          return _EuroStatus(
            title: ArbStrings.ui_185,
            subtitle: ArbStrings.ui_953((rank + 1)),
            color: AppColors.danger,
          );
        }
      }
    }
    final next = userFixtures.where((f) => !widget.career.results.containsKey(f.id)).toList();
    if (next.isEmpty) {
      return _EuroStatus(
        title: ArbStrings.ui_186,
        subtitle: ArbStrings.ui_170,
        color: AppColors.teal,
      );
    }
    final fixture = next.first;
    final home = widget.data.clubById(fixture.homeClubId)?.shortName ?? fixture.homeClubId;
    final away = widget.data.clubById(fixture.awayClubId)?.shortName ?? fixture.awayClubId;
    return _EuroStatus(
      title: fixture.stage == 'league' ? ArbStrings.ui_187 : ArbStrings.ui_174,
      subtitle: '${fixture.roundLabel} · ${formatDateRu(fixture.date)} · $home — $away',
      color: AppColors.teal,
    );
  }

  static String _scoreText(Fixture fixture, FixtureResult result) {
    final home = fixture.homeClubId;
    final away = fixture.awayClubId;
    final base = '$home ${result.homeScore}:${result.awayScore} $away';
    if (!result.decidedOnPenalties) return base;
    return ArbStrings.ui_948((base), (result.shootoutHome), (result.shootoutAway));
  }
}

final TextStyle _headerStyle = TextStyle(
  fontSize: 9.5,
  fontWeight: FontWeight.w800,
  color: AppColors.textMuted,
);

class _EuroStatus {
  const _EuroStatus({
    required this.title,
    this.subtitle,
    this.color,
  });

  final String title;
  final String? subtitle;
  final Color? color;
}

class _CompetitionTab extends StatelessWidget {
  const _CompetitionTab({
    required this.competition,
    required this.selected,
    required this.userIn,
    required this.onTap,
  });

  final EuropeanCompetition competition;
  final bool selected;
  final bool userIn;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = competition.tier == 1
        ? AppColors.info
        : (competition.tier == 2 ? AppColors.accent : AppColors.teal);
    return Material(
      color: selected ? color.withValues(alpha: 0.16) : AppColors.surfaceHigh,
      borderRadius: BorderRadius.circular(9),
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: onTap,
        child: Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(9),
            border: Border.all(
              color: selected ? color.withValues(alpha: 0.7) : AppColors.border,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (userIn) ...[
                Icon(Icons.star_rounded, size: 12, color: color),
                const SizedBox(width: 4),
              ],
              Text(
                competition.shortName,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: selected ? FontWeight.w900 : FontWeight.w600,
                  color: selected ? color : AppColors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ViewToggle extends StatelessWidget {
  const _ViewToggle({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.accent.withValues(alpha: 0.16) : AppColors.surfaceHigh,
      borderRadius: BorderRadius.circular(7),
      child: InkWell(
        borderRadius: BorderRadius.circular(7),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(7),
            border: Border.all(
              color: selected ? AppColors.accent.withValues(alpha: 0.6) : AppColors.border,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: selected ? FontWeight.w900 : FontWeight.w600,
              color: selected ? AppColors.accent : AppColors.textMuted,
            ),
          ),
        ),
      ),
    );
  }
}

class _EuroFixtureRow extends StatelessWidget {
  const _EuroFixtureRow({
    required this.data,
    required this.career,
    required this.fixture,
    required this.highlightUser,
  });

  final GameData data;
  final CareerState career;
  final Fixture fixture;
  final bool highlightUser;

  @override
  Widget build(BuildContext context) {
    final home = data.clubById(fixture.homeClubId);
    final away = data.clubById(fixture.awayClubId);
    final result = career.results[fixture.id];
    final played = result != null;
    final winner = played && fixture.stage != 'league'
        ? EuropeanCupEngine.tieWinner(data, career, fixture)
        : null;
    final userWon = played && highlightUser && winner == career.clubId;
    final scoreColor = !played
        ? AppColors.textMuted
        : (highlightUser ? (userWon ? AppColors.teal : AppColors.danger) : AppColors.text);
    String scoreText;
    if (!played) {
      scoreText = formatDateRu(fixture.date);
    } else {
      scoreText = '${result.homeScore}:${result.awayScore}';
      if (result.decidedOnPenalties) {
        scoreText += ArbStrings.ui_954((result.shootoutHome), (result.shootoutAway));
      }
      if (fixture.stage != 'league' && fixture.stage != 'final' && fixture.leg == 2) {
        final first = EuropeanCupEngine.firstLegOf(data, fixture);
        final firstResult = first == null ? null : career.results[first.id];
        if (first != null && firstResult != null) {
          final aggregateHome = firstResult.awayScore + result.homeScore;
          final aggregateAway = firstResult.homeScore + result.awayScore;
          scoreText += ArbStrings.ui_955((aggregateHome), (aggregateAway));
        }
      }
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 3),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: highlightUser ? AppColors.accent.withValues(alpha: 0.08) : AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(
          color: highlightUser ? AppColors.accent.withValues(alpha: 0.4) : AppColors.border,
        ),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 62,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  formatDateRu(fixture.date),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 9.5, color: AppColors.textMuted),
                ),
                Text(
                  fixture.roundLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    color: AppColors.accent,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Text(
              '${home?.shortName ?? fixture.homeClubId} — ${away?.shortName ?? fixture.awayClubId}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: highlightUser ? FontWeight.w800 : FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              scoreText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: scoreColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
