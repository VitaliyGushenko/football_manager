import 'package:flutter_test/flutter_test.dart';
import 'package:footballmanager/app/theme.dart';
import 'package:footballmanager/features/match/team_talk_dialog.dart';
import 'package:footballmanager/services/data/dataset_loader.dart';
import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('диалог установки: контекст, выбор, реакция и «Без разговора»', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final base = await tester.runAsync(() => DatasetLoader.load());
    expect(base, isNotNull);
    final data = base!.cloneForCareer();
    final state = CareerState.create(
      data: data,
      clubId: 'club:eng_arsenal',
      coachName: 'Тестовый тренер',
      coachNationality: 'Россия',
      coachAge: 40,
      careerSeed: 19,
    );
    CareerEngine.advanceToKickoff(data, state);
    final fixture = CareerEngine.nextUserFixture(data, state)!;
    final talk = TeamTalkEngine.preMatch(data, state, fixture);
    final squad = TeamTalkEngine.matchdaySquad(data, state, fixture);
    final squadIds = [
      for (final entry in state.players.entries)
        if (squad.any((ps) => identical(ps, entry.value))) entry.key,
    ];
    for (final id in squadIds) {
      state.players[id]!.morale = 70;
      state.players[id]!.form = 0;
    }

    String? result;
    await tester.pumpWidget(MaterialApp(
      theme: buildAppTheme(),
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: ElevatedButton(
              key: const ValueKey('open-talk'),
              onPressed: () async {
                result = await showTeamTalkDialog(
                  context,
                  talk: talk,
                  onOptionSelected: (optionId) =>
                      TeamTalkEngine.applyPreMatchDetailed(data, state, fixture, optionId),
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.byKey(const ValueKey('open-talk')));
    await tester.pumpAndSettle();

    expect(find.text('Установка на матч'), findsOneWidget);
    expect(find.text(talk.contextLines.first), findsWidgets);
    expect(talk.options.any((o) => o.id == 'none'), isTrue);

    // Выбор первого варианта показывает экран реакции с реальными именами.
    final firstOption = talk.options.first;
    await tester.tap(find.byKey(ValueKey('team-talk-${firstOption.id}')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('team-talk-reaction-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('team-talk-continue')), findsOneWidget);
    expect(find.text('ЧТО ИЗМЕНИЛОСЬ'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('team-talk-continue')));
    await tester.pumpAndSettle();
    expect(result, firstOption.id);
    expect(state.talkMemory.first.optionId, firstOption.id);

    // «Без разговора» на следующем матче не меняет мораль и форму.
    final skipFixture = Fixture(
      id: '${fixture.id}:skip',
      leagueId: fixture.leagueId,
      season: fixture.season,
      round: fixture.round,
      roundLabel: fixture.roundLabel,
      date: fixture.date,
      time: fixture.time,
      homeClubId: fixture.homeClubId,
      awayClubId: fixture.awayClubId,
      status: 'scheduled',
      homeScore: null,
      awayScore: null,
    );
    for (final id in squadIds) {
      state.players[id]!.morale = 70;
      state.players[id]!.form = 0;
    }
    final skipOutcome = TeamTalkEngine.applyPreMatchDetailed(data, state, skipFixture, 'none');
    expect(skipOutcome.skipped, isTrue);
    for (final id in squadIds) {
      expect(state.players[id]!.morale, closeTo(70, 0.001));
      expect(state.players[id]!.form, closeTo(0, 0.001));
    }
    final skipTalk = TeamTalkEngine.preMatch(data, state, skipFixture);
    expect(skipTalk.options.any((o) => o.id == 'none'), isTrue);
  });
}
