import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import 'format.dart';
import 'widgets.dart';

import '../../l10n/arb_consts.dart';
/// Строка команды в карточке турнирной сетки.
class BracketTeamData {
  const BracketTeamData({
    required this.clubId,
    this.score,
    this.isWinner = false,
    this.isUser = false,
  });

  final String clubId;
  final String? score;
  final bool isWinner;
  final bool isUser;
}

/// Пара (или серия из двух матчей) в турнирной сетке.
class BracketTieData {
  const BracketTieData({
    required this.key,
    required this.home,
    required this.away,
    required this.note,
    this.fixture,
  });

  final String key;
  final BracketTeamData home;
  final BracketTeamData away;
  final String note;
  final Fixture? fixture;
}

class BracketRoundData {
  const BracketRoundData({required this.title, required this.ties});

  final String title;
  final List<BracketTieData> ties;
}

/// Единая сетка плей-офф: колонки раундов, карточки пар с эмблемами,
/// счётом, серией пенальти и подсветкой клуба пользователя.
class TournamentBracketView extends StatelessWidget {
  const TournamentBracketView({
    super.key,
    required this.data,
    required this.career,
    required this.rounds,
    this.onFixtureTap,
  });

  final GameData data;
  final CareerState career;
  final List<BracketRoundData> rounds;
  final ValueChanged<Fixture>? onFixtureTap;

  @override
  Widget build(BuildContext context) {
    if (rounds.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        final viewportHeight = constraints.maxHeight.isFinite && constraints.maxHeight > 80
            ? constraints.maxHeight
            : 360.0;
        return SingleChildScrollView(
          key: const ValueKey('tournament-bracket'),
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.only(bottom: 4),
          child: SizedBox(
            height: viewportHeight,
            child: SingleChildScrollView(
              scrollDirection: Axis.vertical,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < rounds.length; i++)
                    _BracketColumn(
                      key: ValueKey('bracket-round-$i'),
                      data: data,
                      career: career,
                      round: rounds[i],
                      onFixtureTap: onFixtureTap,
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _BracketColumn extends StatelessWidget {
  const _BracketColumn({
    super.key,
    required this.data,
    required this.career,
    required this.round,
    this.onFixtureTap,
  });

  final GameData data;
  final CareerState career;
  final BracketRoundData round;
  final ValueChanged<Fixture>? onFixtureTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 194,
      margin: const EdgeInsets.only(right: 10),
      padding: const EdgeInsets.fromLTRB(6, 5, 6, 7),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            height: 22,
            alignment: Alignment.center,
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(
              color: AppColors.accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Text(
              round.title.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.4,
                color: AppColors.accent,
              ),
            ),
          ),
          for (var i = 0; i < round.ties.length; i++) ...[
            if (i > 0) const SizedBox(height: 7),
            _BracketTieCard(
              data: data,
              career: career,
              tie: round.ties[i],
              onTap: round.ties[i].fixture != null && onFixtureTap != null
                  ? () => onFixtureTap!(round.ties[i].fixture!)
                  : null,
            ),
          ],
        ],
      ),
    );
  }
}

class _BracketTieCard extends StatelessWidget {
  const _BracketTieCard({
    required this.data,
    required this.career,
    required this.tie,
    this.onTap,
  });

  final GameData data;
  final CareerState career;
  final BracketTieData tie;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final highlightUser = tie.home.isUser || tie.away.isUser;
    final child = Container(
      padding: const EdgeInsets.fromLTRB(6, 5, 6, 4),
      decoration: BoxDecoration(
        color: highlightUser
            ? AppColors.accent.withValues(alpha: 0.10)
            : AppColors.surface,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(
          color: highlightUser ? AppColors.accent.withValues(alpha: 0.45) : AppColors.border,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _BracketTeamRow(data: data, line: tie.home),
          const SizedBox(height: 2),
          _BracketTeamRow(data: data, line: tie.away),
          if (tie.note.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              tie.note,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 8.5,
                fontWeight: FontWeight.w600,
                color: AppColors.textDim,
              ),
            ),
          ],
        ],
      ),
    );
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(9),
      child: InkWell(
        key: ValueKey('bracket-tie-${tie.key}'),
        borderRadius: BorderRadius.circular(9),
        onTap: onTap,
        child: child,
      ),
    );
  }
}

