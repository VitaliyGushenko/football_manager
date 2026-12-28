import 'dart:math';

import '../models/career_state.dart';
import '../models/club.dart';
import '../models/game_data.dart';
import '../models/hash.dart';
import '../models/player.dart';
import 'pyramid_engine.dart';
import 'training_engine.dart';
import 'value_estimator.dart';

class ProgressionReport {
  const ProgressionReport({
    required this.evaluatedPlayers,
    required this.attributesImproved,
    required this.overallImproved,
    required this.attributesDeclined,
  });

  final int evaluatedPlayers;
  final int attributesImproved;
  final int overallImproved;
  final int attributesDeclined;
}

/// Развитие всех игроков по ходу сезона.
///
/// Оценка строится на возрасте, потенциале, игровом времени (сыгранные минуты
/// от возможных), статистике (голы/ассисты) и среднем оценочном рейтинге.
/// Лига пользователя оценивается каждую неделю (клуб пользователя — через
/// тренировки, остальные клубы лиги — этим движком), все остальные лиги — раз в месяц.
class ProgressionEngine {
  const ProgressionEngine._();

  static const double _weeklyBase = 0.58;
  static const double _monthlyPeriodScale = 4.4;

  /// Недельная оценка: клуб пользователя (тренировки) + остальные клубы его лиги.
  static void weekly(GameData data, CareerState state, DateTime date) {
    TrainingEngine.weeklyUpdate(data, state, date);
    final userLeagueId = data.clubById(state.clubId)?.leagueId;
    if (userLeagueId == null) return;
    _evaluateClubs(
      data,
      state,
      date,
      clubFilter: (club) => club.leagueId == userLeagueId && club.id != state.clubId,
      periodScale: 1.0,
    );
  }

  /// Месячная оценка: все лиги, кроме лиги пользователя.
  static ProgressionReport monthly(GameData data, CareerState state, DateTime date) {
    final userLeagueId = data.clubById(state.clubId)?.leagueId;
    return _evaluateClubs(
      data,
      state,
      date,
      clubFilter: (club) => club.leagueId != userLeagueId,
      periodScale: _monthlyPeriodScale,
    );
  }

  static ProgressionReport _evaluateClubs(
    GameData data,
    CareerState state,
    DateTime date, {
    required bool Function(Club club) clubFilter,
    required double periodScale,
  }) {
    var evaluated = 0;
    var attributesImproved = 0;
    var overallImproved = 0;
    var attributesDeclined = 0;

    final playersByClub = <String, List<MapEntry<String, PlayerState>>>{};
    for (final entry in state.players.entries) {
      final clubId = entry.value.clubId;
      if (clubId == null) continue;
      playersByClub.putIfAbsent(clubId, () => <MapEntry<String, PlayerState>>[]).add(entry);
    }

    final dateIso = isoDate(date);
    for (final club in data.clubs) {
      if (!clubFilter(club)) continue;
      if (PyramidEngine.isDormantPoolClub(data, club.id)) continue;
      final roster = playersByClub[club.id];
      if (roster == null || roster.isEmpty) continue;
      final clubMatches = max(0, state.clubState(club.id)?.matchesPlayed ?? 0);

      for (final entry in roster) {
        final ps = entry.value;
        final Player? player = data.playerById(entry.key);
        if (player == null) continue;
        evaluated++;
        final rng = Random(stableHash('progression|${player.id}|$dateIso|${state.season}|${state.careerSeed}'));
        var changed = false;

        // Возрастной спад идёт независимо от травм.
        if (TrainingEngine.applyDecline(player: player, ps: ps, periodScale: periodScale, rng: rng)) {
          changed = true;
          attributesDeclined++;
        }

        if (ps.injuryWeeks <= 0) {
          final ageFactor = TrainingEngine.ageGrowthFactor(player.age);
          if (ageFactor > 0) {
            final share = TrainingEngine.playingTimeShare(ps, clubMatches);
            // Молодые игроки набирают опыт в молодёжной команде и на
            // тренировках, даже если ещё не выходят в основе ИИ-клуба.
            final effectiveShare = TrainingEngine.effectivePlayingTimeShare(player.age, share);
            // Компенсация того, что ИИ-клуб не даёт перспективным молодым
            // игровое время основы: без этого таланты «замерзают» на 70–75.
            // Пользовательский клуб тренирует молодёжь отдельно (TrainingEngine).
            final double youthDevelopmentFactor;
            if (player.age <= 18) {
              youthDevelopmentFactor = 1.35;
            } else if (player.age <= 20) {
              youthDevelopmentFactor = 1.20;
            } else if (player.age <= 22) {
              youthDevelopmentFactor = 1.05;
            } else {
              youthDevelopmentFactor = 1.0;
            }
            final averageRating = ps.ratingCount > 0 ? ps.ratingSum / ps.ratingCount : 6.5;
            final ratingFactor = (1 + (averageRating - 6.5) * 0.12).clamp(0.75, 1.35).toDouble();
            final apps = max(1, ps.appearances);
            final contributionsPerMatch = (ps.goals + 0.6 * ps.assists) / apps;
            final statsFactor =
                (1 + min(0.35, contributionsPerMatch * TrainingEngine.positionStatsWeight(player.positionGroup))).toDouble();
            final timeFactor = (0.3 + effectiveShare).clamp(0.3, 1.3).toDouble();
            final gap = max(0, player.potential - player.overall);
            final gapFactor = gap <= 0 ? 0.3 : 1 + min(gap, 12) * 0.035;
            final trainingLevel = state.clubState(club.id)?.trainingLevel ?? 1;
            final facilityFactor = 1.0 + 0.06 * (trainingLevel - 1);
            final points = _weeklyBase *
                ageFactor *
                gapFactor *
                timeFactor *
                ratingFactor *
                statsFactor *
                facilityFactor *
                youthDevelopmentFactor *
                periodScale;
            ps.trainingProgress += points;

            var guard = 0;
            while (ps.trainingProgress >= 10 && guard < 3) {
              guard++;
              ps.trainingProgress -= 10;
              final improved = TrainingEngine.improveAttribute(player, 'balanced', rng);
              if (!improved) {
                ps.trainingProgress = min(ps.trainingProgress, 9.5);
                break;
              }
              attributesImproved++;
              ps.trainingAttributeGains += 1;
              changed = true;
              if (ps.trainingAttributeGains >= 3 && player.overall < player.potential) {
                player.overall += 1;
                ps.trainingAttributeGains -= 3;
                overallImproved++;
                ps.marketValueEur = estimateMarketValue(player.overall, player.potential, player.age);
                player.marketValueEur = ps.marketValueEur;
              }
            }
            if (player.overall >= player.potential && ps.trainingAttributeGains > 2) {
              ps.trainingAttributeGains = 2;
            }
          }
        }

        if (changed) {
          TrainingEngine.savePlayerDevelopment(state, player);
        }
      }
    }

    return ProgressionReport(
      evaluatedPlayers: evaluated,
      attributesImproved: attributesImproved,
      overallImproved: overallImproved,
      attributesDeclined: attributesDeclined,
    );
  }
}
