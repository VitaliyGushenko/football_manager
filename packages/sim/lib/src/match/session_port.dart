import '../analysis/assistant_engine.dart';
import '../analysis/pre_match_analysis.dart';
import '../models/club.dart';
import '../tactics/tactical_plan.dart';
import 'match_beat.dart';
import 'match_engine.dart';

/// Общий контракт сессии матча для UI/контроллера.
abstract class MatchSessionPort {
  Club get homeClub;
  Club get awayClub;
  Club get userClub;
  Club get opponentClub;
  bool get userIsHome;
  MatchPhase get phase;
  MatchSnapshot get snapshot;
  MatchReport? get report;
  HalfTimeSummary? get halfTimeSummary;
  List<MatchChangeRecord> get changes;
  TacticalPlan get userCurrentPlan;
  int get firstHalfStoppageSeconds;
  String get displayClock;
  String clockLabelAt(MatchBeat beat, double progress);

  List<AssistantMessage> get assistantMessages;
  AssistantRecommendation? get activeAssistantAlert;
  AssistantEvaluationInfo? get pendingAssistantEvaluation;
  int get assistantUnreadCount;
  void markAssistantRead();
  void queueAssistantAction(AssistantRecommendation recommendation, AssistantAction action);
  void dismissAssistantAlert();
  AssistantManualReview manualAssistantReview();
  void queueOrders(CoachOrders orders);

  PreMatchExpectation? get expectation;
}