class _BracketTeamRow extends StatelessWidget {
  const _BracketTeamRow({required this.data, required this.line});

  final GameData data;
  final BracketTeamData line;

  @override
  Widget build(BuildContext context) {
    final club = data.clubById(line.clubId);
    final primary = club == null ? AppColors.textDim : colorFromHex(club.colors.primary);
    final secondary = club == null ? AppColors.border : colorFromHex(club.colors.secondary);
    return SizedBox(
      height: 18,
      child: Row(
        children: [
          if (club != null)
            ClubBadge(
              asset: club.badgeAsset,
              name: club.name,
              primary: primary,
              secondary: secondary,
              size: 15,
            )
          else
            Icon(Icons.shield_outlined, size: 13, color: AppColors.textDim),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              club?.shortName ?? line.clubId,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: line.isWinner || line.isUser ? FontWeight.w900 : FontWeight.w600,
                color: line.isWinner ? AppColors.accent : (line.isUser ? AppColors.text : AppColors.text),
              ),
            ),
          ),
          if (line.score != null) ...[
            const SizedBox(width: 4),
            Text(
              line.score!,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w900,
                color: line.isWinner ? AppColors.accent : AppColors.text,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

List<BracketRoundData> buildCupBracketRounds({
  required GameData data,
  required CareerState career,
  required List<Fixture> fixtures,
}) {
  final sorted = [...fixtures]..sort((a, b) {
      final byRound = a.round.compareTo(b.round);
      if (byRound != 0) return byRound;
      final byDate = a.date.compareTo(b.date);
      if (byDate != 0) return byDate;
      return a.id.compareTo(b.id);
    });
  final rounds = <BracketRoundData>[];
  final grouped = <String, List<Fixture>>{};
  for (final fixture in sorted) {
    final label = fixture.roundLabel.isEmpty ? ArbStrings.ui_940((fixture.round)) : fixture.roundLabel;
    grouped.putIfAbsent(label, () => <Fixture>[]).add(fixture);
  }
  for (final entry in grouped.entries) {
    final ties = <BracketTieData>[];
    for (final fixture in entry.value) {
      final result = career.results[fixture.id];
      final winnerId = result == null ? null : CupEngine.winnerOf(fixture, result);
      final penalty = result != null && result.decidedOnPenalties
          ? ArbStrings.ui_941((result.shootoutHome), (result.shootoutAway))
          : '';
      ties.add(
        BracketTieData(
          key: 'cup:${fixture.id}',
          fixture: fixture,
          home: BracketTeamData(
            clubId: fixture.homeClubId,
            score: result?.homeScore.toString(),
            isWinner: winnerId == fixture.homeClubId,
            isUser: fixture.homeClubId == career.clubId,
          ),
          away: BracketTeamData(
            clubId: fixture.awayClubId,
            score: result?.awayScore.toString(),
            isWinner: winnerId == fixture.awayClubId,
            isUser: fixture.awayClubId == career.clubId,
          ),
          note: '${formatDateRu(fixture.date)}$penalty',
        ),
      );
    }
    rounds.add(BracketRoundData(title: entry.key, ties: ties));
  }
  return rounds;
}

const List<String> _euroStageOrder = ['playoff', 'r16', 'qf', 'sf', 'final'];

String _euroStageTitle(String stage) {
  switch (stage) {
    case 'playoff':
      return ArbStrings.ui_152;
    case 'r16':
      return ArbStrings.ui_153;
    case 'qf':
      return ArbStrings.ui_154;
    case 'sf':
      return ArbStrings.ui_155;
    case 'final':
      return ArbStrings.ui_156;
    default:
      return stage;
  }
}

List<BracketRoundData> buildEuropeanBracketRounds({
  required GameData data,
  required CareerState career,
  required List<Fixture> fixtures,
}) {
  final knockout = fixtures
      .where((f) => f.stage != null && f.stage != 'league')
      .toList(growable: false);
  final rounds = <BracketRoundData>[];
  for (final stage in _euroStageOrder) {
    final stageFixtures = knockout.where((f) => f.stage == stage).toList()
      ..sort((a, b) {
        final byDate = a.date.compareTo(b.date);
        if (byDate != 0) return byDate;
        return a.id.compareTo(b.id);
      });
    if (stageFixtures.isEmpty) continue;
    final ties = <BracketTieData>[];
    if (stage == 'final') {
      for (final fixture in stageFixtures) {
        final result = career.results[fixture.id];
        final winnerId = result == null ? null : CupEngine.winnerOf(fixture, result);
        final penalty = result != null && result.decidedOnPenalties
            ? ArbStrings.ui_941((result.shootoutHome), (result.shootoutAway))
            : '';
        ties.add(
          BracketTieData(
            key: 'euro:${fixture.id}',
            fixture: fixture,
            home: BracketTeamData(
              clubId: fixture.homeClubId,
              score: result?.homeScore.toString(),
              isWinner: winnerId == fixture.homeClubId,
              isUser: fixture.homeClubId == career.clubId,
            ),
            away: BracketTeamData(
              clubId: fixture.awayClubId,
              score: result?.awayScore.toString(),
              isWinner: winnerId == fixture.awayClubId,
              isUser: fixture.awayClubId == career.clubId,
            ),
            note: '${formatDateRu(fixture.date)}$penalty',
          ),
        );
      }
    } else {
      final pairs = <String, List<Fixture>>{};
      for (final fixture in stageFixtures) {
        final ids = [fixture.homeClubId, fixture.awayClubId]..sort();
        pairs.putIfAbsent('${ids[0]}|${ids[1]}', () => <Fixture>[]).add(fixture);
      }
      for (final pair in pairs.values) {
        pair.sort((a, b) {
          final byLeg = (a.leg ?? 0).compareTo(b.leg ?? 0);
          if (byLeg != 0) return byLeg;
          return a.id.compareTo(b.id);
        });
        final first = pair.firstWhere((f) => (f.leg ?? 1) == 1, orElse: () => pair.first);
        final second = pair.where((f) => (f.leg ?? 0) == 2).firstOrNull;
        final teamX = first.homeClubId;
        final teamY = first.awayClubId;
        final r1 = career.results[first.id];
        final r2 = second == null ? null : career.results[second.id];
        final bothPlayed = r1 != null && r2 != null;
        String? winnerId;
        if (bothPlayed) {
          final aggX = r1.homeScore + r2.awayScore;
          final aggY = r1.awayScore + r2.homeScore;
          if (aggX > aggY) {
            winnerId = teamX;
          } else if (aggY > aggX) {
            winnerId = teamY;
          } else {
            final sh = r2.shootoutHome;
            final sa = r2.shootoutAway;
            if (sh != null && sa != null && sh != sa && second != null) {
              winnerId = sh > sa ? second.homeClubId : second.awayClubId;
            }
          }
        }
        String? scoreX;
        String? scoreY;
        if (bothPlayed) {
          scoreX = '${r1.homeScore + r2.awayScore}';
          scoreY = '${r1.awayScore + r2.homeScore}';
        } else if (r1 != null) {
          scoreX = '${r1.homeScore}';
          scoreY = '${r1.awayScore}';
        }
        final penalty = bothPlayed && r2.decidedOnPenalties
            ? ArbStrings.ui_157
            : '';
        final note = bothPlayed
            ? ArbStrings.ui_942((formatDateRu(second!.date)), (penalty))
            : ArbStrings.ui_943((formatDateRu(first.date)));
        ties.add(
          BracketTieData(
            key: 'euro:${first.id}',
            fixture: second != null && r2 != null ? second : first,
            home: BracketTeamData(
              clubId: teamX,
              score: scoreX,
              isWinner: winnerId == teamX,
              isUser: teamX == career.clubId,
            ),
            away: BracketTeamData(
              clubId: teamY,
              score: scoreY,
              isWinner: winnerId == teamY,
              isUser: teamY == career.clubId,
            ),
            note: note,
          ),
        );
      }
    }
    rounds.add(BracketRoundData(title: _euroStageTitle(stage), ties: ties));
  }
  return rounds;
}
