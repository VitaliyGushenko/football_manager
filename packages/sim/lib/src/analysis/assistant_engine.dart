import 'dart:math';

import '../engine/cohesion_engine.dart';
import '../match/match_beat.dart';
import '../models/attribute_defs.dart';
import '../models/career_state.dart';
import '../models/fixture.dart';
import '../models/formations.dart';
import '../models/game_data.dart';
import '../models/player.dart';
import '../tactics/player_instructions.dart';
import '../tactics/player_ratings.dart';
import '../tactics/tactical_model.dart';
import '../tactics/tactical_plan.dart';
import '../tactics/tactical_resolver.dart';
import 'metric_format.dart';
import 'pre_match_analysis.dart';

/// Важность сообщения помощника.
enum AssistantSeverity { info, important, urgent }

/// Тип сообщения в ленте помощника.
enum AssistantMessageKind { alert, verdict, info }

/// Итог проверки эффекта изменения. [insufficient] — данных пока мало,
/// это не вывод «не сработало».
enum AssistantVerdict { worked, partial, noEffect, worse, reset, insufficient }

/// Метрика, по которой проверяется эффект изменения.
enum EvaluationMetric {
  opponentCentralEntries,
  opponentLeftEntries,
  opponentRightEntries,
  ownCentralEntries,
  ownLeftEntries,
  ownRightEntries,
  ownShots,
  opponentShots,
  ownBuildUpTurnovers,
  ownFouls,
  teamEnergy,
  ownXg,
  opponentXg,
}

/// Описание того, как проверять эффект действия.
class EvaluationSpec {
  const EvaluationSpec({
    required this.metric,
    required this.higherIsBetter,
    required this.metricLabel,
    this.windowMinutes = 8,
    this.minSample = 6,
    this.naturalDriftPerMinute = 0,
  });

  final EvaluationMetric metric;
  final bool higherIsBetter;
  final String metricLabel;
  final int windowMinutes;
  final int minSample;

  /// Естественное изменение метрики в минуту (например, запас сил сам падает).
  final double naturalDriftPerMinute;
}

/// Конкретное действие, предлагаемое помощником.
class AssistantAction {
  const AssistantAction({
    required this.id,
    required this.group,
    required this.title,
    required this.rationale,
    required this.changes,
    required this.orders,
    required this.evaluation,
    this.expectedEffect,
    this.riskSummary,
    this.expertEstimate = false,
  });

  final String id;
  final String group;
  final String title;
  final String rationale;
  final List<String> changes;
  final CoachOrders orders;
  final EvaluationSpec evaluation;

  /// Ожидаемый эффект по модели или честная пометка экспертной оценки.
  final String? expectedEffect;

  /// Чем рискует команда при применении этого действия.
  final String? riskSummary;

  /// true — эвристическая (не модельная) оценка, например замена.
  final bool expertEstimate;
}

/// Карточка помощника с проблемой и двумя вариантами действий.
class AssistantRecommendation {
  const AssistantRecommendation({
    required this.id,
    required this.problemKey,
    required this.title,
    required this.evidence,
    required this.detail,
    required this.severity,
    required this.primary,
    this.alternative,
    this.metricIntensity = 1,
  });

  final String id;
  final String problemKey;
  final String title;
  final String evidence;
  final String detail;
  final AssistantSeverity severity;
  final AssistantAction primary;
  final AssistantAction? alternative;

  /// Сила проблемы по метрике (для анти-спама после «Позже»).
  final double metricIntensity;
}

/// Сообщение в ленте помощника: алерт, вердикт или информация.
class AssistantMessage {
  const AssistantMessage({
    required this.id,
    required this.minute,
    required this.kind,
    required this.severity,
    required this.title,
    required this.body,
    this.evidence,
    this.verdict,
    this.recommendation,
    this.problemKey,
    this.relatedActionTitle,
  });

  final int id;
  final int minute;
  final AssistantMessageKind kind;
  final AssistantSeverity severity;
  final String title;
  final String body;
  final String? evidence;
  final AssistantVerdict? verdict;
  final AssistantRecommendation? recommendation;

  /// Проблема, к которой относится запись (для связки «рекомендация → вердикт»).
  final String? problemKey;

  /// Название действия, эффект которого проверялся в вердикте.
  final String? relatedActionTitle;
}

/// Информация о текущей проверке эффекта для интерфейса.
class AssistantEvaluationInfo {
  const AssistantEvaluationInfo({
    required this.problemKey,
    required this.actionTitle,
    required this.metricLabel,
    required this.startMinute,
    required this.endMinute,
  });

  final String problemKey;
  final String actionTitle;
  final String metricLabel;
  final int startMinute;
  final int endMinute;
}

/// Игрок на поле в контексте помощника.
class AssistantPlayer {
  const AssistantPlayer({
    required this.playerId,
    required this.name,
    required this.shortName,
    required this.slot,
    required this.slotIndex,
    required this.energy,
    required this.yellowCards,
    required this.duty,
    required this.instructions,
  });

  final String playerId;
  final String name;
  final String shortName;
  final String slot;
  final int slotIndex;
  final double energy;
  final int yellowCards;
  final PlayerDuty duty;
  final List<PlayerInstruction> instructions;
}

/// Всё, что помощник видит в данный момент матча.
class AssistantContext {
  const AssistantContext({
    required this.minute,
    required this.userIsHome,
    required this.userScore,
    required this.opponentScore,
    required this.userMetrics,
    required this.opponentMetrics,
    required this.expected,
    required this.userResolved,
    required this.opponentResolved,
    required this.userPlan,
    required this.userPlayers,
    required this.opponentPlayers,
    required this.userBench,
    required this.userSubsRemaining,
    required this.opponentPlanSignature,
    this.talkNote = '',
  });

  final int minute;
  final bool userIsHome;
  final int userScore;
  final int opponentScore;
  final TeamLiveMetrics userMetrics;
  final TeamLiveMetrics opponentMetrics;
  final ExpectedMatch expected;
  final ResolvedTacticalPlan userResolved;
  final ResolvedTacticalPlan opponentResolved;
  final TacticalPlan userPlan;
  final List<AssistantPlayer> userPlayers;
  final List<AssistantPlayer> opponentPlayers;
  final List<Player> userBench;
  final int userSubsRemaining;

  /// Подпись текущего плана соперника: смена состава или установок меняет её.
  final String opponentPlanSignature;

  /// Выбранная тренером предматчевая установка (для контекста выводов).
  final String talkNote;

  String get userClubId => userResolved.clubId;
  String get opponentClubId => opponentResolved.clubId;

  TacticalProfile get userProfile => userIsHome ? expected.homeProfile : expected.awayProfile;
  TacticalProfile get opponentProfile => userIsHome ? expected.awayProfile : expected.homeProfile;

  ExpectedTeamMetrics get userExpected => userIsHome ? expected.home : expected.away;
  ExpectedTeamMetrics get opponentExpected => userIsHome ? expected.away : expected.home;

  AssistantContext copyWith({
    int? minute,
    int? userScore,
    int? opponentScore,
    TeamLiveMetrics? userMetrics,
    TeamLiveMetrics? opponentMetrics,
    ExpectedMatch? expected,
    ResolvedTacticalPlan? userResolved,
    ResolvedTacticalPlan? opponentResolved,
    TacticalPlan? userPlan,
    List<AssistantPlayer>? userPlayers,
    List<AssistantPlayer>? opponentPlayers,
    List<Player>? userBench,
    int? userSubsRemaining,
    String? opponentPlanSignature,
    String? talkNote,
  }) {
    return AssistantContext(
      minute: minute ?? this.minute,
      userIsHome: userIsHome,
      userScore: userScore ?? this.userScore,
      opponentScore: opponentScore ?? this.opponentScore,
      userMetrics: userMetrics ?? this.userMetrics,
      opponentMetrics: opponentMetrics ?? this.opponentMetrics,
      expected: expected ?? this.expected,
      userResolved: userResolved ?? this.userResolved,
      opponentResolved: opponentResolved ?? this.opponentResolved,
      userPlan: userPlan ?? this.userPlan,
      userPlayers: userPlayers ?? this.userPlayers,
      opponentPlayers: opponentPlayers ?? this.opponentPlayers,
      userBench: userBench ?? this.userBench,
      userSubsRemaining: userSubsRemaining ?? this.userSubsRemaining,
      opponentPlanSignature: opponentPlanSignature ?? this.opponentPlanSignature,
      talkNote: talkNote ?? this.talkNote,
    );
  }
}

/// Сводка перерыва: считается детерминированно из текущих метрик.
class HalfTimeSummary {
  const HalfTimeSummary({
    required this.minute,
    required this.userScore,
    required this.opponentScore,
    required this.userXg,
    required this.opponentXg,
    required this.userShots,
    required this.opponentShots,
    required this.userShotsOnTarget,
    required this.opponentShotsOnTarget,
    required this.userPossessionPct,
    required this.opponentEntriesByCorridor,
    required this.opponentShotsByCorridor,
    required this.ownTurnoversOwnThird,
    required this.tiredPlayers,
    required this.bookedPlayers,
    required this.workedNotes,
    required this.comparisonLines,
    required this.suggestions,
    required this.text,
  });

  final int minute;
  final int userScore;
  final int opponentScore;
  final double userXg;
  final double opponentXg;
  final int userShots;
  final int opponentShots;
  final int userShotsOnTarget;
  final int opponentShotsOnTarget;
  final int userPossessionPct;

  /// Входы соперника в финальную треть по коридорам: 0 — левый, 1 — центр, 2 — правый.
  final List<int> opponentEntriesByCorridor;
  final List<int> opponentShotsByCorridor;
  final int ownTurnoversOwnThird;
  final List<String> tiredPlayers;
  final List<String> bookedPlayers;
  final List<String> workedNotes;
  final List<String> comparisonLines;

  /// Не более двух конкретных предложений на второй тайм.
  final List<AssistantRecommendation> suggestions;

  /// Готовый текст для ленты помощника.
  final String text;
}

/// Результат ручного разбора «Разобрать сейчас».
class AssistantManualReview {
  const AssistantManualReview({
    required this.title,
    required this.body,
    required this.evaluationInProgress,
  });

  final String title;
  final String body;
  final bool evaluationInProgress;
}

/// Движок помощника: замечает проблемы, предлагает проверенные моделью действия
/// и оценивает их эффект по фактическим метрикам следующих минут.
class AssistantEngine {
  AssistantEngine({required this.data, required this.state, required this.fixture});

  final GameData data;
  final CareerState state;
  final Fixture fixture;

  final List<AssistantMessage> _messages = [];
  AssistantRecommendation? _activeAlert;
  _EvaluationState? _evaluation;
  final Map<String, Set<String>> _triedGroups = {};
  final Map<String, int> _failedAttempts = {};
  final Map<String, int> _suppressedUntil = {};
  int _nextId = 1;
  int _alertSeq = 0;
  int _unread = 0;
  int _cooldownUntilMinute = 0;
  int _lastAlertMinute = -100;
  final Map<String, int> _dismissedUntil = {};
  final Map<String, double> _dismissedStrength = {};
  final List<_MetricObservation> _observations = [];
  AssistantContext? _lastContext;

  static const int extendedWindowExtraMinutes = 6;
  static const int dismissedCooldownMinutes = 10;
  static const int maxFailedAttemptsPerProblem = 2;
  static const int exhaustedCooldownMinutes = 15;

  List<AssistantMessage> get messages => List<AssistantMessage>.unmodifiable(_messages);
  AssistantRecommendation? get activeAlert => _activeAlert;
  int get unreadCount => _unread;

  AssistantEvaluationInfo? get pendingEvaluation {
    final e = _evaluation;
    if (e == null) return null;
    return AssistantEvaluationInfo(
      problemKey: e.problemKey,
      actionTitle: e.action.title,
      metricLabel: e.spec.metricLabel,
      startMinute: e.startMinute,
      // Если данных мало, окно проверки продлевается до набора выборки.
      endMinute: e.startMinute + e.spec.windowMinutes + (e.insufficientNotified ? extendedWindowExtraMinutes : 0),
    );
  }

  void markAllRead() => _unread = 0;

  /// Скрывает карточку сразу после того, как тренер поставил действие в очередь.
  void clearActiveAlertForQueuedAction() {
    _activeAlert = null;
  }

  void dismissActiveAlert(int minute) {
    final alert = _activeAlert;
    if (alert == null) return;
    _activeAlert = null;
    _dismissedUntil[alert.problemKey] = max(_dismissedUntil[alert.problemKey] ?? 0, minute + dismissedCooldownMinutes);
    final ctx = _lastContext;
    if (ctx != null) {
      _dismissedStrength[alert.problemKey] = _problemStrength(alert.problemKey, ctx);
    }
    _cooldownUntilMinute = max(_cooldownUntilMinute, minute + 1);
  }

