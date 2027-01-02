# Coach Career 0.57.0 — «Обновление из игры»

Дата: 2027-01-02. Базовая версия: 0.56.0.

## Главное

- **Исправлена проверка обновлений.** Flutter при сборке `--split-per-abi`
  добавляет к `versionCode` APK смещение архитектуры (`+1000` armeabi-v7a,
  `+2000` arm64-v8a, `+4000` x86_64). Установленный APK 0.56.0 arm64 имел
  `versionCode = 7600`, а в `update.json` лежал базовый `5600`, поэтому проверка
  `5600 > 7600` всегда отвечала «установлена последняя версия». Теперь версии
  сравниваются по `versionName` и базовому коду из имени версии, а Atom-фолбэк
  больше не отбрасывает новые релизы из-за ABI-смещения.
- **Совместимость со старыми установленными версиями.** `make_update_manifest.py`
  записывает в `update.json` `versionCode = базовый + 4000`. Следующий релиз
  (0.57.0 → код 9700 в манифесте) видят даже старые 0.55/0.56 на всех ABI, так
  что обновляться можно из игры без переустановки.
- **Баннер обновления в главном меню.** При запуске игра проверяет свежий релиз
  и показывает компактный баннер «Доступно обновление» с кнопкой перехода на
  экран загрузки и установки.
- **Сохранения.** Обновление устанавливается поверх старой версии с тем же
  package name и ключом подписи; данные приложения и сейвы не удаляются.

## Технические детали

- `AppVersion.baseVersionCode` вычисляет базовый код из `versionName`;
  `UpdateInfo.isNewerThan` сравнивает `versionName`,
  `UpdateInfo.isForcedFor` — базовый код с `minSupportedVersionCode`.
- `tool/make_update_manifest.py`: константа `LEGACY_ABI_OFFSET = 4000`
  добавляется к `versionCode` манифеста.
- Новый экран `UpdateScreen` открывает секцию обновлений из главного меню и из
  диалога обязательного обновления.
- `docs/RELEASE.md` дополнен пояснением про ABI-смещение `versionCode`.

## Проверки

- `flutter analyze lib test` — без замечаний.
- `flutter test test/update_check_test.dart test/update_variants_test.dart
  test/wave0_hygiene_test.dart test/stage5_saves_updates_test.dart` — зелёные.
- `flutter test test/widget_test.dart test/theme_picker_test.dart
  test/golden_test.dart test/mobile_layout_test.dart` — зелёные.
- Добавлены регрессионные тесты: `0.56.0 / 7600 → 0.57.0 / 5700` через GitHub
  API и через Atom-фолбэк, а также проверка `isNewerThan`/`isForcedFor` при
  ABI-смещении.
