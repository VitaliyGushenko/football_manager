import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../common/format.dart';
import '../common/widgets.dart';
import '../world/competition_screen.dart';

class CupScreen extends StatelessWidget {
  const CupScreen({super.key, required this.data, required this.career});

  final GameData data;
  final CareerState career;

  @override
  Widget build(BuildContext context) {
    final club = data.clubById(career.clubId);
    final cup = CupEngine.cupForClub(data, career.clubId);
    final cupId = cup?.id;
    final fixtures = cup == null
        ? const <Fixture>[]
        : (data.fixturesOfLeague(cup.id).where((f) => f.season == career.season).toList()
          ..sort((a, b) {
            final byRound = a.round.compareTo(b.round);
            if (byRound != 0) return byRound;
            final byDate = a.date.compareTo(b.date);
            if (byDate != 0) return byDate;
            return a.id.compareTo(b.id);
          }));
    final userFixtures = fixtures
        .where((f) => f.homeClubId == career.clubId || f.awayClubId == career.clubId)
        .toList(growable: false);
    final status = _status(cup, fixtures, userFixtures);

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    tooltip: 'Назад',
                    style: IconButton.styleFrom(
                      backgroundColor: AppColors.surfaceHigh,
                      side: BorderSide(color: AppColors.border),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      minimumSize: const Size(38, 38),
                      maximumSize: const Size(38, 38),
                      padding: EdgeInsets.zero,
                    ),
                    icon: const Icon(Icons.arrow_back_rounded, size: 18),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: AppColors.gold.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.gold.withValues(alpha: 0.4)),
                    ),
                    child: Icon(Icons.emoji_events_outlined, size: 20, color: AppColors.gold),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('Кубок', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, height: 1.05)),
                        Text(
                          '${cup?.name ?? 'Национальный кубок'} · ${club?.name ?? ''} · ${career.season}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                        ),
                      ],
                    ),
                  ),
                  if (cupId != null) ...[
                    const SizedBox(width: 6),
                    TextButton.icon(
                      key: const ValueKey('cup-open-competition'),
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => CompetitionScreen(
                            data: data,
                            career: career,
                            competitionId: cupId,
                          ),
                        ),
                      ),
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.accent,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        minimumSize: const Size(0, 32),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        textStyle: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800),
                      ),
                      icon: const Icon(Icons.public_rounded, size: 14),
                      label: const Text('Турнир'),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 6),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      flex: 5,
                      child: Panel(
                        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SectionTitle('Путь к финалу · ${cup?.shortName ?? ''}', icon: Icons.route_outlined),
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
                                      style: TextStyle(fontSize: 10.5, color: AppColors.textMuted, height: 1.3),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(height: 8),
                            Expanded(
                              child: cup == null || fixtures.isEmpty
                                  ? Center(
                                      child: Text(
                                        'Розыгрыш кубка для вашего клуба начнётся в следующем сезоне.',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                                      ),
                                    )
                                  : userFixtures.isEmpty
                                      ? Center(
                                          child: Text(
                                            'Ваш клуб вступает в борьбу со следующего раунда.',
                                            textAlign: TextAlign.center,
                                            style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                                          ),
                                        )
                                      : ListView.builder(
                                          padding: EdgeInsets.zero,
                                          itemCount: userFixtures.length,
                                          itemBuilder: (context, index) => _CupFixtureRow(
                                            data: data,
                                            career: career,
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
                            SectionTitle('Сетка кубка · ${cup?.shortName ?? ''}', icon: Icons.account_tree_outlined),
                            const SizedBox(height: 5),
                            Expanded(
                              child: fixtures.isEmpty
                                  ? Center(
                                      child: Text('Сетка ещё не сформирована', style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
                                    )
                                  : ListView(
                                      padding: EdgeInsets.zero,
                                      children: [for (final fixture in fixtures) _buildBracketItem(fixture, fixtures)],
                                    ),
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

  Widget _buildBracketItem(Fixture fixture, List<Fixture> all) {
    final index = all.indexOf(fixture);
    final showHeader = index == 0 || all[index - 1].round != fixture.round;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showHeader)
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 3),
            child: Text(
              '${fixture.roundLabel.toUpperCase()} · ${formatDateRu(fixture.date)}',
              style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, letterSpacing: 0.4, color: AppColors.accent),
            ),
          ),
        _CupFixtureRow(
          data: data,
          career: career,
          fixture: fixture,
          highlightUser: fixture.homeClubId == career.clubId || fixture.awayClubId == career.clubId,
          compact: true,
        ),
      ],
    );
  }

  _CupStatus _status(CupCompetition? cup, List<Fixture> fixtures, List<Fixture> userFixtures) {
    if (cup == null) {
      return const _CupStatus(title: 'Кубок недоступен', subtitle: 'Для вашего клуба нет национального кубка.');
    }
    if (fixtures.isEmpty) {
      return _CupStatus(
        title: 'Кубок ещё не стартовал',
        subtitle: 'В этом сохранении розыгрыш ${cup.name} начнётся в следующем сезоне.',
        color: AppColors.textMuted,
      );
    }
    final finals = fixtures.where((f) => f.roundLabel == 'Финал').toList();
    if (finals.isNotEmpty) {
      final finalFixture = finals.first;
      final result = career.results[finalFixture.id];
      if (result != null) {
        final winner = CupEngine.winnerOf(finalFixture, result);
        if (winner == career.clubId) {
          return _CupStatus(
            title: 'Обладатель кубка!',
            subtitle: 'Клуб выиграл турнир и получил призовые €2,50 млн.',
            color: AppColors.gold,
          );
        }
      }
    }
    for (final fixture in userFixtures.reversed) {
      final result = career.results[fixture.id];
      if (result == null) continue;
      final winner = CupEngine.winnerOf(fixture, result);
      if (winner != null && winner != career.clubId) {
        final score = _scoreText(fixture, result);
        return _CupStatus(
          title: 'Клуб выбыл из борьбы',
          subtitle: '${fixture.roundLabel} · $score',
          color: AppColors.danger,
        );
      }
      break;
    }
    final next = userFixtures.where((f) => !career.results.containsKey(f.id)).toList();
    if (next.isEmpty) {
      return _CupStatus(
        title: 'В борьбе за кубок',
        subtitle: 'Следующий раунд ещё не сформирован — следите за сеткой.',
        color: AppColors.teal,
      );
    }
    final fixture = next.first;
    final home = data.clubById(fixture.homeClubId)?.name ?? fixture.homeClubId;
    final away = data.clubById(fixture.awayClubId)?.name ?? fixture.awayClubId;
    return _CupStatus(
      title: 'В борьбе за кубок',
      subtitle: '${fixture.roundLabel} · ${formatDateRu(fixture.date)} · $home — $away',
      color: AppColors.teal,
    );
  }

  static String _scoreText(Fixture fixture, FixtureResult result) {
    final base = '${fixture.homeClubId} ${result.homeScore}:${result.awayScore} ${fixture.awayClubId}';
    if (!result.decidedOnPenalties) return base;
    return '$base (пен. ${result.shootoutHome}:${result.shootoutAway})';
  }
}