  /// Фиксирует применение рекомендованного действия и запускает окно проверки.
  void onActionApplied(AssistantAction action, AssistantContext ctx, String problemKey) {
    _lastContext = ctx;
    _activeAlert = null;
    _triedGroups.putIfAbsent(problemKey, () => <String>{}).add(action.group);
    final baseline = _readMetric(action.evaluation.metric, ctx);
    _evaluation = _EvaluationState(
      problemKey: problemKey,
      action: action,
      spec: action.evaluation,
      startMinute: ctx.minute,
      baselineValue: baseline.isLevel ? baseline.value : baseline.count / max(1.0, baseline.sample),
      baselineCount: baseline.count,
      baselineSample: baseline.isLevel ? 1.0 : baseline.sample,
      userActiveAtStart: ctx.userResolved.slots.length,
      opponentActiveAtStart: ctx.opponentResolved.slots.length,
      opponentFormationAtStart: ctx.opponentResolved.formation,
      opponentSignatureAtStart: ctx.opponentPlanSignature,
    );
    _cooldownUntilMinute = 0;
  }

  /// Соперник перестроился или сделал замену: старые советы могли устареть.
  void onOpponentChanged(AssistantContext ctx, String summary) {
    _activeAlert = null;
    _addMessage(
      ctx,
      kind: AssistantMessageKind.info,
      severity: AssistantSeverity.info,
      title: 'Соперник перестроился',
      body: '$summary Помощник пересчитает рекомендации под новую структуру соперника.',
    );
    _cooldownUntilMinute = max(_cooldownUntilMinute, ctx.minute + 1);
  }

  /// Ручное изменение тактики или иное внешнее вмешательство сбрасывает оценку.
  void onExternalChange(AssistantContext ctx, {String reason = 'тактика изменена вручную'}) {
    _activeAlert = null;
    if (_evaluation != null) {
      final e = _evaluation!;
      _evaluation = null;
      _addMessage(
        ctx,
        kind: AssistantMessageKind.verdict,
        severity: AssistantSeverity.info,
        title: 'Оценка эффекта сброшена',
        body: 'Изменение «${e.action.title}» больше не оцениваем: $reason. Новые рекомендации появятся по свежим данным.',
        verdict: AssistantVerdict.reset,
      );
    }
    _cooldownUntilMinute = max(_cooldownUntilMinute, ctx.minute + 2);
  }

  /// Вызывается после каждого такта матча.
  void observe(AssistantContext ctx) {
    if (ctx.minute <= 0) return;
    _lastContext = ctx;
    _recordObservation(ctx);

    // 1. Проверка эффекта применённого действия.
    if (_evaluation != null) {
      final eval = _evaluation!;
      final conditionsChanged = ctx.userResolved.slots.length != eval.userActiveAtStart ||
          ctx.opponentResolved.slots.length != eval.opponentActiveAtStart ||
          ctx.opponentResolved.formation != eval.opponentFormationAtStart ||
          ctx.opponentPlanSignature != eval.opponentSignatureAtStart;
      if (conditionsChanged) {
        _evaluation = null;
        _addMessage(
          ctx,
          kind: AssistantMessageKind.verdict,
          severity: AssistantSeverity.info,
          title: 'Оценка эффекта сброшена',
          body: 'Изменение «${eval.action.title}» оценивать заново нельзя: изменились условия матча (удаление, травма или перестроение соперника). '
              'Через несколько минут помощник пересчитает рекомендации по новым данным.',
          verdict: AssistantVerdict.reset,
          problemKey: eval.problemKey,
          relatedActionTitle: eval.action.title,
        );
      } else {
        final elapsed = ctx.minute - eval.startMinute;
        if (elapsed >= eval.spec.windowMinutes) {
          final current = _readMetric(eval.spec.metric, ctx);
          final numericPostSample = current.isLevel ? 1.0 : current.sample - eval.baselineSample;
          final sufficient = current.isLevel || numericPostSample >= eval.spec.minSample;
          final capElapsed = eval.spec.windowMinutes + extendedWindowExtraMinutes;
          if (!sufficient) {
            if (elapsed < capElapsed) {
              // Мало данных — не выносим вердикт «не сработало», а честно
              // предупреждаем и продлеваем окно наблюдения.
              if (!eval.insufficientNotified) {
                eval.insufficientNotified = true;
                final got = max(0.0, numericPostSample).round();
                final needed = eval.spec.minSample;
                _addMessage(
                  ctx,
                  kind: AssistantMessageKind.verdict,
                  severity: AssistantSeverity.info,
                  title: 'Проверка эффекта: данных пока мало',
                  body: 'Проверили изменение «${eval.action.title}» (${eval.startMinute}\'–${ctx.minute}\'): '
                      '${_metricNumbers(eval, current, elapsed)}. Данных пока мало ($got ${_sampleUnit(eval.spec)} из нужных $needed). '
                      'Продолжаем наблюдать до ${eval.startMinute + capElapsed}-й минуты.',
                  verdict: AssistantVerdict.insufficient,
                  problemKey: eval.problemKey,
                  relatedActionTitle: eval.action.title,
                );
              }
            } else {
              final outcome = _evaluateOutcome(eval, ctx, current, elapsed);
              _evaluation = null;
              _addVerdict(ctx, eval, outcome);
              _cooldownUntilMinute = max(_cooldownUntilMinute, ctx.minute + 3);
            }
          } else {
            final outcome = _evaluateOutcome(eval, ctx, current, elapsed);
            _evaluation = null;
            _addVerdict(ctx, eval, outcome);
            if (outcome.verdict == AssistantVerdict.noEffect || outcome.verdict == AssistantVerdict.worse) {
              final failures = (_failedAttempts[eval.problemKey] ?? 0) + 1;
              _failedAttempts[eval.problemKey] = failures;
              if (failures >= maxFailedAttemptsPerProblem) {
                // Не зацикливаемся: после нескольких безуспешных попыток
                // оставляем проблему в покое, чтобы не спамить одним и тем же.
                _suppressedUntil[eval.problemKey] = ctx.minute + exhaustedCooldownMinutes;
                _cooldownUntilMinute = max(_cooldownUntilMinute, ctx.minute + 4);
              } else {
                final retry = _detectProblem(eval.problemKey, ctx);
                if (retry != null && !_isDismissed(retry.problemKey, ctx)) {
                  _presentAlert(ctx, retry);
                  return;
                }
                _cooldownUntilMinute = max(_cooldownUntilMinute, ctx.minute + 4);
              }
            } else {
              // Успех или частичный успех сбрасывает счётчик неудач по проблеме.
              if (outcome.verdict == AssistantVerdict.worked || outcome.verdict == AssistantVerdict.partial) {
                _failedAttempts.remove(eval.problemKey);
              }
              // После успешной или частично успешной проверки не дёргаем тренера
              // новыми подсказками несколько минут.
              _cooldownUntilMinute = max(_cooldownUntilMinute, ctx.minute + 5);
            }
          }
        }
      }
    }

    // Срочная красная карточка важнее любых пауз, кулдаунов и уже открытой карточки.
    final red = _detectProblem('red_card', ctx);
    if (red != null && _activeAlert?.problemKey != 'red_card' && ctx.minute > _lastAlertMinute) {
      if ((_evaluation == null || ctx.userResolved.slots.length < 11) && !_isDismissed(red.problemKey, ctx)) {
        _presentAlert(ctx, red);
        return;
      }
    }
    if (_activeAlert != null) return;
    if (_evaluation != null) return;
    if (ctx.minute < _cooldownUntilMinute) return;
    if (ctx.minute - _lastAlertMinute < 3) return;

    final rec = _detectFirst(ctx);
    if (rec != null && !_isDismissed(rec.problemKey, ctx)) _presentAlert(ctx, rec);
  }

  // ---------------------------------------------------------------------------
  // Поиск проблем
  // ---------------------------------------------------------------------------

  AssistantRecommendation? _detectFirst(AssistantContext ctx) {
    final red = _detectProblem('red_card', ctx);
    if (red != null && !_isDismissed(red.problemKey, ctx)) return red;
    if (ctx.minute < 8) return null;
    for (final key in const [
      'central',
      'buildup',
      'under_pressure',
      'low_block',
      'weak_flank',
      'fatigue',
      'yellow_card',
      'late_trailing',
      'late_leading',
    ]) {
      final rec = _detectProblem(key, ctx);
      if (rec != null && !_isDismissed(rec.problemKey, ctx)) return rec;
    }
    return null;
  }

  AssistantRecommendation? _detectProblem(String key, AssistantContext ctx) {
    if (key == 'red_card') return _detectRedCard(ctx);
    if (key == 'central') return _detectCentralCollapse(ctx);
    if (key == 'buildup') return _detectBuildUpFailure(ctx);
    if (key == 'under_pressure') return _detectUnderPressure(ctx);
    if (key == 'low_block') return _detectLowBlock(ctx);
    if (key == 'weak_flank') return _detectWeakFlank(ctx);
    if (key == 'fatigue') return _detectFatigue(ctx);
    if (key == 'yellow_card') return _detectYellowRisk(ctx);
    if (key == 'late_trailing') return _detectLateScore(ctx, trailing: true);
    if (key == 'late_leading') return _detectLateScore(ctx, trailing: false);
    if (key.startsWith('weak_flank:')) {
      final side = key.split(':')[1];
      return _detectWeakFlank(ctx, forceSide: side == 'left' ? 0 : 2);
    }
    if (key.startsWith('yellow_card:')) {
      return _detectYellowRisk(ctx, forcePlayerId: key.split(':')[1]);
    }
    return null;
  }

  // ---------------------------------------------------------------------------
  // Сценарии
  // ---------------------------------------------------------------------------

  AssistantRecommendation? _detectRedCard(AssistantContext ctx) {
    if (ctx.userResolved.slots.length >= 11 || ctx.userMetrics.redCards <= 0) return null;
    const key = 'red_card';
    final spec = EvaluationSpec(
      metric: EvaluationMetric.opponentShots,
      higherIsBetter: false,
      metricLabel: 'удары соперника по нашим воротам',
    );
    final candidates = <_ActionCandidate>[];
    void add(_ActionCandidate? c) {
      if (c != null) candidates.add(c);
    }

    add(_settingAction(
      ctx,
      group: 'compact',
      title: 'Сесть компактнее',
      rationale: 'В меньшинстве важнее сохранить плотность у своих ворот: ниже линия обороны, минимум прессинга и риска.',
      evaluation: spec,
      mentality: 'defensive',
      pressing: 0,
      tempo: 0,
      defensiveLine: 0,
      minGain: -0.15,
    ));
    add(_settingAction(
      ctx,
      group: 'hold',
      title: 'Сохранить структуру и силы',
      rationale: 'Убрать ширину и лишний темп, чтобы команда не разрывалась между линиями.',
      evaluation: EvaluationSpec(
        metric: EvaluationMetric.opponentCentralEntries,
        higherIsBetter: false,
        metricLabel: 'входы соперника в центр',
      ),
      width: 0,
      tempo: 0,
      pressing: 0,
      minGain: -0.15,
    ));
    add(_settingAction(
      ctx,
      group: 'line',
      title: 'Опустить линию обороны',
      rationale: 'Не давать сопернику пространство за спиной, когда у нас на одного игрока меньше.',
      evaluation: spec,
      defensiveLine: 0,
      minGain: -0.15,
    ));

    return _finalizeAlert(
      ctx,
      problemKey: key,
      title: 'Мы в меньшинстве',
      evidence: 'Красная карточка: на поле ${ctx.userResolved.slots.length} игроков против ${ctx.opponentResolved.slots.length}.',
      detail: 'Нужно сразу перестроиться: компактнее и надёжнее сзади. Не тратьте силы на высокий прессинг.',
      severity: AssistantSeverity.urgent,
      candidates: candidates,
    );
  }

