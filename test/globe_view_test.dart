import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:footballmanager/app/theme.dart';
import 'package:footballmanager/features/start/globe_view.dart';
import 'package:material_ui/material_ui.dart';

const _playableCodes = ['ENG', 'SCO', 'ESP', 'POR', 'FRA', 'GER', 'NED', 'BEL', 'ITA', 'AUT', 'TUR'];

Offset _project(double lon, double lat, Rect rect) {
  const lat0 = 51.0 * math.pi / 180.0;
  const lon0 = 15.0 * math.pi / 180.0;
  final radius = rect.shortestSide / 2 - rect.shortestSide * 0.07;
  final center = rect.center;
  final phi = lat * math.pi / 180.0;
  final lambda = lon * math.pi / 180.0;
  final x = math.cos(phi) * math.sin(lambda);
  final y = math.sin(phi);
  final z = math.cos(phi) * math.cos(lambda);
  final rightX = math.cos(lon0);
  final rightZ = -math.sin(lon0);
  final upX = -math.sin(lat0) * math.sin(lon0);
  final upY = math.cos(lat0);
  final upZ = -math.sin(lat0) * math.cos(lon0);
  final cx = x * rightX + z * rightZ;
  final cy = x * upX + y * upY + z * upZ;
  return Offset(center.dx + cx * radius, center.dy - cy * radius);
}

bool _pointInRing(double lon, double lat, List<dynamic> ring) {
  var inside = false;
  var j = ring.length - 1;
  for (var i = 0; i < ring.length; i++) {
    final a = ring[j] as List;
    final b = ring[i] as List;
    final ax = (a[0] as num).toDouble();
    final ay = (a[1] as num).toDouble();
    final bx = (b[0] as num).toDouble();
    final by = (b[1] as num).toDouble();
    if ((ay > lat) != (by > lat)) {
      final x = (bx - ax) * (lat - ay) / (by - ay) + ax;
      if (lon < x) inside = !inside;
    }
    j = i;
  }
  return inside;
}

