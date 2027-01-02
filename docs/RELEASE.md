# Сборка, подпись и релиз Coach Career

Приложение распространяется только через **GitHub Releases** (`VitaliyGushenko/football_manager`):
APK + `update.json` + `checksums.txt`. Google Play не используется.

## 1. Ключ подписи

Ключ создаётся один раз и **не коммитится** в репозиторий (`*.jks` и `android/key.properties`
уже в `.gitignore`). Храните резервную копию ключа и паролей: без него новые APK не установятся
поверх старых.

```bash
keytool -genkeypair -v \
  -keystore android/app/football_manager.jks \
  -keyalg RSA -keysize 2048 -validity 10000 \
  -alias football_manager
```

Для локальной подписи создайте `android/key.properties`:

```properties
storePassword=ПАРОЛЬ_ХРАНИЛИЩА
keyPassword=ПАРОЛЬ_КЛЮЧА
keyAlias=football_manager
storeFile=football_manager.jks
```

`storeFile` указывается относительно `android/app/`. Если файла `key.properties` нет,
`flutter build apk --release` завершится ошибкой — релизный APK нельзя собрать с debug-подписью.
Для локальной проверки без ключа можно явно передать `-PallowDebugRelease=true`: такой APK
не обновится поверх релизного.

## 2. Секреты GitHub Actions

В настройках репозитория → **Settings → Secrets and variables → Actions** добавьте:

| Секрет | Значение |
|---|---|
| `KEYSTORE_BASE64` | `android/app/football_manager.jks`, закодированный в base64 **в одну строку** |
| `KEYSTORE_PASSWORD` | пароль хранилища ключей |
| `KEY_PASSWORD` | пароль ключа |
| `KEY_ALIAS` | `football_manager` |

Linux/macOS:

```bash
base64 -w0 android/app/football_manager.jks
```

PowerShell:

```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes('android/app/football_manager.jks'))
```

Секрет `GITHUB_TOKEN` выдаётся Actions автоматически (`permissions: contents: write` уже
прописан в workflow).

## 3. Версия и запуск релиза

Схема версии: `X.Y.Z`, `versionCode = X * 10000 + Y * 100 + Z` (например, `0.2.0 → 200`).
Для локальных сборок версию также держат в `pubspec.yaml` (`version: 0.2.0+200`).

> **Важно для обновлений:** Flutter при сборке `--split-per-abi` добавляет к
> `versionCode` каждого APK смещение архитектуры (`+1000` armeabi-v7a, `+2000`
> arm64-v8a, `+4000` x86_64). Поэтому `make_update_manifest.py` записывает в
> `update.json` `versionCode = базовый код + 4000`: так обновление видят и старые
> версии приложения, сравнивавшие код напрямую. Новые версии сравнивают
> `versionName`, а для forced/minSupported используют базовый код из имени версии,
> а не `longVersionCode` установленного APK.

Workflow `.github/workflows/android-release.yml` запускается двумя способами:

1. **Тег** — версия берётся из имени тега, а текст изменений — из сообщения тега
   (для лёгкого тега — тема коммита). Удобнее использовать аннотированный тег:

   ```bash
   git tag -a game-v0.2.1 -m "Что нового в версии 0.2.1"
   git push origin game-v0.2.1
   ```

   На Windows надёжнее задать сообщение тега из UTF-8 файла (иначе консоль может
   испортить кириллицу): `git tag -a game-v0.2.1 -F release-notes.txt`.

2. **Вручную** — Actions → **Android release** → **Run workflow**: указать версию `0.2.0`,
   признак prerelease (бета-канал) и текст изменений.

> Если сборка упала на шаге `Build release APK` из-за `429 Too Many Requests` от Maven Central,
> проверьте, что подключены зеркала: `tool/ci/mirrors.gradle` (CI) и репозитории в
> `android/build.gradle.kts` / `android/settings.gradle.kts`. Репозиторий движка Flutter
> (`storage.googleapis.com/download.flutter.io`) должен идти в списке первым, иначе запрос
> `io.flutter:*` дойдёт до Maven Central и оборвётся с 429.

Что делает workflow:

1. ставит Java 17 и Flutter 3.50.1 (Dart 3.14);
2. декодирует keystore из секрета и создаёт `android/key.properties`;
3. запускает `dart analyze`/`dart test` в `packages/sim`, `flutter analyze lib test` и `flutter test`;
4. подключает зеркала Maven (`tool/ci/mirrors.gradle`) и собирает release APK с `--split-per-abi`,
   `--obfuscate` и `--split-debug-info=build/symbols` (до трёх попыток при сбоях сети);