  AssistantRecommendation? _detectCentralCollapse(AssistantContext ctx) {
    const key = 'central';
    final opp = ctx.opponentMetrics;
    if (opp.possessions < 16) return null;
    final centers = opp.corridorEntries(1);
    if (centers < 3) return null;
    final oppExpected = ctx.opponentExpected;
    final oppProfile = ctx.opponentProfile;
    final expectedRate =
        (oppExpected.finalThirdEntries / max(1.0, oppExpected.expectedPossessions)) * oppProfile.corridorShares[1];
    final rate = centers / max(1, opp.possessions);
    final threshold = max(expectedRate * 1.45, expectedRate + 0.035);
    if (rate < threshold) return null;
    if (centers < 4 && opp.corridorShots(1) < 1) return null;

    final expectedNow = expectedRate * opp.possessions;
    final spec = EvaluationSpec(
      metric: EvaluationMetric.opponentCentralEntries,
      higherIsBetter: false,
      metricLabel: 'входы соперника в центр',
    );
    final candidates = <_ActionCandidate>[];
    void add(_ActionCandidate? c) {
      if (c != null) candidates.add(c);
    }

    final centralPlayers = ctx.userPlayers
        .where((p) => const {'DM', 'CM'}.contains(p.slot))
        .toList()
      ..sort((a, b) {
        final bySlot = _centralPriority(a.slot).compareTo(_centralPriority(b.slot));
        if (bySlot != 0) return bySlot;
        return a.energy.compareTo(b.energy);
      });
    if (centralPlayers.isNotEmpty) {
      final dm = centralPlayers.first;
      add(_instructionAction(
        ctx,
        group: 'drop',
        player: dm,
        instruction: const PlayerInstruction(IndividualInstruction.dropDeep),
        rationale: 'Опустить центрального полузащитника глубже: он закроет зону перед защитой и поможет команде чаще получать мяч под давлением.',
        evaluation: spec,
      ));
    }

    final centreBacks = ctx.userPlayers.where((p) => p.slot == 'CB').toList()
      ..sort((a, b) => b.energy.compareTo(a.energy));
    if (centreBacks.isNotEmpty) {
      add(_instructionAction(
        ctx,
        group: 'hold',
        player: centreBacks.first,
        instruction: const PlayerInstruction(IndividualInstruction.holdPosition),
        rationale: 'Центральному защитнику — держать позицию: меньше разрывов между линиями, когда соперник атакует через центр.',
        evaluation: spec,
      ));
    }

    add(_settingAction(
      ctx,
      group: 'line',
      title: 'Линия обороны: низкая',
      rationale: 'Опустить линию обороны, чтобы соперник не находил пространство между защитой и опорной зоной.',
      evaluation: spec,
      defensiveLine: 0,
    ));
    if (ctx.userPlan.pressing > 0) {
      add(_settingAction(
        ctx,
        group: 'pressing',
        title: 'Прессинг: ниже',
        rationale: 'Снизить прессинг: меньше игроков останется позади мяча, если соперник пройдёт центр.',
        evaluation: spec,
        pressing: max(0, ctx.userPlan.pressing - 1),
      ));
    }
    if (ctx.userResolved.slots.length == 11 && ctx.userPlan.formation != '4-2-3-1') {
      add(_formationAction(
        ctx,
        group: 'formation',
        formation: '4-2-3-1',
        rationale: 'Перейти на 4-2-3-1: два опорных полузащитника добавят плотности в центре.',
        evaluation: spec,
      ));
    }

    final target = _opponentTopThreat(ctx);
    if (target != null && centralPlayers.isNotEmpty) {
      final marker = centralPlayers.first;
      if (const {'DM', 'CM'}.contains(marker.slot)) {
        add(_instructionAction(
          ctx,
          group: 'manmark',
          player: marker,
          instruction: PlayerInstruction.manMark(target.playerId),
          title: '${marker.shortName}: опека ${target.shortName}',
          rationale: '${marker.shortName} персонально закроет ${target.shortName} (${_slotLabel(target.slot)}) — главного адресата соперника между линиями. Цена: возможны фолы и разрывы зоны.',
          evaluation: EvaluationSpec(
            metric: EvaluationMetric.opponentShots,
            higherIsBetter: false,
            metricLabel: 'удары соперника по нашим воротам',
          ),
          // Персональная опека — запасной вариант: сначала пробуем
          // структурные меры (опорник, линия, прессинг), иначе она
          // перекрывает их по модельной оценке и ломает проверку эффекта.
          scoreBonus: -0.5,
        ));
      }
    }

    return _finalizeAlert(
      ctx,
      problemKey: key,
      title: 'Проваливаем опорную зону',
      evidence: 'Соперник $centers раз вошёл в центр за ${opp.possessions} владений (по модели ожидалось ~${_n(expectedNow, 1)}); '
          'ударов из центра: ${opp.corridorShots(1)}.',
      detail: 'Их игроки свободно получают мяч перед нашей защитой. Нужно уплотнить центр: опустить опорника, застраховать зону или перестроиться.',
      severity: centers >= 4 || opp.corridorShots(1) >= 2 ? AssistantSeverity.important : AssistantSeverity.info,
      candidates: candidates,
    );
  }

  int _centralPriority(String slot) => switch (slot) {
        'DM' => 0,
        'CM' => 1,
        _ => 2,
      };

  AssistantRecommendation? _detectBuildUpFailure(AssistantContext ctx) {
    const key = 'buildup';
    final user = ctx.userMetrics;
    if (user.possessions < 18) return null;
    final turnovers = user.turnoversOwnThird;
    if (turnovers < 3) return null;
    final rate = turnovers / max(1, user.possessions);
    final press = ctx.opponentProfile.pressLevel;
    if (rate < 0.11) return null;
    if (press < 0.35 && rate < 0.16) return null;

    final spec = EvaluationSpec(
      metric: EvaluationMetric.ownBuildUpTurnovers,
      higherIsBetter: false,
      metricLabel: 'потери в своей трети',
    );
    final candidates = <_ActionCandidate>[];
    void add(_ActionCandidate? c) {
      if (c != null) candidates.add(c);
    }

    add(_settingAction(
      ctx,
      group: 'passing',
      title: 'Стиль паса: длинный',
      rationale: 'Играть прямее и длиннее: быстрее проходить высокий прессинг, не разыгрывая мяч под давлением у своей штрафной.',
      evaluation: spec,
      passingStyle: 2,
    ));
    final centralPlayers = ctx.userPlayers
        .where((p) => const {'DM', 'CM'}.contains(p.slot))
        .toList()
      ..sort((a, b) {
        final bySlot = _centralPriority(a.slot).compareTo(_centralPriority(b.slot));
        if (bySlot != 0) return bySlot;
        return b.energy.compareTo(a.energy);
      });
    if (centralPlayers.isNotEmpty) {
      final dm = centralPlayers.first;
      add(_instructionAction(
        ctx,
        group: 'drop',
        player: dm,
        instruction: const PlayerInstruction(IndividualInstruction.dropDeep),
        rationale: 'Опустить опорника ближе к защитникам: появится дополнительный адресат для короткого выхода из-под прессинга.',
        evaluation: spec,
      ));
    }
    final gks = ctx.userPlayers.where((p) => p.slot == 'GK').toList();
    if (gks.isNotEmpty) {
      add(_instructionAction(
        ctx,
        group: 'gk',
        player: gks.first,
        instruction: const PlayerInstruction.gkDistribution('long'),
        allowReplaceType: true,
        rationale: 'Вратарю — длинный ввод: перепрыгнуть первую волну прессинга и выиграть борьбу за мяч на чужой половине.',
        evaluation: spec,
      ));
    }
    if (ctx.userPlan.formation != '4-4-2' && ctx.userResolved.slots.length == 11) {
      add(_formationAction(
        ctx,
        group: 'formation',
        formation: '4-4-2',
        rationale: 'Перейти на 4-4-2: два форварда дадут длинные адресаты и растянут линии соперника.',
        evaluation: spec,
      ));
    }

    return _finalizeAlert(
      ctx,
      problemKey: key,
      title: 'Не выходим из-под прессинга',
      evidence: 'Потери в своей трети: $turnovers за ${user.possessions} владений (${(rate * 100).round()}%). '
          'Прессинг соперника: ${_n(press, 1)}.',
      detail: 'Соперник душит наш выход из обороны. Помогут более прямой пас, опустившийся опорник или длинный ввод вратаря.',
      severity: AssistantSeverity.important,
      candidates: candidates,
    );
  }

  AssistantRecommendation? _detectLowBlock(AssistantContext ctx) {
    const key = 'low_block';
    final user = ctx.userMetrics;
    if (ctx.minute < 15 || user.possessions < 22) return null;
    if (user.finalThirdEntries < 5 || user.shots > 1) return null;
    final lowLine = ctx.opponentProfile.lineIndex <= -0.5;
    if (!lowLine && user.finalThirdEntries < 7) return null;

    final spec = EvaluationSpec(
      metric: EvaluationMetric.ownShots,
      higherIsBetter: true,
      metricLabel: 'наши удары по воротам',
    );
    final candidates = <_ActionCandidate>[];
    void add(_ActionCandidate? c) {
      if (c != null) candidates.add(c);
    }

    add(_settingAction(
      ctx,
      group: 'width',
      title: 'Ширина: широкая',
      rationale: 'Растянуть низкий блок по ширине и освободить зоны для обострения с флангов.',
      evaluation: spec,
      width: 2,
    ));
    add(_settingAction(
      ctx,
      group: 'tempo',
      title: 'Темп: высокий',
      rationale: 'Ускорить доставку мяча вперёд, пока соперник не успевает перестроиться в обороне.',
      evaluation: spec,
      tempo: 2,
    ));

    final creators = ctx.userPlayers.where((p) => const {'AM', 'CM'}.contains(p.slot)).toList()
      ..sort((a, b) => _overallOf(b).compareTo(_overallOf(a)));
    if (creators.isNotEmpty) {
      add(_instructionAction(
        ctx,
        group: 'through',
        player: creators.first,
        instruction: const PlayerInstruction(IndividualInstruction.throughBalls),
        rationale: 'Искать разрезающий пас: против насыщенной обороны решают передачи вразрез, а не перекатывание мяча.',
        evaluation: spec,
      ));
    }
    final attackers = ctx.userPlayers.where((p) => const {'ST', 'LW', 'RW', 'AM'}.contains(p.slot)).toList()
      ..sort((a, b) => _overallOf(b).compareTo(_overallOf(a)));
    if (attackers.isNotEmpty) {
      add(_instructionAction(
        ctx,
        group: 'shoot',
        player: attackers.first,
        instruction: const PlayerInstruction(IndividualInstruction.shootMore),
        rationale: 'Чаще бить: при плотной обороне нужно создавать больше ударов, даже из-за пределов штрафной.',
        evaluation: spec,
      ));
    }
    final plan = ctx.userPlan;
    if (ctx.userResolved.slots.length == 11 && const {'4-3-3', '4-2-3-1', '4-1-4-1'}.contains(plan.formation)) {
      add(_formationAction(
        ctx,
        group: 'formation',
        formation: '4-4-2',
        rationale: 'Перейти на 4-4-2: два форварда в штрафной создадут дополнительную угрозу против низкого блока.',
        evaluation: spec,
      ));
    }

    return _finalizeAlert(
      ctx,
      problemKey: key,
      title: 'Не получается вскрыть низкий блок',
      evidence: 'Владеем мячом, но входов в финальную треть — ${user.finalThirdEntries} за ${user.possessions} владений, ударов — ${user.shots}. '
          'Соперник играет низкой линией (${_n(ctx.opponentProfile.lineIndex, 1)}).',
      detail: 'Не хватает ширины, темпа и обострения. Попробуйте растянуть оборону или добавить игрока в штрафную.',
      severity: AssistantSeverity.important,
      candidates: candidates,
    );
  }