Future<List<String>> _pumpGlobe(WidgetTester tester, {String? selected}) async {
  tester.view.physicalSize = const Size(800, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final selectedLog = <String>[];
  await tester.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(),
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 560,
            height: 560,
            child: GlobeView(
              key: const ValueKey('globe-test'),
              selectedCountryCode: selected,
              onCountryTap: selectedLog.add,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return selectedLog;
}

void main() {
  test('гео-данные глобуса содержат сушу и все играбельные страны', () {
    final raw = jsonDecode(File('assets/geo/globe_geometry.json').readAsStringSync()) as Map<String, dynamic>;
    final land = raw['land'] as List;
    expect(land.length, greaterThan(100));
    final countries = raw['countries'] as Map<String, dynamic>;
    expect(countries.keys.toSet(), containsAll(_playableCodes));
    for (final code in _playableCodes) {
      final rings = countries[code] as List;
      expect(rings, isNotEmpty, reason: 'нет контуров для $code');
      for (final ring in rings) {
        final points = ring as List;
        expect(points.length, greaterThanOrEqualTo(3));
        for (final point in points) {
          final pair = point as List;
          expect(pair.length, 2);
          final lon = (pair[0] as num).toDouble();
          final lat = (pair[1] as num).toDouble();
          expect(lon, inInclusiveRange(-180, 180));
          expect(lat, inInclusiveRange(-90, 90));
        }
      }
    }
  });

  testWidgets('глобус вращается перетаскиванием, скрывает обратную сторону и сбрасывает ракурс', (tester) async {
    await _pumpGlobe(tester);
    final eng = find.byKey(const ValueKey('globe-country-ENG'));
    expect(eng, findsOneWidget);
    final before = tester.getCenter(eng);
    final surface = find.byKey(const ValueKey('globe-surface'));
    final rect = tester.getRect(surface);

    // Тянем за океан в нижней левой части глобуса.
    final start = rect.center + Offset(-rect.width * 0.28, rect.height * 0.26);
    final gesture = await tester.startGesture(start);
    await gesture.moveBy(const Offset(60, 0));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    final after = tester.getCenter(find.byKey(const ValueKey('globe-country-ENG')));
    expect(after.dx, isNot(closeTo(before.dx, 0.5)));

    // Наклоняем глобус к южному полюсу — Европа уходит на обратную сторону,
    // пины скрываются.
    final second = await tester.startGesture(start);
    await second.moveBy(const Offset(0, -340));
    await tester.pump();
    await second.up();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('globe-country-ENG')), findsNothing);
    expect(find.byKey(const ValueKey('globe-country-ESP')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('globe-reset')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('globe-country-ENG')), findsOneWidget);
    final reset = tester.getCenter(find.byKey(const ValueKey('globe-country-ENG')));
    expect((reset - before).distance, lessThan(0.5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('жест двумя пальцами приближает глобус, сброс возвращает масштаб', (tester) async {
    await _pumpGlobe(tester);
    final surface = find.byKey(const ValueKey('globe-surface'));
    final rect = tester.getRect(surface);
    final before = (tester.getCenter(find.byKey(const ValueKey('globe-country-ENG'))) - rect.center).distance;

    final g1 = await tester.startGesture(rect.center + const Offset(-40, 0), pointer: 1);
    final g2 = await tester.startGesture(rect.center + const Offset(40, 0), pointer: 2);
    await tester.pump();
    await g1.moveTo(rect.center + const Offset(-90, 0));
    await g2.moveTo(rect.center + const Offset(90, 0));
    await tester.pump();
    await g1.up();
    await g2.up();
    await tester.pumpAndSettle();

    final zoomed = (tester.getCenter(find.byKey(const ValueKey('globe-country-ENG'))) - rect.center).distance;
    expect(zoomed, greaterThan(before * 1.05));

    await tester.tap(find.byKey(const ValueKey('globe-reset')));
    await tester.pumpAndSettle();
    final reset = (tester.getCenter(find.byKey(const ValueKey('globe-country-ENG'))) - rect.center).distance;
    expect(reset, closeTo(before, 0.5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('тап по территории играбельной страны и по флажку выбирает страну', (tester) async {
    final log = await _pumpGlobe(tester);
    final surface = find.byKey(const ValueKey('globe-surface'));
    final rect = tester.getRect(surface);

    // Ищем точку внутри Турции подальше от её флажка, чтобы проверить
    // именно выбор по полигону, а не по пину.
    final raw = jsonDecode(File('assets/geo/globe_geometry.json').readAsStringSync()) as Map<String, dynamic>;
    final turkeyRings = ((raw['countries'] as Map)['TUR'] as List).cast<List<dynamic>>();
    final pinCenters = <Offset>[
      for (final code in _playableCodes)
        if (find.byKey(ValueKey('globe-country-$code')).evaluate().isNotEmpty)
          tester.getCenter(find.byKey(ValueKey('globe-country-$code'))),
    ];
    Offset? target;
    for (var lon = 26.0; lon <= 46.0 && target == null; lon += 0.5) {
      for (var lat = 35.5; lat <= 42.5 && target == null; lat += 0.5) {
        final inside = turkeyRings.any((ring) => _pointInRing(lon, lat, ring));
        if (!inside) continue;
        final point = _project(lon, lat, rect);
        if (pinCenters.every((center) => (point - center).distance > 20)) target = point;
      }
    }
    expect(target, isNotNull);
    await tester.tapAt(target!);
    await tester.pumpAndSettle();
    expect(log, contains('TUR'));

    log.clear();
    await tester.tap(find.byKey(const ValueKey('globe-country-ENG')));
    await tester.pumpAndSettle();
    expect(log, contains('ENG'));

    // Клик мимо диска глобуса ничего не выбирает.
    log.clear();
    await tester.tapAt(rect.topLeft + const Offset(4, 4));
    await tester.pumpAndSettle();
    expect(log, isEmpty);
    expect(tester.takeException(), isNull);
  });
}
