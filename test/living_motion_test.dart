import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:footballmanager/app/theme.dart';
import 'package:footballmanager/app/ui/atmosphere.dart';
import 'package:footballmanager/app/ui/broadcast_widgets.dart';
import 'package:footballmanager/app/ui/charts.dart';
import 'package:footballmanager/app/ui/club_identity.dart';
import 'package:footballmanager/app/ui/motion_kit.dart';
import 'package:footballmanager/app/ui/premium_ui.dart';
import 'package:footballmanager/services/haptics.dart';
import 'package:material_ui/material_ui.dart';
import 'package:footballmanager_sim/coach_career_sim.dart';

Widget _wrap(Widget child, {bool reduce = false}) => MaterialApp(
      theme: buildAppTheme(),
      home: MotionScope(
        controller: MotionController.instance,
        child: MediaQuery(
          data: MediaQueryData(disableAnimations: reduce, size: const Size(390, 844)),
          child: Scaffold(body: child),
        ),
      ),
    );

void main() {
  test('MotionTokens и Choreography задают тайминги и каскад', () {
    expect(MotionTokens.instant, const Duration(milliseconds: 90));
    expect(MotionTokens.scene, const Duration(milliseconds: 1100));
    expect(Choreography.stagger(0), Duration.zero);
    expect(Choreography.stagger(3), const Duration(milliseconds: 135));
    expect(Choreography.slice(0.5, 0.0, 1.0), closeTo(Curves.easeOutCubic.transform(0.5), 0.001));
    expect(Choreography.slice(0.1, 0.5, 1.0), 0.0);
    expect(Choreography.slice(1.0, 0.5, 1.0), 1.0);
  });

  testWidgets('SceneTimeline проигрывает сцену и схлопывается при reduceMotion', (tester) async {
    double? value;
    await tester.pumpWidget(_wrap(
      SceneTimeline(
        duration: const Duration(milliseconds: 400),
        builder: (context, controller) {
          value = controller.progress;
          return const SizedBox.shrink();
        },
      ),
    ));
    await tester.pumpAndSettle();
    expect(value, 1.0);

    await tester.pumpWidget(_wrap(
      SceneTimeline(
        duration: const Duration(milliseconds: 400),
        builder: (context, controller) {
          value = controller.progress;
          return const SizedBox.shrink();
        },
      ),
      reduce: true,
    ));
    await tester.pump();
    expect(value, 1.0);
  });

  testWidgets('CountUp показывает финальное число и уважает reduceMotion', (tester) async {
    await tester.pumpWidget(_wrap(const CountUp(value: 42)));
    await tester.pumpAndSettle();
    expect(find.text('42'), findsOneWidget);

    await tester.pumpWidget(_wrap(const CountUp(value: 7, decimals: 1, prefix: 'x', suffix: '%')));
    await tester.pumpAndSettle();
    expect(find.text('x7.0%'), findsOneWidget);

    await tester.pumpWidget(_wrap(const CountUp(value: 99), reduce: true));
    await tester.pump();
    expect(find.text('99'), findsOneWidget);
  });

  testWidgets('графики рендерятся без исключений и показывают значения', (tester) async {
    await tester.pumpWidget(_wrap(
      SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: const [
            Sparkline(values: [1, 3, 2, 5, 4], width: 80),
            SizedBox(height: 8),
            DualBar(leftValue: 12, rightValue: 8, leftLabel: 'A', rightLabel: 'B'),
            SizedBox(height: 8),
            RadarChart(attributes: {'PAC': 80, 'SHO': 70, 'PAS': 60, 'DRI': 75, 'DEF': 50, 'PHY': 65}, size: 140),
            SizedBox(height: 8),
            RingGauge(value: 0.72, size: 64),
            SizedBox(height: 8),
            MomentumChart(values: [-0.4, 0.2, 0.8, -0.1, 0.5], width: 200),
            SizedBox(height: 8),
            PositionDelta(delta: 2),
            PositionDelta(delta: -1),
            PositionDelta(delta: 0),
          ],
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('A'), findsOneWidget);
    expect(find.text('+2'), findsOneWidget);
    expect(find.text('-1'), findsOneWidget);
    expect(find.text('72%'), findsOneWidget);
  });

  testWidgets('broadcast-виджеты: нижняя треть, тикер, печать, медаль, табло', (tester) async {
    await tester.pumpWidget(_wrap(
      SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: const [
            LowerThird(title: 'Goal', subtitle: '10 min'),
            SizedBox(height: 8),
            BroadcastTicker(items: ['A 1:0 B', 'C 2:2 D'], animate: false),
            SizedBox(height: 8),
            Stamp(label: 'DONE'),
            SizedBox(height: 8),
            Medal(label: 'MVP'),
            SizedBox(height: 8),
            ScoreBug(homeName: 'Home', awayName: 'Away', homeScore: 1, awayScore: 0, minute: "45+2'"),
            SizedBox(height: 8),
            MomentumBar(value: 0.4),
          ],
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Goal'), findsOneWidget);
    expect(find.text('DONE'), findsOneWidget);
    expect(find.text('A 1:0 B'), findsOneWidget);
    expect(find.text('1'), findsWidgets);
  });

  testWidgets('BroadcastTicker с анимацией не ломает pumpAndSettle', (tester) async {
    await tester.pumpWidget(_wrap(
      const SizedBox(
        width: 160,
        child: BroadcastTicker(items: ['Alpha', 'Beta', 'Gamma']),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  test('ClubIdentity строится из клуба и даёт читаемый акцент', () {
    final club = Club(
      id: 'club:test',
      name: 'Test FC',
      shortName: 'TFC',
      country: 'Testland',
      leagueId: 'league:test',
      city: 'Testville',
      stadium: 'Test Arena',
      capacity: 20000,
      colors: const ClubColors(primary: '#C8102E', secondary: '#FFFFFF'),
      reputation: 60,
      transferBudgetEur: 1000000,
      wageBudgetEurPerWeek: 1000,
      balanceEur: 0,
      squadValueEur: 0,
      wageBillEur: 0,
      squadOverall: 70,
      badgeAsset: '',
      preferredFormation: '4-3-3',
      preferredStyle: 'balanced',
      rivalClubIds: const [],
    );
    final identity = ClubIdentity.fromClub(club);
    expect(identity.name, 'Test FC');
    expect(identity.primary, const Color(0xFFC8102E));
    expect(identity.stadiumName, 'Test Arena');
    expect(identity.pattern, isA<KitPattern>());
    expect(identity.readableAccent, isNot(identity.primary));
  });

  testWidgets('KitPatternOverlay и CrestWatermark рендерятся', (tester) async {
    const identity = ClubIdentity(
      id: 'club:x',
      primary: Color(0xFF1B5E20),
      secondary: Color(0xFFFFFFFF),
      accent: Color(0xFF66BB6A),
      crestAsset: '',
      name: 'X',
      shortName: 'X',
      pattern: KitPattern.stripes,
      stadiumName: '',
    );
    await tester.pumpWidget(_wrap(
      const SizedBox(
        width: 200,
        height: 100,
        child: Stack(
          children: [
            Positioned.fill(child: KitPatternOverlay(identity: identity)),
            CrestWatermark(asset: 'missing.png'),
          ],
        ),
      ),
    ));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('AtmosphereScene рисует сцену и плавно меняет настроение', (tester) async {
    await tester.pumpWidget(_wrap(
      const AtmosphereScene(
        kind: AtmosphereKind.eveningStadium,
        child: Center(child: Text('hub')),
      ),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('hub'), findsOneWidget);

    await tester.pumpWidget(_wrap(
      const AtmosphereScene(
        kind: AtmosphereKind.cupNight,
        child: Center(child: Text('hub')),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(_wrap(
      const AtmosphereScene(
        kind: AtmosphereKind.trophyHall,
        child: Center(child: Text('hub')),
      ),
      reduce: true,
    ));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('SwipeDismissible срабатывает после свайпа за порог', (tester) async {
    var dismissed = false;
    await tester.pumpWidget(_wrap(
      Center(
        child: SizedBox(
          width: 220,
          child: SwipeDismissible(
            onDismissed: () => dismissed = true,
            child: const LowerThird(title: 'Event', subtitle: 'Swipe me'),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(dismissed, isFalse);
    await tester.drag(find.byType(SwipeDismissible), const Offset(40, 0));
    await tester.pumpAndSettle();
    expect(dismissed, isFalse);
    await tester.drag(find.byType(SwipeDismissible), const Offset(120, 0));
    await tester.pumpAndSettle();
    expect(dismissed, isTrue);
  });

  test('HapticsService хранит тумблер и не падает без платформенного канала', () async {
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(const MethodChannel('coachcareer/storage'), (call) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(const MethodChannel('coachcareer/storage'), null));
    final before = HapticsService.instance.enabled;
    await HapticsService.instance.setEnabled(!before);
    expect(HapticsService.instance.enabled, !before);
    await HapticsService.instance.setEnabled(before);
    await HapticsService.instance.selection();
  });
}