  AssistantRecommendation? _detectWeakFlank(AssistantContext ctx, {int? forceSide}) {
    final user = ctx.userMetrics;
    if (ctx.minute < 10 || user.possessions < 14) return null;
    final totalEntries = user.finalThirdEntries;
    final userProfile = ctx.userProfile;
    final oppProfile = ctx.opponentProfile;

    _FlankCase? buildCase(int corridor) {
      final isLeft = corridor == 0;
      final defensiveSlots = isLeft ? const {'LB', 'LM'} : const {'RB', 'RM'};
      final weakestDefenders = ctx.opponentPlayers.where((p) => defensiveSlots.contains(p.slot)).toList()
        ..sort((a, b) {
          final aBad = (a.yellowCards > 0 ? 2 : 0) + (a.energy < 55 ? 1 : 0);
          final bBad = (b.yellowCards > 0 ? 2 : 0) + (b.energy < 55 ? 1 : 0);
          if (aBad != bBad) return bBad.compareTo(aBad);
          return a.energy.compareTo(b.energy);
        });
      AssistantPlayer? weakDef;
      if (weakestDefenders.isNotEmpty) {
        final d = weakestDefenders.first;
        if (d.yellowCards > 0 || d.energy < 55) weakDef = d;
      }
      final edge = userProfile.attackByChannel[corridor] - oppProfile.defenseByChannel[corridor];
      final ownEntries = user.corridorEntries(corridor);
      final focusNow = isLeft ? ctx.userPlan.attackFocus == 'left' : ctx.userPlan.attackFocus == 'right';
      final lowUsage = totalEntries >= 4 && ownEntries / max(1, totalEntries) < 0.25 && !focusNow;
      final triggered = weakDef != null || (edge >= 4.0 && lowUsage);
      if (!triggered) return null;
      final score = (weakDef != null ? 3.0 : 0.0) + edge + (lowUsage ? 1.0 : 0.0) + (weakDef != null ? (1.0 - weakDef.energy / 100.0) : 0.0);
      return _FlankCase(
        corridor: corridor,
        sideKey: isLeft ? 'left' : 'right',
        weakDefender: weakDef,
        edge: edge,
        ownEntries: ownEntries,
        totalEntries: totalEntries,
        score: score,
      );
    }

    _FlankCase? chosen;
    if (forceSide != null) {
      chosen = buildCase(forceSide);
    } else {
      final left = buildCase(0);
      final right = buildCase(2);
      if (left != null && right != null) {
        chosen = left.score >= right.score ? left : right;
      } else {
        chosen = left ?? right;
      }
    }
    if (chosen == null) return null;

    final isLeft = chosen.corridor == 0;
    final problemKey = 'weak_flank:${chosen.sideKey}';
    final sideName = isLeft ? 'левый' : 'правый';
    final spec = EvaluationSpec(
      metric: isLeft ? EvaluationMetric.ownLeftEntries : EvaluationMetric.ownRightEntries,
      higherIsBetter: true,
      metricLabel: 'входы в финальную треть через $sideName фланг',
    );
    final weak = chosen.weakDefender;
    final evidence = weak != null
        ? 'Их ${weak.shortName} (${weak.slot}) ${weak.yellowCards > 0 ? 'играет на жёлтой' : 'устал: запас сил ${weak.energy.round()}%'}. '
            'Перевес нашей атаки над их обороной в этом коридоре: ${_signed(chosen.edge, 0)}.'
        : 'Перевес нашей атаки над их обороной в ${isLeft ? 'левом' : 'правом'} коридоре ${_signed(chosen.edge, 0)}, '
            'но туда пришлось только ${chosen.ownEntries} из ${chosen.totalEntries} входов в финальную треть.';

    final candidates = <_ActionCandidate>[];
    void add(_ActionCandidate? c) {
      if (c != null) candidates.add(c);
    }

    final focusKey = isLeft ? 'left' : 'right';
    add(_settingAction(
      ctx,
      group: 'focus',
      title: 'Акцент атаки: через $sideName фланг',
      rationale: 'Перенести больше атак на $sideName фланг, где у соперника слабее оборона или не хватает свежести.',
      evaluation: spec,
      attackFocus: focusKey,
      scoreBonus: 0.08,
    ));
    if (ctx.userPlan.width < 2) {
      add(_settingAction(
        ctx,
        group: 'width',
        title: 'Ширина: широкая',
        rationale: 'Шире раскрывать фланги и растягивать оборону соперника.',
        evaluation: spec,
        width: 2,
      ));
    }

    final wideSlots = isLeft ? const ['LW', 'LM', 'LB'] : const ['RW', 'RM', 'RB'];
    final widePlayers = ctx.userPlayers.where((p) => wideSlots.contains(p.slot)).toList()
      ..sort((a, b) => _overallOf(b).compareTo(_overallOf(a)));
    if (widePlayers.isNotEmpty) {
      final winger = widePlayers.first;
      if (const {'LW', 'RW', 'LM', 'RM'}.contains(winger.slot)) {
        add(_instructionAction(
          ctx,
          group: 'wide',
          player: winger,
          instruction: const PlayerInstruction(IndividualInstruction.stayWide),
          rationale: '${winger.shortName} шире открывается на фланге: растянет оборону и получит больше мяча в свободной зоне.',
          evaluation: spec,
        ));
        add(_instructionAction(
          ctx,
          group: 'dribble',
          player: winger,
          instruction: const PlayerInstruction(IndividualInstruction.dribbleMore),
          rationale: '${winger.shortName} чаще идёт в обыгрыш: против уставшего или подсевшего на жёлтую опекуна это создаёт лишние моменты.',
          evaluation: spec,
        ));
      }
    }

    return _finalizeAlert(
      ctx,
      problemKey: problemKey,
      title: 'Слабое место соперника — $sideName фланг',
      evidence: evidence,
      detail: 'Есть смысл нагрузить этот фланг: активнее атаковать через него и дать вингеру больше свободы в единоборствах.',
      severity: weak != null && (weak.yellowCards > 0 || weak.energy < 40) ? AssistantSeverity.important : AssistantSeverity.info,
      candidates: candidates,
    );
  }

  AssistantRecommendation? _detectFatigue(AssistantContext ctx) {
    const key = 'fatigue';
    if (ctx.minute < 55 || ctx.minute >= 88) return null;
    final outfield = ctx.userPlayers.where((p) => p.slot != 'GK').toList();
    if (outfield.isEmpty) return null;
    final avg = outfield.fold<double>(0, (sum, p) => sum + p.energy) / outfield.length;
    final sorted = [...outfield]..sort((a, b) => a.energy.compareTo(b.energy));
    final lowest = sorted.first;
    // Порог синхронизирован с реальным расходом сил движка (~25–35 за матч):
    // раньше <55/<40 при дрейфе -0.78/мин были практически недостижимы.
    if (avg >= 68 && lowest.energy >= 50) return null;

    final spec = EvaluationSpec(
      metric: EvaluationMetric.teamEnergy,
      higherIsBetter: true,
      metricLabel: 'средний запас сил полевых игроков',
      windowMinutes: 6,
      minSample: 1,
      naturalDriftPerMinute: -0.35,
    );
    final candidates = <_ActionCandidate>[];
    void add(_ActionCandidate? c) {
      if (c != null) candidates.add(c);
    }

    add(_substitutionAction(
      ctx,
      outPlayer: lowest,
      group: 'sub',
      rationale: 'Свежие ноги вместо уставшего ${lowest.shortName}: команда добавит интенсивности в концовке.',
      evaluation: spec,
      heuristicGain: 0.06,
    ));
    if (ctx.userPlan.pressing > 0) {
      add(_settingAction(
        ctx,
        group: 'pressing',
        title: 'Прессинг: ниже',
        rationale: 'Снизить прессинг, чтобы команда экономнее расходовала силы. Цена — меньше давления на соперника.',
        evaluation: spec,
        pressing: max(0, ctx.userPlan.pressing - 1),
        minGain: -0.06,
      ));
    }

    return _finalizeAlert(
      ctx,
      problemKey: key,
      title: 'Команда просела физически',
      evidence: 'Средний запас сил полевых игроков — ${avg.round()}%; самый уставший — ${lowest.shortName} '
          '(${_slotLabel(lowest.slot)}, ${lowest.energy.round()}%).',
      detail: 'Пора освежить состав или снять лишний прессинг, пока соперник не воспользовался падением темпа и единоборств.',
      severity: lowest.energy < 32 || avg < 48 ? AssistantSeverity.important : AssistantSeverity.info,
      candidates: candidates,
    );
  }

  AssistantRecommendation? _detectYellowRisk(AssistantContext ctx, {String? forcePlayerId}) {
    if (ctx.minute < 20) return null;
    List<AssistantPlayer> pool;
    if (forcePlayerId != null) {
      pool = ctx.userPlayers.where((p) => p.playerId == forcePlayerId && p.yellowCards >= 1 && p.slot != 'GK').toList();
    } else {
      pool = ctx.userPlayers.where((p) => p.yellowCards >= 1 && p.slot != 'GK').toList();
    }
    if (pool.isEmpty) return null;
    pool.sort((a, b) {
      final aDef = const {'CB', 'LB', 'RB', 'DM', 'CM'}.contains(a.slot) ? 0 : 1;
      final bDef = const {'CB', 'LB', 'RB', 'DM', 'CM'}.contains(b.slot) ? 0 : 1;
      if (aDef != bDef) return aDef.compareTo(bDef);
      return a.energy.compareTo(b.energy);
    });
    final player = pool.first;
    final problemKey = 'yellow_card:${player.playerId}';
    final spec = EvaluationSpec(
      metric: EvaluationMetric.ownFouls,
      higherIsBetter: false,
      metricLabel: 'наши фолы',
      windowMinutes: 8,
      minSample: 4,
    );
    final candidates = <_ActionCandidate>[];
    void add(_ActionCandidate? c) {
      if (c != null) candidates.add(c);
    }

    add(_instructionAction(
      ctx,
      group: 'ease',
      player: player,
      instruction: const PlayerInstruction(IndividualInstruction.easeOffTackle),
      allowReplace: true,
      minGain: -0.06,
      scoreBonus: 0.06,
      rationale: '${player.shortName} осторожнее идёт в отбор: снимаем риск второй жёлтой. Цена — меньше выигранных единоборств.',
      evaluation: spec,
    ));
    if (ctx.userPlan.pressing > 0) {
      add(_settingAction(
        ctx,
        group: 'pressing',
        title: 'Прессинг: ниже',
        rationale: 'Снизить общий прессинг, чтобы не подставлять игрока с жёлтой под новые фолы.',
        evaluation: spec,
        pressing: max(0, ctx.userPlan.pressing - 1),
        minGain: -0.03,
      ));
    }
    add(_substitutionAction(
      ctx,
      outPlayer: player,
      group: 'sub',
      rationale: 'Убрать с поля игрока с жёлтой: замена снимет риск удаления и освежит позицию.',
      evaluation: spec,
      heuristicGain: 0.005,
    ));

    return _finalizeAlert(
      ctx,
      problemKey: problemKey,
      title: '${player.shortName} рискует получить вторую жёлтую',
      evidence: '${player.shortName} (${_slotLabel(player.slot)}) играет на жёлтой карточке; запас сил — ${player.energy.round()}%.',
      detail: 'Стоит снизить агрессию в отборе или заменить игрока, пока он не оставил команду в меньшинстве.',
      severity: AssistantSeverity.important,
      candidates: candidates,
    );
  }

  AssistantRecommendation? _detectUnderPressure(AssistantContext ctx) {
    const key = 'under_pressure';
    if (ctx.minute < 20) return null;
    // Ищем точку 12–20 минут назад по накопленным наблюдениям.
    _MetricObservation? windowStart;
    for (final obs in _observations) {
      if (obs.minute <= ctx.minute - 12) {
        windowStart = obs;
        break;
      }
    }
    if (windowStart == null) return null;
    final elapsed = ctx.minute - windowStart.minute;
    if (elapsed < 12) return null;
    final oppXgDelta = ctx.opponentMetrics.xg - windowStart.opponentXg;
    final ownXgDelta = ctx.userMetrics.xg - windowStart.ownXg;
    final oppShotsDelta = ctx.opponentMetrics.shots - windowStart.opponentShots;
    final ownShotsDelta = ctx.userMetrics.shots - windowStart.ownShots;
    final xgBehind = oppXgDelta >= 0.35 && oppXgDelta - ownXgDelta >= 0.25;
    final shotsBehind = oppShotsDelta >= ownShotsDelta + 1 && oppXgDelta > ownXgDelta + 0.1;
    if (!xgBehind && !shotsBehind) return null;

    final spec = EvaluationSpec(
      metric: EvaluationMetric.opponentXg,
      higherIsBetter: false,
      metricLabel: 'xG соперника на владение',
      windowMinutes: 8,
      minSample: 6,
    );
    final candidates = <_ActionCandidate>[];
    void add(_ActionCandidate? c) {
      if (c != null) candidates.add(c);
    }

    add(_settingAction(
      ctx,
      group: 'line',
      title: 'Линия обороны: ниже',
      rationale: 'Соперник создаёт больше моментов. Опустим линию и сократим пространство за спиной защитников.',
      evaluation: spec,
      defensiveLine: max(0, ctx.userPlan.defensiveLine - 1),
      minGain: -0.4,
    ));
    add(_settingAction(
      ctx,
      group: 'mentality',
      title: 'Ментальность: осторожнее',
      rationale: 'Сделать игру компактнее и надёжнее сзади, пока соперник переигрывает нас по моментам.',
      evaluation: spec,
      mentality: ctx.userPlan.mentality == 'defensive' ? null : 'cautious',
      minGain: -0.4,
    ));
    if (ctx.userPlan.pressing > 0) {
      add(_settingAction(
        ctx,
        group: 'pressing',
        title: 'Прессинг: ниже',
        rationale: 'Снизить прессинг, чтобы не оставлять сопернику свободные зоны между линиями.',
        evaluation: spec,
        pressing: max(0, ctx.userPlan.pressing - 1),
        minGain: -0.4,
      ));
    }
    final holders = ctx.userPlayers.where((p) => const {'CB', 'DM', 'CM'}.contains(p.slot)).toList()
      ..sort((a, b) => _overallOf(b).compareTo(_overallOf(a)));
    if (holders.isNotEmpty) {
      add(_instructionAction(
        ctx,
        group: 'hold',
        player: holders.first,
        instruction: const PlayerInstruction(IndividualInstruction.holdPosition),
        rationale: '${holders.first.shortName} остаётся страховать тылы, пока команда перестраивается компактнее.',
        evaluation: spec,
        minGain: -0.4,
      ));
    }
    if (ctx.userResolved.slots.length == 11 && ctx.userPlan.formation != '4-2-3-1') {
      add(_formationAction(
        ctx,
        group: 'formation',
        formation: '4-2-3-1',
        rationale: 'Перейти на 4-2-3-1: два опорных добавят плотности перед защитой.',
        evaluation: spec,
        minGain: -0.4,
      ));
    }

    return _finalizeAlert(
      ctx,
      problemKey: key,
      title: 'Соперник переигрывает нас по моментам',
      evidence: 'За последние $elapsed мин: xG соперника ${formatMetricNumber(oppXgDelta)} против нашего ${formatMetricNumber(ownXgDelta)}; '
          'удары $oppShotsDelta против $ownShotsDelta.',
      detail: 'Счёт может ещё не гореть, но моменты чаще у соперника. Имеет смысл сыграть компактнее и надёжнее сзади.',
      severity: oppXgDelta - ownXgDelta >= 0.6 ? AssistantSeverity.important : AssistantSeverity.info,
      candidates: candidates,
      intensity: max(0.5, oppXgDelta - ownXgDelta),
    );
  }

