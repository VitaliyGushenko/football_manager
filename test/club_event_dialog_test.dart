import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:footballmanager/app/theme.dart';
import 'package:footballmanager/features/hub/hub_screen.dart';
import 'package:footballmanager/l10n/arb_consts.dart';
import 'package:footballmanager/services/data/dataset_loader.dart';
import 'package:footballmanager/services/save/save_repository.dart';
import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('событие из «Входящих»: выбор, реакция и повторное открытие не применяет эффект', (tester) async {
    tester.view.physicalSize = const Size(720, 1280);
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
      careerSeed: 41,
    );
    final template = ClubEventEngine.templateById('dressing_room_meeting')!;
    final event = ClubEvent(
      id: 'club_event:ui_test',
      templateId: template.id,
      date: isoDate(state.date),
      category: template.category,
      delivery: ClubEventDelivery.inboxChoice,
      title: template.title,
      body: 'После серии неудач лидеры просят разговора. Как поступите?',
      choices: [
        ...template.choices,
        const ClubEventChoice(
          id: 'ignore',
          label: 'Оставить без ответа',
          description: 'Не вмешиваться.',
          reaction: 'Вы решили не вмешиваться.',
        ),
      ],
      requiresAction: true,
    );
    state.clubEvents.activeEvent = event;
    final message = state.addInboxMessage(
      category: template.category,
      title: event.title,
      body: event.body,
      requiresAction: true,
      actionType: 'event',
      targetId: event.id,
      date: state.date,
    );
    final squad = TeamTalkEngine.matchdaySquad(
      data,
      state,
      CareerEngine.nextUserFixture(data, state)!,
    );
    for (final ps in squad) {
      ps.morale = 60;
    }

    final tempDir = Directory.systemTemp.createTempSync('coach_career_event_');
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });
    final repository = SaveRepository(directoryOverride: tempDir, data: base);
    await tester.pumpWidget(MaterialApp(
      theme: buildAppTheme(),
      home: HubScreen(data: data, baseData: base, initialCareer: state, repository: repository),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(ArbStrings.ui_229));
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('inbox-action-${message.id}')), findsOneWidget);
    await tester.tap(find.byKey(ValueKey('inbox-action-${message.id}')));
    await tester.pumpAndSettle();

    expect(find.text('Разговор в раздевалке'), findsOneWidget);
    expect(find.text('ВАШЕ РЕШЕНИЕ'), findsOneWidget);
    expect(find.byKey(const ValueKey('club-event-support')), findsOneWidget);
    expect(find.byKey(const ValueKey('club-event-ignore')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('club-event-support')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Игроки почувствовали поддержку'), findsOneWidget);
    expect(find.byKey(const ValueKey('club-event-continue')), findsOneWidget);
    expect(find.text('ЧТО ИЗМЕНИЛОСЬ'), findsOneWidget);
    expect(squad.every((ps) => ps.morale > 60.0), isTrue);
    final moraleAfterChoice = squad.map((ps) => ps.morale).toList();
    await tester.tap(find.byKey(const ValueKey('club-event-continue')));
    await tester.pumpAndSettle();
    expect(state.clubEvents.activeEvent, isNull);
    expect(state.clubEvents.history.first.choiceId, 'support');
    expect(message.isRead, isTrue);
    expect(tester.takeException(), isNull);

    // Повторное открытие старого письма не запускает событие и не меняет мораль.
    await tester.tap(find.byTooltip(ArbStrings.ui_229));
    await tester.pumpAndSettle();
    if (find.byKey(ValueKey('inbox-action-${message.id}')).evaluate().isNotEmpty) {
      await tester.tap(find.byKey(ValueKey('inbox-action-${message.id}')));
      await tester.pumpAndSettle();
    }
    for (var i = 0; i < squad.length; i++) {
      expect(squad[i].morale, closeTo(moraleAfterChoice[i], 0.001));
    }
    expect(state.clubEvents.activeEvent, isNull);
    expect(tester.takeException(), isNull);
  });
}