class _CupStatus {
  const _CupStatus({required this.title, this.subtitle, this.color});

  final String title;
  final String? subtitle;
  final Color? color;
}

class _CupFixtureRow extends StatelessWidget {
  const _CupFixtureRow({
    required this.data,
    required this.career,
    required this.fixture,
    required this.highlightUser,
    this.compact = false,
  });

  final GameData data;
  final CareerState career;
  final Fixture fixture;
  final bool highlightUser;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final home = data.clubById(fixture.homeClubId);
    final away = data.clubById(fixture.awayClubId);
    final result = career.results[fixture.id];
    final played = result != null;
    final userWon = played && highlightUser && CupEngine.winnerOf(fixture, result) == career.clubId;
    final scoreColor = !played
        ? AppColors.textMuted
        : (highlightUser ? (userWon ? AppColors.teal : AppColors.danger) : AppColors.text);
    final scoreText = !played
        ? formatDateRu(fixture.date)
        : '${result.homeScore}:${result.awayScore}${result.decidedOnPenalties ? ' (пен. ${result.shootoutHome}:${result.shootoutAway})' : ''}';

    return Container(
      margin: const EdgeInsets.only(bottom: 3),
      padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 8, vertical: compact ? 4 : 6),
      decoration: BoxDecoration(
        color: highlightUser ? AppColors.accent.withValues(alpha: 0.08) : AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: highlightUser ? AppColors.accent.withValues(alpha: 0.4) : AppColors.border),
      ),
      child: Row(
        children: [
          if (!compact)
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
                    style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: AppColors.accent),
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
                fontSize: compact ? 10.5 : 11.5,
                fontWeight: highlightUser ? FontWeight.w800 : FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            scoreText,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: compact ? 10 : 11, fontWeight: FontWeight.w800, color: scoreColor),
          ),
        ],
      ),
    );
  }
}