  AssistantRecommendation? _detectLateScore(AssistantContext ctx, {required bool trailing}) {
    if (ctx.minute < 70) return null;
    final diff = ctx.userScore - ctx.opponentScore;
    if (trailing) {
      if (diff >= 0) return null;
    } else {
      if (diff <= 0 || ctx.minute < 75) return null;
    }
    final key = trailing ? 'late_trailing' : 'late_leading';
    final spec = trailing
        ? EvaluationSpec(metric: EvaluationMetric.ownShots, higherIsBetter: true, metricLabel: 'наши удары по воротам')
        : EvaluationSpec(
            metric: EvaluationMetric.opponentShots,
            higherIsBetter: false,
            metricLabel: 'удары соперника по нашим воротам',
          );
    final candidates = <_ActionCandidate>[];
    void add(_ActionCandidate? c) {
      if (c != null) candidates.add(c);
    }

    if (trailing) {
      add(_settingAction(
        ctx,
        group: 'mentality',
        title: 'Ментальность: атакующая',
        rationale: 'Больше игроков и агрессии впереди: нужно отыгрываться, даже ценой риска сзади.',
        evaluation: spec,
        mentality: 'attacking',
      ));
      add(_settingAction(
        ctx,
        group: 'tempo',
        title: 'Темп: высокий',
        rationale: 'Ускорить игру и быстрее доставлять мяч в штрафную.',
        evaluation: spec,
        tempo: 2,
      ));
      add(_settingAction(
        ctx,
        group: 'width',
        title: 'Ширина: широкая',
        rationale: 'Растянуть оборону соперника и создать больше пространства для обострений.',
        evaluation: spec,
        width: 2,
      ));
      final attackers = ctx.userPlayers.where((p) => const {'ST', 'LW', 'RW', 'AM'}.contains(p.slot)).toList()
        ..sort((a, b) => _overallOf(b).compareTo(_overallOf(a)));
      if (attackers.isNotEmpty) {
        add(_instructionAction(
          ctx,
          group: 'shoot',
          player: attackers.first,
          instruction: const PlayerInstruction(IndividualInstruction.shootMore),
          rationale: 'Чаще бить по воротам: в концовке важна каждая попытка обострить игру.',
          evaluation: spec,
        ));
      }
      if (attackers.isNotEmpty) {
        add(_substitutionAction(
          ctx,
          outPlayer: attackers.reduce((a, b) => a.energy <= b.energy ? a : b),
          group: 'sub',
          rationale: 'Выпустить свежего атакующего вместо уставшего — добавит энергии впереди.',
          evaluation: spec,
          heuristicGain: 0.05,
        ));
      }
    } else {
      add(_settingAction(
        ctx,
        group: 'line',
        title: 'Линия обороны: низкая',
        rationale: 'Опустить линию и не давать сопернику пространство за спиной.',
        evaluation: spec,
        defensiveLine: 0,
      ));
      add(_settingAction(
        ctx,
        group: 'mentality',
        title: 'Ментальность: осторожная',
        rationale: 'Удержать счёт: компактнее сзади, меньше риска.',
        evaluation: spec,
        mentality: 'cautious',
      ));
      add(_settingAction(
        ctx,
        group: 'tempo',
        title: 'Темп: низкий',
        rationale: 'Спокойнее владеть мячом и не устраивать открытый футбол.',
        evaluation: spec,
        tempo: 0,
      ));
      final holders = ctx.userPlayers.where((p) => const {'CB', 'LB', 'RB', 'DM', 'CM'}.contains(p.slot)).toList()
        ..sort((a, b) => _overallOf(b).compareTo(_overallOf(a)));
      if (holders.isNotEmpty) {
        final holder = holders.first;
        add(_instructionAction(
          ctx,
          group: 'hold',
          player: holder,
          instruction: const PlayerInstruction(IndividualInstruction.holdPosition),
          rationale: '${holder.shortName} держит позицию и страхует тылы, пока команда удерживает счёт.',
          evaluation: spec,
        ));
      }
      final attackers = ctx.userPlayers.where((p) => const {'ST', 'LW', 'RW', 'AM'}.contains(p.slot)).toList();
      if (attackers.isNotEmpty) {
        add(_substitutionAction(
          ctx,
          outPlayer: attackers.reduce((a, b) => a.energy <= b.energy ? a : b),
          group: 'sub',
          rationale: 'Заменить уставшего атакующего на свежего полузащитника или защитника: больше сил для обороны.',
          evaluation: spec,
          heuristicGain: 0.045,
          preferDefensive: true,
        ));
      }
    }

    return _finalizeAlert(
      ctx,
      problemKey: key,
      title: trailing ? 'Нужно отыгрываться' : 'Нужно удержать счёт',
      evidence: trailing
          ? 'Уступаем в счёте на ${ctx.minute}-й минуте; ударов по воротам — ${ctx.userMetrics.shots}, входов в финальную треть — ${ctx.userMetrics.finalThirdEntries}.'
          : 'Ведём в счёте на ${ctx.minute}-й минуте; соперник нанёс ${ctx.opponentMetrics.shots} удар(ов) и всё чаще владеет мячом.',
      detail: trailing
          ? 'Самое время добавить агрессии впереди: больше темпа, ширины и свежих атакующих игроков.'
          : 'Пора подумать о надёжности сзади: ниже линия, спокойнее темп и свежие ноги в обороне.',
      severity: AssistantSeverity.important,
      candidates: candidates,
    );
  }

  // ---------------------------------------------------------------------------
  // Кандидаты действий
  // ---------------------------------------------------------------------------

  _ActionCandidate? _settingAction(
    AssistantContext ctx, {
    required String group,
    required String title,
    required String rationale,
    required EvaluationSpec evaluation,
    String? mentality,
    int? pressing,
    int? tempo,
    int? width,
    int? passingStyle,
    int? defensiveLine,
    String? attackFocus,
    double minGain = 0.002,
    double scoreBonus = 0,
  }) {
    final plan = ctx.userPlan;
    final orders = CoachOrders(
      mentality: mentality != null && mentality != plan.mentality ? mentality : null,
      pressing: pressing != null && pressing != plan.pressing ? pressing.clamp(0, 2) : null,
      tempo: tempo != null && tempo != plan.tempo ? tempo.clamp(0, 2) : null,
      width: width != null && width != plan.width ? width.clamp(0, 2) : null,
      passingStyle: passingStyle != null && passingStyle != plan.passingStyle ? passingStyle.clamp(0, 2) : null,
      defensiveLine: defensiveLine != null && defensiveLine != plan.defensiveLine ? defensiveLine.clamp(0, 2) : null,
      attackFocus: attackFocus != null && attackFocus != plan.attackFocus ? attackFocus : null,
    );
    if (orders.isEmpty) return null;
    final newPlan = plan.copyWith(
      mentality: orders.mentality ?? plan.mentality,
      pressing: orders.pressing ?? plan.pressing,
      tempo: orders.tempo ?? plan.tempo,
      width: orders.width ?? plan.width,
      passingStyle: orders.passingStyle ?? plan.passingStyle,
      defensiveLine: orders.defensiveLine ?? plan.defensiveLine,
      attackFocus: orders.attackFocus ?? plan.attackFocus,
    );
    final changes = _describeChanges(plan, newPlan);
    return _ActionCandidate(
      group: group,
      title: title,
      rationale: rationale,
      changes: changes,
      orders: orders,
      evaluation: evaluation,
      plan: newPlan,
      minGain: minGain,
      scoreBonus: scoreBonus,
    );
  }

  _ActionCandidate? _formationAction(
    AssistantContext ctx, {
    required String group,
    required String formation,
    required String rationale,
    required EvaluationSpec evaluation,
    double minGain = 0.002,
  }) {
    if (formation == ctx.userPlan.formation || ctx.userResolved.slots.length != 11) return null;
    if (!formationSlots.containsKey(formation)) return null;
    final remapped = _remapLineup(ctx, formation);
    if (remapped.length != 11) return null;
    final newPlan = ctx.userPlan.copyWith(formation: formation, lineup: remapped);
    final changes = _describeChanges(ctx.userPlan, newPlan);
    if (changes.isEmpty) changes.add('схема: ${ctx.userPlan.formation} → $formation');
    return _ActionCandidate(
      group: group,
      title: 'Схема: $formation',
      rationale: rationale,
      changes: changes,
      orders: CoachOrders(formation: formation),
      evaluation: evaluation,
      plan: newPlan,
      minGain: minGain,
    );
  }

  List<String> _remapLineup(AssistantContext ctx, String newFormation) {
    final slots = formationSlots[newFormation];
    if (slots == null) return const [];
    final players = ctx.userResolved.slots.map((s) => s.player).toList(growable: false);
    if (players.length != 11) return const [];
    final used = <String>{};
    final result = <String>[];
    for (final slot in slots) {
      Player? best;
      var bestScore = double.negativeInfinity;
      for (final p in players) {
        if (used.contains(p.id)) continue;
        final familiarity = slotFamiliarity(positions: p.positions, primaryPosition: p.primaryPosition, slot: slot);
        final score = familiarity * 100.0 + ratingForSlot(p, slot) * 0.35 + (p.positions.contains(slot) ? 6.0 : 0.0);
        if (score > bestScore) {
          bestScore = score;
          best = p;
        }
      }
      if (best == null) return const [];
      used.add(best.id);
      result.add(best.id);
    }
    return result;
  }

  _ActionCandidate? _instructionAction(
    AssistantContext ctx, {
    required String group,
    required AssistantPlayer player,
    required PlayerInstruction instruction,
    required String rationale,
    required EvaluationSpec evaluation,
    String? title,
    bool allowReplace = false,
    bool allowReplaceType = false,
    double minGain = 0.002,
    double scoreBonus = 0,
  }) {
    if (!instruction.isValid || !instruction.type.isAllowedForSlot(player.slot)) return null;
    if (ctx.userResolved.slots.length != 11) return null;
    final limit = instructionLimitForSlot(player.slot);
    final current = List<PlayerInstruction>.of(player.instructions);
    final duplicateIndex = current.indexWhere((i) => i.type == instruction.type);
    if (duplicateIndex >= 0) {
      if (!allowReplaceType) return null;
      current.removeAt(duplicateIndex);
    }
    String? removedLabel;
    if (current.length >= limit) {
      if (!allowReplace) return null;
      removedLabel = _instructionLabel(current.removeLast());
    }
    final finalList = [...current, instruction];
    final newInstructions = <String, List<PlayerInstruction>>{
      ...ctx.userPlan.playerInstructions,
      player.playerId: List<PlayerInstruction>.unmodifiable(finalList),
    };
    final newPlan = ctx.userPlan.copyWith(playerInstructions: newInstructions);
    final added = _instructionLabel(instruction);
    final changes = <String>[
      '${player.shortName}: +$added${removedLabel == null ? '' : ' (−$removedLabel)'}',
    ];
    return _ActionCandidate(
      group: group,
      title: title ?? '${player.shortName}: ${added.toLowerCase()}',
      rationale: rationale,
      changes: changes,
      orders: CoachOrders(playerInstructions: {player.playerId: finalList}),
      evaluation: evaluation,
      plan: newPlan,
      minGain: minGain,
      scoreBonus: scoreBonus,
    );
  }

  _ActionCandidate? _substitutionAction(
    AssistantContext ctx, {
    required AssistantPlayer outPlayer,
    required String group,
    required String rationale,
    required EvaluationSpec evaluation,
    required double heuristicGain,
    bool preferDefensive = false,
  }) {
    if (ctx.userSubsRemaining <= 0 || ctx.userBench.isEmpty) return null;
    Player? best;
    var bestScore = double.negativeInfinity;
    for (final p in ctx.userBench) {
      if (p.id == outPlayer.playerId) continue;
      // Вратаря можно заменить только вратарём, полевого — только полевым.
      if (outPlayer.slot == 'GK' && p.positionGroup != 'GK') continue;
      if (outPlayer.slot != 'GK' && p.positionGroup == 'GK') continue;
      final familiarity = slotFamiliarity(positions: p.positions, primaryPosition: p.primaryPosition, slot: outPlayer.slot);
      var score = familiarity * 60.0 + ratingForSlot(p, outPlayer.slot) * 0.4 + p.overall * 0.2;
      if (preferDefensive && p.positionGroup == 'FWD') score -= 25.0;
      if (score > bestScore) {
        bestScore = score;
        best = p;
      }
    }
    if (best == null) return null;
    final incoming = best;
    return _ActionCandidate(
      group: group,
      title: 'Замена: ${outPlayer.shortName} → ${incoming.shortName}',
      rationale: rationale,
      changes: ['замена: ${outPlayer.shortName} → ${incoming.shortName}'],
      orders: CoachOrders(substitutions: [
        MatchSubstitution(outPlayerId: outPlayer.playerId, inPlayerId: incoming.id),
      ]),
      evaluation: evaluation,
      plan: null,
      heuristicGain: heuristicGain,
    );
  }

