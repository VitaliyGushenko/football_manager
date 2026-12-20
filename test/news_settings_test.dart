import 'package:flutter_test/flutter_test.dart';
import 'package:footballmanager/app/news_settings_controller.dart';
import 'package:footballmanager/app/theme.dart';
import 'package:footballmanager/features/settings/settings_screen.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('настройки новостей: слухи, порог трансфера и сильные клубы', (tester) async {
    NewsSettingsController.instance.reset();
    addTearDown(NewsSettingsController.instance.reset);
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(MaterialApp(
      theme: buildAppTheme(),
      home: const SettingsScreen(datasetVersion: 'test', season: '2025/26'),
    ));
    await tester.pumpAndSettle();

    final rumorsToggle = find.byKey(const ValueKey('settings-news-rumors-toggle'));
    final strongToggle = find.byKey(const ValueKey('settings-news-strong-clubs-toggle'));
    final transferSlider = find.byKey(const ValueKey('settings-news-transfer-min'));
    expect(rumorsToggle, findsOneWidget);
    expect(strongToggle, findsOneWidget);
    expect(transferSlider, findsOneWidget);
    expect(NewsSettingsController.instance.preferences.showRumors, isTrue);

    await tester.ensureVisible(rumorsToggle);
    await tester.pumpAndSettle();
    await tester.tap(rumorsToggle);
    await tester.pumpAndSettle();
    expect(NewsSettingsController.instance.preferences.showRumors, isFalse);

    await tester.ensureVisible(strongToggle);
    await tester.pumpAndSettle();
    await tester.tap(strongToggle);
    await tester.pumpAndSettle();
    expect(NewsSettingsController.instance.preferences.strongClubsOnly, isTrue);

    final slider = tester.widget<Slider>(transferSlider);
    slider.onChanged!(3);
    await tester.pumpAndSettle();
    expect(NewsSettingsController.instance.preferences.minTransferFeeEur, 20000000);
    expect(find.text('от €20M'), findsOneWidget);

    expect(tester.takeException(), isNull);
  });
}