5. готовит ассеты релиза: `coach-career-<версия>-arm64-v8a.apk`,
   `coach-career-<версия>-armeabi-v7a.apk`, `coach-career-<версия>-x86_64.apk`,
   `update.json` (скрипт `tool/make_update_manifest.py`), `checksums.txt`, текст заметок;
6. публикует GitHub Release с тегом `game-v<версия>`; при prerelease релиз помечается как
   предварительный (бета-канал);
7. прикладывает символы обфускации артефактом `symbols-<версия>`.

## 4. Формат `update.json`

```json
{
  "versionCode": 200,
  "versionName": "0.2.0",
  "channel": "stable",
  "apkAsset": "coach-career-0.2.0.apk",
  "apkUrl": "https://github.com/VitaliyGushenko/football_manager/releases/download/game-v0.2.0/coach-career-0.2.0.apk",
  "sha256": "…",
  "sizeBytes": 55400000,
  "minSupportedVersionCode": 100,
  "force": false,
  "rolloutPercent": 100,
  "changelog": "Что изменилось…",
  "publishedAt": "2026-12-14T00:00:00Z",
  "variants": {
    "arm64-v8a": {
      "apkAsset": "coach-career-0.37.1-arm64-v8a.apk",
      "apkUrl": "https://github.com/VitaliyGushenko/football_manager/releases/download/game-v0.37.1/coach-career-0.37.1-arm64-v8a.apk",
      "sha256": "…",
      "sizeBytes": 31000000
    },
    "armeabi-v7a": { "apkAsset": "…", "apkUrl": "…", "sha256": "…", "sizeBytes": 28000000 },
    "x86_64": { "apkAsset": "…", "apkUrl": "…", "sha256": "…", "sizeBytes": 30000000 }
  }
}
```

- `variants` — APK под конкретную архитектуру (`Abi.current()`): arm64-v8a, armeabi-v7a, x86_64.
  Приложение скачивает вариант под своё устройство и проверяет его собственные `sha256`/`sizeBytes`.
  Основные поля (`apkAsset`/`apkUrl`/`sha256`/`sizeBytes`) указывают на arm64-v8a — для старых
  клиентов, ещё не знающих о `variants`. Если `variants` нет, используется основной APK.
- `channel: "beta"` (или prerelease-тег) — обновление не предлагается стабильным пользователям.
- `minSupportedVersionCode` выше текущего `versionCode` или `force: true` делает обновление
  обязательным (кнопка «Позже» скрывается).
- `sha256` и `sizeBytes` проверяются после загрузки APK; при несовпадении файл удаляется.

## 5. Как работает обновление в приложении

В главном меню откройте **«Настройки»** → секция **«Обновления и приложение»** →
**«Проверить обновления»**.

`UpdateService` (`lib/services/update/`):

1. получает текущую версию через MethodChannel `coachcareer/updater` (`getVersion`);
2. запрашивает `https://api.github.com/repos/VitaliyGushenko/football_manager/releases`
   (при ошибке — резервная лента `releases.atom`), ищет релизы с тегом `game-v*` и читает
   `update.json` из ассетов;
3. сравнивает `versionCode` и показывает changelog;
4. скачивает APK в `cacheDir/updates`, сообщает прогресс, проверяет размер и SHA-256;
5. при необходимости открывает системный экран «Установка неизвестных приложений» для Coach Career
   (`REQUEST_INSTALL_PACKAGES`), затем передаёт APK установщику через `ApkProvider`
   (`content://com.vitaliygushenko.footballmanager.updates/<файл>` с одноразовым разрешением).

При запуске выполняется проверка обновлений не чаще раза в 24 часа (`checkInterval`), а для
принудительных версий показывается блокирующий диалог. Вручную обновления проверяются из настроек.

## 6. Локальная проверка перед релизом

```bash
# ядро
cd packages/sim && dart analyze && dart test

# приложение
flutter analyze lib test
flutter test
flutter build apk --release   # build/app/outputs/flutter-apk/app-release.apk
```

Проверьте `tool/data/validate_dataset.py` (0 ошибок) и, при необходимости, баланс сезона:
`cd packages/sim && dart run tool/season_report.dart`.

## 7. Чек-лист релиза

- [ ] тесты ядра и приложения зелёные;
- [ ] версия в `pubspec.yaml` обновлена (для локальной сборки);
- [ ] ключ `football_manager.jks` и секреты GitHub на месте;
- [ ] тег `game-vX.Y.Z` отправлен или workflow запущен вручную;
- [ ] в GitHub Release лежат APK, `update.json`, `checksums.txt`;
- [ ] установка APK на устройство и обновление поверх предыдущей версии проверены.