  // ---------------------------------------------------------------------------
  // Оценка кандидатов, выбор основного и альтернативного
  // ---------------------------------------------------------------------------

  _Gain? _evaluatePlanGain(AssistantContext ctx, TacticalPlan plan) {
    try {
      ResolvedTacticalPlan resolved;
      if (ctx.userResolved.slots.length == 11) {
        resolved = ResolvedTacticalPlan.resolve(
          data: data,
          state: state,
          clubId: ctx.userClubId,
          plan: plan,
          useUserSelection: true,
          energy: {for (final p in ctx.userPlayers) p.playerId: p.energy},
        );
      } else {
        resolved = ResolvedTacticalPlan(
          plan: plan,
          clubId: ctx.userClubId,
          slots: ctx.userResolved.slots,
          bench: ctx.userResolved.bench,
          autoFilled: false,
        );
      }
      final userCohesion = CohesionEngine.teamCohesion(
        state,
        resolved.slots.map((slot) => slot.player.id),
      );
      final oppCohesion = CohesionEngine.teamCohesion(
        state,
        ctx.opponentResolved.slots.map((slot) => slot.player.id),
      );
      final baseUserCohesion = CohesionEngine.teamCohesion(
        state,
        ctx.userResolved.slots.map((slot) => slot.player.id),
      );
      final context = MatchContext(
        includeHomeAdvantage: true,
        minute: ctx.minute,
        homeScore: ctx.userIsHome ? ctx.userScore : ctx.opponentScore,
        awayScore: ctx.userIsHome ? ctx.opponentScore : ctx.userScore,
      );
      ExpectedMatch evaluate(ResolvedTacticalPlan userResolved, double userCoh) => TacticalModel.expected(
            home: ctx.userIsHome ? userResolved : ctx.opponentResolved,
            away: ctx.userIsHome ? ctx.opponentResolved : userResolved,
            context: context,
            homeCohesion: ctx.userIsHome ? userCoh : oppCohesion,
            awayCohesion: ctx.userIsHome ? oppCohesion : userCoh,
          );
      final baseExpected = evaluate(ctx.userResolved, baseUserCohesion);
      final expected = evaluate(resolved, userCohesion);
      final baseUserXg = ctx.userIsHome ? baseExpected.home.xg : baseExpected.away.xg;
      final baseOppXg = ctx.userIsHome ? baseExpected.away.xg : baseExpected.home.xg;
      final newUserXg = ctx.userIsHome ? expected.home.xg : expected.away.xg;
      final newOppXg = ctx.userIsHome ? expected.away.xg : expected.home.xg;
      final gain = (newUserXg - newOppXg) - (baseUserXg - baseOppXg);
      final risk = ((max(0.0, -(newUserXg - baseUserXg)) + max(0.0, newOppXg - baseOppXg)) / 0.25).clamp(0.0, 1.0).toDouble();
      return _Gain(
        gain: gain,
        risk: risk,
        newUserXg: newUserXg,
        newOppXg: newOppXg,
        deltaUserXg: newUserXg - baseUserXg,
        deltaOpponentXg: newOppXg - baseOppXg,
      );
    } catch (_) {
      return null;
    }
  }

  AssistantRecommendation? _finalizeAlert(
    AssistantContext ctx, {
    required String problemKey,
    required String title,
    required String evidence,
    required String detail,
    required AssistantSeverity severity,
    required List<_ActionCandidate> candidates,
    double intensity = 1,
  }) {
    final tried = _triedGroups[problemKey] ?? const <String>{};
    final ranked = <_ActionCandidate>[];
    for (var i = 0; i < candidates.length; i++) {
      final c = candidates[i];
      if (tried.contains(c.group)) continue;
      if (_conflictsWithInstructions(ctx, c)) continue;
      if (c.plan != null) {
        final gain = _evaluatePlanGain(ctx, c.plan!);
        if (gain == null) continue;
        if (gain.gain < c.minGain) continue;
        c.gain = gain.gain;
        c.risk = gain.risk;
        c.deltaUserXg = gain.deltaUserXg;
        c.deltaOpponentXg = gain.deltaOpponentXg;
        c.score = gain.gain - 0.02 * gain.risk + c.scoreBonus;
      } else if (c.heuristicGain != null) {
        c.gain = c.heuristicGain!;
        c.risk = 0;
        c.score = c.gain! + c.scoreBonus;
      } else {
        continue;
      }
      c.order = i;
      ranked.add(c);
    }
    if (ranked.isEmpty) return null;
    ranked.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      if (byScore != 0) return byScore;
      return a.order.compareTo(b.order);
    });
    final primary = ranked.first;
    _ActionCandidate? alternative;
    for (final c in ranked.skip(1)) {
      if (c.group != primary.group) {
        alternative = c;
        break;
      }
    }
    // Если строгий порог отсеял все остальные группы, всё равно показываем
    // запасной вариант: игрок сам решит, пробовать ли его, а интерфейс
    // обещает альтернативу рядом с основной рекомендацией.
    if (alternative == null) {
      for (final c in candidates) {
        if (c.group == primary.group) continue;
        if (tried.contains(c.group)) continue;
        if (_conflictsWithInstructions(ctx, c)) continue;
        if (c.plan == null && c.heuristicGain == null) continue;
        if (c.plan != null) {
          final gain = _evaluatePlanGain(ctx, c.plan!);
          if (gain == null) continue;
          c.gain = gain.gain;
          c.risk = gain.risk;
          c.deltaUserXg = gain.deltaUserXg;
          c.deltaOpponentXg = gain.deltaOpponentXg;
        } else {
          c.gain = c.heuristicGain!;
          c.risk = 0;
        }
        alternative = c;
        break;
      }
    }
    _alertSeq++;
    final alertId = 'alert:$problemKey:$_alertSeq';
    AssistantAction toAction(_ActionCandidate c, String suffix) {
      final expert = c.plan == null && c.heuristicGain != null;
      final expected = expert
          ? 'Экспертная оценка (свежесть/роль): эффект около ${formatMetricSigned((c.gain ?? 0) * 10, digits: 2)} к балансу моментов.'
          : 'Ожидаемо на 10 владений: баланс xG ${formatMetricSigned((c.gain ?? 0) * 10, digits: 2)}, '
              'наши xG ${formatMetricSigned((c.deltaUserXg ?? 0) * 10, digits: 2)}, '
              'их xG ${formatMetricSigned((c.deltaOpponentXg ?? 0) * 10, digits: 2)}.';
      final riskText = _riskSummary(ctx, c);
      return AssistantAction(
        id: '$alertId:$suffix',
        group: c.group,
        title: c.title,
        rationale: c.rationale,
        changes: List<String>.unmodifiable(c.changes),
        orders: c.orders,
        evaluation: c.evaluation,
        expectedEffect: expected,
        riskSummary: riskText,
        expertEstimate: expert,
      );
    }

    return AssistantRecommendation(
      id: alertId,
      problemKey: problemKey,
      title: title,
      evidence: evidence,
      detail: detail,
      severity: severity,
      primary: toAction(primary, 'primary'),
      alternative: alternative == null ? null : toAction(alternative, 'alternative'),
      metricIntensity: intensity,
    );
  }

  /// Проверка совместимости рекомендации с уже выданными указаниями.
  bool _conflictsWithInstructions(AssistantContext ctx, _ActionCandidate c) {
    final instructions = <IndividualInstruction>{};
    for (final p in ctx.userPlayers) {
      for (final i in p.instructions) {
        instructions.add(i.type);
      }
    }
    final newPressing = c.orders.pressing;
    if (newPressing != null && newPressing < ctx.userPlan.pressing && instructions.contains(IndividualInstruction.pressAggressive)) {
      return true;
    }
    final newWidth = c.orders.width;
    if (newWidth != null && newWidth == 0 && instructions.contains(IndividualInstruction.stayWide)) {
      return true;
    }
    if (c.orders.mentality == 'cautious' || c.orders.mentality == 'defensive') {
      if (instructions.contains(IndividualInstruction.runsBehind) && c.orders.tempo == 2) return true;
    }
    return false;
  }

  String _riskSummary(AssistantContext ctx, _ActionCandidate c) {
    final risk = c.risk;
    final label = risk <= 0.2 ? 'низкий' : (risk <= 0.55 ? 'средний' : 'высокий');
    final reasons = <String>[];
    final orders = c.orders;
    if (orders.pressing != null && orders.pressing! < ctx.userPlan.pressing) {
      reasons.add('ниже прессинг — меньше давления на соперника');
    }
    if (orders.defensiveLine != null && orders.defensiveLine! < ctx.userPlan.defensiveLine) {
      reasons.add('ниже линия — отдаём территорию');
    }
    if (orders.tempo != null && orders.tempo! > ctx.userPlan.tempo) {
      reasons.add('выше темп — больше потерь мяча');
    }
    if (orders.mentality == 'attacking' || orders.mentality == 'positive') {
      reasons.add('больше игроков впереди — остаётся пространство сзади');
    }
    if (orders.mentality == 'cautious' || orders.mentality == 'defensive') {
      reasons.add('осторожнее впереди — меньше моментов у своих ворот');
    }
    if (orders.attackFocus == 'left' || orders.attackFocus == 'right') {
      reasons.add('одно направление атаки легче перекрыть');
    }
    if (c.plan == null && c.heuristicGain != null) {
      reasons.add('замена меняет сыгранность и структуру');
    }
    if (reasons.isEmpty) reasons.add('возможное ухудшение моментов');
    return 'Риск $label (${(risk * 100).round()}%): ${reasons.join('; ')}.';
  }

  void _presentAlert(AssistantContext ctx, AssistantRecommendation rec) {
    _activeAlert = rec;
    _lastAlertMinute = ctx.minute;
    // Если та же проблема уже есть в ленте — не дублируем карточку, а
    // обновляем её (например, при изменившемся Evidence).
    for (var i = _messages.length - 1; i >= 0; i--) {
      final existing = _messages[i];
      if (existing.kind == AssistantMessageKind.alert && existing.problemKey == rec.problemKey) {
        if (existing.evidence == rec.evidence && existing.title == rec.title) {
          _messages[i] = AssistantMessage(
            id: existing.id,
            minute: existing.minute,
            kind: existing.kind,
            severity: rec.severity,
            title: rec.title,
            body: rec.detail,
            evidence: rec.evidence,
            recommendation: rec,
            problemKey: rec.problemKey,
          );
        } else {
          _messages[i] = AssistantMessage(
            id: existing.id,
            minute: ctx.minute,
            kind: existing.kind,
            severity: rec.severity,
            title: rec.title,
            body: rec.detail,
            evidence: rec.evidence,
            recommendation: rec,
            problemKey: rec.problemKey,
          );
        }
        return;
      }
    }
    _addMessage(
      ctx,
      kind: AssistantMessageKind.alert,
      severity: rec.severity,
      title: rec.title,
      body: rec.detail,
      evidence: rec.evidence,
      recommendation: rec,
      problemKey: rec.problemKey,
    );
  }

  // ---------------------------------------------------------------------------
  // Проверка эффекта
  // ---------------------------------------------------------------------------

  _EvalReading _readMetric(EvaluationMetric metric, AssistantContext ctx) {
    _EvalReading rate(num count, num sample) {
      final s = max(1.0, sample.toDouble());
      final c = count.toDouble();
      return _EvalReading(value: c / s, count: c, sample: s, isLevel: false);
    }

    switch (metric) {
      case EvaluationMetric.opponentCentralEntries:
        return rate(ctx.opponentMetrics.corridorEntries(1), ctx.opponentMetrics.possessions);
      case EvaluationMetric.opponentLeftEntries:
        return rate(ctx.opponentMetrics.corridorEntries(0), ctx.opponentMetrics.possessions);
      case EvaluationMetric.opponentRightEntries:
        return rate(ctx.opponentMetrics.corridorEntries(2), ctx.opponentMetrics.possessions);
      case EvaluationMetric.ownCentralEntries:
        return rate(ctx.userMetrics.corridorEntries(1), ctx.userMetrics.possessions);
      case EvaluationMetric.ownLeftEntries:
        return rate(ctx.userMetrics.corridorEntries(0), ctx.userMetrics.possessions);
      case EvaluationMetric.ownRightEntries:
        return rate(ctx.userMetrics.corridorEntries(2), ctx.userMetrics.possessions);
      case EvaluationMetric.ownShots:
        return rate(ctx.userMetrics.shots, ctx.userMetrics.possessions);
      case EvaluationMetric.opponentShots:
        return rate(ctx.opponentMetrics.shots, ctx.opponentMetrics.possessions);
      case EvaluationMetric.ownBuildUpTurnovers:
        return rate(ctx.userMetrics.turnoversOwnThird, ctx.userMetrics.possessions);
      case EvaluationMetric.ownFouls:
        return rate(ctx.userMetrics.fouls, max(1, ctx.minute));
      case EvaluationMetric.teamEnergy:
        final outfield = ctx.userPlayers.where((p) => p.slot != 'GK').toList();
        final avg = outfield.isEmpty ? 0.0 : outfield.fold<double>(0, (s, p) => s + p.energy) / outfield.length;
        return _EvalReading(value: avg, count: avg, sample: 1, isLevel: true);
      case EvaluationMetric.ownXg:
        return rate(ctx.userMetrics.xg, ctx.userMetrics.possessions);
      case EvaluationMetric.opponentXg:
        return rate(ctx.opponentMetrics.xg, ctx.opponentMetrics.possessions);
    }
  }

  _EvalOutcome _evaluateOutcome(_EvaluationState eval, AssistantContext ctx, _EvalReading current, int elapsed) {
    final spec = eval.spec;
    if (current.isLevel) {
      final postValue = current.value;
      final benchmark = eval.baselineValue + spec.naturalDriftPerMinute * elapsed;
      final delta = postValue - benchmark;
      // Для энергетических действий «сработало» требует заметного превышения
      // естественного дрейфа, а не любого положительного отклонения.
      final threshold = spec.metric == EvaluationMetric.teamEnergy ? 3.0 : 1.5;
      final verdict = delta >= threshold
          ? AssistantVerdict.worked
          : (delta >= (spec.metric == EvaluationMetric.teamEnergy ? 1.0 : 0.2)
              ? AssistantVerdict.partial
              : (delta <= -2.5 ? AssistantVerdict.worse : AssistantVerdict.noEffect));
      return _EvalOutcome(
        verdict: verdict,
        dataSufficient: true,
        isLevel: true,
        preValue: eval.baselineCount,
        postValue: postValue,
        benchmark: benchmark,
        elapsedMinutes: elapsed,
      );
    }
    final postCount = current.count - eval.baselineCount;
    final postSample = current.sample - eval.baselineSample;
    final preRate = eval.baselineValue;
    final sufficient = postSample >= spec.minSample;
    if (!sufficient) {
      return _EvalOutcome(
        verdict: AssistantVerdict.insufficient,
        dataSufficient: false,
        isLevel: false,
        preRate: preRate,
        postRate: postSample <= 0 ? preRate : postCount / max(1.0, postSample),
        preCount: eval.baselineCount,
        preSample: eval.baselineSample,
        postCount: max(0.0, postCount),
        postSample: max(0.0, postSample),
        elapsedMinutes: elapsed,
      );
    }
    final postRate = postCount / max(1.0, postSample);
    final signed = spec.higherIsBetter ? postRate - preRate : preRate - postRate;
    final relative = signed / max(preRate.abs(), 0.02);
    AssistantVerdict verdict;
    if (relative >= 0.18) {
      verdict = AssistantVerdict.worked;
    } else if (relative >= 0.05) {
      verdict = AssistantVerdict.partial;
    } else if (relative <= -0.15) {
      verdict = AssistantVerdict.worse;
    } else {
      verdict = AssistantVerdict.noEffect;
    }
    return _EvalOutcome(
      verdict: verdict,
      dataSufficient: sufficient,
      isLevel: false,
      preRate: preRate,
      postRate: postRate,
      preCount: eval.baselineCount,
      preSample: eval.baselineSample,
      postCount: postCount,
      postSample: postSample,
      elapsedMinutes: elapsed,
    );
  }

  String _sampleUnit(EvaluationSpec spec) => spec.metric == EvaluationMetric.ownFouls ? 'мин' : 'владений';

  String _metricNumbers(_EvaluationState eval, _EvalReading current, int elapsed) {
    final spec = eval.spec;
    final unit = _sampleUnit(spec);
    if (current.isLevel) {
      final benchmark = eval.baselineValue + spec.naturalDriftPerMinute * elapsed;
      return 'средний запас сил — ${eval.baselineCount.round()}% → ${current.value.round()}% '
          '(естественное снижение дало бы к этой минуте ~${benchmark.round()}%)';
    }
    final postCount = current.count - eval.baselineCount;
    final postSample = current.sample - eval.baselineSample;
    return '${spec.metricLabel}: ${eval.baselineCount.round()} за ${eval.baselineSample.round()} $unit → '
        '${postCount.round()} за ${postSample.round()} $unit';
  }

  void _addVerdict(AssistantContext ctx, _EvaluationState eval, _EvalOutcome outcome) {
    final spec = eval.spec;
    final unit = _sampleUnit(spec);
    String numbers;
    if (outcome.isLevel) {
      numbers = 'средний запас сил — ${eval.baselineCount.round()}% → ${outcome.postValue.round()}% '
          '(естественное снижение дало бы к этой минуте ~${outcome.benchmark!.round()}%)';
    } else {
      numbers = '${spec.metricLabel}: ${outcome.preCount.round()} за ${outcome.preSample.round()} $unit → '
          '${outcome.postCount.round()} за ${outcome.postSample.round()} $unit';
    }
    final String verdictTitle;
    final String conclusion;
    switch (outcome.verdict) {
      case AssistantVerdict.worked:
        verdictTitle = 'Проверка эффекта: сработало';
        conclusion = 'Похоже, изменение сработало — оставляем.';
        break;
      case AssistantVerdict.partial:
        verdictTitle = 'Проверка эффекта: есть признаки улучшения';
        conclusion = outcome.dataSufficient
            ? 'Эффект есть, но пока не решающий: стоит посмотреть ещё несколько минут.'
            : 'Выборка небольшая, вывод осторожный: улучшение намечается, но данных пока мало.';
        break;
      case AssistantVerdict.worse:
        verdictTitle = 'Проверка эффекта: стало хуже';
        conclusion = 'Стало хуже. Лучше откатить изменение или выбрать другой вариант.';
        break;
      case AssistantVerdict.noEffect:
      case AssistantVerdict.reset:
        verdictTitle = 'Проверка эффекта: без явного улучшения';
        conclusion = outcome.dataSufficient
            ? 'Явного улучшения нет. Попробуем другой вариант.'
            : 'Данных пока мало, вывод предварительный.';
        break;
      case AssistantVerdict.insufficient:
        verdictTitle = 'Проверка эффекта: данных пока мало';
        final got = outcome.postSample.round();
        final needed = spec.minSample;
        conclusion = 'Данных пока мало ($got $unit из нужных $needed). '
            'Оценка предварительная, по этой выборке не делаем вывод «не сработало»; '
            'помощник продолжит наблюдать.';
        break;
    }
    final confidenceLine = outcome.verdict == AssistantVerdict.insufficient
        ? 'Уверенность: предварительно (выборка меньше нужной).'
        : (outcome.dataSufficient
            ? 'Уверенность: выборка достаточная.'
            : 'Уверенность: предварительно.');
    _addMessage(
      ctx,
      kind: AssistantMessageKind.verdict,
      severity: outcome.verdict == AssistantVerdict.worse || outcome.verdict == AssistantVerdict.noEffect
          ? AssistantSeverity.important
          : AssistantSeverity.info,
      title: verdictTitle,
      body: 'Проверили изменение «${eval.action.title}» (${eval.startMinute}\'–${ctx.minute}\'): $numbers. '
          '$confidenceLine $conclusion${ctx.talkNote.isEmpty ? '' : ' ${ctx.talkNote}.'}',
      verdict: outcome.verdict,
      problemKey: eval.problemKey,
      relatedActionTitle: eval.action.title,
    );
  }

  List<String> _describeChanges(TacticalPlan before, TacticalPlan after) {
    final changes = <String>[];
    if (before.formation != after.formation) changes.add('схема: ${before.formation} → ${after.formation}');
    if (before.mentality != after.mentality) {
      changes.add('ментальность: ${mentalityLabelsRu[before.mentality] ?? before.mentality} → ${mentalityLabelsRu[after.mentality] ?? after.mentality}');
    }
    if (before.pressing != after.pressing) changes.add('прессинг: ${pressingLabelsRu[before.pressing]} → ${pressingLabelsRu[after.pressing]}');
    if (before.tempo != after.tempo) changes.add('темп: ${tempoLabelsRu[before.tempo]} → ${tempoLabelsRu[after.tempo]}');
    if (before.width != after.width) changes.add('ширина: ${widthLabelsRu[before.width]} → ${widthLabelsRu[after.width]}');
    if (before.passingStyle != after.passingStyle) {
      changes.add('стиль паса: ${passingStyleLabelsRu[before.passingStyle]} → ${passingStyleLabelsRu[after.passingStyle]}');
    }
    if (before.defensiveLine != after.defensiveLine) {
      changes.add('линия обороны: ${defensiveLineLabelsRu[before.defensiveLine]} → ${defensiveLineLabelsRu[after.defensiveLine]}');
    }
    if (before.attackFocus != after.attackFocus) {
      changes.add('акцент атаки: ${attackFocusLabelsRu[before.attackFocus]} → ${attackFocusLabelsRu[after.attackFocus]}');
    }
    return changes;
  }

  String _instructionLabel(PlayerInstruction instruction) {
    if (instruction.type == IndividualInstruction.manMark) {
      final name = data.playerById(instruction.targetPlayerId ?? '')?.shortName ?? instruction.targetPlayerId ?? '?';
      return 'опека $name';
    }
    if (instruction.type == IndividualInstruction.gkDistribution) {
      return 'ввод мяча ${instruction.value == 'long' ? 'длинный' : 'короткий'}';
    }
    return instruction.type.label.toLowerCase();
  }

  AssistantPlayer? _opponentTopThreat(AssistantContext ctx) {
    final oppProfile = ctx.opponentProfile;
    if (oppProfile.attackImpact.isEmpty) return null;
    final id = oppProfile.attackImpact.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
    for (final p in ctx.opponentPlayers) {
      if (p.playerId == id) return p;
    }
    return null;
  }

  double _overallOf(AssistantPlayer p) => data.playerById(p.playerId)?.overall.toDouble() ?? 60.0;

  void _addMessage(
    AssistantContext ctx, {
    required AssistantMessageKind kind,
    required AssistantSeverity severity,
    required String title,
    required String body,
    String? evidence,
    AssistantVerdict? verdict,
    AssistantRecommendation? recommendation,
    String? problemKey,
    String? relatedActionTitle,
  }) {
    _messages.add(AssistantMessage(
      id: _nextId++,
      minute: ctx.minute,
      kind: kind,
      severity: severity,
      title: title,
      body: body,
      evidence: evidence,
      verdict: verdict,
      recommendation: recommendation,
      problemKey: problemKey,
      relatedActionTitle: relatedActionTitle,
    ));
    _unread++;
  }

  void _recordObservation(AssistantContext ctx) {
    if (_observations.isNotEmpty && _observations.last.minute == ctx.minute) {
      _observations[_observations.length - 1] = _MetricObservation(
        minute: ctx.minute,
        ownXg: ctx.userMetrics.xg,
        opponentXg: ctx.opponentMetrics.xg,
        ownShots: ctx.userMetrics.shots,
        opponentShots: ctx.opponentMetrics.shots,
      );
      return;
    }
    if (_observations.isNotEmpty && _observations.last.minute > ctx.minute) return;
    _observations.add(_MetricObservation(
      minute: ctx.minute,
      ownXg: ctx.userMetrics.xg,
      opponentXg: ctx.opponentMetrics.xg,
      ownShots: ctx.userMetrics.shots,
      opponentShots: ctx.opponentMetrics.shots,
    ));
    if (_observations.length > 60) {
      _observations.removeRange(0, _observations.length - 50);
    }
  }

  double _problemStrength(String problemKey, AssistantContext ctx) {
    if (problemKey == 'central') {
      return ctx.opponentMetrics.corridorEntries(1).toDouble() + ctx.opponentMetrics.corridorShots(1) * 2.0;
    }
    if (problemKey == 'buildup') return ctx.userMetrics.turnoversOwnThird.toDouble();
    if (problemKey == 'low_block') return ctx.userMetrics.finalThirdEntries.toDouble() + ctx.userMetrics.possessions * 0.1;
    if (problemKey.startsWith('weak_flank')) return ctx.userMetrics.finalThirdEntries.toDouble();
    if (problemKey == 'fatigue') {
      final outfield = ctx.userPlayers.where((p) => p.slot != 'GK').toList();
      if (outfield.isEmpty) return 1;
      final avg = outfield.fold<double>(0, (s, p) => s + p.energy) / outfield.length;
      return max(1.0, 100.0 - avg);
    }
    if (problemKey.startsWith('yellow_card')) return 1.0;
    if (problemKey == 'late_trailing' || problemKey == 'late_leading') return ctx.minute.toDouble();
    if (problemKey == 'under_pressure') {
      return (ctx.opponentMetrics.xg - ctx.userMetrics.xg).abs() + ctx.opponentMetrics.shots * 0.1;
    }
    return 1.0;
  }

  bool _isDismissed(String problemKey, AssistantContext ctx) {
    final suppressedUntil = _suppressedUntil[problemKey];
    if (suppressedUntil != null) {
      if (ctx.minute >= suppressedUntil) {
        _suppressedUntil.remove(problemKey);
        _failedAttempts.remove(problemKey);
      } else {
        return true;
      }
    }
    final until = _dismissedUntil[problemKey];
    if (until == null) return false;
    if (ctx.minute >= until) {
      _dismissedUntil.remove(problemKey);
      _dismissedStrength.remove(problemKey);
      return false;
    }
    final previous = _dismissedStrength[problemKey] ?? 0;
    final current = _problemStrength(problemKey, ctx);
    // Существенное ухудшение (примерно +50%) снимает паузу раньше срока.
    if (previous > 0 && current >= previous * 1.5 && current > previous + 0.01) {
      _dismissedUntil.remove(problemKey);
      _dismissedStrength.remove(problemKey);
      return false;
    }
    return true;
  }

  /// Сводка перерыва: детерминированно из текущих метрик и предматчевого ожидания.
  HalfTimeSummary buildHalfTimeSummary(
    AssistantContext ctx, {
    PreMatchExpectation? expectation,
  }) {
    final user = ctx.userMetrics;
    final opp = ctx.opponentMetrics;
    final totalPossession = user.possessionSeconds + opp.possessionSeconds;
    final userPossessionPct = totalPossession <= 0
        ? (ctx.userExpected.possession * 100).round().clamp(0, 100)
        : ((user.possessionSeconds / totalPossession) * 100).round().clamp(0, 100);
    final outfield = ctx.userPlayers.where((p) => p.slot != 'GK').toList()
      ..sort((a, b) => a.energy.compareTo(b.energy));
    final tired = [
      for (final p in outfield.take(2))
        if (p.energy < 65) '${p.shortName} (${_slotLabel(p.slot)}, ${p.energy.round()}%)',
    ];
    final booked = [
      for (final p in ctx.userPlayers)
        if (p.yellowCards > 0) '${p.shortName} (${_slotLabel(p.slot)})',
    ];
    final oppEntries = [for (var c = 0; c < 3; c++) opp.corridorEntries(c)];
    final oppShotsBy = [for (var c = 0; c < 3; c++) opp.corridorShots(c)];

    final worked = [
      for (final m in _messages)
        if (m.kind == AssistantMessageKind.verdict && m.verdict == AssistantVerdict.worked)
          m.relatedActionTitle ?? m.title,
    ];

    final comparison = <String>[];
    if (expectation != null) {
      comparison.add(
        'К перерыву xG ${formatMetricNumber(user.xg)} — ${formatMetricNumber(opp.xg)} '
        '(прогноз на матч: ${formatMetricNumber(expectation.userExpectedXg)} — ${formatMetricNumber(expectation.opponentExpectedXg)}).',
      );
      comparison.add(
        'Владение $userPossessionPct% (прогноз ${formatMetricNumber(expectation.userPossession * 100, digits: 0)}%).',
      );
    }

    // До двух конкретных предложений на второй тайм.
    final suggestions = <AssistantRecommendation>[];
    final usedKeys = <String>{};
    for (final key in const [
      'central',
      'buildup',
      'under_pressure',
      'low_block',
      'weak_flank',
      'fatigue',
      'yellow_card',
      'late_trailing',
      'late_leading',
    ]) {
      if (suggestions.length >= 2) break;
      final rec = _detectProblem(key, ctx);
      if (rec == null) continue;
      if (!usedKeys.add(rec.problemKey)) continue;
      if (_isDismissed(rec.problemKey, ctx)) continue;
      suggestions.add(rec);
    }
    if (suggestions.isEmpty) {
      final fallback = <AssistantRecommendation>[];
      if (ctx.userScore < ctx.opponentScore) {
        final attacking = _detectLateScore(ctx.copyWith(minute: 76), trailing: true);
        if (attacking != null) fallback.add(attacking);
      } else if (ctx.userScore > ctx.opponentScore) {
        final holding = _detectLateScore(ctx.copyWith(minute: 78), trailing: false);
        if (holding != null) fallback.add(holding);
      }
      suggestions.addAll(fallback.take(2 - suggestions.length));
    }

    String corridorBreakdown(List<int> values) => values.join('/');

    final lines = <String>[
      'Счёт ${ctx.userScore}–${ctx.opponentScore}; xG ${formatMetricNumber(user.xg)} — ${formatMetricNumber(opp.xg)}, '
          'удары ${user.shots} (в створ ${user.shotsOnTarget}) — ${opp.shots} (в створ ${opp.shotsOnTarget}).',
      'Владение $userPossessionPct% — ${100 - userPossessionPct}%. '
          'Входы соперника в финальную треть по коридорам (левый/центр/правый): ${corridorBreakdown(oppEntries)}'
          '${oppEntries.reduce(max) > 0 ? ', чаще всего — ${corridorLabelRu(oppEntries.indexOf(oppEntries.reduce(max)))}' : ''}.',
      'Наши потери в своей трети: ${user.turnoversOwnThird}.',
      if (tired.isNotEmpty) 'Уставшие: ${tired.join(', ')}.',
      if (booked.isNotEmpty) 'С жёлтой: ${booked.join(', ')}.',
      if (worked.isNotEmpty) 'Уже сработало: ${worked.join(', ')}.',
      if (ctx.talkNote.isNotEmpty) '${ctx.talkNote}.',
      ...comparison,
    ];
    return HalfTimeSummary(
      minute: ctx.minute,
      userScore: ctx.userScore,
      opponentScore: ctx.opponentScore,
      userXg: user.xg,
      opponentXg: opp.xg,
      userShots: user.shots,
      opponentShots: opp.shots,
      userShotsOnTarget: user.shotsOnTarget,
      opponentShotsOnTarget: opp.shotsOnTarget,
      userPossessionPct: userPossessionPct,
      opponentEntriesByCorridor: List.unmodifiable(oppEntries),
      opponentShotsByCorridor: List.unmodifiable(oppShotsBy),
      ownTurnoversOwnThird: user.turnoversOwnThird,
      tiredPlayers: List.unmodifiable(tired),
      bookedPlayers: List.unmodifiable(booked),
      workedNotes: List.unmodifiable(worked),
      comparisonLines: List.unmodifiable(comparison),
      suggestions: List.unmodifiable(suggestions),
      text: lines.join(' '),
    );
  }

  /// Дублирует сводку перерыва в ленту помощника.
  void addHalfTimeMessage(AssistantContext ctx, HalfTimeSummary summary) {
    _addMessage(
      ctx,
      kind: AssistantMessageKind.info,
      severity: AssistantSeverity.info,
      title: 'Сводка первого тайма',
      body: summary.text,
    );
  }

  /// «Разобрать сейчас»: отчёт по текущим метрикам без ожидания кулдауна.
  /// Не создаёт алертов и не меняет текущую оценку эффекта.
  AssistantManualReview manualReview(AssistantContext ctx, {bool addMessage = true}) {
    final user = ctx.userMetrics;
    final opp = ctx.opponentMetrics;
    final totalPossession = user.possessionSeconds + opp.possessionSeconds;
    final userPossessionPct = totalPossession <= 0
        ? (ctx.userExpected.possession * 100).round().clamp(0, 100)
        : ((user.possessionSeconds / totalPossession) * 100).round().clamp(0, 100);
    final oppEntries = [for (var c = 0; c < 3; c++) opp.corridorEntries(c)];
    final maxEntries = oppEntries.reduce(max);
    final dangerousCorridor = maxEntries > 0 ? corridorLabelRu(oppEntries.indexOf(maxEntries)) : null;
    final outfield = ctx.userPlayers.where((p) => p.slot != 'GK').toList()
      ..sort((a, b) => a.energy.compareTo(b.energy));
    final lines = <String>[
      if (_evaluation != null)
        'Идёт проверка эффекта: «${_evaluation!.action.title}» наблюдается по метрике '
            '«${_evaluation!.spec.metricLabel}» до ${pendingEvaluation!.endMinute}-й минуты, '
            'текущий разбор её не меняет.',
      'Счёт ${ctx.userScore}–${ctx.opponentScore}, xG ${formatMetricNumber(user.xg)} — ${formatMetricNumber(opp.xg)}, '
          'удары ${user.shots} (в створ ${user.shotsOnTarget}) — ${opp.shots} (в створ ${opp.shotsOnTarget}), владение $userPossessionPct%.',
      'Входы в финальную треть: у нас ${user.corridorEntries(0)}/${user.corridorEntries(1)}/${user.corridorEntries(2)} '
          '(левый/центр/правый), у соперника ${oppEntries.join('/')}'
          '${dangerousCorridor == null ? '' : ', опаснее всего — $dangerousCorridor'}.',
      'Потери в своей трети: ${user.turnoversOwnThird}; фолы: ${user.fouls} — ${opp.fouls}.',
      if (outfield.isNotEmpty)
        'Средний запас сил полевых: ${(outfield.fold<double>(0, (s, p) => s + p.energy) / outfield.length).round()}%; '
            'самый уставший — ${outfield.first.shortName} (${outfield.first.energy.round()}%).',
      if (_messages.any((m) => m.kind == AssistantMessageKind.verdict && m.verdict == AssistantVerdict.reset))
        'Были сброшенные проверки эффекта — условия менялись.',
      if (ctx.talkNote.isNotEmpty) '${ctx.talkNote}.',
    ];
    final body = lines.join(' ');
    if (addMessage) {
      _addMessage(
        ctx,
        kind: AssistantMessageKind.info,
        severity: AssistantSeverity.info,
        title: 'Разбор на ${ctx.minute}-й минуте',
        body: body,
      );
    }
    return AssistantManualReview(
      title: 'Разбор на ${ctx.minute}-й минуте',
      body: body,
      evaluationInProgress: _evaluation != null,
    );
  }
}

class _MetricObservation {
  const _MetricObservation({
    required this.minute,
    required this.ownXg,
    required this.opponentXg,
    required this.ownShots,
    required this.opponentShots,
  });

  final int minute;
  final double ownXg;
  final double opponentXg;
  final int ownShots;
  final int opponentShots;
}

class _FlankCase {
  _FlankCase({
    required this.corridor,
    required this.sideKey,
    required this.weakDefender,
    required this.edge,
    required this.ownEntries,
    required this.totalEntries,
    required this.score,
  });

  final int corridor;
  final String sideKey;
  final AssistantPlayer? weakDefender;
  final double edge;
  final int ownEntries;
  final int totalEntries;
  final double score;
}

class _ActionCandidate {
  _ActionCandidate({
    required this.group,
    required this.title,
    required this.rationale,
    required this.changes,
    required this.orders,
    required this.evaluation,
    this.plan,
    this.minGain = 0.002,
    this.heuristicGain,
    this.scoreBonus = 0,
  });

  double? deltaUserXg;
  double? deltaOpponentXg;

  final String group;
  final String title;
  final String rationale;
  final List<String> changes;
  final CoachOrders orders;
  final EvaluationSpec evaluation;
  final TacticalPlan? plan;
  final double minGain;
  final double? heuristicGain;
  final double scoreBonus;

  double? gain;
  double risk = 0;
  double score = 0;
  int order = 0;
}

class _Gain {
  const _Gain({
    required this.gain,
    required this.risk,
    required this.newUserXg,
    required this.newOppXg,
    required this.deltaUserXg,
    required this.deltaOpponentXg,
  });

  final double gain;
  final double risk;
  final double newUserXg;
  final double newOppXg;
  final double deltaUserXg;
  final double deltaOpponentXg;
}

class _EvalReading {
  const _EvalReading({required this.value, required this.count, required this.sample, required this.isLevel});

  final double value;
  final double count;
  final double sample;
  final bool isLevel;
}

class _EvalOutcome {
  const _EvalOutcome({
    required this.verdict,
    required this.dataSufficient,
    required this.isLevel,
    this.preRate = 0,
    this.postRate = 0,
    this.preCount = 0,
    this.preSample = 0,
    this.postCount = 0,
    this.postSample = 0,
    this.preValue = 0,
    this.postValue = 0,
    this.benchmark,
    required this.elapsedMinutes,
  });

  final AssistantVerdict verdict;
  final bool dataSufficient;
  final bool isLevel;
  final double preRate;
  final double postRate;
  final double preCount;
  final double preSample;
  final double postCount;
  final double postSample;
  final double preValue;
  final double postValue;
  final double? benchmark;
  final int elapsedMinutes;
}

class _EvaluationState {
  _EvaluationState({
    required this.problemKey,
    required this.action,
    required this.spec,
    required this.startMinute,
    required this.baselineValue,
    required this.baselineCount,
    required this.baselineSample,
    required this.userActiveAtStart,
    required this.opponentActiveAtStart,
    required this.opponentFormationAtStart,
    required this.opponentSignatureAtStart,
  });

  final String problemKey;
  final AssistantAction action;
  final EvaluationSpec spec;
  final int startMinute;
  final double baselineValue;
  final double baselineCount;
  final double baselineSample;
  final int userActiveAtStart;
  final int opponentActiveAtStart;
  final String opponentFormationAtStart;
  final String opponentSignatureAtStart;

  /// Уже предупредили, что данных мало и окно продлено.
  bool insufficientNotified = false;
}

String _slotLabel(String slot) => positionShortRu[slot] ?? slot;

String _n(double value, [int digits = 2]) => formatMetricNumber(value, digits: digits);

String _signed(double value, [int digits = 1]) => formatMetricSigned(value, digits: digits);
