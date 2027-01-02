// ignore_for_file: deprecated_member_use
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_ru.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('ru')];

  /// No description provided for @appTitle.
  ///
  /// In ru, this message translates to:
  /// **'Coach Career'**
  String get appTitle;

  /// No description provided for @loadingSeason.
  ///
  /// In ru, this message translates to:
  /// **'Загрузка данных сезона 2025/26…'**
  String get loadingSeason;

  /// No description provided for @loadErrorTitle.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось загрузить данные игры'**
  String get loadErrorTitle;

  /// No description provided for @retry.
  ///
  /// In ru, this message translates to:
  /// **'Повторить'**
  String get retry;

  /// No description provided for @back.
  ///
  /// In ru, this message translates to:
  /// **'Назад'**
  String get back;

  /// No description provided for @cancel.
  ///
  /// In ru, this message translates to:
  /// **'Отмена'**
  String get cancel;

  /// No description provided for @confirm.
  ///
  /// In ru, this message translates to:
  /// **'Подтвердить'**
  String get confirm;

  /// No description provided for @close.
  ///
  /// In ru, this message translates to:
  /// **'Закрыть'**
  String get close;

  /// No description provided for @diagnosticsTitle.
  ///
  /// In ru, this message translates to:
  /// **'Журнал ошибок'**
  String get diagnosticsTitle;

  /// No description provided for @diagnosticsHint.
  ///
  /// In ru, this message translates to:
  /// **'Последние ошибки приложения сохраняются локально. Пришлите журнал разработчику, если игра работает нестабильно.'**
  String get diagnosticsHint;

  /// No description provided for @diagnosticsOpen.
  ///
  /// In ru, this message translates to:
  /// **'Открыть журнал ошибок'**
  String get diagnosticsOpen;

  /// No description provided for @diagnosticsEmpty.
  ///
  /// In ru, this message translates to:
  /// **'Ошибок пока нет.'**
  String get diagnosticsEmpty;

  /// No description provided for @diagnosticsCopy.
  ///
  /// In ru, this message translates to:
  /// **'Копировать'**
  String get diagnosticsCopy;

  /// No description provided for @diagnosticsCopied.
  ///
  /// In ru, this message translates to:
  /// **'Журнал скопирован в буфер обмена.'**
  String get diagnosticsCopied;

  /// No description provided for @diagnosticsClear.
  ///
  /// In ru, this message translates to:
  /// **'Очистить'**
  String get diagnosticsClear;

  /// No description provided for @diagnosticsCleared.
  ///
  /// In ru, this message translates to:
  /// **'Журнал ошибок очищен.'**
  String get diagnosticsCleared;

  /// No description provided for @diagnosticsUnavailable.
  ///
  /// In ru, this message translates to:
  /// **'Журнал недоступен на этом устройстве.'**
  String get diagnosticsUnavailable;

  /// No description provided for @continueGame.
  ///
  /// In ru, this message translates to:
  /// **'Продолжить'**
  String get continueGame;

  /// No description provided for @loadingSave.
  ///
  /// In ru, this message translates to:
  /// **'Загрузка сохранения…'**
  String get loadingSave;

  /// No description provided for @noSavesYet.
  ///
  /// In ru, this message translates to:
  /// **'Сохранений пока нет'**
  String get noSavesYet;

  /// No description provided for @newGame.
  ///
  /// In ru, this message translates to:
  /// **'Новая игра'**
  String get newGame;

  /// No description provided for @newGameSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Выбрать страну, лигу и клуб'**
  String get newGameSubtitle;

  /// No description provided for @loadGame.
  ///
  /// In ru, this message translates to:
  /// **'Загрузить'**
  String get loadGame;

  /// No description provided for @loadGameSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Продолжить сохранённую карьеру'**
  String get loadGameSubtitle;

  /// No description provided for @settings.
  ///
  /// In ru, this message translates to:
  /// **'Настройки'**
  String get settings;

  /// No description provided for @settingsSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Оформление интерфейса'**
  String get settingsSubtitle;

  /// No description provided for @mainMenu.
  ///
  /// In ru, this message translates to:
  /// **'Главное меню'**
  String get mainMenu;

  /// No description provided for @brandSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Футбольный менеджер · сезон {season}'**
  String brandSubtitle(String season);

  /// No description provided for @brandTagline.
  ///
  /// In ru, this message translates to:
  /// **'Возглавьте клуб, постройте тактику, пройдите путь от тура к туру и впишите своё имя в историю футбола.'**
  String get brandTagline;

  /// No description provided for @statLeagues.
  ///
  /// In ru, this message translates to:
  /// **'Лиги'**
  String get statLeagues;

  /// No description provided for @statClubs.
  ///
  /// In ru, this message translates to:
  /// **'Клубы'**
  String get statClubs;

  /// No description provided for @statPlayers.
  ///
  /// In ru, this message translates to:
  /// **'Игроки'**
  String get statPlayers;

  /// No description provided for @statSeason.
  ///
  /// In ru, this message translates to:
  /// **'Сезон'**
  String get statSeason;

  /// No description provided for @featuresLine.
  ///
  /// In ru, this message translates to:
  /// **'Реальные составы 2025/26 · 2D-матч · тактика · трансферы · еврокубки'**
  String get featuresLine;

  /// No description provided for @datasetVersion.
  ///
  /// In ru, this message translates to:
  /// **'Версия датасета {version}'**
  String datasetVersion(String version);

  /// No description provided for @couldNotLoadSave.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось загрузить сохранение.'**
  String get couldNotLoadSave;

  /// No description provided for @savesTitle.
  ///
  /// In ru, this message translates to:
  /// **'Сохранения'**
  String get savesTitle;

  /// No description provided for @savesSaveSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Выберите слот для сохранения текущей карьеры'**
  String get savesSaveSubtitle;

  /// No description provided for @savesLoadSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Выберите карьеру для продолжения'**
  String get savesLoadSubtitle;

  /// No description provided for @autosave.
  ///
  /// In ru, this message translates to:
  /// **'Автосохранение'**
  String get autosave;

  /// No description provided for @autoUpdated.
  ///
  /// In ru, this message translates to:
  /// **'обновляется автоматически'**
  String get autoUpdated;

  /// No description provided for @emptySlot.
  ///
  /// In ru, this message translates to:
  /// **'Пусто'**
  String get emptySlot;

  /// No description provided for @seasonSaved.
  ///
  /// In ru, this message translates to:
  /// **'Сезон {season} · {date} · сохранено {savedAt}'**
  String seasonSaved(String season, String date, String savedAt);

  /// No description provided for @saveButton.
  ///
  /// In ru, this message translates to:
  /// **'Сохранить'**
  String get saveButton;

  /// No description provided for @overwriteButton.
  ///
  /// In ru, this message translates to:
  /// **'Перезаписать'**
  String get overwriteButton;

  /// No description provided for @loadSaveTooltip.
  ///
  /// In ru, this message translates to:
  /// **'Загрузить сохранение'**
  String get loadSaveTooltip;

  /// No description provided for @deleteSaveTooltip.
  ///
  /// In ru, this message translates to:
  /// **'Удалить сохранение'**
  String get deleteSaveTooltip;

  /// No description provided for @importSave.
  ///
  /// In ru, this message translates to:
  /// **'Импортировать сохранение'**
  String get importSave;

  /// No description provided for @importSaveTitle.
  ///
  /// In ru, this message translates to:
  /// **'Импорт сохранения'**
  String get importSaveTitle;

  /// No description provided for @importSaveHint.
  ///
  /// In ru, this message translates to:
  /// **'Вставьте код сохранения (начинается с CCSAVE1: или содержит base64).'**
  String get importSaveHint;

  /// No description provided for @slotLabel.
  ///
  /// In ru, this message translates to:
  /// **'Слот:'**
  String get slotLabel;

  /// No description provided for @slotName.
  ///
  /// In ru, this message translates to:
  /// **'Слот {slot}'**
  String slotName(int slot);

  /// No description provided for @importConfirm.
  ///
  /// In ru, this message translates to:
  /// **'Импортировать'**
  String get importConfirm;

  /// No description provided for @importSuccess.
  ///
  /// In ru, this message translates to:
  /// **'Сохранение импортировано в слот {slot}.'**
  String importSuccess(int slot);

  /// No description provided for @importFailed.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось импортировать сохранение.'**
  String get importFailed;

  /// No description provided for @exportSave.
  ///
  /// In ru, this message translates to:
  /// **'Экспортировать сохранение'**
  String get exportSave;

  /// No description provided for @exportSuccess.
  ///
  /// In ru, this message translates to:
  /// **'Код сохранения скопирован в буфер обмена.'**
  String get exportSuccess;

  /// No description provided for @exportFailed.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось экспортировать сохранение.'**
  String get exportFailed;

  /// No description provided for @refresh.
  ///
  /// In ru, this message translates to:
  /// **'Обновить'**
  String get refresh;

  /// No description provided for @saveOverwriteTitle.
  ///
  /// In ru, this message translates to:
  /// **'Перезаписать слот {slot}?'**
  String saveOverwriteTitle(int slot);

  /// No description provided for @saveOverwriteBody.
  ///
  /// In ru, this message translates to:
  /// **'Текущее сохранение ({club}, {date}) будет заменено.'**
  String saveOverwriteBody(String club, String date);

  /// No description provided for @saveSaved.
  ///
  /// In ru, this message translates to:
  /// **'Карьера сохранена в слот {slot}'**
  String saveSaved(int slot);

  /// No description provided for @deleteSlotTitle.
  ///
  /// In ru, this message translates to:
  /// **'Удалить слот {slot}?'**
  String deleteSlotTitle(int slot);

  /// No description provided for @deleteSlotBody.
  ///
  /// In ru, this message translates to:
  /// **'Сохранение будет удалено без возможности восстановления.'**
  String get deleteSlotBody;

  /// No description provided for @saveFailed.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось сохранить: {error}'**
  String saveFailed(String error);

  /// No description provided for @loadFailed.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось загрузить сохранение'**
  String get loadFailed;

  /// No description provided for @boardCupObjective.
  ///
  /// In ru, this message translates to:
  /// **'Кубок: {text}'**
  String boardCupObjective(String text);

  /// No description provided for @boardEuroObjective.
  ///
  /// In ru, this message translates to:
  /// **'Еврокубки: {text}'**
  String boardEuroObjective(String text);

  /// No description provided for @checkUpdates.
  ///
  /// In ru, this message translates to:
  /// **'Проверить обновления'**
  String get checkUpdates;

  /// No description provided for @updatesChannel.
  ///
  /// In ru, this message translates to:
  /// **'Канал обновлений'**
  String get updatesChannel;

  /// No description provided for @updateAvailable.
  ///
  /// In ru, this message translates to:
  /// **'Доступно обновление {version}'**
  String updateAvailable(String version);

  /// No description provided for @downloadUpdate.
  ///
  /// In ru, this message translates to:
  /// **'Скачать'**
  String get downloadUpdate;

  /// No description provided for @cancelDownload.
  ///
  /// In ru, this message translates to:
  /// **'Отменить'**
  String get cancelDownload;

  /// No description provided for @later.
  ///
  /// In ru, this message translates to:
  /// **'Позже'**
  String get later;

  /// No description provided for @downloading.
  ///
  /// In ru, this message translates to:
  /// **'Загрузка…'**
  String get downloading;

  /// No description provided for @themeSection.
  ///
  /// In ru, this message translates to:
  /// **'Тема оформления'**
  String get themeSection;

  /// No description provided for @themeHint.
  ///
  /// In ru, this message translates to:
  /// **'Выберите яркость и оттенок — изменения применяются сразу ко всему приложению.'**
  String get themeHint;

  /// No description provided for @followSystemTheme.
  ///
  /// In ru, this message translates to:
  /// **'Следовать системной теме'**
  String get followSystemTheme;

  /// No description provided for @activeThemeSection.
  ///
  /// In ru, this message translates to:
  /// **'Активная тема'**
  String get activeThemeSection;

  /// No description provided for @themeCardSample.
  ///
  /// In ru, this message translates to:
  /// **'Пример карточки'**
  String get themeCardSample;

  /// No description provided for @themeCardBody.
  ///
  /// In ru, this message translates to:
  /// **'Основной текст и подпись'**
  String get themeCardBody;

  /// No description provided for @themeCardButton.
  ///
  /// In ru, this message translates to:
  /// **'Кнопка'**
  String get themeCardButton;

  /// No description provided for @soundSection.
  ///
  /// In ru, this message translates to:
  /// **'Звук'**
  String get soundSection;

  /// No description provided for @backgroundMusic.
  ///
  /// In ru, this message translates to:
  /// **'Фоновая музыка'**
  String get backgroundMusic;

  /// No description provided for @soundEffects.
  ///
  /// In ru, this message translates to:
  /// **'Звуковые эффекты'**
  String get soundEffects;

  /// No description provided for @stadiumAtmosphere.
  ///
  /// In ru, this message translates to:
  /// **'Атмосфера стадиона'**
  String get stadiumAtmosphere;

  /// No description provided for @themesCount.
  ///
  /// In ru, this message translates to:
  /// **'Комбинаций тем: {count}'**
  String themesCount(int count);

  /// No description provided for @cloudSectionTitle.
  ///
  /// In ru, this message translates to:
  /// **'Облачные сохранения'**
  String get cloudSectionTitle;

  /// No description provided for @cloudSectionHint.
  ///
  /// In ru, this message translates to:
  /// **'Опционально: WebDAV (Nextcloud, Яндекс.Диск, собственный сервер). Сохранения выгружаются и загружаются из экрана сохранений.'**
  String get cloudSectionHint;

  /// No description provided for @cloudUrlHint.
  ///
  /// In ru, this message translates to:
  /// **'https://cloud.example.com/remote.php/dav/files/user/'**
  String get cloudUrlHint;

  /// No description provided for @cloudLoginHint.
  ///
  /// In ru, this message translates to:
  /// **'Логин'**
  String get cloudLoginHint;

  /// No description provided for @cloudPasswordHint.
  ///
  /// In ru, this message translates to:
  /// **'Пароль приложения'**
  String get cloudPasswordHint;

  /// No description provided for @cloudSaveButton.
  ///
  /// In ru, this message translates to:
  /// **'Сохранить'**
  String get cloudSaveButton;

  /// No description provided for @cloudTestButton.
  ///
  /// In ru, this message translates to:
  /// **'Проверить'**
  String get cloudTestButton;

  /// No description provided for @cloudSaved.
  ///
  /// In ru, this message translates to:
  /// **'Настройки облака сохранены. Кнопки облака появятся в слотах сохранений.'**
  String get cloudSaved;

  /// No description provided for @cloudDisabled.
  ///
  /// In ru, this message translates to:
  /// **'Облако отключено: укажите адрес WebDAV и логин.'**
  String get cloudDisabled;

  /// No description provided for @cloudSaveFailed.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось сохранить настройки облака: {error}'**
  String cloudSaveFailed(String error);

  /// No description provided for @cloudConnected.
  ///
  /// In ru, this message translates to:
  /// **'Соединение с облаком установлено.'**
  String get cloudConnected;

  /// No description provided for @cloudError.
  ///
  /// In ru, this message translates to:
  /// **'Ошибка облака: {message}'**
  String cloudError(String message);

  /// No description provided for @cloudConnectFailed.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось подключиться к облаку: {error}'**
  String cloudConnectFailed(String error);

  /// No description provided for @cloudUploadTooltip.
  ///
  /// In ru, this message translates to:
  /// **'Выгрузить в облако'**
  String get cloudUploadTooltip;

  /// No description provided for @cloudDownloadTooltip.
  ///
  /// In ru, this message translates to:
  /// **'Загрузить из облака'**
  String get cloudDownloadTooltip;

  /// No description provided for @cloudUploaded.
  ///
  /// In ru, this message translates to:
  /// **'Сохранение выгружено в облако (слот {slot}).'**
  String cloudUploaded(int slot);

  /// No description provided for @cloudUploadFailed.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось выгрузить сохранение: {error}'**
  String cloudUploadFailed(String error);

  /// No description provided for @cloudDownloaded.
  ///
  /// In ru, this message translates to:
  /// **'Сохранение загружено из облака в слот {slot}.'**
  String cloudDownloaded(int slot);

  /// No description provided for @cloudEmpty.
  ///
  /// In ru, this message translates to:
  /// **'В облаке нет сохранения для этого слота.'**
  String get cloudEmpty;

  /// No description provided for @cloudDownloadFailed.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось загрузить сохранение из облака: {error}'**
  String cloudDownloadFailed(String error);

  /// No description provided for @cloudConfirmTitle.
  ///
  /// In ru, this message translates to:
  /// **'Загрузить сохранение из облака в слот {slot}?'**
  String cloudConfirmTitle(int slot);

  /// No description provided for @cloudConfirmBody.
  ///
  /// In ru, this message translates to:
  /// **'Текущее содержимое слота будет заменено версией из облака.'**
  String get cloudConfirmBody;

  /// No description provided for @ui_1.
  ///
  /// In ru, this message translates to:
  /// **'Тёмные'**
  String get ui_1;

  /// No description provided for @ui_2.
  ///
  /// In ru, this message translates to:
  /// **'Светлые'**
  String get ui_2;

  /// No description provided for @ui_3.
  ///
  /// In ru, this message translates to:
  /// **'Необычные'**
  String get ui_3;

  /// No description provided for @ui_4.
  ///
  /// In ru, this message translates to:
  /// **'Изумруд'**
  String get ui_4;

  /// No description provided for @ui_5.
  ///
  /// In ru, this message translates to:
  /// **'Фирменная тёмная зелень Coach Career'**
  String get ui_5;

  /// No description provided for @ui_6.
  ///
  /// In ru, this message translates to:
  /// **'Океан'**
  String get ui_6;

  /// No description provided for @ui_7.
  ///
  /// In ru, this message translates to:
  /// **'Глубокий синий и прохладный бирюзовый'**
  String get ui_7;

  /// No description provided for @ui_8.
  ///
  /// In ru, this message translates to:
  /// **'Графит'**
  String get ui_8;

  /// No description provided for @ui_9.
  ///
  /// In ru, this message translates to:
  /// **'Сдержанный стальной и ледяной'**
  String get ui_9;

  /// No description provided for @ui_10.
  ///
  /// In ru, this message translates to:
  /// **'День'**
  String get ui_10;

  /// No description provided for @ui_11.
  ///
  /// In ru, this message translates to:
  /// **'Светлый дневной интерфейс с зелёными акцентами'**
  String get ui_11;

  /// No description provided for @ui_12.
  ///
  /// In ru, this message translates to:
  /// **'Бумага'**
  String get ui_12;

  /// No description provided for @ui_13.
  ///
  /// In ru, this message translates to:
  /// **'Тёплая кремовая бумага и кирпично-синие чернила'**
  String get ui_13;

  /// No description provided for @ui_14.
  ///
  /// In ru, this message translates to:
  /// **'Лаванда'**
  String get ui_14;

  /// No description provided for @ui_15.
  ///
  /// In ru, this message translates to:
  /// **'Светлая сирень и глубокий фиолетовый'**
  String get ui_15;

  /// No description provided for @ui_16.
  ///
  /// In ru, this message translates to:
  /// **'Неон'**
  String get ui_16;

  /// No description provided for @ui_17.
  ///
  /// In ru, this message translates to:
  /// **'Киберпанк: кислотный розовый и электрик на ночном фоне'**
  String get ui_17;

  /// No description provided for @ui_18.
  ///
  /// In ru, this message translates to:
  /// **'Контраст'**
  String get ui_18;

  /// No description provided for @ui_19.
  ///
  /// In ru, this message translates to:
  /// **'Резкий чёрно-белый интерфейс с оранжевым акцентом'**
  String get ui_19;

  /// No description provided for @ui_20.
  ///
  /// In ru, this message translates to:
  /// **'Матч ещё не сегодня и не завтра — сначала пройдите дни.'**
  String get ui_20;

  /// No description provided for @ui_21.
  ///
  /// In ru, this message translates to:
  /// **'Матч уже завершён или не найден.'**
  String get ui_21;

  /// No description provided for @ui_22.
  ///
  /// In ru, this message translates to:
  /// **'Предложение больше не действительно.'**
  String get ui_22;

  /// No description provided for @ui_23.
  ///
  /// In ru, this message translates to:
  /// **'Вы решили завершить карьеру.'**
  String get ui_23;

  /// No description provided for @ui_24.
  ///
  /// In ru, this message translates to:
  /// **'Слот пуст'**
  String get ui_24;

  /// No description provided for @ui_25.
  ///
  /// In ru, this message translates to:
  /// **'Штаб помощников'**
  String get ui_25;

  /// No description provided for @ui_26.
  ///
  /// In ru, this message translates to:
  /// **'Состав и потребности'**
  String get ui_26;

  /// No description provided for @ui_27.
  ///
  /// In ru, this message translates to:
  /// **'Позиции укомплектованы — явных дефицитов нет.'**
  String get ui_27;

  /// No description provided for @ui_28.
  ///
  /// In ru, this message translates to:
  /// **'Скауты и клубы ИИ считают потребности состава по этой же модели.'**
  String get ui_28;

  /// No description provided for @ui_29.
  ///
  /// In ru, this message translates to:
  /// **'Рекомендации скаутов'**
  String get ui_29;

  /// No description provided for @ui_30.
  ///
  /// In ru, this message translates to:
  /// **'Рынок'**
  String get ui_30;

  /// No description provided for @ui_31.
  ///
  /// In ru, this message translates to:
  /// **'Кого продать или отдать в аренду'**
  String get ui_31;

  /// No description provided for @ui_32.
  ///
  /// In ru, this message translates to:
  /// **'Явных кандидатов на выход нет: состав сбалансирован по глубине, возрасту и зарплатам.'**
  String get ui_32;

  /// No description provided for @ui_33.
  ///
  /// In ru, this message translates to:
  /// **'Список учитывает глубину позиции, возраст, зарплату и игровое время.'**
  String get ui_33;

  /// No description provided for @ui_34.
  ///
  /// In ru, this message translates to:
  /// **'Мои игроки'**
  String get ui_34;

  /// No description provided for @ui_35.
  ///
  /// In ru, this message translates to:
  /// **'Тренировки'**
  String get ui_35;

  /// No description provided for @ui_36.
  ///
  /// In ru, this message translates to:
  /// **'Открыть тренировки'**
  String get ui_36;

  /// No description provided for @ui_37.
  ///
  /// In ru, this message translates to:
  /// **'Совет директоров и финансы'**
  String get ui_37;

  /// No description provided for @ui_38.
  ///
  /// In ru, this message translates to:
  /// **'Открыть совет'**
  String get ui_38;

  /// No description provided for @ui_39.
  ///
  /// In ru, this message translates to:
  /// **'Модель не нашла заметных улучшений — план сбалансирован.'**
  String get ui_39;

  /// No description provided for @ui_40.
  ///
  /// In ru, this message translates to:
  /// **'Варианты ниже проверены тактической моделью: xG, владение и риски пересчитаны.'**
  String get ui_40;

  /// No description provided for @ui_41.
  ///
  /// In ru, this message translates to:
  /// **'Открыть тактику'**
  String get ui_41;

  /// No description provided for @ui_42.
  ///
  /// In ru, this message translates to:
  /// **'Последние матчи и уроки'**
  String get ui_42;

  /// No description provided for @ui_43.
  ///
  /// In ru, this message translates to:
  /// **'Данных по матчам пока нет.'**
  String get ui_43;

  /// No description provided for @ui_44.
  ///
  /// In ru, this message translates to:
  /// **'Цель сезона'**
  String get ui_44;

  /// No description provided for @ui_45.
  ///
  /// In ru, this message translates to:
  /// **'Цель не назначена'**
  String get ui_45;

  /// No description provided for @ui_46.
  ///
  /// In ru, this message translates to:
  /// **'Место сейчас'**
  String get ui_46;

  /// No description provided for @ui_47.
  ///
  /// In ru, this message translates to:
  /// **'Матчей сыграно'**
  String get ui_47;

  /// No description provided for @ui_48.
  ///
  /// In ru, this message translates to:
  /// **'Цель'**
  String get ui_48;

  /// No description provided for @ui_49.
  ///
  /// In ru, this message translates to:
  /// **'Репутация'**
  String get ui_49;

  /// No description provided for @ui_50.
  ///
  /// In ru, this message translates to:
  /// **'Финансы и доверие'**
  String get ui_50;

  /// No description provided for @ui_51.
  ///
  /// In ru, this message translates to:
  /// **'Баланс клуба'**
  String get ui_51;

  /// No description provided for @ui_52.
  ///
  /// In ru, this message translates to:
  /// **'Зарплатная ведомость'**
  String get ui_52;

  /// No description provided for @ui_53.
  ///
  /// In ru, this message translates to:
  /// **'Зарплатный бюджет'**
  String get ui_53;

  /// No description provided for @ui_54.
  ///
  /// In ru, this message translates to:
  /// **'Трансферный бюджет'**
  String get ui_54;

  /// No description provided for @ui_55.
  ///
  /// In ru, this message translates to:
  /// **'Зарплатная ведомость превышает бюджет — совет недоволен расточительностью.'**
  String get ui_55;

  /// No description provided for @ui_56.
  ///
  /// In ru, this message translates to:
  /// **'Отрицательный баланс клуба снижает доверие совета директоров.'**
  String get ui_56;

  /// No description provided for @ui_57.
  ///
  /// In ru, this message translates to:
  /// **'Финансы под контролем: бюджет соблюдается, баланс положительный.'**
  String get ui_57;

  /// No description provided for @ui_58.
  ///
  /// In ru, this message translates to:
  /// **'Прогноз бюджета'**
  String get ui_58;

  /// No description provided for @ui_59.
  ///
  /// In ru, this message translates to:
  /// **'Ежемесячные доходы'**
  String get ui_59;

  /// No description provided for @ui_60.
  ///
  /// In ru, this message translates to:
  /// **'Ежемесячные зарплаты'**
  String get ui_60;

  /// No description provided for @ui_61.
  ///
  /// In ru, this message translates to:
  /// **'Итог за месяц'**
  String get ui_61;

  /// No description provided for @ui_62.
  ///
  /// In ru, this message translates to:
  /// **'Баланс через 3 месяца'**
  String get ui_62;

  /// No description provided for @ui_63.
  ///
  /// In ru, this message translates to:
  /// **'нет'**
  String get ui_63;

  /// No description provided for @ui_64.
  ///
  /// In ru, this message translates to:
  /// **'минус'**
  String get ui_64;

  /// No description provided for @ui_65.
  ///
  /// In ru, this message translates to:
  /// **'превышает'**
  String get ui_65;

  /// No description provided for @ui_66.
  ///
  /// In ru, this message translates to:
  /// **'Последние изменения доверия'**
  String get ui_66;

  /// No description provided for @ui_67.
  ///
  /// In ru, this message translates to:
  /// **'Пока изменений доверия не было.'**
  String get ui_67;

  /// No description provided for @ui_68.
  ///
  /// In ru, this message translates to:
  /// **'Как меняется доверие'**
  String get ui_68;

  /// No description provided for @ui_69.
  ///
  /// In ru, this message translates to:
  /// **'Победа в матче: +2…+3, ничья: 0, поражение: −2…−3.'**
  String get ui_69;

  /// No description provided for @ui_70.
  ///
  /// In ru, this message translates to:
  /// **'Еженедельный обзор: позиция в таблице относительно цели.'**
  String get ui_70;

  /// No description provided for @ui_71.
  ///
  /// In ru, this message translates to:
  /// **'Финансы: отрицательный баланс или превышение зарплатного бюджета — минус.'**
  String get ui_71;

  /// No description provided for @ui_72.
  ///
  /// In ru, this message translates to:
  /// **'Итоги сезона: выполнение цели +8…+10, провал — снижение доверия.'**
  String get ui_72;

  /// No description provided for @ui_73.
  ///
  /// In ru, this message translates to:
  /// **'Совет директоров'**
  String get ui_73;

  /// No description provided for @ui_74.
  ///
  /// In ru, this message translates to:
  /// **'Полная поддержка совета'**
  String get ui_74;

  /// No description provided for @ui_75.
  ///
  /// In ru, this message translates to:
  /// **'Совет доверяет тренеру'**
  String get ui_75;

  /// No description provided for @ui_76.
  ///
  /// In ru, this message translates to:
  /// **'Под пристальным вниманием'**
  String get ui_76;

  /// No description provided for @ui_77.
  ///
  /// In ru, this message translates to:
  /// **'На грани увольнения'**
  String get ui_77;

  /// No description provided for @ui_78.
  ///
  /// In ru, this message translates to:
  /// **'Критическое недоверие'**
  String get ui_78;

  /// No description provided for @ui_79.
  ///
  /// In ru, this message translates to:
  /// **'Без клуба'**
  String get ui_79;

  /// No description provided for @ui_80.
  ///
  /// In ru, this message translates to:
  /// **'Наследие'**
  String get ui_80;

  /// No description provided for @ui_81.
  ///
  /// In ru, this message translates to:
  /// **'Сезонов'**
  String get ui_81;

  /// No description provided for @ui_82.
  ///
  /// In ru, this message translates to:
  /// **'Матчей'**
  String get ui_82;

  /// No description provided for @ui_83.
  ///
  /// In ru, this message translates to:
  /// **'Побед'**
  String get ui_83;

  /// No description provided for @ui_84.
  ///
  /// In ru, this message translates to:
  /// **'Процент побед'**
  String get ui_84;

  /// No description provided for @ui_85.
  ///
  /// In ru, this message translates to:
  /// **'Титулов'**
  String get ui_85;

  /// No description provided for @ui_86.
  ///
  /// In ru, this message translates to:
  /// **'Доверие совета'**
  String get ui_86;

  /// No description provided for @ui_87.
  ///
  /// In ru, this message translates to:
  /// **'Лучшее место'**
  String get ui_87;

  /// No description provided for @ui_88.
  ///
  /// In ru, this message translates to:
  /// **'Карьера тренера'**
  String get ui_88;

  /// No description provided for @ui_89.
  ///
  /// In ru, this message translates to:
  /// **'Чемпионства'**
  String get ui_89;

  /// No description provided for @ui_90.
  ///
  /// In ru, this message translates to:
  /// **'Кубки'**
  String get ui_90;

  /// No description provided for @ui_91.
  ///
  /// In ru, this message translates to:
  /// **'Еврокубки'**
  String get ui_91;

  /// No description provided for @ui_92.
  ///
  /// In ru, this message translates to:
  /// **'Ничьи'**
  String get ui_92;

  /// No description provided for @ui_93.
  ///
  /// In ru, this message translates to:
  /// **'Поражения'**
  String get ui_93;

  /// No description provided for @ui_94.
  ///
  /// In ru, this message translates to:
  /// **'Карьера только начинается.'**
  String get ui_94;

  /// No description provided for @ui_95.
  ///
  /// In ru, this message translates to:
  /// **'Пока нет выигранных титулов. Первый трофей откроет коллекцию.'**
  String get ui_95;

  /// No description provided for @ui_96.
  ///
  /// In ru, this message translates to:
  /// **'титул'**
  String get ui_96;

  /// No description provided for @ui_97.
  ///
  /// In ru, this message translates to:
  /// **'титула'**
  String get ui_97;

  /// No description provided for @ui_98.
  ///
  /// In ru, this message translates to:
  /// **'титулов'**
  String get ui_98;

  /// No description provided for @ui_99.
  ///
  /// In ru, this message translates to:
  /// **'сезон'**
  String get ui_99;

  /// No description provided for @ui_100.
  ///
  /// In ru, this message translates to:
  /// **'сезона'**
  String get ui_100;

  /// No description provided for @ui_101.
  ///
  /// In ru, this message translates to:
  /// **'сезонов'**
  String get ui_101;

  /// No description provided for @ui_102.
  ///
  /// In ru, this message translates to:
  /// **'Англия'**
  String get ui_102;

  /// No description provided for @ui_103.
  ///
  /// In ru, this message translates to:
  /// **'Испания'**
  String get ui_103;

  /// No description provided for @ui_104.
  ///
  /// In ru, this message translates to:
  /// **'Германия'**
  String get ui_104;

  /// No description provided for @ui_105.
  ///
  /// In ru, this message translates to:
  /// **'Франция'**
  String get ui_105;

  /// No description provided for @ui_106.
  ///
  /// In ru, this message translates to:
  /// **'Италия'**
  String get ui_106;

  /// No description provided for @ui_107.
  ///
  /// In ru, this message translates to:
  /// **'Португалия'**
  String get ui_107;

  /// No description provided for @ui_108.
  ///
  /// In ru, this message translates to:
  /// **'Нидерланды'**
  String get ui_108;

  /// No description provided for @ui_109.
  ///
  /// In ru, this message translates to:
  /// **'Бельгия'**
  String get ui_109;

  /// No description provided for @ui_110.
  ///
  /// In ru, this message translates to:
  /// **'Турция'**
  String get ui_110;

  /// No description provided for @ui_111.
  ///
  /// In ru, this message translates to:
  /// **'Австрия'**
  String get ui_111;

  /// No description provided for @ui_112.
  ///
  /// In ru, this message translates to:
  /// **'Шотландия'**
  String get ui_112;

  /// No description provided for @ui_113.
  ///
  /// In ru, this message translates to:
  /// **'янв'**
  String get ui_113;

  /// No description provided for @ui_114.
  ///
  /// In ru, this message translates to:
  /// **'фев'**
  String get ui_114;

  /// No description provided for @ui_115.
  ///
  /// In ru, this message translates to:
  /// **'мар'**
  String get ui_115;

  /// No description provided for @ui_116.
  ///
  /// In ru, this message translates to:
  /// **'апр'**
  String get ui_116;

  /// No description provided for @ui_117.
  ///
  /// In ru, this message translates to:
  /// **'мая'**
  String get ui_117;

  /// No description provided for @ui_118.
  ///
  /// In ru, this message translates to:
  /// **'июн'**
  String get ui_118;

  /// No description provided for @ui_119.
  ///
  /// In ru, this message translates to:
  /// **'июл'**
  String get ui_119;

  /// No description provided for @ui_120.
  ///
  /// In ru, this message translates to:
  /// **'авг'**
  String get ui_120;

  /// No description provided for @ui_121.
  ///
  /// In ru, this message translates to:
  /// **'сен'**
  String get ui_121;

  /// No description provided for @ui_122.
  ///
  /// In ru, this message translates to:
  /// **'окт'**
  String get ui_122;

  /// No description provided for @ui_123.
  ///
  /// In ru, this message translates to:
  /// **'ноя'**
  String get ui_123;

  /// No description provided for @ui_124.
  ///
  /// In ru, this message translates to:
  /// **'дек'**
  String get ui_124;

  /// No description provided for @ui_125.
  ///
  /// In ru, this message translates to:
  /// **'января'**
  String get ui_125;

  /// No description provided for @ui_126.
  ///
  /// In ru, this message translates to:
  /// **'февраля'**
  String get ui_126;

  /// No description provided for @ui_127.
  ///
  /// In ru, this message translates to:
  /// **'марта'**
  String get ui_127;

  /// No description provided for @ui_128.
  ///
  /// In ru, this message translates to:
  /// **'апреля'**
  String get ui_128;

  /// No description provided for @ui_129.
  ///
  /// In ru, this message translates to:
  /// **'июня'**
  String get ui_129;

  /// No description provided for @ui_130.
  ///
  /// In ru, this message translates to:
  /// **'июля'**
  String get ui_130;

  /// No description provided for @ui_131.
  ///
  /// In ru, this message translates to:
  /// **'августа'**
  String get ui_131;

  /// No description provided for @ui_132.
  ///
  /// In ru, this message translates to:
  /// **'сентября'**
  String get ui_132;

  /// No description provided for @ui_133.
  ///
  /// In ru, this message translates to:
  /// **'октября'**
  String get ui_133;

  /// No description provided for @ui_134.
  ///
  /// In ru, this message translates to:
  /// **'ноября'**
  String get ui_134;

  /// No description provided for @ui_135.
  ///
  /// In ru, this message translates to:
  /// **'декабря'**
  String get ui_135;

  /// No description provided for @ui_136.
  ///
  /// In ru, this message translates to:
  /// **'год'**
  String get ui_136;

  /// No description provided for @ui_137.
  ///
  /// In ru, this message translates to:
  /// **'года'**
  String get ui_137;

  /// No description provided for @ui_138.
  ///
  /// In ru, this message translates to:
  /// **'лет'**
  String get ui_138;

  /// No description provided for @ui_139.
  ///
  /// In ru, this message translates to:
  /// **'Левая'**
  String get ui_139;

  /// No description provided for @ui_140.
  ///
  /// In ru, this message translates to:
  /// **'Правая'**
  String get ui_140;

  /// No description provided for @ui_141.
  ///
  /// In ru, this message translates to:
  /// **'Обе'**
  String get ui_141;

  /// No description provided for @ui_142.
  ///
  /// In ru, this message translates to:
  /// **'Отличное'**
  String get ui_142;

  /// No description provided for @ui_143.
  ///
  /// In ru, this message translates to:
  /// **'Хорошее'**
  String get ui_143;

  /// No description provided for @ui_144.
  ///
  /// In ru, this message translates to:
  /// **'Нормальное'**
  String get ui_144;

  /// No description provided for @ui_145.
  ///
  /// In ru, this message translates to:
  /// **'Плохое'**
  String get ui_145;

  /// No description provided for @ui_146.
  ///
  /// In ru, this message translates to:
  /// **'Критическое'**
  String get ui_146;

  /// No description provided for @ui_147.
  ///
  /// In ru, this message translates to:
  /// **'Отличная'**
  String get ui_147;

  /// No description provided for @ui_148.
  ///
  /// In ru, this message translates to:
  /// **'Хорошая'**
  String get ui_148;

  /// No description provided for @ui_149.
  ///
  /// In ru, this message translates to:
  /// **'Средняя'**
  String get ui_149;

  /// No description provided for @ui_150.
  ///
  /// In ru, this message translates to:
  /// **'Плохая'**
  String get ui_150;

  /// No description provided for @ui_151.
  ///
  /// In ru, this message translates to:
  /// **'Очень плохая'**
  String get ui_151;

  /// No description provided for @ui_152.
  ///
  /// In ru, this message translates to:
  /// **'Стыковые матчи'**
  String get ui_152;

  /// No description provided for @ui_153.
  ///
  /// In ru, this message translates to:
  /// **'1/8 финала'**
  String get ui_153;

  /// No description provided for @ui_154.
  ///
  /// In ru, this message translates to:
  /// **'1/4 финала'**
  String get ui_154;

  /// No description provided for @ui_155.
  ///
  /// In ru, this message translates to:
  /// **'1/2 финала'**
  String get ui_155;

  /// No description provided for @ui_156.
  ///
  /// In ru, this message translates to:
  /// **'Финал'**
  String get ui_156;

  /// No description provided for @ui_157.
  ///
  /// In ru, this message translates to:
  /// **' · пен.'**
  String get ui_157;

  /// No description provided for @ui_158.
  ///
  /// In ru, this message translates to:
  /// **'Кубок'**
  String get ui_158;

  /// No description provided for @ui_159.
  ///
  /// In ru, this message translates to:
  /// **'Турнир'**
  String get ui_159;

  /// No description provided for @ui_160.
  ///
  /// In ru, this message translates to:
  /// **'Розыгрыш кубка для вашего клуба начнётся в следующем сезоне.'**
  String get ui_160;

  /// No description provided for @ui_161.
  ///
  /// In ru, this message translates to:
  /// **'Ваш клуб вступает в борьбу со следующего раунда.'**
  String get ui_161;

  /// No description provided for @ui_162.
  ///
  /// In ru, this message translates to:
  /// **'Сетка ещё не сформирована'**
  String get ui_162;

  /// No description provided for @ui_163.
  ///
  /// In ru, this message translates to:
  /// **'Кубок недоступен'**
  String get ui_163;

  /// No description provided for @ui_164.
  ///
  /// In ru, this message translates to:
  /// **'Для вашего клуба нет национального кубка.'**
  String get ui_164;

  /// No description provided for @ui_165.
  ///
  /// In ru, this message translates to:
  /// **'Кубок ещё не стартовал'**
  String get ui_165;

  /// No description provided for @ui_166.
  ///
  /// In ru, this message translates to:
  /// **'Обладатель кубка!'**
  String get ui_166;

  /// No description provided for @ui_167.
  ///
  /// In ru, this message translates to:
  /// **'Клуб выиграл турнир и получил призовые €2,50 млн.'**
  String get ui_167;

  /// No description provided for @ui_168.
  ///
  /// In ru, this message translates to:
  /// **'Клуб выбыл из борьбы'**
  String get ui_168;

  /// No description provided for @ui_169.
  ///
  /// In ru, this message translates to:
  /// **'В борьбе за кубок'**
  String get ui_169;

  /// No description provided for @ui_170.
  ///
  /// In ru, this message translates to:
  /// **'Следующий раунд ещё не сформирован — следите за сеткой.'**
  String get ui_170;

  /// No description provided for @ui_171.
  ///
  /// In ru, this message translates to:
  /// **'Еврокубки УЕФА'**
  String get ui_171;

  /// No description provided for @ui_172.
  ///
  /// In ru, this message translates to:
  /// **'Открыть турнир'**
  String get ui_172;

  /// No description provided for @ui_173.
  ///
  /// In ru, this message translates to:
  /// **'Таблица'**
  String get ui_173;

  /// No description provided for @ui_174.
  ///
  /// In ru, this message translates to:
  /// **'Плей-офф'**
  String get ui_174;

  /// No description provided for @ui_175.
  ///
  /// In ru, this message translates to:
  /// **'Общий этап ещё не сформирован'**
  String get ui_175;

  /// No description provided for @ui_176.
  ///
  /// In ru, this message translates to:
  /// **'Таблица появится после матчей общего этапа'**
  String get ui_176;

  /// No description provided for @ui_177.
  ///
  /// In ru, this message translates to:
  /// **'Клуб'**
  String get ui_177;

  /// No description provided for @ui_178.
  ///
  /// In ru, this message translates to:
  /// **'И'**
  String get ui_178;

  /// No description provided for @ui_179.
  ///
  /// In ru, this message translates to:
  /// **'О'**
  String get ui_179;

  /// No description provided for @ui_180.
  ///
  /// In ru, this message translates to:
  /// **'1–8 — напрямую в 1/8 финала · 9–24 — стыковые матчи · 25–36 — вылет'**
  String get ui_180;

  /// No description provided for @ui_181.
  ///
  /// In ru, this message translates to:
  /// **'Плей-офф начнётся после завершения общего этапа.'**
  String get ui_181;

  /// No description provided for @ui_182.
  ///
  /// In ru, this message translates to:
  /// **'Турнир ещё не стартовал'**
  String get ui_182;

  /// No description provided for @ui_183.
  ///
  /// In ru, this message translates to:
  /// **'Клуб не участвует'**
  String get ui_183;

  /// No description provided for @ui_184.
  ///
  /// In ru, this message translates to:
  /// **'В этом сезоне команда не пробилась в этот еврокубок.'**
  String get ui_184;

  /// No description provided for @ui_185.
  ///
  /// In ru, this message translates to:
  /// **'Клуб завершил выступление'**
  String get ui_185;

  /// No description provided for @ui_186.
  ///
  /// In ru, this message translates to:
  /// **'В борьбе за титул'**
  String get ui_186;

  /// No description provided for @ui_187.
  ///
  /// In ru, this message translates to:
  /// **'Общий этап'**
  String get ui_187;

  /// No description provided for @ui_188.
  ///
  /// In ru, this message translates to:
  /// **'Финансы'**
  String get ui_188;

  /// No description provided for @ui_189.
  ///
  /// In ru, this message translates to:
  /// **'Бюджеты'**
  String get ui_189;

  /// No description provided for @ui_190.
  ///
  /// In ru, this message translates to:
  /// **'Свободные средства клуба'**
  String get ui_190;

  /// No description provided for @ui_191.
  ///
  /// In ru, this message translates to:
  /// **'Доступно на покупку игроков'**
  String get ui_191;

  /// No description provided for @ui_192.
  ///
  /// In ru, this message translates to:
  /// **'Игроков'**
  String get ui_192;

  /// No description provided for @ui_193.
  ///
  /// In ru, this message translates to:
  /// **'Стоимость состава'**
  String get ui_193;

  /// No description provided for @ui_194.
  ///
  /// In ru, this message translates to:
  /// **'Рассрочки трансферов'**
  String get ui_194;

  /// No description provided for @ui_195.
  ///
  /// In ru, this message translates to:
  /// **'Инфраструктура'**
  String get ui_195;

  /// No description provided for @ui_196.
  ///
  /// In ru, this message translates to:
  /// **'Спонсоры'**
  String get ui_196;

  /// No description provided for @ui_197.
  ///
  /// In ru, this message translates to:
  /// **'Предложений спонсоров пока нет.'**
  String get ui_197;

  /// No description provided for @ui_198.
  ///
  /// In ru, this message translates to:
  /// **'Подписать'**
  String get ui_198;

  /// No description provided for @ui_199.
  ///
  /// In ru, this message translates to:
  /// **'МАКС'**
  String get ui_199;

  /// No description provided for @ui_200.
  ///
  /// In ru, this message translates to:
  /// **'Операций пока нет'**
  String get ui_200;

  /// No description provided for @ui_201.
  ///
  /// In ru, this message translates to:
  /// **'Трансферы'**
  String get ui_201;

  /// No description provided for @ui_202.
  ///
  /// In ru, this message translates to:
  /// **'Зарплаты'**
  String get ui_202;

  /// No description provided for @ui_203.
  ///
  /// In ru, this message translates to:
  /// **'Доходы'**
  String get ui_203;

  /// No description provided for @ui_204.
  ///
  /// In ru, this message translates to:
  /// **'Призовые'**
  String get ui_204;

  /// No description provided for @ui_205.
  ///
  /// In ru, this message translates to:
  /// **'Бюджет'**
  String get ui_205;

  /// No description provided for @ui_206.
  ///
  /// In ru, this message translates to:
  /// **'Контракты'**
  String get ui_206;

  /// No description provided for @ui_207.
  ///
  /// In ru, this message translates to:
  /// **'Матчей у клуба больше нет.'**
  String get ui_207;

  /// No description provided for @ui_208.
  ///
  /// In ru, this message translates to:
  /// **'Сезон завершён. Итоговые таблицы готовы.'**
  String get ui_208;

  /// No description provided for @ui_209.
  ///
  /// In ru, this message translates to:
  /// **'Доиграть сезон?'**
  String get ui_209;

  /// No description provided for @ui_210.
  ///
  /// In ru, this message translates to:
  /// **'Оставшиеся матчи всех лиг будут симулированы автоматически. Это может занять несколько секунд.'**
  String get ui_210;

  /// No description provided for @ui_211.
  ///
  /// In ru, this message translates to:
  /// **'Начать новый сезон?'**
  String get ui_211;

  /// No description provided for @ui_212.
  ///
  /// In ru, this message translates to:
  /// **'Вы уволены'**
  String get ui_212;

  /// No description provided for @ui_213.
  ///
  /// In ru, this message translates to:
  /// **'К предложениям'**
  String get ui_213;

  /// No description provided for @ui_214.
  ///
  /// In ru, this message translates to:
  /// **'текущий клуб'**
  String get ui_214;

  /// No description provided for @ui_215.
  ///
  /// In ru, this message translates to:
  /// **'Завершить карьеру?'**
  String get ui_215;

  /// No description provided for @ui_216.
  ///
  /// In ru, this message translates to:
  /// **'Вы откажетесь от всех предложений клубов, и текущая карьера тренера будет завершена.'**
  String get ui_216;

  /// No description provided for @ui_217.
  ///
  /// In ru, this message translates to:
  /// **'Карьера тренера завершена.'**
  String get ui_217;

  /// No description provided for @ui_218.
  ///
  /// In ru, this message translates to:
  /// **'Карьера завершена'**
  String get ui_218;

  /// No description provided for @ui_219.
  ///
  /// In ru, this message translates to:
  /// **'В главное меню'**
  String get ui_219;

  /// No description provided for @ui_220.
  ///
  /// In ru, this message translates to:
  /// **'Завершить карьеру'**
  String get ui_220;

  /// No description provided for @ui_221.
  ///
  /// In ru, this message translates to:
  /// **'Предложения клубов'**
  String get ui_221;

  /// No description provided for @ui_222.
  ///
  /// In ru, this message translates to:
  /// **'Предложений пока нет. Завершите карьеру, чтобы вернуться в меню.'**
  String get ui_222;

  /// No description provided for @ui_223.
  ///
  /// In ru, this message translates to:
  /// **'Возглавить'**
  String get ui_223;

  /// No description provided for @ui_224.
  ///
  /// In ru, this message translates to:
  /// **'Клуб не найден'**
  String get ui_224;

  /// No description provided for @ui_225.
  ///
  /// In ru, this message translates to:
  /// **'Симуляция…'**
  String get ui_225;

  /// No description provided for @ui_226.
  ///
  /// In ru, this message translates to:
  /// **'Выйти в меню'**
  String get ui_226;

  /// No description provided for @ui_227.
  ///
  /// In ru, this message translates to:
  /// **'Профиль тренера'**
  String get ui_227;

  /// No description provided for @ui_228.
  ///
  /// In ru, this message translates to:
  /// **'Турниры'**
  String get ui_228;

  /// No description provided for @ui_229.
  ///
  /// In ru, this message translates to:
  /// **'Входящие'**
  String get ui_229;

  /// No description provided for @ui_230.
  ///
  /// In ru, this message translates to:
  /// **'Следующий матч'**
  String get ui_230;

  /// No description provided for @ui_231.
  ///
  /// In ru, this message translates to:
  /// **'Сезон завершён'**
  String get ui_231;

  /// No description provided for @ui_232.
  ///
  /// In ru, this message translates to:
  /// **'Матчей у клуба больше нет'**
  String get ui_232;

  /// No description provided for @ui_233.
  ///
  /// In ru, this message translates to:
  /// **'Совет директоров расторг контракт. Начните новую карьеру в главном меню.'**
  String get ui_233;

  /// No description provided for @ui_234.
  ///
  /// In ru, this message translates to:
  /// **'Нажмите «Доиграть сезон», чтобы завершить чемпионаты всех лиг.'**
  String get ui_234;

  /// No description provided for @ui_235.
  ///
  /// In ru, this message translates to:
  /// **'Остановить'**
  String get ui_235;

  /// No description provided for @ui_236.
  ///
  /// In ru, this message translates to:
  /// **'К матчу'**
  String get ui_236;

  /// No description provided for @ui_237.
  ///
  /// In ru, this message translates to:
  /// **'Играть'**
  String get ui_237;

  /// No description provided for @ui_238.
  ///
  /// In ru, this message translates to:
  /// **'Доиграть сезон'**
  String get ui_238;

  /// No description provided for @ui_239.
  ///
  /// In ru, this message translates to:
  /// **'Начать новый сезон'**
  String get ui_239;

  /// No description provided for @ui_240.
  ///
  /// In ru, this message translates to:
  /// **'План на ближайший матч сохранён в подготовке — нажмите «К матчу», чтобы вернуться к нему.'**
  String get ui_240;

  /// No description provided for @ui_241.
  ///
  /// In ru, this message translates to:
  /// **'Главная новость'**
  String get ui_241;

  /// No description provided for @ui_242.
  ///
  /// In ru, this message translates to:
  /// **'Все новости'**
  String get ui_242;

  /// No description provided for @ui_243.
  ///
  /// In ru, this message translates to:
  /// **'Новостей пока нет'**
  String get ui_243;

  /// No description provided for @ui_244.
  ///
  /// In ru, this message translates to:
  /// **'Открыть входящие'**
  String get ui_244;

  /// No description provided for @ui_245.
  ///
  /// In ru, this message translates to:
  /// **'день матча'**
  String get ui_245;

  /// No description provided for @ui_246.
  ///
  /// In ru, this message translates to:
  /// **'Симуляция остановлена вручную. Нажмите «Играть», чтобы продолжить.'**
  String get ui_246;

  /// No description provided for @ui_247.
  ///
  /// In ru, this message translates to:
  /// **'Сезон завершён — симуляция остановлена.'**
  String get ui_247;

  /// No description provided for @ui_248.
  ///
  /// In ru, this message translates to:
  /// **'Карьера завершена.'**
  String get ui_248;

  /// No description provided for @ui_249.
  ///
  /// In ru, this message translates to:
  /// **'Ошибка симуляции дня.'**
  String get ui_249;

  /// No description provided for @ui_250.
  ///
  /// In ru, this message translates to:
  /// **'соперник'**
  String get ui_250;

  /// No description provided for @ui_251.
  ///
  /// In ru, this message translates to:
  /// **'СОВЕТ ДИРЕКТОРОВ'**
  String get ui_251;

  /// No description provided for @ui_252.
  ///
  /// In ru, this message translates to:
  /// **'ШТАБ ПОМОЩНИКОВ'**
  String get ui_252;

  /// No description provided for @ui_253.
  ///
  /// In ru, this message translates to:
  /// **'Почему тактика не работает, кого купить и что поправить в тренировках'**
  String get ui_253;

  /// No description provided for @ui_254.
  ///
  /// In ru, this message translates to:
  /// **'История трофеев клуба и витрина кубков'**
  String get ui_254;

  /// No description provided for @ui_255.
  ///
  /// In ru, this message translates to:
  /// **'ПРЕДЛОЖЕНИЯ КЛУБОВ'**
  String get ui_255;

  /// No description provided for @ui_256.
  ///
  /// In ru, this message translates to:
  /// **'Отклонить'**
  String get ui_256;

  /// No description provided for @ui_257.
  ///
  /// In ru, this message translates to:
  /// **'Все турниры'**
  String get ui_257;

  /// No description provided for @ui_258.
  ///
  /// In ru, this message translates to:
  /// **'Таблица недоступна'**
  String get ui_258;

  /// No description provided for @ui_259.
  ///
  /// In ru, this message translates to:
  /// **'ДОМА'**
  String get ui_259;

  /// No description provided for @ui_260.
  ///
  /// In ru, this message translates to:
  /// **'В ГОСТЯХ'**
  String get ui_260;

  /// No description provided for @ui_261.
  ///
  /// In ru, this message translates to:
  /// **'В'**
  String get ui_261;

  /// No description provided for @ui_262.
  ///
  /// In ru, this message translates to:
  /// **'Н'**
  String get ui_262;

  /// No description provided for @ui_263.
  ///
  /// In ru, this message translates to:
  /// **'П'**
  String get ui_263;

  /// No description provided for @ui_264.
  ///
  /// In ru, this message translates to:
  /// **'РМ'**
  String get ui_264;

  /// No description provided for @ui_265.
  ///
  /// In ru, this message translates to:
  /// **'Форма'**
  String get ui_265;

  /// No description provided for @ui_266.
  ///
  /// In ru, this message translates to:
  /// **'ПОСЛЕДНИЙ МАТЧ'**
  String get ui_266;

  /// No description provided for @ui_267.
  ///
  /// In ru, this message translates to:
  /// **'Отчёт и разбор'**
  String get ui_267;

  /// No description provided for @ui_268.
  ///
  /// In ru, this message translates to:
  /// **'Входящих пока нет'**
  String get ui_268;

  /// No description provided for @ui_269.
  ///
  /// In ru, this message translates to:
  /// **'МАТЧ'**
  String get ui_269;

  /// No description provided for @ui_270.
  ///
  /// In ru, this message translates to:
  /// **'КЛУБ'**
  String get ui_270;

  /// No description provided for @ui_271.
  ///
  /// In ru, this message translates to:
  /// **'СОСТАВ'**
  String get ui_271;

  /// No description provided for @ui_272.
  ///
  /// In ru, this message translates to:
  /// **'ТРАВМА'**
  String get ui_272;

  /// No description provided for @ui_273.
  ///
  /// In ru, this message translates to:
  /// **'Читать →'**
  String get ui_273;

  /// No description provided for @ui_274.
  ///
  /// In ru, this message translates to:
  /// **'1-й тайм'**
  String get ui_274;

  /// No description provided for @ui_275.
  ///
  /// In ru, this message translates to:
  /// **'Перерыв'**
  String get ui_275;

  /// No description provided for @ui_276.
  ///
  /// In ru, this message translates to:
  /// **'2-й тайм'**
  String get ui_276;

  /// No description provided for @ui_277.
  ///
  /// In ru, this message translates to:
  /// **'Матч завершён'**
  String get ui_277;

  /// No description provided for @ui_278.
  ///
  /// In ru, this message translates to:
  /// **'Выйти из матча'**
  String get ui_278;

  /// No description provided for @ui_279.
  ///
  /// In ru, this message translates to:
  /// **'Сетка зон'**
  String get ui_279;

  /// No description provided for @ui_280.
  ///
  /// In ru, this message translates to:
  /// **'Тактика'**
  String get ui_280;

  /// No description provided for @ui_281.
  ///
  /// In ru, this message translates to:
  /// **'Замена'**
  String get ui_281;

  /// No description provided for @ui_282.
  ///
  /// In ru, this message translates to:
  /// **'Матч'**
  String get ui_282;

  /// No description provided for @ui_283.
  ///
  /// In ru, this message translates to:
  /// **'Анализ'**
  String get ui_283;

  /// No description provided for @ui_284.
  ///
  /// In ru, this message translates to:
  /// **'Состав'**
  String get ui_284;

  /// No description provided for @ui_285.
  ///
  /// In ru, this message translates to:
  /// **'Помощник'**
  String get ui_285;

  /// No description provided for @ui_286.
  ///
  /// In ru, this message translates to:
  /// **'Открыть'**
  String get ui_286;

  /// No description provided for @ui_287.
  ///
  /// In ru, this message translates to:
  /// **'Применить'**
  String get ui_287;

  /// No description provided for @ui_288.
  ///
  /// In ru, this message translates to:
  /// **'КОММЕНТАРИЙ'**
  String get ui_288;

  /// No description provided for @ui_289.
  ///
  /// In ru, this message translates to:
  /// **'Матч начинается…'**
  String get ui_289;

  /// No description provided for @ui_290.
  ///
  /// In ru, this message translates to:
  /// **'xG — ожидаемые голы (качество моментов). Цифры берутся из метрик движка после завершённых тактов.'**
  String get ui_290;

  /// No description provided for @ui_291.
  ///
  /// In ru, this message translates to:
  /// **'КАРТА АКТИВНОСТИ · 5 КАНАЛОВ × 3 ТРЕТИ'**
  String get ui_291;

  /// No description provided for @ui_292.
  ///
  /// In ru, this message translates to:
  /// **'Чужая'**
  String get ui_292;

  /// No description provided for @ui_293.
  ///
  /// In ru, this message translates to:
  /// **'Своя'**
  String get ui_293;

  /// No description provided for @ui_294.
  ///
  /// In ru, this message translates to:
  /// **'Соперник пока не входил в финальную треть.'**
  String get ui_294;

  /// No description provided for @ui_295.
  ///
  /// In ru, this message translates to:
  /// **'Разобрать'**
  String get ui_295;

  /// No description provided for @ui_296.
  ///
  /// In ru, this message translates to:
  /// **'Пауза на важных'**
  String get ui_296;

  /// No description provided for @ui_297.
  ///
  /// In ru, this message translates to:
  /// **'Помощник пока не видит устойчивых проблем. Он сообщит, если заметит провал зоны, слабый фланг соперника, усталость или риск карточки.'**
  String get ui_297;

  /// No description provided for @ui_298.
  ///
  /// In ru, this message translates to:
  /// **'Понятно'**
  String get ui_298;

  /// No description provided for @ui_299.
  ///
  /// In ru, this message translates to:
  /// **'Показать в анализе'**
  String get ui_299;

  /// No description provided for @ui_300.
  ///
  /// In ru, this message translates to:
  /// **'ОСНОВНОЙ ВАРИАНТ'**
  String get ui_300;

  /// No description provided for @ui_301.
  ///
  /// In ru, this message translates to:
  /// **'ЧТО ИЗМЕНИТСЯ'**
  String get ui_301;

  /// No description provided for @ui_302.
  ///
  /// In ru, this message translates to:
  /// **'ОЖИДАЕМЫЙ ЭФФЕКТ'**
  String get ui_302;

  /// No description provided for @ui_303.
  ///
  /// In ru, this message translates to:
  /// **'ЧЕМ РИСКУЕМ'**
  String get ui_303;

  /// No description provided for @ui_304.
  ///
  /// In ru, this message translates to:
  /// **'ПЕРЕРЫВ'**
  String get ui_304;

  /// No description provided for @ui_305.
  ///
  /// In ru, this message translates to:
  /// **'Разбор'**
  String get ui_305;

  /// No description provided for @ui_306.
  ///
  /// In ru, this message translates to:
  /// **'ПРЕДЛОЖЕНИЯ НА ВТОРОЙ ТАЙМ'**
  String get ui_306;

  /// No description provided for @ui_307.
  ///
  /// In ru, this message translates to:
  /// **'Внесите коррективы в тактику или сделайте замены, затем начните второй тайм.'**
  String get ui_307;

  /// No description provided for @ui_308.
  ///
  /// In ru, this message translates to:
  /// **'Начать второй тайм'**
  String get ui_308;

  /// No description provided for @ui_309.
  ///
  /// In ru, this message translates to:
  /// **'Тактика по ходу матча не менялась.'**
  String get ui_309;

  /// No description provided for @ui_310.
  ///
  /// In ru, this message translates to:
  /// **'Разбор матча'**
  String get ui_310;

  /// No description provided for @ui_311.
  ///
  /// In ru, this message translates to:
  /// **'Повтор матча'**
  String get ui_311;

  /// No description provided for @ui_312.
  ///
  /// In ru, this message translates to:
  /// **'Сделать эту тактику основной'**
  String get ui_312;

  /// No description provided for @ui_313.
  ///
  /// In ru, this message translates to:
  /// **'Пауза'**
  String get ui_313;

  /// No description provided for @ui_314.
  ///
  /// In ru, this message translates to:
  /// **'До события'**
  String get ui_314;

  /// No description provided for @ui_315.
  ///
  /// In ru, this message translates to:
  /// **'Пропустить тайм'**
  String get ui_315;

  /// No description provided for @ui_316.
  ///
  /// In ru, this message translates to:
  /// **'Пропустить матч'**
  String get ui_316;

  /// No description provided for @ui_317.
  ///
  /// In ru, this message translates to:
  /// **'Выйти из матча?'**
  String get ui_317;

  /// No description provided for @ui_318.
  ///
  /// In ru, this message translates to:
  /// **'Матч не будет доигран, а результат не засчитается в карьере.'**
  String get ui_318;

  /// No description provided for @ui_319.
  ///
  /// In ru, this message translates to:
  /// **'Остаться'**
  String get ui_319;

  /// No description provided for @ui_320.
  ///
  /// In ru, this message translates to:
  /// **'Выйти'**
  String get ui_320;

  /// No description provided for @ui_321.
  ///
  /// In ru, this message translates to:
  /// **'ВЫ'**
  String get ui_321;

  /// No description provided for @ui_322.
  ///
  /// In ru, this message translates to:
  /// **'Голы'**
  String get ui_322;

  /// No description provided for @ui_323.
  ///
  /// In ru, this message translates to:
  /// **'Удары'**
  String get ui_323;

  /// No description provided for @ui_324.
  ///
  /// In ru, this message translates to:
  /// **'В створ'**
  String get ui_324;

  /// No description provided for @ui_325.
  ///
  /// In ru, this message translates to:
  /// **'Владение'**
  String get ui_325;

  /// No description provided for @ui_326.
  ///
  /// In ru, this message translates to:
  /// **'Входы в финальную треть: левый'**
  String get ui_326;

  /// No description provided for @ui_327.
  ///
  /// In ru, this message translates to:
  /// **'Входы в финальную треть: центр'**
  String get ui_327;

  /// No description provided for @ui_328.
  ///
  /// In ru, this message translates to:
  /// **'Входы в финальную треть: правый'**
  String get ui_328;

  /// No description provided for @ui_329.
  ///
  /// In ru, this message translates to:
  /// **'Потери в своей трети'**
  String get ui_329;

  /// No description provided for @ui_330.
  ///
  /// In ru, this message translates to:
  /// **'Фолы'**
  String get ui_330;

  /// No description provided for @ui_331.
  ///
  /// In ru, this message translates to:
  /// **'Жёлтые'**
  String get ui_331;

  /// No description provided for @ui_332.
  ///
  /// In ru, this message translates to:
  /// **'Красные'**
  String get ui_332;

  /// No description provided for @ui_333.
  ///
  /// In ru, this message translates to:
  /// **'Угловые'**
  String get ui_333;

  /// No description provided for @ui_334.
  ///
  /// In ru, this message translates to:
  /// **'Запас сил'**
  String get ui_334;

  /// No description provided for @ui_335.
  ///
  /// In ru, this message translates to:
  /// **'Тактика на матч'**
  String get ui_335;

  /// No description provided for @ui_336.
  ///
  /// In ru, this message translates to:
  /// **'АТАКА ↑'**
  String get ui_336;

  /// No description provided for @ui_337.
  ///
  /// In ru, this message translates to:
  /// **'Стрелки'**
  String get ui_337;

  /// No description provided for @ui_338.
  ///
  /// In ru, this message translates to:
  /// **'Связи'**
  String get ui_338;

  /// No description provided for @ui_339.
  ///
  /// In ru, this message translates to:
  /// **'Модель: новое лучше'**
  String get ui_339;

  /// No description provided for @ui_340.
  ///
  /// In ru, this message translates to:
  /// **'Модель: новое хуже'**
  String get ui_340;

  /// No description provided for @ui_341.
  ///
  /// In ru, this message translates to:
  /// **'Модель: без заметной разницы'**
  String get ui_341;

  /// No description provided for @ui_342.
  ///
  /// In ru, this message translates to:
  /// **'СХЕМА'**
  String get ui_342;

  /// No description provided for @ui_343.
  ///
  /// In ru, this message translates to:
  /// **'МЕНТАЛЬНОСТЬ'**
  String get ui_343;

  /// No description provided for @ui_344.
  ///
  /// In ru, this message translates to:
  /// **'ЛИНИЯ ОБОРОНЫ'**
  String get ui_344;

  /// No description provided for @ui_345.
  ///
  /// In ru, this message translates to:
  /// **'АКЦЕНТ АТАКИ'**
  String get ui_345;

  /// No description provided for @ui_346.
  ///
  /// In ru, this message translates to:
  /// **'ПРЕССИНГ'**
  String get ui_346;

  /// No description provided for @ui_347.
  ///
  /// In ru, this message translates to:
  /// **'ТЕМП'**
  String get ui_347;

  /// No description provided for @ui_348.
  ///
  /// In ru, this message translates to:
  /// **'ШИРИНА'**
  String get ui_348;

  /// No description provided for @ui_349.
  ///
  /// In ru, this message translates to:
  /// **'СТИЛЬ ПАСА'**
  String get ui_349;

  /// No description provided for @ui_350.
  ///
  /// In ru, this message translates to:
  /// **'Изменения вступят в силу с ближайшего возобновления.'**
  String get ui_350;

  /// No description provided for @ui_351.
  ///
  /// In ru, this message translates to:
  /// **'Замены недоступны: лимит исчерпан или скамейка пуста.'**
  String get ui_351;

  /// No description provided for @ui_352.
  ///
  /// In ru, this message translates to:
  /// **'НА ПОЛЕ — КОГО ЗАМЕНИТЬ'**
  String get ui_352;

  /// No description provided for @ui_353.
  ///
  /// In ru, this message translates to:
  /// **'СКАМЕЙКА — КТО ВЫЙДЕТ'**
  String get ui_353;

  /// No description provided for @ui_354.
  ///
  /// In ru, this message translates to:
  /// **'Выберите игрока на поле и игрока со скамейки.'**
  String get ui_354;

  /// No description provided for @ui_355.
  ///
  /// In ru, this message translates to:
  /// **'Сделать замену'**
  String get ui_355;

  /// No description provided for @ui_356.
  ///
  /// In ru, this message translates to:
  /// **'по команде тренера'**
  String get ui_356;

  /// No description provided for @ui_357.
  ///
  /// In ru, this message translates to:
  /// **'красная карточка'**
  String get ui_357;

  /// No description provided for @ui_358.
  ///
  /// In ru, this message translates to:
  /// **'помощник просит внимание'**
  String get ui_358;

  /// No description provided for @ui_359.
  ///
  /// In ru, this message translates to:
  /// **'важный сигнал помощника'**
  String get ui_359;

  /// No description provided for @ui_360.
  ///
  /// In ru, this message translates to:
  /// **'открыто меню'**
  String get ui_360;

  /// No description provided for @ui_361.
  ///
  /// In ru, this message translates to:
  /// **'приложение было свёрнуто'**
  String get ui_361;

  /// No description provided for @ui_362.
  ///
  /// In ru, this message translates to:
  /// **'ключевой момент матча'**
  String get ui_362;

  /// No description provided for @ui_363.
  ///
  /// In ru, this message translates to:
  /// **'начало'**
  String get ui_363;

  /// No description provided for @ui_364.
  ///
  /// In ru, this message translates to:
  /// **'розыгрыш'**
  String get ui_364;

  /// No description provided for @ui_365.
  ///
  /// In ru, this message translates to:
  /// **'продвижение'**
  String get ui_365;

  /// No description provided for @ui_366.
  ///
  /// In ru, this message translates to:
  /// **'вход в треть'**
  String get ui_366;

  /// No description provided for @ui_367.
  ///
  /// In ru, this message translates to:
  /// **'удар'**
  String get ui_367;

  /// No description provided for @ui_368.
  ///
  /// In ru, this message translates to:
  /// **'гол'**
  String get ui_368;

  /// No description provided for @ui_369.
  ///
  /// In ru, this message translates to:
  /// **'фол'**
  String get ui_369;

  /// No description provided for @ui_370.
  ///
  /// In ru, this message translates to:
  /// **'карточка'**
  String get ui_370;

  /// No description provided for @ui_371.
  ///
  /// In ru, this message translates to:
  /// **'травма'**
  String get ui_371;

  /// No description provided for @ui_372.
  ///
  /// In ru, this message translates to:
  /// **'замена'**
  String get ui_372;

  /// No description provided for @ui_373.
  ///
  /// In ru, this message translates to:
  /// **'тактика'**
  String get ui_373;

  /// No description provided for @ui_374.
  ///
  /// In ru, this message translates to:
  /// **'перерыв'**
  String get ui_374;

  /// No description provided for @ui_375.
  ///
  /// In ru, this message translates to:
  /// **'конец матча'**
  String get ui_375;

  /// No description provided for @ui_376.
  ///
  /// In ru, this message translates to:
  /// **'ПОВТОР МАТЧА'**
  String get ui_376;

  /// No description provided for @ui_377.
  ///
  /// In ru, this message translates to:
  /// **'Перетаскивайте таймлайн или прогресс такта, чтобы остановить нужный кадр.'**
  String get ui_377;

  /// No description provided for @ui_378.
  ///
  /// In ru, this message translates to:
  /// **'В этом такте нет текстовых событий'**
  String get ui_378;

  /// No description provided for @ui_379.
  ///
  /// In ru, this message translates to:
  /// **'Прогресс такта'**
  String get ui_379;

  /// No description provided for @ui_380.
  ///
  /// In ru, this message translates to:
  /// **'Эпизод'**
  String get ui_380;

  /// No description provided for @ui_381.
  ///
  /// In ru, this message translates to:
  /// **'Такт'**
  String get ui_381;

  /// No description provided for @ui_382.
  ///
  /// In ru, this message translates to:
  /// **'Отчёт'**
  String get ui_382;

  /// No description provided for @ui_383.
  ///
  /// In ru, this message translates to:
  /// **'События'**
  String get ui_383;

  /// No description provided for @ui_384.
  ///
  /// In ru, this message translates to:
  /// **'Статистика'**
  String get ui_384;

  /// No description provided for @ui_385.
  ///
  /// In ru, this message translates to:
  /// **'Передачи'**
  String get ui_385;

  /// No description provided for @ui_386.
  ///
  /// In ru, this message translates to:
  /// **'Длинные передачи'**
  String get ui_386;

  /// No description provided for @ui_387.
  ///
  /// In ru, this message translates to:
  /// **'Дриблинг'**
  String get ui_387;

  /// No description provided for @ui_388.
  ///
  /// In ru, this message translates to:
  /// **'Перехваты'**
  String get ui_388;

  /// No description provided for @ui_389.
  ///
  /// In ru, this message translates to:
  /// **'Оценки'**
  String get ui_389;

  /// No description provided for @ui_390.
  ///
  /// In ru, this message translates to:
  /// **'Тактических изменений и вердиктов помощника не было — матч прошёл по исходному плану.'**
  String get ui_390;

  /// No description provided for @ui_391.
  ///
  /// In ru, this message translates to:
  /// **'Выводы'**
  String get ui_391;

  /// No description provided for @ui_392.
  ///
  /// In ru, this message translates to:
  /// **'Изменение внесено вручную — без автоматической проверки эффекта.'**
  String get ui_392;

  /// No description provided for @ui_393.
  ///
  /// In ru, this message translates to:
  /// **'Стандарт'**
  String get ui_393;

  /// No description provided for @ui_394.
  ///
  /// In ru, this message translates to:
  /// **'Наша атака →'**
  String get ui_394;

  /// No description provided for @ui_395.
  ///
  /// In ru, this message translates to:
  /// **'Атака соперника ←'**
  String get ui_395;

  /// No description provided for @ui_396.
  ///
  /// In ru, this message translates to:
  /// **'Легенда поля'**
  String get ui_396;

  /// No description provided for @ui_397.
  ///
  /// In ru, this message translates to:
  /// **'Легенда'**
  String get ui_397;

  /// No description provided for @ui_398.
  ///
  /// In ru, this message translates to:
  /// **'— короткий пас   --- длинная передача   ━ удар'**
  String get ui_398;

  /// No description provided for @ui_399.
  ///
  /// In ru, this message translates to:
  /// **'Вспышка у мяча — гол, сейв, блок, фол или карточка.'**
  String get ui_399;

  /// No description provided for @ui_400.
  ///
  /// In ru, this message translates to:
  /// **'Что скажете команде?'**
  String get ui_400;

  /// No description provided for @ui_401.
  ///
  /// In ru, this message translates to:
  /// **'Выбор повлияет на мораль и форму игроков команды.'**
  String get ui_401;

  /// No description provided for @ui_402.
  ///
  /// In ru, this message translates to:
  /// **'К списку новостей'**
  String get ui_402;

  /// No description provided for @ui_403.
  ///
  /// In ru, this message translates to:
  /// **'Новости'**
  String get ui_403;

  /// No description provided for @ui_404.
  ///
  /// In ru, this message translates to:
  /// **'В этой рубрике пока нет материалов'**
  String get ui_404;

  /// No description provided for @ui_405.
  ///
  /// In ru, this message translates to:
  /// **'СЛУХ'**
  String get ui_405;

  /// No description provided for @ui_406.
  ///
  /// In ru, this message translates to:
  /// **'УПОМЯНУТЫ В МАТЕРИАЛЕ'**
  String get ui_406;

  /// No description provided for @ui_407.
  ///
  /// In ru, this message translates to:
  /// **'Все'**
  String get ui_407;

  /// No description provided for @ui_408.
  ///
  /// In ru, this message translates to:
  /// **'Матчи'**
  String get ui_408;

  /// No description provided for @ui_409.
  ///
  /// In ru, this message translates to:
  /// **'Бомбардиры'**
  String get ui_409;

  /// No description provided for @ui_410.
  ///
  /// In ru, this message translates to:
  /// **'Обзоры'**
  String get ui_410;

  /// No description provided for @ui_411.
  ///
  /// In ru, this message translates to:
  /// **'Пресса'**
  String get ui_411;

  /// No description provided for @ui_412.
  ///
  /// In ru, this message translates to:
  /// **'Слухи'**
  String get ui_412;

  /// No description provided for @ui_413.
  ///
  /// In ru, this message translates to:
  /// **'ПРОГНОЗ'**
  String get ui_413;

  /// No description provided for @ui_414.
  ///
  /// In ru, this message translates to:
  /// **'ГОНКА'**
  String get ui_414;

  /// No description provided for @ui_415.
  ///
  /// In ru, this message translates to:
  /// **'ГОНКА БОМБАРДИРОВ'**
  String get ui_415;

  /// No description provided for @ui_416.
  ///
  /// In ru, this message translates to:
  /// **'СЕНСАЦИЯ'**
  String get ui_416;

  /// No description provided for @ui_417.
  ///
  /// In ru, this message translates to:
  /// **'КРИЗИС'**
  String get ui_417;

  /// No description provided for @ui_418.
  ///
  /// In ru, this message translates to:
  /// **'ВЫЖИВАНИЕ'**
  String get ui_418;

  /// No description provided for @ui_419.
  ///
  /// In ru, this message translates to:
  /// **'ИТОГИ СЕЗОНА'**
  String get ui_419;

  /// No description provided for @ui_420.
  ///
  /// In ru, this message translates to:
  /// **'ОБЗОР ТУРА'**
  String get ui_420;

  /// No description provided for @ui_421.
  ///
  /// In ru, this message translates to:
  /// **'ТРАНСФЕРЫ'**
  String get ui_421;

  /// No description provided for @ui_422.
  ///
  /// In ru, this message translates to:
  /// **'КУБОК'**
  String get ui_422;

  /// No description provided for @ui_423.
  ///
  /// In ru, this message translates to:
  /// **'КОНТРАКТЫ'**
  String get ui_423;

  /// No description provided for @ui_424.
  ///
  /// In ru, this message translates to:
  /// **'СЕЗОН'**
  String get ui_424;

  /// No description provided for @ui_425.
  ///
  /// In ru, this message translates to:
  /// **'ТРЕНИРОВКИ'**
  String get ui_425;

  /// No description provided for @ui_426.
  ///
  /// In ru, this message translates to:
  /// **'АКАДЕМИЯ'**
  String get ui_426;

  /// No description provided for @ui_427.
  ///
  /// In ru, this message translates to:
  /// **'ПРЕССА'**
  String get ui_427;

  /// No description provided for @ui_428.
  ///
  /// In ru, this message translates to:
  /// **'ЛИГА'**
  String get ui_428;

  /// No description provided for @ui_429.
  ///
  /// In ru, this message translates to:
  /// **'ГЛАВНОЕ'**
  String get ui_429;

  /// No description provided for @ui_430.
  ///
  /// In ru, this message translates to:
  /// **'Читать полностью →'**
  String get ui_430;

  /// No description provided for @ui_431.
  ///
  /// In ru, this message translates to:
  /// **'материал'**
  String get ui_431;

  /// No description provided for @ui_432.
  ///
  /// In ru, this message translates to:
  /// **'материала'**
  String get ui_432;

  /// No description provided for @ui_433.
  ///
  /// In ru, this message translates to:
  /// **'материалов'**
  String get ui_433;

  /// No description provided for @ui_434.
  ///
  /// In ru, this message translates to:
  /// **'Пропустить'**
  String get ui_434;

  /// No description provided for @ui_435.
  ///
  /// In ru, this message translates to:
  /// **'Уточняющий вопрос'**
  String get ui_435;

  /// No description provided for @ui_436.
  ///
  /// In ru, this message translates to:
  /// **'Уточнить'**
  String get ui_436;

  /// No description provided for @ui_437.
  ///
  /// In ru, this message translates to:
  /// **'Готово'**
  String get ui_437;

  /// No description provided for @ui_438.
  ///
  /// In ru, this message translates to:
  /// **'Далее'**
  String get ui_438;

  /// No description provided for @ui_439.
  ///
  /// In ru, this message translates to:
  /// **'Пресс-конференция пропущена'**
  String get ui_439;

  /// No description provided for @ui_440.
  ///
  /// In ru, this message translates to:
  /// **'Вы досрочно завершили общение с прессой'**
  String get ui_440;

  /// No description provided for @ui_441.
  ///
  /// In ru, this message translates to:
  /// **'Пресс-конференция завершена'**
  String get ui_441;

  /// No description provided for @ui_442.
  ///
  /// In ru, this message translates to:
  /// **'Пресса обязательно отметит, что тренер не стал отвечать на все вопросы.'**
  String get ui_442;

  /// No description provided for @ui_443.
  ///
  /// In ru, this message translates to:
  /// **'Пресса отреагирует на это завтра: в ленте появятся заметки и разные взгляды на ваши слова.'**
  String get ui_443;

  /// No description provided for @ui_444.
  ///
  /// In ru, this message translates to:
  /// **'План возвращён к исходной тактике.'**
  String get ui_444;

  /// No description provided for @ui_445.
  ///
  /// In ru, this message translates to:
  /// **'Тактика сохранена в карьеру.'**
  String get ui_445;

  /// No description provided for @ui_446.
  ///
  /// In ru, this message translates to:
  /// **'План применяется только на этот матч.'**
  String get ui_446;

  /// No description provided for @ui_447.
  ///
  /// In ru, this message translates to:
  /// **'Тактика изменена — прогноз пересчитан.'**
  String get ui_447;

  /// No description provided for @ui_448.
  ///
  /// In ru, this message translates to:
  /// **'Выйти в хаб?'**
  String get ui_448;

  /// No description provided for @ui_449.
  ///
  /// In ru, this message translates to:
  /// **'Матч останется несыгранным, вернётесь к подготовке.'**
  String get ui_449;

  /// No description provided for @ui_450.
  ///
  /// In ru, this message translates to:
  /// **'Выйти в хаб'**
  String get ui_450;

  /// No description provided for @ui_451.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось построить анализ матча'**
  String get ui_451;

  /// No description provided for @ui_452.
  ///
  /// In ru, this message translates to:
  /// **'Вернуться в хаб'**
  String get ui_452;

  /// No description provided for @ui_453.
  ///
  /// In ru, this message translates to:
  /// **'Начать матч без анализа'**
  String get ui_453;

  /// No description provided for @ui_454.
  ///
  /// In ru, this message translates to:
  /// **'ПРОГНОЗ НА МАТЧ'**
  String get ui_454;

  /// No description provided for @ui_455.
  ///
  /// In ru, this message translates to:
  /// **'Мы'**
  String get ui_455;

  /// No description provided for @ui_456.
  ///
  /// In ru, this message translates to:
  /// **'Соперник'**
  String get ui_456;

  /// No description provided for @ui_457.
  ///
  /// In ru, this message translates to:
  /// **'Входы в финальную треть'**
  String get ui_457;

  /// No description provided for @ui_458.
  ///
  /// In ru, this message translates to:
  /// **'СВОЯ ТАКТИКА'**
  String get ui_458;

  /// No description provided for @ui_459.
  ///
  /// In ru, this message translates to:
  /// **'Изменить тактику'**
  String get ui_459;

  /// No description provided for @ui_460.
  ///
  /// In ru, this message translates to:
  /// **'Только на этот матч'**
  String get ui_460;

  /// No description provided for @ui_461.
  ///
  /// In ru, this message translates to:
  /// **'Сохранить в карьеру'**
  String get ui_461;

  /// No description provided for @ui_462.
  ///
  /// In ru, this message translates to:
  /// **'ИЗ ПРОШЛОГО ОПЫТА'**
  String get ui_462;

  /// No description provided for @ui_463.
  ///
  /// In ru, this message translates to:
  /// **'План на матч'**
  String get ui_463;

  /// No description provided for @ui_464.
  ///
  /// In ru, this message translates to:
  /// **'Почему'**
  String get ui_464;

  /// No description provided for @ui_465.
  ///
  /// In ru, this message translates to:
  /// **'Состав соперника'**
  String get ui_465;

  /// No description provided for @ui_466.
  ///
  /// In ru, this message translates to:
  /// **'лидер атак'**
  String get ui_466;

  /// No description provided for @ui_467.
  ///
  /// In ru, this message translates to:
  /// **'ЧТО ПРЕДЛАГАЕМ ИЗМЕНИТЬ'**
  String get ui_467;

  /// No description provided for @ui_468.
  ///
  /// In ru, this message translates to:
  /// **'Модель не видит изменений, которые дали бы устойчивый выигрыш относительно текущего плана. Это нормально: план уже близок к оптимальному под этого соперника.'**
  String get ui_468;

  /// No description provided for @ui_469.
  ///
  /// In ru, this message translates to:
  /// **'КЛЮЧЕВЫЕ ДУЭЛИ'**
  String get ui_469;

  /// No description provided for @ui_470.
  ///
  /// In ru, this message translates to:
  /// **'СИЛЬНАЯ СТОРОНА'**
  String get ui_470;

  /// No description provided for @ui_471.
  ///
  /// In ru, this message translates to:
  /// **'СЛАБОЕ МЕСТО'**
  String get ui_471;

  /// No description provided for @ui_472.
  ///
  /// In ru, this message translates to:
  /// **'НЕЙТРАЛЬНО'**
  String get ui_472;

  /// No description provided for @ui_473.
  ///
  /// In ru, this message translates to:
  /// **'Левый'**
  String get ui_473;

  /// No description provided for @ui_474.
  ///
  /// In ru, this message translates to:
  /// **'Центр'**
  String get ui_474;

  /// No description provided for @ui_475.
  ///
  /// In ru, this message translates to:
  /// **'Правый'**
  String get ui_475;

  /// No description provided for @ui_476.
  ///
  /// In ru, this message translates to:
  /// **'СХЕМА ПРОТИВ СХЕМЫ'**
  String get ui_476;

  /// No description provided for @ui_477.
  ///
  /// In ru, this message translates to:
  /// **'КЛЮЧЕВЫЕ ИГРОКИ'**
  String get ui_477;

  /// No description provided for @ui_478.
  ///
  /// In ru, this message translates to:
  /// **'СЛАБЫЕ МЕСТА'**
  String get ui_478;

  /// No description provided for @ui_479.
  ///
  /// In ru, this message translates to:
  /// **'Явных кадровых слабостей не видно — играйте от своей модели.'**
  String get ui_479;

  /// No description provided for @ui_480.
  ///
  /// In ru, this message translates to:
  /// **'ВЕРОЯТНЫЙ СОСТАВ'**
  String get ui_480;

  /// No description provided for @ui_481.
  ///
  /// In ru, this message translates to:
  /// **'завершение'**
  String get ui_481;

  /// No description provided for @ui_482.
  ///
  /// In ru, this message translates to:
  /// **'пас'**
  String get ui_482;

  /// No description provided for @ui_483.
  ///
  /// In ru, this message translates to:
  /// **'дриблинг'**
  String get ui_483;

  /// No description provided for @ui_484.
  ///
  /// In ru, this message translates to:
  /// **'скорость'**
  String get ui_484;

  /// No description provided for @ui_485.
  ///
  /// In ru, this message translates to:
  /// **'отбор'**
  String get ui_485;

  /// No description provided for @ui_486.
  ///
  /// In ru, this message translates to:
  /// **'игра головой'**
  String get ui_486;

  /// No description provided for @ui_487.
  ///
  /// In ru, this message translates to:
  /// **'План на матч изменён'**
  String get ui_487;

  /// No description provided for @ui_488.
  ///
  /// In ru, this message translates to:
  /// **'Вернуть исходный'**
  String get ui_488;

  /// No description provided for @ui_489.
  ///
  /// In ru, this message translates to:
  /// **'План на матч не изменён'**
  String get ui_489;

  /// No description provided for @ui_490.
  ///
  /// In ru, this message translates to:
  /// **'Начать матч'**
  String get ui_490;

  /// No description provided for @ui_491.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось прочитать сохранение.'**
  String get ui_491;

  /// No description provided for @ui_492.
  ///
  /// In ru, this message translates to:
  /// **'Расторгнуть'**
  String get ui_492;

  /// No description provided for @ui_493.
  ///
  /// In ru, this message translates to:
  /// **'Игрок больше не в вашем клубе'**
  String get ui_493;

  /// No description provided for @ui_494.
  ///
  /// In ru, this message translates to:
  /// **'Разговор и контракт'**
  String get ui_494;

  /// No description provided for @ui_495.
  ///
  /// In ru, this message translates to:
  /// **'Мораль'**
  String get ui_495;

  /// No description provided for @ui_496.
  ///
  /// In ru, this message translates to:
  /// **'Зарплата'**
  String get ui_496;

  /// No description provided for @ui_497.
  ///
  /// In ru, this message translates to:
  /// **'Контракт'**
  String get ui_497;

  /// No description provided for @ui_498.
  ///
  /// In ru, this message translates to:
  /// **'Обещание'**
  String get ui_498;

  /// No description provided for @ui_499.
  ///
  /// In ru, this message translates to:
  /// **'Место в основе'**
  String get ui_499;

  /// No description provided for @ui_500.
  ///
  /// In ru, this message translates to:
  /// **'Травма'**
  String get ui_500;

  /// No description provided for @ui_501.
  ///
  /// In ru, this message translates to:
  /// **'Дисквал.'**
  String get ui_501;

  /// No description provided for @ui_502.
  ///
  /// In ru, this message translates to:
  /// **'Разговор'**
  String get ui_502;

  /// No description provided for @ui_503.
  ///
  /// In ru, this message translates to:
  /// **'Похвалить'**
  String get ui_503;

  /// No description provided for @ui_504.
  ///
  /// In ru, this message translates to:
  /// **'Поддержать'**
  String get ui_504;

  /// No description provided for @ui_505.
  ///
  /// In ru, this message translates to:
  /// **'Покритиковать'**
  String get ui_505;

  /// No description provided for @ui_506.
  ///
  /// In ru, this message translates to:
  /// **'Пообещать основу'**
  String get ui_506;

  /// No description provided for @ui_507.
  ///
  /// In ru, this message translates to:
  /// **'Обсудить продление'**
  String get ui_507;

  /// No description provided for @ui_508.
  ///
  /// In ru, this message translates to:
  /// **'Расторгнуть контракт'**
  String get ui_508;

  /// No description provided for @ui_509.
  ///
  /// In ru, this message translates to:
  /// **'Разговоры с игроком доступны раз в неделю. Переговоры по контракту можно начинать в любой момент.'**
  String get ui_509;

  /// No description provided for @ui_510.
  ///
  /// In ru, this message translates to:
  /// **'Сейчас'**
  String get ui_510;

  /// No description provided for @ui_511.
  ///
  /// In ru, this message translates to:
  /// **'Контракт до'**
  String get ui_511;

  /// No description provided for @ui_512.
  ///
  /// In ru, this message translates to:
  /// **'Запрос'**
  String get ui_512;

  /// No description provided for @ui_513.
  ///
  /// In ru, this message translates to:
  /// **'Срок'**
  String get ui_513;

  /// No description provided for @ui_514.
  ///
  /// In ru, this message translates to:
  /// **'Ваше предложение'**
  String get ui_514;

  /// No description provided for @ui_515.
  ///
  /// In ru, this message translates to:
  /// **'Уменьшить зарплату'**
  String get ui_515;

  /// No description provided for @ui_516.
  ///
  /// In ru, this message translates to:
  /// **'Увеличить зарплату'**
  String get ui_516;

  /// No description provided for @ui_517.
  ///
  /// In ru, this message translates to:
  /// **'Предложить требуемое'**
  String get ui_517;

  /// No description provided for @ui_518.
  ///
  /// In ru, this message translates to:
  /// **'Предложить контракт'**
  String get ui_518;

  /// No description provided for @ui_519.
  ///
  /// In ru, this message translates to:
  /// **'Вратари'**
  String get ui_519;

  /// No description provided for @ui_520.
  ///
  /// In ru, this message translates to:
  /// **'Защита'**
  String get ui_520;

  /// No description provided for @ui_521.
  ///
  /// In ru, this message translates to:
  /// **'Полузащита'**
  String get ui_521;

  /// No description provided for @ui_522.
  ///
  /// In ru, this message translates to:
  /// **'Атака'**
  String get ui_522;

  /// No description provided for @ui_523.
  ///
  /// In ru, this message translates to:
  /// **'Поиск игрока'**
  String get ui_523;

  /// No description provided for @ui_524.
  ///
  /// In ru, this message translates to:
  /// **'По рейтингу'**
  String get ui_524;

  /// No description provided for @ui_525.
  ///
  /// In ru, this message translates to:
  /// **'По имени'**
  String get ui_525;

  /// No description provided for @ui_526.
  ///
  /// In ru, this message translates to:
  /// **'По возрасту'**
  String get ui_526;

  /// No description provided for @ui_527.
  ///
  /// In ru, this message translates to:
  /// **'По стоимости'**
  String get ui_527;

  /// No description provided for @ui_528.
  ///
  /// In ru, this message translates to:
  /// **'По зарплате'**
  String get ui_528;

  /// No description provided for @ui_529.
  ///
  /// In ru, this message translates to:
  /// **'По контракту'**
  String get ui_529;

  /// No description provided for @ui_530.
  ///
  /// In ru, this message translates to:
  /// **'Поз'**
  String get ui_530;

  /// No description provided for @ui_531.
  ///
  /// In ru, this message translates to:
  /// **'Игрок'**
  String get ui_531;

  /// No description provided for @ui_532.
  ///
  /// In ru, this message translates to:
  /// **'Возр'**
  String get ui_532;

  /// No description provided for @ui_533.
  ///
  /// In ru, this message translates to:
  /// **'Рейт'**
  String get ui_533;

  /// No description provided for @ui_534.
  ///
  /// In ru, this message translates to:
  /// **'Стоим.'**
  String get ui_534;

  /// No description provided for @ui_535.
  ///
  /// In ru, this message translates to:
  /// **'З/п'**
  String get ui_535;

  /// No description provided for @ui_536.
  ///
  /// In ru, this message translates to:
  /// **'Нет игроков по фильтру'**
  String get ui_536;

  /// No description provided for @ui_537.
  ///
  /// In ru, this message translates to:
  /// **'Выберите игрока'**
  String get ui_537;

  /// No description provided for @ui_538.
  ///
  /// In ru, this message translates to:
  /// **'Вратарские навыки'**
  String get ui_538;

  /// No description provided for @ui_539.
  ///
  /// In ru, this message translates to:
  /// **'Техника'**
  String get ui_539;

  /// No description provided for @ui_540.
  ///
  /// In ru, this message translates to:
  /// **'Ментальность'**
  String get ui_540;

  /// No description provided for @ui_541.
  ///
  /// In ru, this message translates to:
  /// **'Физика'**
  String get ui_541;

  /// No description provided for @ui_542.
  ///
  /// In ru, this message translates to:
  /// **'Потенциал'**
  String get ui_542;

  /// No description provided for @ui_543.
  ///
  /// In ru, this message translates to:
  /// **'Сгенерирован'**
  String get ui_543;

  /// No description provided for @ui_544.
  ///
  /// In ru, this message translates to:
  /// **'В аренде'**
  String get ui_544;

  /// No description provided for @ui_545.
  ///
  /// In ru, this message translates to:
  /// **'Контракт истекает'**
  String get ui_545;

  /// No description provided for @ui_546.
  ///
  /// In ru, this message translates to:
  /// **'Обещание: основа'**
  String get ui_546;

  /// No description provided for @ui_547.
  ///
  /// In ru, this message translates to:
  /// **'Позиция'**
  String get ui_547;

  /// No description provided for @ui_548.
  ///
  /// In ru, this message translates to:
  /// **'Стоимость'**
  String get ui_548;

  /// No description provided for @ui_549.
  ///
  /// In ru, this message translates to:
  /// **'Статус контракта'**
  String get ui_549;

  /// No description provided for @ui_550.
  ///
  /// In ru, this message translates to:
  /// **'Рост'**
  String get ui_550;

  /// No description provided for @ui_551.
  ///
  /// In ru, this message translates to:
  /// **'Вес'**
  String get ui_551;

  /// No description provided for @ui_552.
  ///
  /// In ru, this message translates to:
  /// **'Нога'**
  String get ui_552;

  /// No description provided for @ui_553.
  ///
  /// In ru, this message translates to:
  /// **'Номер'**
  String get ui_553;

  /// No description provided for @ui_554.
  ///
  /// In ru, this message translates to:
  /// **'В основе'**
  String get ui_554;

  /// No description provided for @ui_555.
  ///
  /// In ru, this message translates to:
  /// **'Минуты'**
  String get ui_555;

  /// No description provided for @ui_556.
  ///
  /// In ru, this message translates to:
  /// **'Ср. рейтинг'**
  String get ui_556;

  /// No description provided for @ui_557.
  ///
  /// In ru, this message translates to:
  /// **'Ассисты'**
  String get ui_557;

  /// No description provided for @ui_558.
  ///
  /// In ru, this message translates to:
  /// **'ЖК'**
  String get ui_558;

  /// No description provided for @ui_559.
  ///
  /// In ru, this message translates to:
  /// **'КК'**
  String get ui_559;

  /// No description provided for @ui_560.
  ///
  /// In ru, this message translates to:
  /// **'Действия'**
  String get ui_560;

  /// No description provided for @ui_561.
  ///
  /// In ru, this message translates to:
  /// **'Россия'**
  String get ui_561;

  /// No description provided for @ui_562.
  ///
  /// In ru, this message translates to:
  /// **'Бразилия'**
  String get ui_562;

  /// No description provided for @ui_563.
  ///
  /// In ru, this message translates to:
  /// **'Аргентина'**
  String get ui_563;

  /// No description provided for @ui_564.
  ///
  /// In ru, this message translates to:
  /// **'Хорватия'**
  String get ui_564;

  /// No description provided for @ui_565.
  ///
  /// In ru, this message translates to:
  /// **'Сербия'**
  String get ui_565;

  /// No description provided for @ui_566.
  ///
  /// In ru, this message translates to:
  /// **'США'**
  String get ui_566;

  /// No description provided for @ui_567.
  ///
  /// In ru, this message translates to:
  /// **'Япония'**
  String get ui_567;

  /// No description provided for @ui_568.
  ///
  /// In ru, this message translates to:
  /// **'Марокко'**
  String get ui_568;

  /// No description provided for @ui_569.
  ///
  /// In ru, this message translates to:
  /// **'Сенегал'**
  String get ui_569;

  /// No description provided for @ui_570.
  ///
  /// In ru, this message translates to:
  /// **'Тренер'**
  String get ui_570;

  /// No description provided for @ui_571.
  ///
  /// In ru, this message translates to:
  /// **'Сбросить ракурс'**
  String get ui_571;

  /// No description provided for @ui_572.
  ///
  /// In ru, this message translates to:
  /// **'Глобус Европы'**
  String get ui_572;

  /// No description provided for @ui_573.
  ///
  /// In ru, this message translates to:
  /// **'Вращайте глобус перетаскиванием и нажмите на страну, чтобы выбрать лигу и клуб'**
  String get ui_573;

  /// No description provided for @ui_574.
  ///
  /// In ru, this message translates to:
  /// **'Назад в главное меню'**
  String get ui_574;

  /// No description provided for @ui_575.
  ///
  /// In ru, this message translates to:
  /// **'Выберите страну, лигу и клуб для начала карьеры'**
  String get ui_575;

  /// No description provided for @ui_576.
  ///
  /// In ru, this message translates to:
  /// **'Страны'**
  String get ui_576;

  /// No description provided for @ui_577.
  ///
  /// In ru, this message translates to:
  /// **'1 лига · выберите турнир'**
  String get ui_577;

  /// No description provided for @ui_578.
  ///
  /// In ru, this message translates to:
  /// **'Другая страна'**
  String get ui_578;

  /// No description provided for @ui_579.
  ///
  /// In ru, this message translates to:
  /// **'Для этой страны пока нет лиг'**
  String get ui_579;

  /// No description provided for @ui_580.
  ///
  /// In ru, this message translates to:
  /// **'Назад к выбору лиги'**
  String get ui_580;

  /// No description provided for @ui_581.
  ///
  /// In ru, this message translates to:
  /// **'Имя тренера'**
  String get ui_581;

  /// No description provided for @ui_582.
  ///
  /// In ru, this message translates to:
  /// **'Случайный клуб'**
  String get ui_582;

  /// No description provided for @ui_583.
  ///
  /// In ru, this message translates to:
  /// **'Поиск клуба'**
  String get ui_583;

  /// No description provided for @ui_584.
  ///
  /// In ru, this message translates to:
  /// **'По репутации'**
  String get ui_584;

  /// No description provided for @ui_585.
  ///
  /// In ru, this message translates to:
  /// **'По составу'**
  String get ui_585;

  /// No description provided for @ui_586.
  ///
  /// In ru, this message translates to:
  /// **'По бюджету'**
  String get ui_586;

  /// No description provided for @ui_587.
  ///
  /// In ru, this message translates to:
  /// **'По названию'**
  String get ui_587;

  /// No description provided for @ui_588.
  ///
  /// In ru, this message translates to:
  /// **'Клубы не найдены'**
  String get ui_588;

  /// No description provided for @ui_589.
  ///
  /// In ru, this message translates to:
  /// **'Выберите клуб'**
  String get ui_589;

  /// No description provided for @ui_590.
  ///
  /// In ru, this message translates to:
  /// **'Любой из 120 клубов — старт карьеры без ограничений'**
  String get ui_590;

  /// No description provided for @ui_591.
  ///
  /// In ru, this message translates to:
  /// **'репутация'**
  String get ui_591;

  /// No description provided for @ui_592.
  ///
  /// In ru, this message translates to:
  /// **'Лучшие игроки'**
  String get ui_592;

  /// No description provided for @ui_593.
  ///
  /// In ru, this message translates to:
  /// **'Начать карьеру'**
  String get ui_593;

  /// No description provided for @ui_594.
  ///
  /// In ru, this message translates to:
  /// **'бюджет'**
  String get ui_594;

  /// No description provided for @ui_595.
  ///
  /// In ru, this message translates to:
  /// **'Вратарю доступно одно указание.'**
  String get ui_595;

  /// No description provided for @ui_596.
  ///
  /// In ru, this message translates to:
  /// **'Можно выбрать не больше двух указаний. Снимите одно из активных.'**
  String get ui_596;

  /// No description provided for @ui_597.
  ///
  /// In ru, this message translates to:
  /// **'Персональная опека настраивается перед конкретным матчем: соперник ещё не определён.'**
  String get ui_597;

  /// No description provided for @ui_598.
  ///
  /// In ru, this message translates to:
  /// **'Кого персонально опекать?'**
  String get ui_598;

  /// No description provided for @ui_599.
  ///
  /// In ru, this message translates to:
  /// **'открывает возможности и цену указаний'**
  String get ui_599;

  /// No description provided for @ui_600.
  ///
  /// In ru, this message translates to:
  /// **'РОЛЬ В СХЕМЕ'**
  String get ui_600;

  /// No description provided for @ui_601.
  ///
  /// In ru, this message translates to:
  /// **'Ввод: короткий'**
  String get ui_601;

  /// No description provided for @ui_602.
  ///
  /// In ru, this message translates to:
  /// **'Ввод: длинный'**
  String get ui_602;

  /// No description provided for @ui_603.
  ///
  /// In ru, this message translates to:
  /// **'Наведите на указание, чтобы увидеть эффект и цену. Активные указания отмечаются на поле.'**
  String get ui_603;

  /// No description provided for @ui_604.
  ///
  /// In ru, this message translates to:
  /// **'Переставить'**
  String get ui_604;

  /// No description provided for @ui_605.
  ///
  /// In ru, this message translates to:
  /// **'Защ'**
  String get ui_605;

  /// No description provided for @ui_606.
  ///
  /// In ru, this message translates to:
  /// **'Под'**
  String get ui_606;

  /// No description provided for @ui_607.
  ///
  /// In ru, this message translates to:
  /// **'Атк'**
  String get ui_607;

  /// No description provided for @ui_608.
  ///
  /// In ru, this message translates to:
  /// **'Сбалансированный'**
  String get ui_608;

  /// No description provided for @ui_609.
  ///
  /// In ru, this message translates to:
  /// **'Высокий прессинг'**
  String get ui_609;

  /// No description provided for @ui_610.
  ///
  /// In ru, this message translates to:
  /// **'Низкий блок'**
  String get ui_610;

  /// No description provided for @ui_611.
  ///
  /// In ru, this message translates to:
  /// **'Быстрый фланговый футбол'**
  String get ui_611;

  /// No description provided for @ui_612.
  ///
  /// In ru, this message translates to:
  /// **'Выберите игрока из запаса или резерва, чтобы занять слот.'**
  String get ui_612;

  /// No description provided for @ui_613.
  ///
  /// In ru, this message translates to:
  /// **'Выберите игрока из списка справа, чтобы поставить его на скамейку.'**
  String get ui_613;

  /// No description provided for @ui_614.
  ///
  /// In ru, this message translates to:
  /// **'Нельзя оставить стартовый состав из 10 игроков: нет доступной замены.'**
  String get ui_614;

  /// No description provided for @ui_615.
  ///
  /// In ru, this message translates to:
  /// **'Состав подобран автоматически с учётом пригодности и свежести.'**
  String get ui_615;

  /// No description provided for @ui_616.
  ///
  /// In ru, this message translates to:
  /// **'Заполните стартовый состав: нужно 11 игроков.'**
  String get ui_616;

  /// No description provided for @ui_617.
  ///
  /// In ru, this message translates to:
  /// **'В составе или на скамейке есть повторяющиеся игроки.'**
  String get ui_617;

  /// No description provided for @ui_618.
  ///
  /// In ru, this message translates to:
  /// **'Игрок не может быть одновременно в составе и на скамейке.'**
  String get ui_618;

  /// No description provided for @ui_619.
  ///
  /// In ru, this message translates to:
  /// **'Уберите травмированных или дисквалифицированных игроков.'**
  String get ui_619;

  /// No description provided for @ui_620.
  ///
  /// In ru, this message translates to:
  /// **'Тактика сохранена.'**
  String get ui_620;

  /// No description provided for @ui_621.
  ///
  /// In ru, this message translates to:
  /// **'Автоподбор состава'**
  String get ui_621;

  /// No description provided for @ui_622.
  ///
  /// In ru, this message translates to:
  /// **'Применить к матчу'**
  String get ui_622;

  /// No description provided for @ui_623.
  ///
  /// In ru, this message translates to:
  /// **'Установки'**
  String get ui_623;

  /// No description provided for @ui_624.
  ///
  /// In ru, this message translates to:
  /// **'Штаб'**
  String get ui_624;

  /// No description provided for @ui_625.
  ///
  /// In ru, this message translates to:
  /// **'Сравнение'**
  String get ui_625;

  /// No description provided for @ui_626.
  ///
  /// In ru, this message translates to:
  /// **'СТАРТОВЫЙ СОСТАВ'**
  String get ui_626;

  /// No description provided for @ui_627.
  ///
  /// In ru, this message translates to:
  /// **'Нажмите на игрока на поле — откроется карточка с ролью и указаниями. Перетаскивайте игроков или выбирайте их нажатием.'**
  String get ui_627;

  /// No description provided for @ui_628.
  ///
  /// In ru, this message translates to:
  /// **'Вр'**
  String get ui_628;

  /// No description provided for @ui_629.
  ///
  /// In ru, this message translates to:
  /// **'Пз'**
  String get ui_629;

  /// No description provided for @ui_630.
  ///
  /// In ru, this message translates to:
  /// **'Нап'**
  String get ui_630;

  /// No description provided for @ui_631.
  ///
  /// In ru, this message translates to:
  /// **'Все доступные игроки — в стартовом составе.'**
  String get ui_631;

  /// No description provided for @ui_632.
  ///
  /// In ru, this message translates to:
  /// **'скам.'**
  String get ui_632;

  /// No description provided for @ui_633.
  ///
  /// In ru, this message translates to:
  /// **'запас'**
  String get ui_633;

  /// No description provided for @ui_634.
  ///
  /// In ru, this message translates to:
  /// **'Модель не нашла заметных улучшений для текущего плана.'**
  String get ui_634;

  /// No description provided for @ui_635.
  ///
  /// In ru, this message translates to:
  /// **'Рекомендации ниже проверены тактической моделью — состав и установки можно применить сразу.'**
  String get ui_635;

  /// No description provided for @ui_636.
  ///
  /// In ru, this message translates to:
  /// **'Применить вариант'**
  String get ui_636;

  /// No description provided for @ui_637.
  ///
  /// In ru, this message translates to:
  /// **'Тактика соответствует составу: критичных несоответствий ролей и качеств нет.'**
  String get ui_637;

  /// No description provided for @ui_638.
  ///
  /// In ru, this message translates to:
  /// **'сейчас'**
  String get ui_638;

  /// No description provided for @ui_639.
  ///
  /// In ru, this message translates to:
  /// **'текущей тактики'**
  String get ui_639;

  /// No description provided for @ui_640.
  ///
  /// In ru, this message translates to:
  /// **'Текущая тактика'**
  String get ui_640;

  /// No description provided for @ui_641.
  ///
  /// In ru, this message translates to:
  /// **'+ Сохранить черновик'**
  String get ui_641;

  /// No description provided for @ui_642.
  ///
  /// In ru, this message translates to:
  /// **'Удалить'**
  String get ui_642;

  /// No description provided for @ui_643.
  ///
  /// In ru, this message translates to:
  /// **'Схема'**
  String get ui_643;

  /// No description provided for @ui_644.
  ///
  /// In ru, this message translates to:
  /// **'Прессинг'**
  String get ui_644;

  /// No description provided for @ui_645.
  ///
  /// In ru, this message translates to:
  /// **'Темп'**
  String get ui_645;

  /// No description provided for @ui_646.
  ///
  /// In ru, this message translates to:
  /// **'Ширина'**
  String get ui_646;

  /// No description provided for @ui_647.
  ///
  /// In ru, this message translates to:
  /// **'Стиль паса'**
  String get ui_647;

  /// No description provided for @ui_648.
  ///
  /// In ru, this message translates to:
  /// **'Линия обороны'**
  String get ui_648;

  /// No description provided for @ui_649.
  ///
  /// In ru, this message translates to:
  /// **'Акцент атаки'**
  String get ui_649;

  /// No description provided for @ui_650.
  ///
  /// In ru, this message translates to:
  /// **'xG за матч'**
  String get ui_650;

  /// No description provided for @ui_651.
  ///
  /// In ru, this message translates to:
  /// **'xG соперника'**
  String get ui_651;

  /// No description provided for @ui_652.
  ///
  /// In ru, this message translates to:
  /// **'Владение, %'**
  String get ui_652;

  /// No description provided for @ui_653.
  ///
  /// In ru, this message translates to:
  /// **'Шанс победы, %'**
  String get ui_653;

  /// No description provided for @ui_654.
  ///
  /// In ru, this message translates to:
  /// **'Знакомство с тактикой, %'**
  String get ui_654;

  /// No description provided for @ui_655.
  ///
  /// In ru, this message translates to:
  /// **'Модель: разница в пределах погрешности'**
  String get ui_655;

  /// No description provided for @ui_656.
  ///
  /// In ru, this message translates to:
  /// **'Черновик сброшен к текущей тактике.'**
  String get ui_656;

  /// No description provided for @ui_657.
  ///
  /// In ru, this message translates to:
  /// **'Сбросить к текущей'**
  String get ui_657;

  /// No description provided for @ui_658.
  ///
  /// In ru, this message translates to:
  /// **'Сохранить как основную'**
  String get ui_658;

  /// No description provided for @ui_659.
  ///
  /// In ru, this message translates to:
  /// **'ПРЕСЕТЫ'**
  String get ui_659;

  /// No description provided for @ui_660.
  ///
  /// In ru, this message translates to:
  /// **'Сохранить вариант тактики'**
  String get ui_660;

  /// No description provided for @ui_661.
  ///
  /// In ru, this message translates to:
  /// **'Название варианта'**
  String get ui_661;

  /// No description provided for @ui_662.
  ///
  /// In ru, this message translates to:
  /// **'Сохранить вариант'**
  String get ui_662;

  /// No description provided for @ui_663.
  ///
  /// In ru, this message translates to:
  /// **'Перетащите или нажмите'**
  String get ui_663;

  /// No description provided for @ui_664.
  ///
  /// In ru, this message translates to:
  /// **'Как в команде'**
  String get ui_664;

  /// No description provided for @ui_665.
  ///
  /// In ru, this message translates to:
  /// **'Игрок тренируется по общему фокусу команды.'**
  String get ui_665;

  /// No description provided for @ui_666.
  ///
  /// In ru, this message translates to:
  /// **'Лёгкая нагрузка: игроки быстрее восстанавливают физику, но прогрессируют медленнее.'**
  String get ui_666;

  /// No description provided for @ui_667.
  ///
  /// In ru, this message translates to:
  /// **'Интенсивная нагрузка: тренировочный прогресс выше, но физика снижается быстрее.'**
  String get ui_667;

  /// No description provided for @ui_668.
  ///
  /// In ru, this message translates to:
  /// **'Обычная нагрузка: сбалансированное соотношение прогресса и восстановления.'**
  String get ui_668;

  /// No description provided for @ui_669.
  ///
  /// In ru, this message translates to:
  /// **'Академия'**
  String get ui_669;

  /// No description provided for @ui_670.
  ///
  /// In ru, this message translates to:
  /// **'Скауты'**
  String get ui_670;

  /// No description provided for @ui_671.
  ///
  /// In ru, this message translates to:
  /// **'Фокус тренировок'**
  String get ui_671;

  /// No description provided for @ui_672.
  ///
  /// In ru, this message translates to:
  /// **'Интенсивность'**
  String get ui_672;

  /// No description provided for @ui_673.
  ///
  /// In ru, this message translates to:
  /// **'Совет штаба'**
  String get ui_673;

  /// No description provided for @ui_674.
  ///
  /// In ru, this message translates to:
  /// **'Академия и молодёжь'**
  String get ui_674;

  /// No description provided for @ui_675.
  ///
  /// In ru, this message translates to:
  /// **'Игроков до 20'**
  String get ui_675;

  /// No description provided for @ui_676.
  ///
  /// In ru, this message translates to:
  /// **'Выпускников академии'**
  String get ui_676;

  /// No description provided for @ui_677.
  ///
  /// In ru, this message translates to:
  /// **'Лучший потенциал'**
  String get ui_677;

  /// No description provided for @ui_678.
  ///
  /// In ru, this message translates to:
  /// **'Молодёжная лига'**
  String get ui_678;

  /// No description provided for @ui_679.
  ///
  /// In ru, this message translates to:
  /// **'Нажмите на игрока справа, чтобы выбрать индивидуальную программу развития.'**
  String get ui_679;

  /// No description provided for @ui_680.
  ///
  /// In ru, this message translates to:
  /// **'В клубе нет игроков до 20 лет'**
  String get ui_680;

  /// No description provided for @ui_681.
  ///
  /// In ru, this message translates to:
  /// **'Миссия не нашла подходящих целей.'**
  String get ui_681;

  /// No description provided for @ui_682.
  ///
  /// In ru, this message translates to:
  /// **'БЫСТРЫЙ ОБЗОР ШТАБА'**
  String get ui_682;

  /// No description provided for @ui_683.
  ///
  /// In ru, this message translates to:
  /// **'Скауты не нашли доступных усилений под текущие задачи и бюджет.'**
  String get ui_683;

  /// No description provided for @ui_684.
  ///
  /// In ru, this message translates to:
  /// **'Свободный агент'**
  String get ui_684;

  /// No description provided for @ui_685.
  ///
  /// In ru, this message translates to:
  /// **'В команде нет игроков'**
  String get ui_685;

  /// No description provided for @ui_686.
  ///
  /// In ru, this message translates to:
  /// **'Заявка'**
  String get ui_686;

  /// No description provided for @ui_687.
  ///
  /// In ru, this message translates to:
  /// **'Рекомендации'**
  String get ui_687;

  /// No description provided for @ui_688.
  ///
  /// In ru, this message translates to:
  /// **'Предложения'**
  String get ui_688;

  /// No description provided for @ui_689.
  ///
  /// In ru, this message translates to:
  /// **'История'**
  String get ui_689;

  /// No description provided for @ui_690.
  ///
  /// In ru, this message translates to:
  /// **'Свободно в зарплатах'**
  String get ui_690;

  /// No description provided for @ui_691.
  ///
  /// In ru, this message translates to:
  /// **'ВРТ'**
  String get ui_691;

  /// No description provided for @ui_692.
  ///
  /// In ru, this message translates to:
  /// **'ЗАЩ'**
  String get ui_692;

  /// No description provided for @ui_693.
  ///
  /// In ru, this message translates to:
  /// **'ПОЛ'**
  String get ui_693;

  /// No description provided for @ui_694.
  ///
  /// In ru, this message translates to:
  /// **'НАП'**
  String get ui_694;

  /// No description provided for @ui_695.
  ///
  /// In ru, this message translates to:
  /// **'Свободные'**
  String get ui_695;

  /// No description provided for @ui_696.
  ///
  /// In ru, this message translates to:
  /// **'Наблюдение'**
  String get ui_696;

  /// No description provided for @ui_697.
  ///
  /// In ru, this message translates to:
  /// **'Игроки не найдены'**
  String get ui_697;

  /// No description provided for @ui_698.
  ///
  /// In ru, this message translates to:
  /// **'Поиск и фильтры слева. Свободных агентов можно подписывать даже при закрытом окне.'**
  String get ui_698;

  /// No description provided for @ui_699.
  ///
  /// In ru, this message translates to:
  /// **'В НАБЛЮДЕНИИ'**
  String get ui_699;

  /// No description provided for @ui_700.
  ///
  /// In ru, this message translates to:
  /// **'Рейтинг'**
  String get ui_700;

  /// No description provided for @ui_701.
  ///
  /// In ru, this message translates to:
  /// **'Цена'**
  String get ui_701;

  /// No description provided for @ui_702.
  ///
  /// In ru, this message translates to:
  /// **'Цена клуба'**
  String get ui_702;

  /// No description provided for @ui_703.
  ///
  /// In ru, this message translates to:
  /// **'бесплатно'**
  String get ui_703;

  /// No description provided for @ui_704.
  ///
  /// In ru, this message translates to:
  /// **'Запросит'**
  String get ui_704;

  /// No description provided for @ui_705.
  ///
  /// In ru, this message translates to:
  /// **'Игрок находится в аренде — переход невозможен до окончания аренды.'**
  String get ui_705;

  /// No description provided for @ui_706.
  ///
  /// In ru, this message translates to:
  /// **'Трансферное окно закрыто. Доступны только свободные агенты.'**
  String get ui_706;

  /// No description provided for @ui_707.
  ///
  /// In ru, this message translates to:
  /// **'Заявка заполнена (30 игроков). Сначала продайте или отпустите игрока.'**
  String get ui_707;

  /// No description provided for @ui_708.
  ///
  /// In ru, this message translates to:
  /// **'Купить'**
  String get ui_708;

  /// No description provided for @ui_709.
  ///
  /// In ru, this message translates to:
  /// **'Арендовать'**
  String get ui_709;

  /// No description provided for @ui_710.
  ///
  /// In ru, this message translates to:
  /// **'Обмен'**
  String get ui_710;

  /// No description provided for @ui_711.
  ///
  /// In ru, this message translates to:
  /// **'Открыть профиль игрока'**
  String get ui_711;

  /// No description provided for @ui_712.
  ///
  /// In ru, this message translates to:
  /// **'Убрать из наблюдения'**
  String get ui_712;

  /// No description provided for @ui_713.
  ///
  /// In ru, this message translates to:
  /// **'В список наблюдения'**
  String get ui_713;

  /// No description provided for @ui_714.
  ///
  /// In ru, this message translates to:
  /// **'Лучше искать более подходящую цель на эту позицию.'**
  String get ui_714;

  /// No description provided for @ui_715.
  ///
  /// In ru, this message translates to:
  /// **'Сделка станет возможной после устранения причин выше.'**
  String get ui_715;

  /// No description provided for @ui_716.
  ///
  /// In ru, this message translates to:
  /// **'Игрок сразу займёт место в основе и поднимет уровень позиции.'**
  String get ui_716;

  /// No description provided for @ui_717.
  ///
  /// In ru, this message translates to:
  /// **'Добавит конкуренцию и глубину состава на позиции.'**
  String get ui_717;

  /// No description provided for @ui_718.
  ///
  /// In ru, this message translates to:
  /// **'Вложение в будущее: со временем может вырасти в основного игрока.'**
  String get ui_718;

  /// No description provided for @ui_719.
  ///
  /// In ru, this message translates to:
  /// **'Управление игроком доступно в разделе «Состав».'**
  String get ui_719;

  /// No description provided for @ui_720.
  ///
  /// In ru, this message translates to:
  /// **'В клубе нет игроков'**
  String get ui_720;

  /// No description provided for @ui_721.
  ///
  /// In ru, this message translates to:
  /// **'Выставляйте игроков на трансфер или в аренду — клубы пришлют предложения во вкладке «Предложения».'**
  String get ui_721;

  /// No description provided for @ui_722.
  ///
  /// In ru, this message translates to:
  /// **'НА ТРАНСФЕРЕ'**
  String get ui_722;

  /// No description provided for @ui_723.
  ///
  /// In ru, this message translates to:
  /// **'В АРЕНДУ'**
  String get ui_723;

  /// No description provided for @ui_724.
  ///
  /// In ru, this message translates to:
  /// **'В АРЕНДЕ'**
  String get ui_724;

  /// No description provided for @ui_725.
  ///
  /// In ru, this message translates to:
  /// **'Снять с трансфера'**
  String get ui_725;

  /// No description provided for @ui_726.
  ///
  /// In ru, this message translates to:
  /// **'Выставить на трансфер'**
  String get ui_726;

  /// No description provided for @ui_727.
  ///
  /// In ru, this message translates to:
  /// **'Снять с аренды'**
  String get ui_727;

  /// No description provided for @ui_728.
  ///
  /// In ru, this message translates to:
  /// **'Выставить в аренду'**
  String get ui_728;

  /// No description provided for @ui_729.
  ///
  /// In ru, this message translates to:
  /// **'Трансферное окно закрыто. Выставить игрока можно, но предложения клубов появятся после открытия окна.'**
  String get ui_729;

  /// No description provided for @ui_730.
  ///
  /// In ru, this message translates to:
  /// **'Предложений пока нет'**
  String get ui_730;

  /// No description provided for @ui_731.
  ///
  /// In ru, this message translates to:
  /// **'Выставьте игроков на трансфер или в аренду во вкладке «Мои игроки» и продвигайте дни — клубы сделают предложения.'**
  String get ui_731;

  /// No description provided for @ui_732.
  ///
  /// In ru, this message translates to:
  /// **'Трансферное окно закрыто. Предложения появятся после открытия окна (1 января).'**
  String get ui_732;

  /// No description provided for @ui_733.
  ///
  /// In ru, this message translates to:
  /// **'Сделок пока нет'**
  String get ui_733;

  /// No description provided for @ui_734.
  ///
  /// In ru, this message translates to:
  /// **'Аренда'**
  String get ui_734;

  /// No description provided for @ui_735.
  ///
  /// In ru, this message translates to:
  /// **'без доплаты'**
  String get ui_735;

  /// No description provided for @ui_736.
  ///
  /// In ru, this message translates to:
  /// **'без компенсации'**
  String get ui_736;

  /// No description provided for @ui_737.
  ///
  /// In ru, this message translates to:
  /// **'Свободный'**
  String get ui_737;

  /// No description provided for @ui_738.
  ///
  /// In ru, this message translates to:
  /// **'АР'**
  String get ui_738;

  /// No description provided for @ui_739.
  ///
  /// In ru, this message translates to:
  /// **' без доплаты'**
  String get ui_739;

  /// No description provided for @ui_740.
  ///
  /// In ru, this message translates to:
  /// **'ОБМЕН'**
  String get ui_740;

  /// No description provided for @ui_741.
  ///
  /// In ru, this message translates to:
  /// **'АРЕНДА'**
  String get ui_741;

  /// No description provided for @ui_742.
  ///
  /// In ru, this message translates to:
  /// **'ТРАНСФЕР'**
  String get ui_742;

  /// No description provided for @ui_743.
  ///
  /// In ru, this message translates to:
  /// **'Принять'**
  String get ui_743;

  /// No description provided for @ui_744.
  ///
  /// In ru, this message translates to:
  /// **'Введите корректную сумму и зарплату цифрами.'**
  String get ui_744;

  /// No description provided for @ui_745.
  ///
  /// In ru, this message translates to:
  /// **'Сумма трансфера'**
  String get ui_745;

  /// No description provided for @ui_746.
  ///
  /// In ru, this message translates to:
  /// **'Уменьшить сумму'**
  String get ui_746;

  /// No description provided for @ui_747.
  ///
  /// In ru, this message translates to:
  /// **'Сумма'**
  String get ui_747;

  /// No description provided for @ui_748.
  ///
  /// In ru, this message translates to:
  /// **'Увеличить сумму'**
  String get ui_748;

  /// No description provided for @ui_749.
  ///
  /// In ru, this message translates to:
  /// **'Зарплата в неделю'**
  String get ui_749;

  /// No description provided for @ui_750.
  ///
  /// In ru, this message translates to:
  /// **'Оплата сразу'**
  String get ui_750;

  /// No description provided for @ui_751.
  ///
  /// In ru, this message translates to:
  /// **'Селл-он: нет'**
  String get ui_751;

  /// No description provided for @ui_752.
  ///
  /// In ru, this message translates to:
  /// **'Бонус: нет'**
  String get ui_752;

  /// No description provided for @ui_753.
  ///
  /// In ru, this message translates to:
  /// **'Подписать контракт'**
  String get ui_753;

  /// No description provided for @ui_754.
  ///
  /// In ru, this message translates to:
  /// **'Предложить'**
  String get ui_754;

  /// No description provided for @ui_755.
  ///
  /// In ru, this message translates to:
  /// **'Возраст'**
  String get ui_755;

  /// No description provided for @ui_756.
  ///
  /// In ru, this message translates to:
  /// **'Зарплата игрока'**
  String get ui_756;

  /// No description provided for @ui_757.
  ///
  /// In ru, this message translates to:
  /// **'Ваша доля'**
  String get ui_757;

  /// No description provided for @ui_758.
  ///
  /// In ru, this message translates to:
  /// **'Свободно'**
  String get ui_758;

  /// No description provided for @ui_759.
  ///
  /// In ru, this message translates to:
  /// **'Доля зарплаты'**
  String get ui_759;

  /// No description provided for @ui_760.
  ///
  /// In ru, this message translates to:
  /// **'Запросить аренду'**
  String get ui_760;

  /// No description provided for @ui_761.
  ///
  /// In ru, this message translates to:
  /// **'млн'**
  String get ui_761;

  /// No description provided for @ui_762.
  ///
  /// In ru, this message translates to:
  /// **'тыс'**
  String get ui_762;

  /// No description provided for @ui_763.
  ///
  /// In ru, this message translates to:
  /// **'Выберите своего игрока для обмена.'**
  String get ui_763;

  /// No description provided for @ui_764.
  ///
  /// In ru, this message translates to:
  /// **'Введите корректную сумму доплаты.'**
  String get ui_764;

  /// No description provided for @ui_765.
  ///
  /// In ru, this message translates to:
  /// **'Ваш игрок на выход'**
  String get ui_765;

  /// No description provided for @ui_766.
  ///
  /// In ru, this message translates to:
  /// **'В составе нет игроков для обмена'**
  String get ui_766;

  /// No description provided for @ui_767.
  ///
  /// In ru, this message translates to:
  /// **'Доплата'**
  String get ui_767;

  /// No description provided for @ui_768.
  ///
  /// In ru, this message translates to:
  /// **'Доплачиваете вы'**
  String get ui_768;

  /// No description provided for @ui_769.
  ///
  /// In ru, this message translates to:
  /// **'Доплачивают вам'**
  String get ui_769;

  /// No description provided for @ui_770.
  ///
  /// In ru, this message translates to:
  /// **'Без доплаты'**
  String get ui_770;

  /// No description provided for @ui_771.
  ///
  /// In ru, this message translates to:
  /// **'Сумма доплаты'**
  String get ui_771;

  /// No description provided for @ui_772.
  ///
  /// In ru, this message translates to:
  /// **'Рассчитать по стоимости игроков'**
  String get ui_772;

  /// No description provided for @ui_773.
  ///
  /// In ru, this message translates to:
  /// **'Предложить обмен'**
  String get ui_773;

  /// No description provided for @ui_774.
  ///
  /// In ru, this message translates to:
  /// **'Финалов'**
  String get ui_774;

  /// No description provided for @ui_775.
  ///
  /// In ru, this message translates to:
  /// **'Поражений в финалах'**
  String get ui_775;

  /// No description provided for @ui_776.
  ///
  /// In ru, this message translates to:
  /// **'Текущий сезон'**
  String get ui_776;

  /// No description provided for @ui_777.
  ///
  /// In ru, this message translates to:
  /// **'победа'**
  String get ui_777;

  /// No description provided for @ui_778.
  ///
  /// In ru, this message translates to:
  /// **'Годы побед'**
  String get ui_778;

  /// No description provided for @ui_779.
  ///
  /// In ru, this message translates to:
  /// **'Пока нет побед в этом турнире.'**
  String get ui_779;

  /// No description provided for @ui_780.
  ///
  /// In ru, this message translates to:
  /// **'Финалы'**
  String get ui_780;

  /// No description provided for @ui_781.
  ///
  /// In ru, this message translates to:
  /// **'Финалов пока не было.'**
  String get ui_781;

  /// No description provided for @ui_782.
  ///
  /// In ru, this message translates to:
  /// **'Годы до старта карьеры — восстановленная базовая история клуба.'**
  String get ui_782;

  /// No description provided for @ui_783.
  ///
  /// In ru, this message translates to:
  /// **'Всего трофеев'**
  String get ui_783;

  /// No description provided for @ui_784.
  ///
  /// In ru, this message translates to:
  /// **'Лучшее место в лиге'**
  String get ui_784;

  /// No description provided for @ui_785.
  ///
  /// In ru, this message translates to:
  /// **'Крупнейшая победа'**
  String get ui_785;

  /// No description provided for @ui_786.
  ///
  /// In ru, this message translates to:
  /// **'Крупнейшее поражение'**
  String get ui_786;

  /// No description provided for @ui_787.
  ///
  /// In ru, this message translates to:
  /// **'Лучший бомбардир'**
  String get ui_787;

  /// No description provided for @ui_788.
  ///
  /// In ru, this message translates to:
  /// **'Большие победы и поражения считаются по матчам текущего сезона; лучший бомбардир и место — с учётом архива карьеры.'**
  String get ui_788;

  /// No description provided for @ui_789.
  ///
  /// In ru, this message translates to:
  /// **'Трофеи клуба'**
  String get ui_789;

  /// No description provided for @ui_790.
  ///
  /// In ru, this message translates to:
  /// **'Ваши трофеи'**
  String get ui_790;

  /// No description provided for @ui_791.
  ///
  /// In ru, this message translates to:
  /// **'В этом сезоне'**
  String get ui_791;

  /// No description provided for @ui_792.
  ///
  /// In ru, this message translates to:
  /// **'Рекорды'**
  String get ui_792;

  /// No description provided for @ui_793.
  ///
  /// In ru, this message translates to:
  /// **'Только трофеи вашего клуба: реальная история на начало сезона 2025/26 и победы в вашей карьере.'**
  String get ui_793;

  /// No description provided for @ui_794.
  ///
  /// In ru, this message translates to:
  /// **'Изображения трофеев: Images by Woopicx.com'**
  String get ui_794;

  /// No description provided for @ui_795.
  ///
  /// In ru, this message translates to:
  /// **'Трофейная комната'**
  String get ui_795;

  /// No description provided for @ui_796.
  ///
  /// In ru, this message translates to:
  /// **'У клуба пока нет трофеев'**
  String get ui_796;

  /// No description provided for @ui_797.
  ///
  /// In ru, this message translates to:
  /// **'Выиграйте чемпионат, национальный кубок или еврокубок — и они появятся здесь.'**
  String get ui_797;

  /// No description provided for @ui_798.
  ///
  /// In ru, this message translates to:
  /// **'Пока без титулов'**
  String get ui_798;

  /// No description provided for @ui_799.
  ///
  /// In ru, this message translates to:
  /// **'В ЭТОМ СЕЗОНЕ'**
  String get ui_799;

  /// No description provided for @ui_800.
  ///
  /// In ru, this message translates to:
  /// **'У вас уже установлена последняя версия.'**
  String get ui_800;

  /// No description provided for @ui_801.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось проверить обновления.'**
  String get ui_801;

  /// No description provided for @ui_802.
  ///
  /// In ru, this message translates to:
  /// **'Скачать обновление?'**
  String get ui_802;

  /// No description provided for @ui_803.
  ///
  /// In ru, this message translates to:
  /// **'Загрузка завершена. Запускаю установщик…'**
  String get ui_803;

  /// No description provided for @ui_804.
  ///
  /// In ru, this message translates to:
  /// **'Подтвердите установку в системном окне Android.'**
  String get ui_804;

  /// No description provided for @ui_805.
  ///
  /// In ru, this message translates to:
  /// **'Загрузка обновления отменена.'**
  String get ui_805;

  /// No description provided for @ui_806.
  ///
  /// In ru, this message translates to:
  /// **'Обновления и приложение'**
  String get ui_806;

  /// No description provided for @ui_807.
  ///
  /// In ru, this message translates to:
  /// **'Подготовка обновления…'**
  String get ui_807;

  /// No description provided for @ui_808.
  ///
  /// In ru, this message translates to:
  /// **'Проверьте наличие новой версии на GitHub Releases. APK загружается с проверкой размера и SHA-256.'**
  String get ui_808;

  /// No description provided for @ui_809.
  ///
  /// In ru, this message translates to:
  /// **'Проверка…'**
  String get ui_809;

  /// No description provided for @ui_810.
  ///
  /// In ru, this message translates to:
  /// **'Календарь'**
  String get ui_810;

  /// No description provided for @ui_811.
  ///
  /// In ru, this message translates to:
  /// **'Трофеи'**
  String get ui_811;

  /// No description provided for @ui_812.
  ///
  /// In ru, this message translates to:
  /// **'Совет'**
  String get ui_812;

  /// No description provided for @ui_813.
  ///
  /// In ru, this message translates to:
  /// **'Тренировки сохранены'**
  String get ui_813;

  /// No description provided for @ui_814.
  ///
  /// In ru, this message translates to:
  /// **'МОЙ КЛУБ'**
  String get ui_814;

  /// No description provided for @ui_815.
  ///
  /// In ru, this message translates to:
  /// **'Место'**
  String get ui_815;

  /// No description provided for @ui_816.
  ///
  /// In ru, this message translates to:
  /// **'Очки'**
  String get ui_816;

  /// No description provided for @ui_817.
  ///
  /// In ru, this message translates to:
  /// **'Игры'**
  String get ui_817;

  /// No description provided for @ui_818.
  ///
  /// In ru, this message translates to:
  /// **'Сила состава'**
  String get ui_818;

  /// No description provided for @ui_819.
  ///
  /// In ru, this message translates to:
  /// **'Матчей в этом сезоне нет'**
  String get ui_819;

  /// No description provided for @ui_820.
  ///
  /// In ru, this message translates to:
  /// **'Статистика клуба за сезон'**
  String get ui_820;

  /// No description provided for @ui_821.
  ///
  /// In ru, this message translates to:
  /// **'Игроков с матчами'**
  String get ui_821;

  /// No description provided for @ui_822.
  ///
  /// In ru, this message translates to:
  /// **'Выходов'**
  String get ui_822;

  /// No description provided for @ui_823.
  ///
  /// In ru, this message translates to:
  /// **'Лучшие игроки по среднему рейтингу'**
  String get ui_823;

  /// No description provided for @ui_824.
  ///
  /// In ru, this message translates to:
  /// **'Игроки ещё не выходили на поле в этом сезоне'**
  String get ui_824;

  /// No description provided for @ui_825.
  ///
  /// In ru, this message translates to:
  /// **'Сделок в этой карьере не было'**
  String get ui_825;

  /// No description provided for @ui_826.
  ///
  /// In ru, this message translates to:
  /// **'История появится после завершения первого сезона.'**
  String get ui_826;

  /// No description provided for @ui_827.
  ///
  /// In ru, this message translates to:
  /// **'Клуб не попал в призовые строки архива.'**
  String get ui_827;

  /// No description provided for @ui_828.
  ///
  /// In ru, this message translates to:
  /// **'гола'**
  String get ui_828;

  /// No description provided for @ui_829.
  ///
  /// In ru, this message translates to:
  /// **'голов'**
  String get ui_829;

  /// No description provided for @ui_830.
  ///
  /// In ru, this message translates to:
  /// **'ассист'**
  String get ui_830;

  /// No description provided for @ui_831.
  ///
  /// In ru, this message translates to:
  /// **'ассиста'**
  String get ui_831;

  /// No description provided for @ui_832.
  ///
  /// In ru, this message translates to:
  /// **'ассистов'**
  String get ui_832;

  /// No description provided for @ui_833.
  ///
  /// In ru, this message translates to:
  /// **'ПОЗ'**
  String get ui_833;

  /// No description provided for @ui_834.
  ///
  /// In ru, this message translates to:
  /// **'ИГРОК'**
  String get ui_834;

  /// No description provided for @ui_835.
  ///
  /// In ru, this message translates to:
  /// **'РЕЙТ'**
  String get ui_835;

  /// No description provided for @ui_836.
  ///
  /// In ru, this message translates to:
  /// **'Г'**
  String get ui_836;

  /// No description provided for @ui_837.
  ///
  /// In ru, this message translates to:
  /// **'А'**
  String get ui_837;

  /// No description provided for @ui_838.
  ///
  /// In ru, this message translates to:
  /// **'Турнир не найден'**
  String get ui_838;

  /// No description provided for @ui_839.
  ///
  /// In ru, this message translates to:
  /// **'Сетка'**
  String get ui_839;

  /// No description provided for @ui_840.
  ///
  /// In ru, this message translates to:
  /// **'Ассистенты'**
  String get ui_840;

  /// No description provided for @ui_841.
  ///
  /// In ru, this message translates to:
  /// **'Таблица общего этапа'**
  String get ui_841;

  /// No description provided for @ui_842.
  ///
  /// In ru, this message translates to:
  /// **'Турнирная таблица'**
  String get ui_842;

  /// No description provided for @ui_843.
  ///
  /// In ru, this message translates to:
  /// **'Таблица пока недоступна'**
  String get ui_843;

  /// No description provided for @ui_844.
  ///
  /// In ru, this message translates to:
  /// **'Календарь турнира пока не сформирован'**
  String get ui_844;

  /// No description provided for @ui_845.
  ///
  /// In ru, this message translates to:
  /// **'Сетка пока не сформирована'**
  String get ui_845;

  /// No description provided for @ui_846.
  ///
  /// In ru, this message translates to:
  /// **'Статистика появится после первых матчей турнира.'**
  String get ui_846;

  /// No description provided for @ui_847.
  ///
  /// In ru, this message translates to:
  /// **'голы'**
  String get ui_847;

  /// No description provided for @ui_848.
  ///
  /// In ru, this message translates to:
  /// **'ассисты'**
  String get ui_848;

  /// No description provided for @ui_849.
  ///
  /// In ru, this message translates to:
  /// **'М'**
  String get ui_849;

  /// No description provided for @ui_850.
  ///
  /// In ru, this message translates to:
  /// **'Матч не найден'**
  String get ui_850;

  /// No description provided for @ui_851.
  ///
  /// In ru, this message translates to:
  /// **'Матч ещё не сыгран'**
  String get ui_851;

  /// No description provided for @ui_852.
  ///
  /// In ru, this message translates to:
  /// **'Ход матча'**
  String get ui_852;

  /// No description provided for @ui_853.
  ///
  /// In ru, this message translates to:
  /// **'Подробности матча недоступны — сохранён только счёт.'**
  String get ui_853;

  /// No description provided for @ui_854.
  ///
  /// In ru, this message translates to:
  /// **'Составы'**
  String get ui_854;

  /// No description provided for @ui_855.
  ///
  /// In ru, this message translates to:
  /// **'Составы сохраняются для матчей вашего клуба.'**
  String get ui_855;

  /// No description provided for @ui_856.
  ///
  /// In ru, this message translates to:
  /// **'Голов и карточек не было'**
  String get ui_856;

  /// No description provided for @ui_857.
  ///
  /// In ru, this message translates to:
  /// **'Профиль игрока'**
  String get ui_857;

  /// No description provided for @ui_858.
  ///
  /// In ru, this message translates to:
  /// **'Игрок не найден в текущей карьере'**
  String get ui_858;

  /// No description provided for @ui_859.
  ///
  /// In ru, this message translates to:
  /// **'Молодёжная команда: игрок ещё не переведён в основной состав.'**
  String get ui_859;

  /// No description provided for @ui_860.
  ///
  /// In ru, this message translates to:
  /// **'В основу'**
  String get ui_860;

  /// No description provided for @ui_861.
  ///
  /// In ru, this message translates to:
  /// **'Предложить трансфер'**
  String get ui_861;

  /// No description provided for @ui_862.
  ///
  /// In ru, this message translates to:
  /// **'Статистика по турнирам'**
  String get ui_862;

  /// No description provided for @ui_863.
  ///
  /// In ru, this message translates to:
  /// **'Разбивка по турнирам появится после матчей в этой карьере. Ниже — суммарная статистика.'**
  String get ui_863;

  /// No description provided for @ui_864.
  ///
  /// In ru, this message translates to:
  /// **'Итого'**
  String get ui_864;

  /// No description provided for @ui_865.
  ///
  /// In ru, this message translates to:
  /// **'Матчей в этом сезоне пока нет.'**
  String get ui_865;

  /// No description provided for @ui_866.
  ///
  /// In ru, this message translates to:
  /// **'Переходов в этой карьере не было.'**
  String get ui_866;

  /// No description provided for @ui_867.
  ///
  /// In ru, this message translates to:
  /// **'Игрок ещё не накопил совместных минут с партнёрами — сыгранность появится по ходу сезона.'**
  String get ui_867;

  /// No description provided for @ui_868.
  ///
  /// In ru, this message translates to:
  /// **'ТУРНИР'**
  String get ui_868;

  /// No description provided for @ui_869.
  ///
  /// In ru, this message translates to:
  /// **'МИН'**
  String get ui_869;

  /// No description provided for @ui_870.
  ///
  /// In ru, this message translates to:
  /// **'Чемпионат'**
  String get ui_870;

  /// No description provided for @ui_871.
  ///
  /// In ru, this message translates to:
  /// **'Национальный кубок'**
  String get ui_871;

  /// No description provided for @ui_872.
  ///
  /// In ru, this message translates to:
  /// **'Еврокубок'**
  String get ui_872;

  /// No description provided for @ui_873.
  ///
  /// In ru, this message translates to:
  /// **'Европа'**
  String get ui_873;

  /// No description provided for @ui_874.
  ///
  /// In ru, this message translates to:
  /// **'Турниры и мир'**
  String get ui_874;

  /// No description provided for @ui_875.
  ///
  /// In ru, this message translates to:
  /// **'Поиск клуба или игрока по всей Европе'**
  String get ui_875;

  /// No description provided for @ui_876.
  ///
  /// In ru, this message translates to:
  /// **'Очистить'**
  String get ui_876;

  /// No description provided for @ui_877.
  ///
  /// In ru, this message translates to:
  /// **'Национальные кубки'**
  String get ui_877;

  /// No description provided for @ui_878.
  ///
  /// In ru, this message translates to:
  /// **'Сегодня матчей нет — вернитесь в главное меню карьеры и нажмите «Играть».'**
  String get ui_878;

  /// No description provided for @ui_879.
  ///
  /// In ru, this message translates to:
  /// **'К турниру'**
  String get ui_879;

  /// No description provided for @ui_880.
  ///
  /// In ru, this message translates to:
  /// **'Голов пока нет — сыграйте первые туры.'**
  String get ui_880;

  /// No description provided for @ui_881.
  ///
  /// In ru, this message translates to:
  /// **'Ассистов пока нет — сыграйте первые туры.'**
  String get ui_881;

  /// No description provided for @ui_882.
  ///
  /// In ru, this message translates to:
  /// **'Лучшие бомбардиры Европы (все турниры)'**
  String get ui_882;

  /// No description provided for @ui_883.
  ///
  /// In ru, this message translates to:
  /// **'Главные новости'**
  String get ui_883;

  /// No description provided for @ui_884.
  ///
  /// In ru, this message translates to:
  /// **'Бомбардиры появятся после первых туров.'**
  String get ui_884;

  /// No description provided for @ui_885.
  ///
  /// In ru, this message translates to:
  /// **'Новостей пока нет.'**
  String get ui_885;

  /// No description provided for @ui_886.
  ///
  /// In ru, this message translates to:
  /// **'История чемпионов появится после завершения первого сезона.'**
  String get ui_886;

  /// No description provided for @ui_887.
  ///
  /// In ru, this message translates to:
  /// **'Чемпионы'**
  String get ui_887;

  /// No description provided for @ui_888.
  ///
  /// In ru, this message translates to:
  /// **'Не указан адрес облака или логин.'**
  String get ui_888;

  /// No description provided for @ui_889.
  ///
  /// In ru, this message translates to:
  /// **'Основной сейв повреждён, загружена резервная копия.'**
  String get ui_889;

  /// No description provided for @ui_890.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось прочитать сохранение: файл не найден или повреждён.'**
  String get ui_890;

  /// No description provided for @ui_891.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось импортировать сохранение: повреждённый код.'**
  String get ui_891;

  /// No description provided for @ui_892.
  ///
  /// In ru, this message translates to:
  /// **'GitHub API временно ограничил запросы'**
  String get ui_892;

  /// No description provided for @ui_893.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось разобрать список релизов GitHub'**
  String get ui_893;

  /// No description provided for @ui_894.
  ///
  /// In ru, this message translates to:
  /// **'В ленте GitHub нет релизов game-v*'**
  String get ui_894;

  /// No description provided for @ui_895.
  ///
  /// In ru, this message translates to:
  /// **'В релизе нет корректного update.json'**
  String get ui_895;

  /// No description provided for @ui_896.
  ///
  /// In ru, this message translates to:
  /// **'В манифесте обновления отсутствует корректный SHA-256 — загрузка запрещена.'**
  String get ui_896;

  /// No description provided for @ui_897.
  ///
  /// In ru, this message translates to:
  /// **'Файл слишком мал — похоже, скачалась страница вместо APK'**
  String get ui_897;

  /// No description provided for @ui_898.
  ///
  /// In ru, this message translates to:
  /// **'SHA-256 не совпал: файл повреждён или подменён'**
  String get ui_898;

  /// No description provided for @ui_899.
  ///
  /// In ru, this message translates to:
  /// **'Разрешите установку из этого источника и нажмите «Установить» ещё раз.'**
  String get ui_899;

  /// No description provided for @ui_900.
  ///
  /// In ru, this message translates to:
  /// **'Таймаут соединения с GitHub'**
  String get ui_900;

  /// No description provided for @ui_901.
  ///
  /// In ru, this message translates to:
  /// **'Нет соединения с интернетом'**
  String get ui_901;

  /// No description provided for @ui_902.
  ///
  /// In ru, this message translates to:
  /// **'Ошибка симуляции дня: {p0}'**
  String ui_902(String p0);

  /// No description provided for @ui_903.
  ///
  /// In ru, this message translates to:
  /// **'Ошибка симуляции сезона: {p0}'**
  String ui_903(String p0);

  /// No description provided for @ui_904.
  ///
  /// In ru, this message translates to:
  /// **'Ошибка подготовки дня матча: {p0}'**
  String ui_904(String p0);

  /// No description provided for @ui_905.
  ///
  /// In ru, this message translates to:
  /// **'Ошибка завершения матча: {p0}'**
  String ui_905(String p0);

  /// No description provided for @ui_906.
  ///
  /// In ru, this message translates to:
  /// **'Ошибка перехода сезона: {p0}'**
  String ui_906(String p0);

  /// No description provided for @ui_907.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось принять предложение: {p0}'**
  String ui_907(String p0);

  /// No description provided for @ui_908.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось сохранить: {p0}'**
  String ui_908(String p0);

  /// No description provided for @ui_909.
  ///
  /// In ru, this message translates to:
  /// **'Автосохранение не удалось: {p0}'**
  String ui_909(String p0);

  /// No description provided for @ui_910.
  ///
  /// In ru, this message translates to:
  /// **'Тактика обновлена: {p0}'**
  String ui_910(String p0);

  /// No description provided for @ui_911.
  ///
  /// In ru, this message translates to:
  /// **'Фокус тренировок: {p0}'**
  String ui_911(String p0);

  /// No description provided for @ui_912.
  ///
  /// In ru, this message translates to:
  /// **'{p0} · {p1} · доверие совета {p2}%'**
  String ui_912(String p0, String p1, String p2);

  /// No description provided for @ui_913.
  ///
  /// In ru, this message translates to:
  /// **'Уровень команды {p0}, игроков в заявке {p1}, трансферный бюджет {p2}.'**
  String ui_913(String p0, String p1, String p2);

  /// No description provided for @ui_914.
  ///
  /// In ru, this message translates to:
  /// **'Свободно в зарплатном бюджете {p0}/нед (ведомость {p1} из {p2}).'**
  String ui_914(String p0, String p1, String p2);

  /// No description provided for @ui_915.
  ///
  /// In ru, this message translates to:
  /// **'{p0} ({p1}): {p2}. Совет: {p3}.'**
  String ui_915(String p0, String p1, String p2, String p3);

  /// No description provided for @ui_916.
  ///
  /// In ru, this message translates to:
  /// **'Совет: {p0} — {p1}'**
  String ui_916(String p0, String p1);

  /// No description provided for @ui_917.
  ///
  /// In ru, this message translates to:
  /// **'Текущий фокус: {p0}.'**
  String ui_917(String p0);

  /// No description provided for @ui_918.
  ///
  /// In ru, this message translates to:
  /// **'Включить «{p0}»'**
  String ui_918(String p0);

  /// No description provided for @ui_919.
  ///
  /// In ru, this message translates to:
  /// **'Доверие совета: {p0}%. Цель: {p1} (не ниже {p2}-го места).'**
  String ui_919(String p0, String p1, String p2);

  /// No description provided for @ui_920.
  ///
  /// In ru, this message translates to:
  /// **'Прогноз: через 3 месяца баланс {p0} ({p1}{p2}/мес).'**
  String ui_920(String p0, String p1, String p2);

  /// No description provided for @ui_921.
  ///
  /// In ru, this message translates to:
  /// **'Тактика: {p0}'**
  String ui_921(String p0);

  /// No description provided for @ui_922.
  ///
  /// In ru, this message translates to:
  /// **'Оценка против {p0}{p1}.'**
  String ui_922(String p0, String p1);

  /// No description provided for @ui_923.
  ///
  /// In ru, this message translates to:
  /// **'Прогноз модели: xG {p0} — {p1}, владение {p2}%, победа {p3}%.'**
  String ui_923(String p0, String p1, String p2, String p3);

  /// No description provided for @ui_924.
  ///
  /// In ru, this message translates to:
  /// **'Сильно: {p0}'**
  String ui_924(String p0);

  /// No description provided for @ui_925.
  ///
  /// In ru, this message translates to:
  /// **'Слабо: {p0}'**
  String ui_925(String p0);

  /// No description provided for @ui_926.
  ///
  /// In ru, this message translates to:
  /// **'Вариант {p0}: {p1} — {p2} {p3}'**
  String ui_926(String p0, String p1, String p2, String p3);

  /// No description provided for @ui_927.
  ///
  /// In ru, this message translates to:
  /// **'Применить вариант {p0}'**
  String ui_927(String p0);

  /// No description provided for @ui_928.
  ///
  /// In ru, this message translates to:
  /// **'Итоговое место — не ниже {p0}-го.'**
  String ui_928(String p0);

  /// No description provided for @ui_929.
  ///
  /// In ru, this message translates to:
  /// **'{p0}-е'**
  String ui_929(String p0);

  /// No description provided for @ui_930.
  ///
  /// In ru, this message translates to:
  /// **'Топ-{p0}'**
  String ui_930(String p0);

  /// No description provided for @ui_931.
  ///
  /// In ru, this message translates to:
  /// **'Доверие совета · {p0}%'**
  String ui_931(String p0);

  /// No description provided for @ui_932.
  ///
  /// In ru, this message translates to:
  /// **'В конце сезона совет оценивает итоговое место относительно цели. Выполнение цели повышает доверие и приносит бонус к трансферному бюджету. Невыполнение цели снижает доверие; при низком доверии, провале сезона или вылете тренер может быть уволен.'**
  String get ui_932;

  /// No description provided for @ui_933.
  ///
  /// In ru, this message translates to:
  /// **'{p0}/нед'**
  String ui_933(String p0);

  /// No description provided for @ui_934.
  ///
  /// In ru, this message translates to:
  /// **'Зал славы Coach Career: {p0} {p1} и {p2} {p3} во главе клубов.'**
  String ui_934(String p0, String p1, String p2, String p3);

  /// No description provided for @ui_935.
  ///
  /// In ru, this message translates to:
  /// **'Клубы в карьере · {p0}'**
  String ui_935(String p0);

  /// No description provided for @ui_936.
  ///
  /// In ru, this message translates to:
  /// **'Завершено сезонов: {p0}. Текущий сезон: {p1}.'**
  String ui_936(String p0, String p1);

  /// No description provided for @ui_937.
  ///
  /// In ru, this message translates to:
  /// **'Трофеи тренера · {p0}'**
  String ui_937(String p0);

  /// No description provided for @ui_938.
  ///
  /// In ru, this message translates to:
  /// **'Достижения · {p0}/{p1}'**
  String ui_938(String p0, String p1);

  /// No description provided for @ui_939.
  ///
  /// In ru, this message translates to:
  /// **'{p0} см'**
  String ui_939(String p0);

  /// No description provided for @ui_940.
  ///
  /// In ru, this message translates to:
  /// **'Раунд {p0}'**
  String ui_940(String p0);

  /// No description provided for @ui_941.
  ///
  /// In ru, this message translates to:
  /// **' · пен. {p0}:{p1}'**
  String ui_941(String p0, String p1);

  /// No description provided for @ui_942.
  ///
  /// In ru, this message translates to:
  /// **'{p0} · сумма{p1}'**
  String ui_942(String p0, String p1);

  /// No description provided for @ui_943.
  ///
  /// In ru, this message translates to:
  /// **'{p0} · первый матч'**
  String ui_943(String p0);

  /// No description provided for @ui_944.
  ///
  /// In ru, this message translates to:
  /// **'Рейтинг {p0}'**
  String ui_944(String p0);

  /// No description provided for @ui_945.
  ///
  /// In ru, this message translates to:
  /// **'Путь к финалу · {p0}'**
  String ui_945(String p0);

  /// No description provided for @ui_946.
  ///
  /// In ru, this message translates to:
  /// **'Сетка кубка · {p0}'**
  String ui_946(String p0);

  /// No description provided for @ui_947.
  ///
  /// In ru, this message translates to:
  /// **'В этом сохранении розыгрыш {p0} начнётся в следующем сезоне.'**
  String ui_947(String p0);

  /// No description provided for @ui_948.
  ///
  /// In ru, this message translates to:
  /// **'{p0} (пен. {p1}:{p2})'**
  String ui_948(String p0, String p1, String p2);

  /// No description provided for @ui_949.
  ///
  /// In ru, this message translates to:
  /// **'Розыгрыш {p0} в этом сохранении начнётся в следующем сезоне.'**
  String ui_949(String p0);

  /// No description provided for @ui_950.
  ///
  /// In ru, this message translates to:
  /// **'{p0} не участвует в {p1} в сезоне {p2}.'**
  String ui_950(String p0, String p1, String p2);

  /// No description provided for @ui_951.
  ///
  /// In ru, this message translates to:
  /// **'Победитель {p0}!'**
  String ui_951(String p0);

  /// No description provided for @ui_952.
  ///
  /// In ru, this message translates to:
  /// **'Клуб выиграл турнир и получил призовые €{p0} млн.'**
  String ui_952(String p0);

  /// No description provided for @ui_953.
  ///
  /// In ru, this message translates to:
  /// **'Общий этап: {p0}-е место — в плей-офф не попали.'**
  String ui_953(String p0);

  /// No description provided for @ui_954.
  ///
  /// In ru, this message translates to:
  /// **' (пен. {p0}:{p1})'**
  String ui_954(String p0, String p1);

  /// No description provided for @ui_955.
  ///
  /// In ru, this message translates to:
  /// **' · сумма {p0}:{p1}'**
  String ui_955(String p0, String p1);

  /// No description provided for @ui_956.
  ///
  /// In ru, this message translates to:
  /// **'Бюджет {p0}/нед · свободно {p1}/нед'**
  String ui_956(String p0, String p1);

  /// No description provided for @ui_957.
  ///
  /// In ru, this message translates to:
  /// **'Стадион: {p0} из {p1} зрителей · матчевый день {p2}/мес · прогноз {p3}{p4}/мес'**
  String ui_957(String p0, String p1, String p2, String p3, String p4);

  /// No description provided for @ui_958.
  ///
  /// In ru, this message translates to:
  /// **'{p0} · {p1} {p2} до {p3}'**
  String ui_958(String p0, String p1, String p2, String p3);

  /// No description provided for @ui_959.
  ///
  /// In ru, this message translates to:
  /// **'Доходы: ТВ, спонсоры и коммерция. Расходы: зарплаты (ежемесячно), трансферы и компенсации. Модернизация инфраструктуры оплачивается с баланса клуба.'**
  String get ui_959;

  /// No description provided for @ui_960.
  ///
  /// In ru, this message translates to:
  /// **'{p0}/год · осталось сезонов: {p1}'**
  String ui_960(String p0, String p1);

  /// No description provided for @ui_961.
  ///
  /// In ru, this message translates to:
  /// **'{p0}/год · {p1} сез. · бонус {p2}'**
  String ui_961(String p0, String p1, String p2);

  /// No description provided for @ui_962.
  ///
  /// In ru, this message translates to:
  /// **'{p0} · ур. {p1}/{p2}'**
  String ui_962(String p0, String p1, String p2);

  /// No description provided for @ui_963.
  ///
  /// In ru, this message translates to:
  /// **'Леджер операций · {p0}'**
  String ui_963(String p0);

  /// No description provided for @ui_964.
  ///
  /// In ru, this message translates to:
  /// **'Будут обновлены составы лиг, календарь, аренды, контракты, бюджеты и развитие игроков. Совет директоров оценит итоги сезона.'**
  String get ui_964;

  /// No description provided for @ui_965.
  ///
  /// In ru, this message translates to:
  /// **'Сезон {p0}'**
  String ui_965(String p0);

  /// No description provided for @ui_966.
  ///
  /// In ru, this message translates to:
  /// **'Возглавить {p0}?'**
  String ui_966(String p0);

  /// No description provided for @ui_967.
  ///
  /// In ru, this message translates to:
  /// **'Вы покинете {p0} и возглавите {p1} ({p2}). Состав, тактика, трансферный список и задачи совета будут сброшены под новый клуб.'**
  String ui_967(String p0, String p1, String p2);

  /// No description provided for @ui_968.
  ///
  /// In ru, this message translates to:
  /// **'Вы возглавили {p0}'**
  String ui_968(String p0);

  /// No description provided for @ui_969.
  ///
  /// In ru, this message translates to:
  /// **'Предложение от {p0} отклонено'**
  String ui_969(String p0);

  /// No description provided for @ui_970.
  ///
  /// In ru, this message translates to:
  /// **'{p0} · репутация тренера {p1}%'**
  String ui_970(String p0, String p1);

  /// No description provided for @ui_971.
  ///
  /// In ru, this message translates to:
  /// **'{p0} · репутация тренера {p1}% · {p2}'**
  String ui_971(String p0, String p1, String p2);

  /// No description provided for @ui_972.
  ///
  /// In ru, this message translates to:
  /// **'{p0} · репутация клуба {p1}'**
  String ui_972(String p0, String p1);

  /// No description provided for @ui_973.
  ///
  /// In ru, this message translates to:
  /// **'Все матчи сезона {p0} симулированы. Нажмите «Начать новый сезон» — совет директоров оценит итоги, а составы лиг, календарь, аренды и игроки будут обновлены.'**
  String ui_973(String p0);

  /// No description provided for @ui_974.
  ///
  /// In ru, this message translates to:
  /// **'{p0}: сыграно {p1} из {p2} матчей'**
  String ui_974(String p0, String p1, String p2);

  /// No description provided for @ui_975.
  ///
  /// In ru, this message translates to:
  /// **'Лучший бомбардир: {p0} ({p1})'**
  String ui_975(String p0, String p1);

  /// No description provided for @ui_976.
  ///
  /// In ru, this message translates to:
  /// **'Идёт симуляция дней: {p0}. Следующий день — через мгновение…'**
  String ui_976(String p0);

  /// No description provided for @ui_977.
  ///
  /// In ru, this message translates to:
  /// **'Симуляция остановлена: есть непрочитанные входящие ({p0}).'**
  String ui_977(String p0);

  /// No description provided for @ui_978.
  ///
  /// In ru, this message translates to:
  /// **'Сегодня матч: {p0}. Симуляция остановлена перед матчем.'**
  String ui_978(String p0);

  /// No description provided for @ui_979.
  ///
  /// In ru, this message translates to:
  /// **'Завтра матч: {p0}. Симуляция остановлена перед матчем.'**
  String ui_979(String p0);

  /// No description provided for @ui_980.
  ///
  /// In ru, this message translates to:
  /// **'{p0} (дома)'**
  String ui_980(String p0);

  /// No description provided for @ui_981.
  ///
  /// In ru, this message translates to:
  /// **'{p0} (в гостях)'**
  String ui_981(String p0);

  /// No description provided for @ui_982.
  ///
  /// In ru, this message translates to:
  /// **'Доверие {p0}%'**
  String ui_982(String p0);

  /// No description provided for @ui_983.
  ///
  /// In ru, this message translates to:
  /// **'Цель: {p0} (не ниже {p1}-го места)'**
  String ui_983(String p0, String p1);

  /// No description provided for @ui_984.
  ///
  /// In ru, this message translates to:
  /// **'ТРОФЕЙНАЯ КОМНАТА · {p0}'**
  String ui_984(String p0);

  /// No description provided for @ui_985.
  ///
  /// In ru, this message translates to:
  /// **'В этом сезоне пополнение: +{p0}. Открыть витрину кубков'**
  String ui_985(String p0);

  /// No description provided for @ui_986.
  ///
  /// In ru, this message translates to:
  /// **'Возглавить {p0}'**
  String ui_986(String p0);

  /// No description provided for @ui_987.
  ///
  /// In ru, this message translates to:
  /// **'Турнирная таблица · {p0}'**
  String ui_987(String p0);

  /// No description provided for @ui_988.
  ///
  /// In ru, this message translates to:
  /// **'Тур {p0}'**
  String ui_988(String p0);

  /// No description provided for @ui_989.
  ///
  /// In ru, this message translates to:
  /// **'Пауза: {p0}'**
  String ui_989(String p0);

  /// No description provided for @ui_990.
  ///
  /// In ru, this message translates to:
  /// **'ДАННЫЕ ДВИЖКА · {p0} — {p1}'**
  String ui_990(String p0, String p1);

  /// No description provided for @ui_991.
  ///
  /// In ru, this message translates to:
  /// **'Соперник чаще входит в финальную треть через {p0} ({p1} раз).'**
  String ui_991(String p0, String p1);

  /// No description provided for @ui_992.
  ///
  /// In ru, this message translates to:
  /// **'Мы чаще входим через {p0}.'**
  String ui_992(String p0);

  /// No description provided for @ui_993.
  ///
  /// In ru, this message translates to:
  /// **'СОСТАВ · {p0} · ЗАМЕНЫ {p1}/5'**
  String ui_993(String p0, String p1);

  /// No description provided for @ui_994.
  ///
  /// In ru, this message translates to:
  /// **'АЛЬТЕРНАТИВА · {p0}'**
  String ui_994(String p0);

  /// No description provided for @ui_995.
  ///
  /// In ru, this message translates to:
  /// **'Экспертная оценка · {p0}'**
  String ui_995(String p0);

  /// No description provided for @ui_996.
  ///
  /// In ru, this message translates to:
  /// **'Изменение вступит в силу с ближайшего возобновления. Через {p0} минут помощник проверит эффект по метрике: {p1}.'**
  String ui_996(String p0, String p1);

  /// No description provided for @ui_997.
  ///
  /// In ru, this message translates to:
  /// **'xG {p0} — {p1}, удары {p2} (в створ {p3}) — {p4} (в створ {p5}), владение {p6}%.'**
  String ui_997(
    String p0,
    String p1,
    String p2,
    String p3,
    String p4,
    String p5,
    String p6,
  );

  /// No description provided for @ui_998.
  ///
  /// In ru, this message translates to:
  /// **'Входы соперника по коридорам (левый/центр/правый): {p0}. Наши потери в своей трети: {p1}.'**
  String ui_998(String p0, String p1);

  /// No description provided for @ui_999.
  ///
  /// In ru, this message translates to:
  /// **'Уставшие: {p0}.'**
  String ui_999(String p0);

  /// No description provided for @ui_1000.
  ///
  /// In ru, this message translates to:
  /// **'С жёлтой: {p0}.'**
  String ui_1000(String p0);

  /// No description provided for @ui_1001.
  ///
  /// In ru, this message translates to:
  /// **'Уже сработало: {p0}.'**
  String ui_1001(String p0);

  /// No description provided for @ui_1002.
  ///
  /// In ru, this message translates to:
  /// **'По ходу матча тактика менялась: {p0} {p1}.'**
  String ui_1002(String p0, String p1);

  /// No description provided for @ui_1003.
  ///
  /// In ru, this message translates to:
  /// **'Сыгранность {p0}%'**
  String ui_1003(String p0);

  /// No description provided for @ui_1004.
  ///
  /// In ru, this message translates to:
  /// **'xG соперника: {p0} → {p1}'**
  String ui_1004(String p0, String p1);

  /// No description provided for @ui_1005.
  ///
  /// In ru, this message translates to:
  /// **'Владение: {p0}% → {p1}% · победа: {p2}% → {p3}%'**
  String ui_1005(String p0, String p1, String p2, String p3);

  /// No description provided for @ui_1006.
  ///
  /// In ru, this message translates to:
  /// **'Осталось замен: {p0} · {p1}'**
  String ui_1006(String p0, String p1);

  /// No description provided for @ui_1007.
  ///
  /// In ru, this message translates to:
  /// **'{p0} · силы {p1}%{p2}'**
  String ui_1007(String p0, String p1, String p2);

  /// No description provided for @ui_1008.
  ///
  /// In ru, this message translates to:
  /// **'{p0} уступит место…'**
  String ui_1008(String p0);

  /// No description provided for @ui_1009.
  ///
  /// In ru, this message translates to:
  /// **'{p0} → {p1}. Замена вступит в силу при возобновлении.'**
  String ui_1009(String p0, String p1);

  /// No description provided for @ui_1010.
  ///
  /// In ru, this message translates to:
  /// **'Такт {p0}/{p1}'**
  String ui_1010(String p0, String p1);

  /// No description provided for @ui_1011.
  ///
  /// In ru, this message translates to:
  /// **'ТАКТ {p0} · {p1}'**
  String ui_1011(String p0, String p1);

  /// No description provided for @ui_1012.
  ///
  /// In ru, this message translates to:
  /// **'Матч завершён{p0}'**
  String ui_1012(String p0);

  /// No description provided for @ui_1013.
  ///
  /// In ru, this message translates to:
  /// **'На следующий матч: {p0}'**
  String ui_1013(String p0);

  /// No description provided for @ui_1014.
  ///
  /// In ru, this message translates to:
  /// **'Силы {p0}% · роль: {p1}{p2}'**
  String ui_1014(String p0, String p1, String p2);

  /// No description provided for @ui_1015.
  ///
  /// In ru, this message translates to:
  /// **'{p0} новых'**
  String ui_1015(String p0);

  /// No description provided for @ui_1016.
  ///
  /// In ru, this message translates to:
  /// **'СЛУХ · {p0}%'**
  String ui_1016(String p0);

  /// No description provided for @ui_1017.
  ///
  /// In ru, this message translates to:
  /// **'Другие взгляды на событие · {p0}'**
  String ui_1017(String p0);

  /// No description provided for @ui_1018.
  ///
  /// In ru, this message translates to:
  /// **'Ещё {p0} {p1} по теме'**
  String ui_1018(String p0, String p1);

  /// No description provided for @ui_1019.
  ///
  /// In ru, this message translates to:
  /// **'Вопрос {p0} из {p1}'**
  String ui_1019(String p0, String p1);

  /// No description provided for @ui_1020.
  ///
  /// In ru, this message translates to:
  /// **'Тон: {p0} · {p1}'**
  String ui_1020(String p0, String p1);

  /// No description provided for @ui_1021.
  ///
  /// In ru, this message translates to:
  /// **'Ответов дано: {p0}'**
  String ui_1021(String p0);

  /// No description provided for @ui_1022.
  ///
  /// In ru, this message translates to:
  /// **'{p0} · прессинг: {p1}'**
  String ui_1022(String p0, String p1);

  /// No description provided for @ui_1023.
  ///
  /// In ru, this message translates to:
  /// **'План обновлён: {p0}'**
  String ui_1023(String p0);

  /// No description provided for @ui_1024.
  ///
  /// In ru, this message translates to:
  /// **'Подготовка к матчу · {p0} — {p1}'**
  String ui_1024(String p0, String p1);

  /// No description provided for @ui_1025.
  ///
  /// In ru, this message translates to:
  /// **'Подготовка к матчу · Мы — {p0}'**
  String ui_1025(String p0);

  /// No description provided for @ui_1026.
  ///
  /// In ru, this message translates to:
  /// **'Победа {p0}'**
  String ui_1026(String p0);

  /// No description provided for @ui_1027.
  ///
  /// In ru, this message translates to:
  /// **'Ничья {p0}'**
  String ui_1027(String p0);

  /// No description provided for @ui_1028.
  ///
  /// In ru, this message translates to:
  /// **'Поражение {p0}'**
  String ui_1028(String p0);

  /// No description provided for @ui_1029.
  ///
  /// In ru, this message translates to:
  /// **'Темп: {p0} · ширина: {p1} · стиль паса: {p2} · линия: {p3} · акцент: {p4}'**
  String ui_1029(String p0, String p1, String p2, String p3, String p4);

  /// No description provided for @ui_1030.
  ///
  /// In ru, this message translates to:
  /// **'В карьере остаётся {p0}{p1}.'**
  String ui_1030(String p0, String p1);

  /// No description provided for @ui_1031.
  ///
  /// In ru, this message translates to:
  /// **'Главный игрок соперника: {p0} — {p1}.'**
  String ui_1031(String p0, String p1);

  /// No description provided for @ui_1032.
  ///
  /// In ru, this message translates to:
  /// **'Ожидаемая картина: наш xG {p0} против {p1}, шанс победы {p2}.'**
  String ui_1032(String p0, String p1, String p2);

  /// No description provided for @ui_1033.
  ///
  /// In ru, this message translates to:
  /// **'{p0}, рейтинг {p1}'**
  String ui_1033(String p0, String p1);

  /// No description provided for @ui_1034.
  ///
  /// In ru, this message translates to:
  /// **'риск: {p0}'**
  String ui_1034(String p0);

  /// No description provided for @ui_1035.
  ///
  /// In ru, this message translates to:
  /// **'Наш xG: {p0} → {p1} · их xG: {p2} → {p3}'**
  String ui_1035(String p0, String p1, String p2, String p3);

  /// No description provided for @ui_1036.
  ///
  /// In ru, this message translates to:
  /// **'Шанс победы: {p0} → {p1} · владение: {p2} → {p3}'**
  String ui_1036(String p0, String p1, String p2, String p3);

  /// No description provided for @ui_1037.
  ///
  /// In ru, this message translates to:
  /// **'Число справа — перевес нашей атаки над их обороной в коридоре (в пунктах рейтинга). {p0}'**
  String ui_1037(String p0);

  /// No description provided for @ui_1038.
  ///
  /// In ru, this message translates to:
  /// **'{p0} ({p1}): травмирован.'**
  String ui_1038(String p0, String p1);

  /// No description provided for @ui_1039.
  ///
  /// In ru, this message translates to:
  /// **'{p0} ({p1}): дисквалифицирован.'**
  String ui_1039(String p0, String p1);

  /// No description provided for @ui_1040.
  ///
  /// In ru, this message translates to:
  /// **'{p0} ({p1}): устал (запас {p2}%).'**
  String ui_1040(String p0, String p1, String p2);

  /// No description provided for @ui_1041.
  ///
  /// In ru, this message translates to:
  /// **'Вратарь {p0} слабоват в игре на выходах ({p1}).'**
  String ui_1041(String p0, String p1);

  /// No description provided for @ui_1042.
  ///
  /// In ru, this message translates to:
  /// **'Вратарь {p0} нестабильно обрабатывает мяч ({p1}).'**
  String ui_1042(String p0, String p1);

  /// No description provided for @ui_1043.
  ///
  /// In ru, this message translates to:
  /// **'Наименее сильный в обороне: {p0} ({p1}, {p2}).'**
  String ui_1043(String p0, String p1, String p2);

  /// No description provided for @ui_1044.
  ///
  /// In ru, this message translates to:
  /// **'сильная сторона — {p0} ({p1})'**
  String ui_1044(String p0, String p1);

  /// No description provided for @ui_1045.
  ///
  /// In ru, this message translates to:
  /// **'Уязвимое направление обороны соперника: {p0} (наш перевес {p1}).'**
  String ui_1045(String p0, String p1);

  /// No description provided for @ui_1046.
  ///
  /// In ru, this message translates to:
  /// **'Расторгнуть контракт с {p0}?'**
  String ui_1046(String p0);

  /// No description provided for @ui_1047.
  ///
  /// In ru, this message translates to:
  /// **'Игрок покинет клуб и станет свободным агентом. Компенсация составит примерно {p0}.'**
  String ui_1047(String p0);

  /// No description provided for @ui_1048.
  ///
  /// In ru, this message translates to:
  /// **'{p0} нед.'**
  String ui_1048(String p0);

  /// No description provided for @ui_1049.
  ///
  /// In ru, this message translates to:
  /// **'{p0} матч(а)'**
  String ui_1049(String p0);

  /// No description provided for @ui_1050.
  ///
  /// In ru, this message translates to:
  /// **'Продление контракта · {p0}'**
  String ui_1050(String p0);

  /// No description provided for @ui_1051.
  ///
  /// In ru, this message translates to:
  /// **'{p0} лет'**
  String ui_1051(String p0);

  /// No description provided for @ui_1052.
  ///
  /// In ru, this message translates to:
  /// **'{p0} · Тренер: {p1}'**
  String ui_1052(String p0, String p1);

  /// No description provided for @ui_1053.
  ///
  /// In ru, this message translates to:
  /// **'Истекают: {p0}'**
  String ui_1053(String p0);

  /// No description provided for @ui_1054.
  ///
  /// In ru, this message translates to:
  /// **'{p0} кг'**
  String ui_1054(String p0);

  /// No description provided for @ui_1055.
  ///
  /// In ru, this message translates to:
  /// **'Контракт {p0}: до {p1}. Стоит обсудить продление в разделе «Действия».'**
  String ui_1055(String p0, String p1);

  /// No description provided for @ui_1056.
  ///
  /// In ru, this message translates to:
  /// **'Контракт: {p0}'**
  String ui_1056(String p0);

  /// No description provided for @ui_1057.
  ///
  /// In ru, this message translates to:
  /// **'Страна {p0}'**
  String ui_1057(String p0);

  /// No description provided for @ui_1058.
  ///
  /// In ru, this message translates to:
  /// **'{p0} лиг · {p1} клубов'**
  String ui_1058(String p0, String p1);

  /// No description provided for @ui_1059.
  ///
  /// In ru, this message translates to:
  /// **'В игре доступны {p0} стран. Кликните по стране на глобусе или выберите из списка.'**
  String ui_1059(String p0);

  /// No description provided for @ui_1060.
  ///
  /// In ru, this message translates to:
  /// **'{p0} лиги · выберите турнир'**
  String ui_1060(String p0);

  /// No description provided for @ui_1061.
  ///
  /// In ru, this message translates to:
  /// **'{p0} · {p1} клубов'**
  String ui_1061(String p0, String p1);

  /// No description provided for @ui_1062.
  ///
  /// In ru, this message translates to:
  /// **'Сезон {p0} · {p1} лиг · {p2} клубов'**
  String ui_1062(String p0, String p1, String p2);

  /// No description provided for @ui_1063.
  ///
  /// In ru, this message translates to:
  /// **'Состав {p0} · Реп. {p1} · {p2}'**
  String ui_1063(String p0, String p1, String p2);

  /// No description provided for @ui_1064.
  ///
  /// In ru, this message translates to:
  /// **'ИНДИВИДУАЛЬНЫЕ УКАЗАНИЯ · {p0}/{p1}'**
  String ui_1064(String p0, String p1);

  /// No description provided for @ui_1065.
  ///
  /// In ru, this message translates to:
  /// **'{p0} Риск: {p1}'**
  String ui_1065(String p0, String p1);

  /// No description provided for @ui_1066.
  ///
  /// In ru, this message translates to:
  /// **'Опека: {p0}'**
  String ui_1066(String p0);

  /// No description provided for @ui_1067.
  ///
  /// In ru, this message translates to:
  /// **'{p0}: выберите слот на поле или на скамейке.'**
  String ui_1067(String p0);

  /// No description provided for @ui_1068.
  ///
  /// In ru, this message translates to:
  /// **'Пресет «{p0}» применён к установкам.'**
  String ui_1068(String p0);

  /// No description provided for @ui_1069.
  ///
  /// In ru, this message translates to:
  /// **'Разбор штаба: {p0}'**
  String ui_1069(String p0);

  /// No description provided for @ui_1070.
  ///
  /// In ru, this message translates to:
  /// **'Прогноз: xG {p0} — {p1}, владение {p2}%, победа {p3}%.'**
  String ui_1070(String p0, String p1, String p2, String p3);

  /// No description provided for @ui_1071.
  ///
  /// In ru, this message translates to:
  /// **'Изменения: {p0}'**
  String ui_1071(String p0);

  /// No description provided for @ui_1072.
  ///
  /// In ru, this message translates to:
  /// **'Применён вариант штаба: {p0}. Нажмите «Сохранить», чтобы закрепить.'**
  String ui_1072(String p0);

  /// No description provided for @ui_1073.
  ///
  /// In ru, this message translates to:
  /// **'Вариант {p0}'**
  String ui_1073(String p0);

  /// No description provided for @ui_1074.
  ///
  /// In ru, this message translates to:
  /// **'варианта «{p0}»'**
  String ui_1074(String p0);

  /// No description provided for @ui_1075.
  ///
  /// In ru, this message translates to:
  /// **'Сравнение тактик: {p0} → черновик'**
  String ui_1075(String p0);

  /// No description provided for @ui_1076.
  ///
  /// In ru, this message translates to:
  /// **'{p0} · {p1} · прессинг: {p2}'**
  String ui_1076(String p0, String p1, String p2);

  /// No description provided for @ui_1077.
  ///
  /// In ru, this message translates to:
  /// **'Загружен вариант «{p0}» в черновик.'**
  String ui_1077(String p0);

  /// No description provided for @ui_1078.
  ///
  /// In ru, this message translates to:
  /// **'Модель: черновик лучше {p0}'**
  String ui_1078(String p0);

  /// No description provided for @ui_1079.
  ///
  /// In ru, this message translates to:
  /// **'Модель: черновик хуже {p0}'**
  String ui_1079(String p0);

  /// No description provided for @ui_1080.
  ///
  /// In ru, this message translates to:
  /// **'Разница xG: {p0}{p1} в пользу {p2}.'**
  String ui_1080(String p0, String p1, String p2);

  /// No description provided for @ui_1081.
  ///
  /// In ru, this message translates to:
  /// **'Плюс: {p0}'**
  String ui_1081(String p0);

  /// No description provided for @ui_1082.
  ///
  /// In ru, this message translates to:
  /// **'Минус: {p0}'**
  String ui_1082(String p0);

  /// No description provided for @ui_1083.
  ///
  /// In ru, this message translates to:
  /// **'СКАМЕЙКА · {p0}/7'**
  String ui_1083(String p0);

  /// No description provided for @ui_1084.
  ///
  /// In ru, this message translates to:
  /// **'Выбран: {p0}'**
  String ui_1084(String p0);

  /// No description provided for @ui_1085.
  ///
  /// In ru, this message translates to:
  /// **'Индивидуально: {p0}'**
  String ui_1085(String p0);

  /// No description provided for @ui_1086.
  ///
  /// In ru, this message translates to:
  /// **'Индивидуальная программа · {p0}'**
  String ui_1086(String p0);

  /// No description provided for @ui_1087.
  ///
  /// In ru, this message translates to:
  /// **'{p0} · обновление каждую неделю, по понедельникам'**
  String ui_1087(String p0);

  /// No description provided for @ui_1088.
  ///
  /// In ru, this message translates to:
  /// **'Рекомендуемый фокус: {p0} — {p1}'**
  String ui_1088(String p0, String p1);

  /// No description provided for @ui_1089.
  ///
  /// In ru, this message translates to:
  /// **'Выбрать «{p0}»'**
  String ui_1089(String p0);

  /// No description provided for @ui_1090.
  ///
  /// In ru, this message translates to:
  /// **'Прогресс игроков · {p0}'**
  String ui_1090(String p0);

  /// No description provided for @ui_1091.
  ///
  /// In ru, this message translates to:
  /// **'Шкала показывает накопленный прогресс до следующего улучшения атрибута. Травмированные игроки не тренируются. Нажмите на игрока, чтобы назначить индивидуальную программу.'**
  String get ui_1091;

  /// No description provided for @ui_1092.
  ///
  /// In ru, this message translates to:
  /// **'Игроки до 20 лет — ближайший резерв клуба. Футболисты до 23 лет регулярно набирают игровой опыт в молодёжной команде, даже если редко выходят в основе, и поэтому быстрее прогрессируют. Индивидуальная программа помогает точечно развивать их сильные качества.'**
  String get ui_1092;

  /// No description provided for @ui_1093.
  ///
  /// In ru, this message translates to:
  /// **'{p0}-е место'**
  String ui_1093(String p0);

  /// No description provided for @ui_1094.
  ///
  /// In ru, this message translates to:
  /// **'И · О — сыгранные матчи и очки. Молодёжная команда играет еженедельно параллельно с основным составом.'**
  String get ui_1094;

  /// No description provided for @ui_1095.
  ///
  /// In ru, this message translates to:
  /// **'Молодёжь · {p0}'**
  String ui_1095(String p0);

  /// No description provided for @ui_1096.
  ///
  /// In ru, this message translates to:
  /// **'Активные миссии: {p0}'**
  String ui_1096(String p0);

  /// No description provided for @ui_1097.
  ///
  /// In ru, this message translates to:
  /// **'ОТЧЁТ МИССИИ · {p0} · {p1}'**
  String ui_1097(String p0, String p1);

  /// No description provided for @ui_1098.
  ///
  /// In ru, this message translates to:
  /// **'Отчёт скаутов · {p0}'**
  String ui_1098(String p0);

  /// No description provided for @ui_1099.
  ///
  /// In ru, this message translates to:
  /// **'Цели подобраны под потребности состава, трансферный и зарплатный бюджеты и репутацию клуба. Оценка скаута — примерный диапазон; длительные миссии дают более точный отчёт, но стоят денег и времени.'**
  String get ui_1099;

  /// No description provided for @ui_1100.
  ///
  /// In ru, this message translates to:
  /// **'Скаут · {p0}'**
  String ui_1100(String p0);

  /// No description provided for @ui_1101.
  ///
  /// In ru, this message translates to:
  /// **'Стоимость миссии: {p0}–{p1}; срок {p2} дн.'**
  String ui_1101(String p0, String p1, String p2);

  /// No description provided for @ui_1102.
  ///
  /// In ru, this message translates to:
  /// **'Оценка скаута: {p0}–{p1}'**
  String ui_1102(String p0, String p1);

  /// No description provided for @ui_1103.
  ///
  /// In ru, this message translates to:
  /// **'Потенциал: {p0}–{p1}'**
  String ui_1103(String p0, String p1);

  /// No description provided for @ui_1104.
  ///
  /// In ru, this message translates to:
  /// **'Цена: {p0}'**
  String ui_1104(String p0);

  /// No description provided for @ui_1105.
  ///
  /// In ru, this message translates to:
  /// **'Зарплата: {p0}'**
  String ui_1105(String p0);

  /// No description provided for @ui_1106.
  ///
  /// In ru, this message translates to:
  /// **'{p0} л. · пот. {p1}'**
  String ui_1106(String p0, String p1);

  /// No description provided for @ui_1107.
  ///
  /// In ru, this message translates to:
  /// **'Травма {p0} нед.'**
  String ui_1107(String p0);

  /// No description provided for @ui_1108.
  ///
  /// In ru, this message translates to:
  /// **'{p0} — игрок вашего клуба!'**
  String ui_1108(String p0);

  /// No description provided for @ui_1109.
  ///
  /// In ru, this message translates to:
  /// **'{p0} переходит в ваш клуб на правах аренды.'**
  String ui_1109(String p0);

  /// No description provided for @ui_1110.
  ///
  /// In ru, this message translates to:
  /// **'Обмен с участием {p0} оформлен!'**
  String ui_1110(String p0);

  /// No description provided for @ui_1111.
  ///
  /// In ru, this message translates to:
  /// **'Предложения ({p0})'**
  String ui_1111(String p0);

  /// No description provided for @ui_1112.
  ///
  /// In ru, this message translates to:
  /// **'Рекомендации штаба · {p0}'**
  String ui_1112(String p0);

  /// No description provided for @ui_1113.
  ///
  /// In ru, this message translates to:
  /// **'Цели подобраны под потребности состава, трансферный и зарплатный бюджеты и репутацию клуба. Оценка скаута — примерный диапазон рейтинга. Нажмите на игрока, чтобы открыть его на рынке.'**
  String get ui_1113;

  /// No description provided for @ui_1114.
  ///
  /// In ru, this message translates to:
  /// **'Потенциал: до {p0}'**
  String ui_1114(String p0);

  /// No description provided for @ui_1115.
  ///
  /// In ru, this message translates to:
  /// **'Рынок · {p0}'**
  String ui_1115(String p0);

  /// No description provided for @ui_1116.
  ///
  /// In ru, this message translates to:
  /// **'Желание игрока: {p0}{p1}.'**
  String ui_1116(String p0, String p1);

  /// No description provided for @ui_1117.
  ///
  /// In ru, this message translates to:
  /// **'Штаб: {p0}'**
  String ui_1117(String p0);

  /// No description provided for @ui_1118.
  ///
  /// In ru, this message translates to:
  /// **'Риск: {p0}'**
  String ui_1118(String p0);

  /// No description provided for @ui_1119.
  ///
  /// In ru, this message translates to:
  /// **'Мои игроки · {p0}'**
  String ui_1119(String p0);

  /// No description provided for @ui_1120.
  ///
  /// In ru, this message translates to:
  /// **'Игрок арендован у {p0} до {p1}. Выставлять его на трансфер или в аренду нельзя.'**
  String ui_1120(String p0, String p1);

  /// No description provided for @ui_1121.
  ///
  /// In ru, this message translates to:
  /// **'Травма: {p0} нед.'**
  String ui_1121(String p0);

  /// No description provided for @ui_1122.
  ///
  /// In ru, this message translates to:
  /// **'Дисквалификация: {p0} матч(а).'**
  String ui_1122(String p0);

  /// No description provided for @ui_1123.
  ///
  /// In ru, this message translates to:
  /// **'Есть предложения по игроку: {p0}. Откройте вкладку «Предложения».'**
  String ui_1123(String p0);

  /// No description provided for @ui_1124.
  ///
  /// In ru, this message translates to:
  /// **'Окно открыто до {p0}. Предложения по выставленным игрокам появляются при продвижении дней.'**
  String ui_1124(String p0);

  /// No description provided for @ui_1125.
  ///
  /// In ru, this message translates to:
  /// **'Предложения по вашим игрокам · {p0}'**
  String ui_1125(String p0);

  /// No description provided for @ui_1126.
  ///
  /// In ru, this message translates to:
  /// **'История трансферов · {p0}'**
  String ui_1126(String p0);

  /// No description provided for @ui_1127.
  ///
  /// In ru, this message translates to:
  /// **'доплата {p0}'**
  String ui_1127(String p0);

  /// No description provided for @ui_1128.
  ///
  /// In ru, this message translates to:
  /// **'{p0}% зарплаты'**
  String ui_1128(String p0);

  /// No description provided for @ui_1129.
  ///
  /// In ru, this message translates to:
  /// **' + доплата {p0} от клуба'**
  String ui_1129(String p0);

  /// No description provided for @ui_1130.
  ///
  /// In ru, this message translates to:
  /// **' (вы доплачиваете {p0})'**
  String ui_1130(String p0);

  /// No description provided for @ui_1131.
  ///
  /// In ru, this message translates to:
  /// **'{p0} предлагает {p1}{p2} за {p3}'**
  String ui_1131(String p0, String p1, String p2, String p3);

  /// No description provided for @ui_1132.
  ///
  /// In ru, this message translates to:
  /// **'{p0} берёт в аренду до конца сезона · доля зарплаты {p1}%'**
  String ui_1132(String p0, String p1);

  /// No description provided for @ui_1133.
  ///
  /// In ru, this message translates to:
  /// **'{p0} предлагает {p1} · зарплата {p2} · {p3} лет'**
  String ui_1133(String p0, String p1, String p2, String p3);

  /// No description provided for @ui_1134.
  ///
  /// In ru, this message translates to:
  /// **'Действует до {p0} · роль: {p1}{p2}'**
  String ui_1134(String p0, String p1, String p2);

  /// No description provided for @ui_1135.
  ///
  /// In ru, this message translates to:
  /// **'Свободный агент · {p0}'**
  String ui_1135(String p0);

  /// No description provided for @ui_1136.
  ///
  /// In ru, this message translates to:
  /// **'Трансфер · {p0}'**
  String ui_1136(String p0);

  /// No description provided for @ui_1137.
  ///
  /// In ru, this message translates to:
  /// **'свободно {p0}/нед'**
  String ui_1137(String p0);

  /// No description provided for @ui_1138.
  ///
  /// In ru, this message translates to:
  /// **'Игрок: {p0}'**
  String ui_1138(String p0);

  /// No description provided for @ui_1139.
  ///
  /// In ru, this message translates to:
  /// **'Роль: {p0}'**
  String ui_1139(String p0);

  /// No description provided for @ui_1140.
  ///
  /// In ru, this message translates to:
  /// **'Рассрочка: {p0} платежа'**
  String ui_1140(String p0);

  /// No description provided for @ui_1141.
  ///
  /// In ru, this message translates to:
  /// **'Селл-он: {p0}%'**
  String ui_1141(String p0);

  /// No description provided for @ui_1142.
  ///
  /// In ru, this message translates to:
  /// **'Бонус: {p0}%'**
  String ui_1142(String p0);

  /// No description provided for @ui_1143.
  ///
  /// In ru, this message translates to:
  /// **'Сейчас: {p0}{p1}{p2}'**
  String ui_1143(String p0, String p1, String p2);

  /// No description provided for @ui_1144.
  ///
  /// In ru, this message translates to:
  /// **'Аренда · {p0}'**
  String ui_1144(String p0);

  /// No description provided for @ui_1145.
  ///
  /// In ru, this message translates to:
  /// **'Обмен · {p0}'**
  String ui_1145(String p0);

  /// No description provided for @ui_1146.
  ///
  /// In ru, this message translates to:
  /// **'Ваш клуб отдаёт: {p0} — оценка {p1}. Мнение игрока: {p2}.'**
  String ui_1146(String p0, String p1, String p2);

  /// No description provided for @ui_1147.
  ///
  /// In ru, this message translates to:
  /// **'Рекорды клуба · {p0}'**
  String ui_1147(String p0);

  /// No description provided for @ui_1148.
  ///
  /// In ru, this message translates to:
  /// **'{p0}-е{p1}'**
  String ui_1148(String p0, String p1);

  /// No description provided for @ui_1149.
  ///
  /// In ru, this message translates to:
  /// **'{p0} с {p1} ({p2}, {p3})'**
  String ui_1149(String p0, String p1, String p2, String p3);

  /// No description provided for @ui_1150.
  ///
  /// In ru, this message translates to:
  /// **'{p0} от {p1} ({p2}, {p3})'**
  String ui_1150(String p0, String p1, String p2, String p3);

  /// No description provided for @ui_1151.
  ///
  /// In ru, this message translates to:
  /// **'{p0} — {p1} гол.{p2}'**
  String ui_1151(String p0, String p1, String p2);

  /// No description provided for @ui_1152.
  ///
  /// In ru, this message translates to:
  /// **'Витрина трофеев · {p0} турниров'**
  String ui_1152(String p0);

  /// No description provided for @ui_1153.
  ///
  /// In ru, this message translates to:
  /// **'Трофеи клуба {p0}: реальная история на начало сезона 2025/26 и победы в вашей карьере.'**
  String ui_1153(String p0);

  /// No description provided for @ui_1154.
  ///
  /// In ru, this message translates to:
  /// **'{p0} · сезон {p1}'**
  String ui_1154(String p0, String p1);

  /// No description provided for @ui_1155.
  ///
  /// In ru, this message translates to:
  /// **'Будет загружен файл {p0} размером {p1}. Рекомендуется подключение к Wi-Fi, если мобильный трафик ограничен.'**
  String ui_1155(String p0, String p1);

  /// No description provided for @ui_1156.
  ///
  /// In ru, this message translates to:
  /// **'Ошибка обновления: {p0}'**
  String ui_1156(String p0);

  /// No description provided for @ui_1157.
  ///
  /// In ru, this message translates to:
  /// **'{p0} МБ'**
  String ui_1157(String p0);

  /// No description provided for @ui_1158.
  ///
  /// In ru, this message translates to:
  /// **'{p0} КБ'**
  String ui_1158(String p0);

  /// No description provided for @ui_1159.
  ///
  /// In ru, this message translates to:
  /// **'{p0} Б'**
  String ui_1159(String p0);

  /// No description provided for @ui_1160.
  ///
  /// In ru, this message translates to:
  /// **'Coach Career · версия {p0}{p1}{p2}'**
  String ui_1160(String p0, String p1, String p2);

  /// No description provided for @ui_1161.
  ///
  /// In ru, this message translates to:
  /// **'Загрузка APK… {p0}%'**
  String ui_1161(String p0);

  /// No description provided for @ui_1162.
  ///
  /// In ru, this message translates to:
  /// **'Coach Career — неофициальный фанатский проект. Не связан с EA Sports, клубами и лигами. Данные: FC 26 (CC BY 4.0), календарь openfootball (CC0), эмблемы — товарные знаки клубов. Изображения трофеев: Images by Woopicx.com.'**
  String get ui_1162;

  /// No description provided for @ui_1163.
  ///
  /// In ru, this message translates to:
  /// **'{p0} · {p1} · сезон {p2}'**
  String ui_1163(String p0, String p1, String p2);

  /// No description provided for @ui_1164.
  ///
  /// In ru, this message translates to:
  /// **'Состав · {p0}'**
  String ui_1164(String p0);

  /// No description provided for @ui_1165.
  ///
  /// In ru, this message translates to:
  /// **'Календарь и результаты · {p0}'**
  String ui_1165(String p0);

  /// No description provided for @ui_1166.
  ///
  /// In ru, this message translates to:
  /// **'{p0} матчей · {p1} {p2} · {p3} {p4}'**
  String ui_1166(String p0, String p1, String p2, String p3, String p4);

  /// No description provided for @ui_1167.
  ///
  /// In ru, this message translates to:
  /// **'Трансферы клуба · {p0}'**
  String ui_1167(String p0);

  /// No description provided for @ui_1168.
  ///
  /// In ru, this message translates to:
  /// **'История клуба · {p0} сезонов'**
  String ui_1168(String p0);

  /// No description provided for @ui_1169.
  ///
  /// In ru, this message translates to:
  /// **'{p0}: {p1}-е место, {p2} очк. ({p3}–{p4}–{p5}, мячи {p6}:{p7})'**
  String ui_1169(
    String p0,
    String p1,
    String p2,
    String p3,
    String p4,
    String p5,
    String p6,
    String p7,
  );

  /// No description provided for @ui_1170.
  ///
  /// In ru, this message translates to:
  /// **'Победитель: {p0}'**
  String ui_1170(String p0);

  /// No description provided for @ui_1171.
  ///
  /// In ru, this message translates to:
  /// **'Игрок сезона: {p0}'**
  String ui_1171(String p0);

  /// No description provided for @ui_1172.
  ///
  /// In ru, this message translates to:
  /// **'Лучший бомбардир сезона: {p0} ({p1})'**
  String ui_1172(String p0, String p1);

  /// No description provided for @ui_1173.
  ///
  /// In ru, this message translates to:
  /// **'Молодой игрок сезона: {p0}'**
  String ui_1173(String p0);

  /// No description provided for @ui_1174.
  ///
  /// In ru, this message translates to:
  /// **'Свободный агент · {p0} матчей'**
  String ui_1174(String p0);

  /// No description provided for @ui_1175.
  ///
  /// In ru, this message translates to:
  /// **'{p0} матчей · ср. рейтинг {p1}'**
  String ui_1175(String p0, String p1);

  /// No description provided for @ui_1176.
  ///
  /// In ru, this message translates to:
  /// **'Пенальти: {p0}:{p1}'**
  String ui_1176(String p0, String p1);

  /// No description provided for @ui_1177.
  ///
  /// In ru, this message translates to:
  /// **'Гол: {p0} ({p1})'**
  String ui_1177(String p0, String p1);

  /// No description provided for @ui_1178.
  ///
  /// In ru, this message translates to:
  /// **'Ассист: {p0}'**
  String ui_1178(String p0);

  /// No description provided for @ui_1179.
  ///
  /// In ru, this message translates to:
  /// **'Игрок в аренде у {p0} до {p1}.'**
  String ui_1179(String p0, String p1);

  /// No description provided for @ui_1180.
  ///
  /// In ru, this message translates to:
  /// **'Журнал матчей · {p0}'**
  String ui_1180(String p0);

  /// No description provided for @ui_1181.
  ///
  /// In ru, this message translates to:
  /// **'Трансферы игрока · {p0}'**
  String ui_1181(String p0);

  /// No description provided for @ui_1182.
  ///
  /// In ru, this message translates to:
  /// **'Аренда · {p0}% зарплаты'**
  String ui_1182(String p0);

  /// No description provided for @ui_1183.
  ///
  /// In ru, this message translates to:
  /// **'{p0} · {p1} лет'**
  String ui_1183(String p0, String p1);

  /// No description provided for @ui_1184.
  ///
  /// In ru, this message translates to:
  /// **'Связи с партнёрами · {p0}'**
  String ui_1184(String p0);

  /// No description provided for @ui_1185.
  ///
  /// In ru, this message translates to:
  /// **'Сыграно вместе: {p0} мин · {p1} матчей'**
  String ui_1185(String p0, String p1);

  /// No description provided for @ui_1186.
  ///
  /// In ru, this message translates to:
  /// **'Г {p0}'**
  String ui_1186(String p0);

  /// No description provided for @ui_1187.
  ///
  /// In ru, this message translates to:
  /// **'П {p0}'**
  String ui_1187(String p0);

  /// No description provided for @ui_1188.
  ///
  /// In ru, this message translates to:
  /// **'ЖК {p0}'**
  String ui_1188(String p0);

  /// No description provided for @ui_1189.
  ///
  /// In ru, this message translates to:
  /// **'КК {p0}'**
  String ui_1189(String p0);

  /// No description provided for @ui_1190.
  ///
  /// In ru, this message translates to:
  /// **'{p0} · Победитель: {p1}'**
  String ui_1190(String p0, String p1);

  /// No description provided for @ui_1191.
  ///
  /// In ru, this message translates to:
  /// **'{p0} · Лидер: {p1} ({p2} очк.)'**
  String ui_1191(String p0, String p1, String p2);

  /// No description provided for @ui_1192.
  ///
  /// In ru, this message translates to:
  /// **'{p0} · {p1} клубов · сыграно {p2} из {p3}'**
  String ui_1192(String p0, String p1, String p2, String p3);

  /// No description provided for @ui_1193.
  ///
  /// In ru, this message translates to:
  /// **'{p0} · сыграно {p1} из {p2}'**
  String ui_1193(String p0, String p1, String p2);

  /// No description provided for @ui_1194.
  ///
  /// In ru, this message translates to:
  /// **'{p0} лиг · {p1} кубков · {p2} еврокубков · сезон {p3}'**
  String ui_1194(String p0, String p1, String p2, String p3);

  /// No description provided for @ui_1195.
  ///
  /// In ru, this message translates to:
  /// **'По запросу «{p0}» ничего не найдено'**
  String ui_1195(String p0);

  /// No description provided for @ui_1196.
  ///
  /// In ru, this message translates to:
  /// **'Клубы · {p0}'**
  String ui_1196(String p0);

  /// No description provided for @ui_1197.
  ///
  /// In ru, this message translates to:
  /// **'Игроки · {p0}'**
  String ui_1197(String p0);

  /// No description provided for @ui_1198.
  ///
  /// In ru, this message translates to:
  /// **'Матчи дня · {p0}'**
  String ui_1198(String p0);

  /// No description provided for @ui_1199.
  ///
  /// In ru, this message translates to:
  /// **'Бомбардиры · {p0}'**
  String ui_1199(String p0);

  /// No description provided for @ui_1200.
  ///
  /// In ru, this message translates to:
  /// **'{p0} матчей'**
  String ui_1200(String p0);

  /// No description provided for @ui_1201.
  ///
  /// In ru, this message translates to:
  /// **'Ассистенты · {p0}'**
  String ui_1201(String p0);

  /// No description provided for @ui_1202.
  ///
  /// In ru, this message translates to:
  /// **'История сезонов · {p0}'**
  String ui_1202(String p0);

  /// No description provided for @ui_1203.
  ///
  /// In ru, this message translates to:
  /// **'{p0} в {p1} матчах'**
  String ui_1203(String p0, String p1);

  /// No description provided for @ui_1204.
  ///
  /// In ru, this message translates to:
  /// **'Клуб: {p0}'**
  String ui_1204(String p0);

  /// No description provided for @ui_1205.
  ///
  /// In ru, this message translates to:
  /// **'Облако ответило HTTP {p0}.'**
  String ui_1205(String p0);

  /// No description provided for @ui_1206.
  ///
  /// In ru, this message translates to:
  /// **'Сервер отклонил логин или пароль (HTTP {p0}).'**
  String ui_1206(String p0);

  /// No description provided for @ui_1207.
  ///
  /// In ru, this message translates to:
  /// **'Сервер облака недоступен (HTTP {p0}).'**
  String ui_1207(String p0);

  /// No description provided for @ui_1208.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось загрузить данные игры: {p0}'**
  String ui_1208(String p0);

  /// No description provided for @ui_1209.
  ///
  /// In ru, this message translates to:
  /// **'Файл {p0} имеет неверный формат'**
  String ui_1209(String p0);

  /// No description provided for @ui_1210.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось прочитать сохранение: {p0}'**
  String ui_1210(String p0);

  /// No description provided for @ui_1211.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось импортировать сохранение: {p0}'**
  String ui_1211(String p0);

  /// No description provided for @ui_1212.
  ///
  /// In ru, this message translates to:
  /// **'Обновление {p0} пока раздаётся поэтапно.'**
  String ui_1212(String p0);

  /// No description provided for @ui_1213.
  ///
  /// In ru, this message translates to:
  /// **'GitHub API ответил HTTP {p0}'**
  String ui_1213(String p0);

  /// No description provided for @ui_1214.
  ///
  /// In ru, this message translates to:
  /// **'github.com ответил HTTP {p0}'**
  String ui_1214(String p0);

  /// No description provided for @ui_1215.
  ///
  /// In ru, this message translates to:
  /// **'HTTP {p0} для {p1}'**
  String ui_1215(String p0, String p1);

  /// No description provided for @ui_1216.
  ///
  /// In ru, this message translates to:
  /// **'Сервер вернул HTTP {p0}'**
  String ui_1216(String p0);

  /// No description provided for @ui_1217.
  ///
  /// In ru, this message translates to:
  /// **'Размер не совпал: ожидалось {p0}, получено {p1}'**
  String ui_1217(String p0, String p1);

  /// No description provided for @ui_1218.
  ///
  /// In ru, this message translates to:
  /// **' (ближайший матч)'**
  String get ui_1218;

  /// No description provided for @ui_1219.
  ///
  /// In ru, this message translates to:
  /// **' (типичный соперник лиги)'**
  String get ui_1219;

  /// No description provided for @ui_1220.
  ///
  /// In ru, this message translates to:
  /// **'Ваш клуб'**
  String get ui_1220;

  /// No description provided for @ui_1221.
  ///
  /// In ru, this message translates to:
  /// **'выплата'**
  String get ui_1221;

  /// No description provided for @ui_1222.
  ///
  /// In ru, this message translates to:
  /// **'поступление'**
  String get ui_1222;

  /// No description provided for @ui_1223.
  ///
  /// In ru, this message translates to:
  /// **'клуба'**
  String get ui_1223;

  /// No description provided for @ui_1224.
  ///
  /// In ru, this message translates to:
  /// **'раз'**
  String get ui_1224;

  /// No description provided for @ui_1225.
  ///
  /// In ru, this message translates to:
  /// **'раза'**
  String get ui_1225;

  /// No description provided for @ui_1226.
  ///
  /// In ru, this message translates to:
  /// **' · ЖК'**
  String get ui_1226;

  /// No description provided for @ui_1227.
  ///
  /// In ru, this message translates to:
  /// **' · Лучший игрок: {p0}'**
  String ui_1227(String p0);

  /// No description provided for @ui_1228.
  ///
  /// In ru, this message translates to:
  /// **' · ЖК {p0}'**
  String ui_1228(String p0);

  /// No description provided for @ui_1229.
  ///
  /// In ru, this message translates to:
  /// **' — этот план только на матч'**
  String get ui_1229;

  /// No description provided for @ui_1230.
  ///
  /// In ru, this message translates to:
  /// **'истекает'**
  String get ui_1230;

  /// No description provided for @ui_1231.
  ///
  /// In ru, this message translates to:
  /// **'Высший дивизион'**
  String get ui_1231;

  /// No description provided for @ui_1232.
  ///
  /// In ru, this message translates to:
  /// **'Второй дивизион'**
  String get ui_1232;

  /// No description provided for @ui_1233.
  ///
  /// In ru, this message translates to:
  /// **'черновика'**
  String get ui_1233;

  /// No description provided for @ui_1234.
  ///
  /// In ru, this message translates to:
  /// **'{p0} ({p1} дн.)'**
  String ui_1234(String p0, String p1);

  /// No description provided for @ui_1235.
  ///
  /// In ru, this message translates to:
  /// **'6 млн'**
  String get ui_1235;

  /// No description provided for @ui_1236.
  ///
  /// In ru, this message translates to:
  /// **'3 млн'**
  String get ui_1236;

  /// No description provided for @ui_1237.
  ///
  /// In ru, this message translates to:
  /// **'1 млн'**
  String get ui_1237;

  /// No description provided for @ui_1238.
  ///
  /// In ru, this message translates to:
  /// **'другого клуба'**
  String get ui_1238;

  /// No description provided for @ui_1239.
  ///
  /// In ru, this message translates to:
  /// **'конца сезона'**
  String get ui_1239;

  /// No description provided for @ui_1240.
  ///
  /// In ru, this message translates to:
  /// **'игрока'**
  String get ui_1240;

  /// No description provided for @ui_1241.
  ///
  /// In ru, this message translates to:
  /// **' · сейчас {p0}'**
  String ui_1241(String p0);

  /// No description provided for @ui_1242.
  ///
  /// In ru, this message translates to:
  /// **' · остаток {p0} в рассрочку'**
  String ui_1242(String p0);

  /// No description provided for @ui_1243.
  ///
  /// In ru, this message translates to:
  /// **' · селл-он {p0}% снижает цену продавца'**
  String ui_1243(String p0);

  /// No description provided for @ui_1244.
  ///
  /// In ru, this message translates to:
  /// **'клуб'**
  String get ui_1244;

  /// No description provided for @ui_1245.
  ///
  /// In ru, this message translates to:
  /// **' · датасет {p0}'**
  String ui_1245(String p0);

  /// No description provided for @ui_1246.
  ///
  /// In ru, this message translates to:
  /// **' · сезон {p0}'**
  String ui_1246(String p0);

  /// No description provided for @ui_1247.
  ///
  /// In ru, this message translates to:
  /// **'воспроизведение'**
  String get ui_1247;

  /// No description provided for @ui_1248.
  ///
  /// In ru, this message translates to:
  /// **'пауза'**
  String get ui_1248;

  /// No description provided for @ui_1249.
  ///
  /// In ru, this message translates to:
  /// **'чемпионат'**
  String get ui_1249;

  /// No description provided for @ui_1250.
  ///
  /// In ru, this message translates to:
  /// **'кубок'**
  String get ui_1250;

  /// No description provided for @ui_1251.
  ///
  /// In ru, this message translates to:
  /// **'еврокубок'**
  String get ui_1251;

  /// No description provided for @ui_1252.
  ///
  /// In ru, this message translates to:
  /// **'пока без титулов'**
  String get ui_1252;

  /// No description provided for @ui_1253.
  ///
  /// In ru, this message translates to:
  /// **'Бета-канал'**
  String get ui_1253;

  /// No description provided for @ui_1254.
  ///
  /// In ru, this message translates to:
  /// **'Стабильный релиз'**
  String get ui_1254;

  /// No description provided for @ui_1255.
  ///
  /// In ru, this message translates to:
  /// **' · травма'**
  String get ui_1255;

  /// No description provided for @ui_1256.
  ///
  /// In ru, this message translates to:
  /// **' · дисквал.'**
  String get ui_1256;

  /// No description provided for @ui_1257.
  ///
  /// In ru, this message translates to:
  /// **'Красная карточка'**
  String get ui_1257;

  /// No description provided for @ui_1258.
  ///
  /// In ru, this message translates to:
  /// **'Жёлтая карточка'**
  String get ui_1258;

  /// No description provided for @ui_1259.
  ///
  /// In ru, this message translates to:
  /// **'—'**
  String get ui_1259;

  /// No description provided for @ui_1260.
  ///
  /// In ru, this message translates to:
  /// **' (пен. {p0}:{p1})'**
  String ui_1260(String p0, String p1);

  /// No description provided for @ui_1261.
  ///
  /// In ru, this message translates to:
  /// **'{p0} · {p1} · {p2}'**
  String ui_1261(String p0, String p1, String p2);

  /// No description provided for @ui_1262.
  ///
  /// In ru, this message translates to:
  /// **'{p0}:{p1}{p2}'**
  String ui_1262(String p0, String p1, String p2);

  /// No description provided for @ui_1263.
  ///
  /// In ru, this message translates to:
  /// **'{p0} · {p1}'**
  String ui_1263(String p0, String p1);

  /// No description provided for @ui_1264.
  ///
  /// In ru, this message translates to:
  /// **'{p0} · {p1} · {p2}×'**
  String ui_1264(String p0, String p1, String p2);

  /// No description provided for @ui_1265.
  ///
  /// In ru, this message translates to:
  /// **'{p0}: {p1}'**
  String ui_1265(String p0, String p1);

  /// No description provided for @ui_1266.
  ///
  /// In ru, this message translates to:
  /// **'{p0}: {p1} ({p2})'**
  String ui_1266(String p0, String p1, String p2);

  /// No description provided for @ui_1267.
  ///
  /// In ru, this message translates to:
  /// **'{p0} → {p1}'**
  String ui_1267(String p0, String p1);

  /// No description provided for @ui_1268.
  ///
  /// In ru, this message translates to:
  /// **'{p0} · {p1}{p2}{p3}'**
  String ui_1268(String p0, String p1, String p2, String p3);

  /// No description provided for @ui_1269.
  ///
  /// In ru, this message translates to:
  /// **'ПРОВЕРЯЕМ ЭФФЕКТ · '**
  String get ui_1269;

  /// No description provided for @ui_1270.
  ///
  /// In ru, this message translates to:
  /// **'Основание ('**
  String get ui_1270;

  /// No description provided for @ui_1271.
  ///
  /// In ru, this message translates to:
  /// **'◇ сплошное кольцо — владелец мяча'**
  String get ui_1271;

  /// No description provided for @ui_1272.
  ///
  /// In ru, this message translates to:
  /// **'◇ пунктирное кольцо — адресат передачи или бьющий'**
  String get ui_1272;

  /// No description provided for @ui_1273.
  ///
  /// In ru, this message translates to:
  /// **'Стрелка: '**
  String get ui_1273;

  /// No description provided for @ui_1274.
  ///
  /// In ru, this message translates to:
  /// **'\\nПоражений в финалах: {p0}.'**
  String ui_1274(String p0);

  /// No description provided for @helpTitle.
  ///
  /// In ru, this message translates to:
  /// **'Справка и глоссарий'**
  String get helpTitle;

  /// No description provided for @helpSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Как играть и что означают механики'**
  String get helpSubtitle;

  /// No description provided for @glossaryTitle.
  ///
  /// In ru, this message translates to:
  /// **'Глоссарий'**
  String get glossaryTitle;

  /// No description provided for @guideTitle.
  ///
  /// In ru, this message translates to:
  /// **'Как играть'**
  String get guideTitle;

  /// No description provided for @aboutTitle.
  ///
  /// In ru, this message translates to:
  /// **'Об игре'**
  String get aboutTitle;

  /// No description provided for @aboutSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Версия, данные и лицензии'**
  String get aboutSubtitle;

  /// No description provided for @onboardingTitle.
  ///
  /// In ru, this message translates to:
  /// **'Добро пожаловать в Coach Career'**
  String get onboardingTitle;

  /// No description provided for @onboardingSkip.
  ///
  /// In ru, this message translates to:
  /// **'Пропустить'**
  String get onboardingSkip;

  /// No description provided for @onboardingNext.
  ///
  /// In ru, this message translates to:
  /// **'Далее'**
  String get onboardingNext;

  /// No description provided for @onboardingStart.
  ///
  /// In ru, this message translates to:
  /// **'Начать карьеру'**
  String get onboardingStart;

  /// No description provided for @newGameOverwriteTitle.
  ///
  /// In ru, this message translates to:
  /// **'Перезаписать автосохранение?'**
  String get newGameOverwriteTitle;

  /// No description provided for @newGameOverwriteBody.
  ///
  /// In ru, this message translates to:
  /// **'Новая карьера заменит текущее автосохранение. Продолжить?'**
  String get newGameOverwriteBody;

  /// No description provided for @newGameOverwriteConfirm.
  ///
  /// In ru, this message translates to:
  /// **'Начать заново'**
  String get newGameOverwriteConfirm;

  /// No description provided for @saveStatusSaved.
  ///
  /// In ru, this message translates to:
  /// **'Сохранено'**
  String get saveStatusSaved;

  /// No description provided for @saveStatusError.
  ///
  /// In ru, this message translates to:
  /// **'Ошибка сохранения'**
  String get saveStatusError;

  /// No description provided for @simulationCancelled.
  ///
  /// In ru, this message translates to:
  /// **'Симуляция сезона отменена'**
  String get simulationCancelled;

  /// No description provided for @seasonSimulating.
  ///
  /// In ru, this message translates to:
  /// **'Симуляция сезона…'**
  String get seasonSimulating;

  /// No description provided for @cancelSimulation.
  ///
  /// In ru, this message translates to:
  /// **'Отменить'**
  String get cancelSimulation;

  /// No description provided for @cloudClearButton.
  ///
  /// In ru, this message translates to:
  /// **'Удалить настройки облака'**
  String get cloudClearButton;

  /// No description provided for @cloudCleared.
  ///
  /// In ru, this message translates to:
  /// **'Настройки облака удалены'**
  String get cloudCleared;

  /// No description provided for @cloudInvalidUrl.
  ///
  /// In ru, this message translates to:
  /// **'Укажите адрес WebDAV, начинающийся с https://.'**
  String get cloudInvalidUrl;

  /// No description provided for @promisesTitle.
  ///
  /// In ru, this message translates to:
  /// **'Обещания прессы'**
  String get promisesTitle;

  /// No description provided for @mediaPressureTitle.
  ///
  /// In ru, this message translates to:
  /// **'Медиадавление'**
  String get mediaPressureTitle;

  /// No description provided for @inboxReadAll.
  ///
  /// In ru, this message translates to:
  /// **'Прочитать все'**
  String get inboxReadAll;

  /// No description provided for @inboxAction.
  ///
  /// In ru, this message translates to:
  /// **'Перейти'**
  String get inboxAction;

  /// No description provided for @onboardingPage1Title.
  ///
  /// In ru, this message translates to:
  /// **'Выберите клуб'**
  String get onboardingPage1Title;

  /// No description provided for @onboardingPage1Body.
  ///
  /// In ru, this message translates to:
  /// **'В новой игре выберите страну, лигу и клуб. Совет директоров сразу поставит цель на сезон.'**
  String get onboardingPage1Body;

  /// No description provided for @onboardingPage2Title.
  ///
  /// In ru, this message translates to:
  /// **'Состав и тактика'**
  String get onboardingPage2Title;

  /// No description provided for @onboardingPage2Body.
  ///
  /// In ru, this message translates to:
  /// **'В хабе откройте клуб, чтобы изучить состав, выбрать схему, роли и указания игрокам.'**
  String get onboardingPage2Body;

  /// No description provided for @onboardingPage3Title.
  ///
  /// In ru, this message translates to:
  /// **'День матча'**
  String get onboardingPage3Title;

  /// No description provided for @onboardingPage3Body.
  ///
  /// In ru, this message translates to:
  /// **'Перед матчем доступны пресс-конференция, установка и разбор соперника. В live-матче можно менять тактику и делать замены.'**
  String get onboardingPage3Body;

  /// No description provided for @onboardingPage4Title.
  ///
  /// In ru, this message translates to:
  /// **'Финансы и трансферы'**
  String get onboardingPage4Title;

  /// No description provided for @onboardingPage4Body.
  ///
  /// In ru, this message translates to:
  /// **'Следите за зарплатной ведомостью, бюджетом и спонсорами. Рассрочки и селл-он помогают в сделках, но учитывайте будущие платежи.'**
  String get onboardingPage4Body;

  /// No description provided for @onboardingPage5Title.
  ///
  /// In ru, this message translates to:
  /// **'Сохранение и прогресс'**
  String get onboardingPage5Title;

  /// No description provided for @onboardingPage5Body.
  ///
  /// In ru, this message translates to:
  /// **'Игра автоматически сохраняется после каждого дня. Ручные слоты и облачная копия доступны в разделе сохранений.'**
  String get onboardingPage5Body;

  /// No description provided for @helpGlossaryBody.
  ///
  /// In ru, this message translates to:
  /// **'Сыгранность — сыгранность пары игроков влияет на точность пасов и взаимопонимание. Мораль и форма влияют на игру и развитие. Доверие совета растёт от результатов и падает при провале цели. Давление СМИ усиливается после резких заявлений и неудач. Обещания прессы имеют срок и последствия. Рассрочка — оплата трансфера частями в будущих сезонах. Селл-он — процент бывшему клубу с будущей продажи. Скаутинг — миссии по поиску игроков. Аренда — временный переход с долей зарплаты.'**
  String get helpGlossaryBody;

  /// No description provided for @aboutBody.
  ///
  /// In ru, this message translates to:
  /// **'Coach Career — футбольный менеджер для Android. Данные игроков основаны на открытом датасете FC 26 (CC BY 4.0), календарь — openfootball/football.json (CC0). Проект не связан с Electronic Arts, EA Sports FC, SoFIFA и клубами; эмблемы и названия используются в информационных целях.'**
  String get aboutBody;

  /// No description provided for @helpSearchHint.
  ///
  /// In ru, this message translates to:
  /// **'Поиск по глоссарию'**
  String get helpSearchHint;

  /// No description provided for @aboutDatasetLabel.
  ///
  /// In ru, this message translates to:
  /// **'Датасет'**
  String get aboutDatasetLabel;

  /// No description provided for @aboutLicensesButton.
  ///
  /// In ru, this message translates to:
  /// **'Лицензии open source'**
  String get aboutLicensesButton;

  /// No description provided for @forcedUpdateTitle.
  ///
  /// In ru, this message translates to:
  /// **'Требуется обновление'**
  String get forcedUpdateTitle;

  /// No description provided for @forcedUpdateBody.
  ///
  /// In ru, this message translates to:
  /// **'Эта версия приложения больше не поддерживается. Установите обновление, чтобы продолжить игру.'**
  String get forcedUpdateBody;

  /// No description provided for @openSettings.
  ///
  /// In ru, this message translates to:
  /// **'Открыть настройки обновления'**
  String get openSettings;

  /// No description provided for @financeInsufficientFunds.
  ///
  /// In ru, this message translates to:
  /// **'Не хватает средств'**
  String get financeInsufficientFunds;

  /// No description provided for @ledgerInfrastructure.
  ///
  /// In ru, this message translates to:
  /// **'Инфраструктура'**
  String get ledgerInfrastructure;

  /// No description provided for @ledgerScouting.
  ///
  /// In ru, this message translates to:
  /// **'Скаутинг'**
  String get ledgerScouting;

  /// No description provided for @ledgerSponsor.
  ///
  /// In ru, this message translates to:
  /// **'Спонсоры'**
  String get ledgerSponsor;

  /// No description provided for @ledgerOperations.
  ///
  /// In ru, this message translates to:
  /// **'Содержание клуба'**
  String get ledgerOperations;

  /// No description provided for @tacticsUnsavedTitle.
  ///
  /// In ru, this message translates to:
  /// **'Выйти из тактики без сохранения?'**
  String get tacticsUnsavedTitle;

  /// No description provided for @tacticsUnsavedBody.
  ///
  /// In ru, this message translates to:
  /// **'Изменения в тактике не сохранены. Они будут потеряны при выходе.'**
  String get tacticsUnsavedBody;

  /// No description provided for @tacticsUnsavedStay.
  ///
  /// In ru, this message translates to:
  /// **'Остаться'**
  String get tacticsUnsavedStay;

  /// No description provided for @tacticsUnsavedLeave.
  ///
  /// In ru, this message translates to:
  /// **'Выйти без сохранения'**
  String get tacticsUnsavedLeave;

  /// No description provided for @tacticsDeletePlanTitle.
  ///
  /// In ru, this message translates to:
  /// **'Удалить вариант «{name}»?'**
  String tacticsDeletePlanTitle(Object name);

  /// No description provided for @tacticsDeletePlanBody.
  ///
  /// In ru, this message translates to:
  /// **'Сохранённый вариант тактики будет удалён.'**
  String get tacticsDeletePlanBody;

  /// No description provided for @tacticsDeletePlanConfirm.
  ///
  /// In ru, this message translates to:
  /// **'Удалить'**
  String get tacticsDeletePlanConfirm;

  /// No description provided for @hubExitTitle.
  ///
  /// In ru, this message translates to:
  /// **'Выйти в главное меню?'**
  String get hubExitTitle;

  /// No description provided for @hubExitBody.
  ///
  /// In ru, this message translates to:
  /// **'Текущий прогресс сохранён в автосохранении. Вы можете продолжить карьеру позже.'**
  String get hubExitBody;

  /// No description provided for @hubExitConfirm.
  ///
  /// In ru, this message translates to:
  /// **'Выйти'**
  String get hubExitConfirm;

  /// No description provided for @promiseStatusActive.
  ///
  /// In ru, this message translates to:
  /// **'активно'**
  String get promiseStatusActive;

  /// No description provided for @promiseStatusFulfilled.
  ///
  /// In ru, this message translates to:
  /// **'выполнено'**
  String get promiseStatusFulfilled;

  /// No description provided for @promiseStatusBroken.
  ///
  /// In ru, this message translates to:
  /// **'провалено'**
  String get promiseStatusBroken;

  /// No description provided for @promiseUntil.
  ///
  /// In ru, this message translates to:
  /// **'до'**
  String get promiseUntil;

  /// No description provided for @mediaPressureNormal.
  ///
  /// In ru, this message translates to:
  /// **'низкое'**
  String get mediaPressureNormal;

  /// No description provided for @mediaPressureHigh.
  ///
  /// In ru, this message translates to:
  /// **'высокое'**
  String get mediaPressureHigh;

  /// No description provided for @inMatchRolesTitle.
  ///
  /// In ru, this message translates to:
  /// **'Роли игроков'**
  String get inMatchRolesTitle;

  /// No description provided for @inMatchInstructionsTitle.
  ///
  /// In ru, this message translates to:
  /// **'Указания игроку'**
  String get inMatchInstructionsTitle;

  /// No description provided for @skipCancel.
  ///
  /// In ru, this message translates to:
  /// **'Отменить пропуск'**
  String get skipCancel;

  /// No description provided for @matchReportSubstitutes.
  ///
  /// In ru, this message translates to:
  /// **'Вышедшие на замену'**
  String get matchReportSubstitutes;

  /// No description provided for @routinePassShort.
  ///
  /// In ru, this message translates to:
  /// **'короткий пас'**
  String get routinePassShort;

  /// No description provided for @routinePassLong.
  ///
  /// In ru, this message translates to:
  /// **'длинную передачу'**
  String get routinePassLong;

  /// No description provided for @routineClear.
  ///
  /// In ru, this message translates to:
  /// **'выносит мяч'**
  String get routineClear;

  /// No description provided for @routineMisplaced.
  ///
  /// In ru, this message translates to:
  /// **'неточная передача'**
  String get routineMisplaced;

  /// No description provided for @ui_1275.
  ///
  /// In ru, this message translates to:
  /// **'Поле'**
  String get ui_1275;

  /// No description provided for @ui_1276.
  ///
  /// In ru, this message translates to:
  /// **'АТАКА →'**
  String get ui_1276;

  /// No description provided for @hubPressBefore.
  ///
  /// In ru, this message translates to:
  /// **'Пресс-конференция перед матчем'**
  String get hubPressBefore;

  /// No description provided for @hubPressAfter.
  ///
  /// In ru, this message translates to:
  /// **'Пресс-конференция после матча'**
  String get hubPressAfter;

  /// No description provided for @hubSimulateMatch.
  ///
  /// In ru, this message translates to:
  /// **'Симуляция матча'**
  String get hubSimulateMatch;

  /// No description provided for @matchAttendance.
  ///
  /// In ru, this message translates to:
  /// **'Посещаемость: {p0}'**
  String matchAttendance(String p0);

  /// No description provided for @sponsorBonus.
  ///
  /// In ru, this message translates to:
  /// **'Бонус: {p0} за место не ниже {p1}-го'**
  String sponsorBonus(String p0, String p1);

  /// No description provided for @newsSettingsSection.
  ///
  /// In ru, this message translates to:
  /// **'Новости'**
  String get newsSettingsSection;

  /// No description provided for @newsSettingsHint.
  ///
  /// In ru, this message translates to:
  /// **'Управляйте тем, что попадает в газету: слухи, громкие трансферы и матчи сильных клубов.'**
  String get newsSettingsHint;

  /// No description provided for @newsShowRumors.
  ///
  /// In ru, this message translates to:
  /// **'Показывать слухи'**
  String get newsShowRumors;

  /// No description provided for @newsTransferMinTitle.
  ///
  /// In ru, this message translates to:
  /// **'Трансферы от суммы'**
  String get newsTransferMinTitle;

  /// No description provided for @newsTransferMinAll.
  ///
  /// In ru, this message translates to:
  /// **'Все'**
  String get newsTransferMinAll;

  /// No description provided for @newsTransferMinFrom.
  ///
  /// In ru, this message translates to:
  /// **'от {p0}'**
  String newsTransferMinFrom(String p0);

  /// No description provided for @newsTransferMinHint.
  ///
  /// In ru, this message translates to:
  /// **'Трансферы и слухи ниже выбранной суммы не попадают в ленту. Ваши сделки и предложения видны всегда.'**
  String get newsTransferMinHint;

  /// No description provided for @newsStrongClubsTitle.
  ///
  /// In ru, this message translates to:
  /// **'Счёт матчей только сильных клубов'**
  String get newsStrongClubsTitle;

  /// No description provided for @newsStrongClubsHint.
  ///
  /// In ru, this message translates to:
  /// **'Матчевые отчёты и обзоры туров — только с участием сильных клубов и вашей команды.'**
  String get newsStrongClubsHint;

  /// No description provided for @newsSettingsOpenTooltip.
  ///
  /// In ru, this message translates to:
  /// **'Настройки новостей'**
  String get newsSettingsOpenTooltip;

  /// No description provided for @newsOpinionsTitle.
  ///
  /// In ru, this message translates to:
  /// **'Мнения экспертов'**
  String get newsOpinionsTitle;

  /// No description provided for @newsVerdictStrengthen.
  ///
  /// In ru, this message translates to:
  /// **'Усилит'**
  String get newsVerdictStrengthen;

  /// No description provided for @newsVerdictDoubt.
  ///
  /// In ru, this message translates to:
  /// **'Не усилит'**
  String get newsVerdictDoubt;

  /// No description provided for @newsVerdictNeed.
  ///
  /// In ru, this message translates to:
  /// **'Закроет проблему'**
  String get newsVerdictNeed;

  /// No description provided for @newsVerdictUnclear.
  ///
  /// In ru, this message translates to:
  /// **'Непонятный трансфер'**
  String get newsVerdictUnclear;

  /// No description provided for @ui_1277.
  ///
  /// In ru, this message translates to:
  /// **'Игрок не найден'**
  String get ui_1277;

  /// No description provided for @ui_1278.
  ///
  /// In ru, this message translates to:
  /// **'Сравнение игроков'**
  String get ui_1278;

  /// No description provided for @ui_1279.
  ///
  /// In ru, this message translates to:
  /// **'Разница: {p0}'**
  String ui_1279(String p0);

  /// No description provided for @ui_1280.
  ///
  /// In ru, this message translates to:
  /// **'Перевес: +{p0}'**
  String ui_1280(String p0);

  /// No description provided for @ui_1281.
  ///
  /// In ru, this message translates to:
  /// **'Почему {p0}'**
  String ui_1281(String p0);

  /// No description provided for @ui_1282.
  ///
  /// In ru, this message translates to:
  /// **'Риски и слабые места'**
  String get ui_1282;

  /// No description provided for @ui_1283.
  ///
  /// In ru, this message translates to:
  /// **'За {p0}'**
  String ui_1283(String p0);

  /// No description provided for @ui_1284.
  ///
  /// In ru, this message translates to:
  /// **'Ключевые качества на позиции'**
  String get ui_1284;

  /// No description provided for @ui_1285.
  ///
  /// In ru, this message translates to:
  /// **'Под текущую тактику'**
  String get ui_1285;

  /// No description provided for @ui_1286.
  ///
  /// In ru, this message translates to:
  /// **'Переобучение'**
  String get ui_1286;

  /// No description provided for @ui_1287.
  ///
  /// In ru, this message translates to:
  /// **'Сравнить'**
  String get ui_1287;

  /// No description provided for @ui_1288.
  ///
  /// In ru, this message translates to:
  /// **'Переквалификация'**
  String get ui_1288;

  /// No description provided for @ui_1289.
  ///
  /// In ru, this message translates to:
  /// **'Переобучение отменено.'**
  String get ui_1289;

  /// No description provided for @ui_1290.
  ///
  /// In ru, this message translates to:
  /// **'Переквалификация: {p0}'**
  String ui_1290(String p0);

  /// No description provided for @ui_1291.
  ///
  /// In ru, this message translates to:
  /// **'{p0} · рейтинг {p1} · позиции: {p2}'**
  String ui_1291(String p0, String p1, String p2);

  /// No description provided for @ui_1292.
  ///
  /// In ru, this message translates to:
  /// **'Идёт переобучение на позицию {p0}'**
  String ui_1292(String p0);

  /// No description provided for @ui_1293.
  ///
  /// In ru, this message translates to:
  /// **'Остался 1 день из {p0}.'**
  String ui_1293(String p0);

  /// No description provided for @ui_1294.
  ///
  /// In ru, this message translates to:
  /// **'Осталось {p0} дн. из {p1}.'**
  String ui_1294(String p0, String p1);

  /// No description provided for @ui_1295.
  ///
  /// In ru, this message translates to:
  /// **'Отменить переобучение'**
  String get ui_1295;

  /// No description provided for @ui_1296.
  ///
  /// In ru, this message translates to:
  /// **'Выберите новую позицию'**
  String get ui_1296;

  /// No description provided for @ui_1297.
  ///
  /// In ru, this message translates to:
  /// **'Начать переобучение'**
  String get ui_1297;

  /// No description provided for @ui_1298.
  ///
  /// In ru, this message translates to:
  /// **'Позиция {p0}: {p1}'**
  String ui_1298(String p0, String p1);

  /// No description provided for @ui_1299.
  ///
  /// In ru, this message translates to:
  /// **'{p0} дн.'**
  String ui_1299(String p0);

  /// No description provided for @ui_1300.
  ///
  /// In ru, this message translates to:
  /// **'Сейчас: {p0}'**
  String ui_1300(String p0);

  /// No description provided for @ui_1301.
  ///
  /// In ru, this message translates to:
  /// **'На новой: {p0}'**
  String ui_1301(String p0);

  /// No description provided for @ui_1302.
  ///
  /// In ru, this message translates to:
  /// **'Рейтинг: {p0} → {p1} ({p2})'**
  String ui_1302(String p0, String p1, String p2);

  /// No description provided for @ui_1303.
  ///
  /// In ru, this message translates to:
  /// **'Сильные качества для позиции'**
  String get ui_1303;

  /// No description provided for @ui_1304.
  ///
  /// In ru, this message translates to:
  /// **'Чего не хватает'**
  String get ui_1304;

  /// No description provided for @ui_1305.
  ///
  /// In ru, this message translates to:
  /// **'Тактический контекст'**
  String get ui_1305;

  /// No description provided for @ui_1306.
  ///
  /// In ru, this message translates to:
  /// **'Что будет по завершении'**
  String get ui_1306;

  /// No description provided for @ui_1307.
  ///
  /// In ru, this message translates to:
  /// **'Игрок освоит позицию {p0}. Ожидаемый рейтинг: {p1} ({p2}). Пригодность позиции сейчас: {p3}%.'**
  String ui_1307(String p0, String p1, String p2, String p3);

  /// No description provided for @ui_1308.
  ///
  /// In ru, this message translates to:
  /// **'Обучение идёт с учётом возраста, целеустремлённости и уровня тренировочной базы. Прогресс можно отслеживать в списке состава тактики.'**
  String get ui_1308;

  /// No description provided for @ui_1309.
  ///
  /// In ru, this message translates to:
  /// **'На этой позиции нет игрока для сравнения.'**
  String get ui_1309;

  /// No description provided for @ui_1310.
  ///
  /// In ru, this message translates to:
  /// **'На скамейке нет игрока для сравнения.'**
  String get ui_1310;

  /// No description provided for @ui_1311.
  ///
  /// In ru, this message translates to:
  /// **'Сравнение: {p0}. Выберите второго игрока на поле, скамейке или в резерве.'**
  String ui_1311(String p0);

  /// No description provided for @ui_1312.
  ///
  /// In ru, this message translates to:
  /// **'Выберите другого игрока для сравнения.'**
  String get ui_1312;

  /// No description provided for @ui_1313.
  ///
  /// In ru, this message translates to:
  /// **'Переобучение: {p0} · {p1} дн.'**
  String ui_1313(String p0, String p1);

  /// No description provided for @ui_1314.
  ///
  /// In ru, this message translates to:
  /// **'Сравнение: {p0} — выберите второго игрока'**
  String ui_1314(String p0);

  /// No description provided for @ui_1315.
  ///
  /// In ru, this message translates to:
  /// **'Обучить'**
  String get ui_1315;

  /// No description provided for @ui_1316.
  ///
  /// In ru, this message translates to:
  /// **'Составы'**
  String get ui_1316;

  /// No description provided for @ui_1317.
  ///
  /// In ru, this message translates to:
  /// **'Сохранить состав'**
  String get ui_1317;

  /// No description provided for @ui_1318.
  ///
  /// In ru, this message translates to:
  /// **'Состав сохранён.'**
  String get ui_1318;

  /// No description provided for @ui_1319.
  ///
  /// In ru, this message translates to:
  /// **'Усталость перед матчем'**
  String get ui_1319;

  /// No description provided for @ui_1320.
  ///
  /// In ru, this message translates to:
  /// **'Совет: сделайте ротацию или планируйте ранние замены.'**
  String get ui_1320;

  /// No description provided for @ui_1321.
  ///
  /// In ru, this message translates to:
  /// **'Нельзя начать матч: исправьте состав.'**
  String get ui_1321;

  /// No description provided for @ui_1322.
  ///
  /// In ru, this message translates to:
  /// **'Исправить состав'**
  String get ui_1322;

  /// No description provided for @ui_1323.
  ///
  /// In ru, this message translates to:
  /// **'Травма: игрок не может продолжать — сделайте замену вручную.'**
  String get ui_1323;

  /// No description provided for @ui_1324.
  ///
  /// In ru, this message translates to:
  /// **'Фильтры рынка'**
  String get ui_1324;

  /// No description provided for @ui_1325.
  ///
  /// In ru, this message translates to:
  /// **'Любой диапазон'**
  String get ui_1325;

  /// No description provided for @ui_1326.
  ///
  /// In ru, this message translates to:
  /// **'Сбросить'**
  String get ui_1326;

  /// No description provided for @ui_1327.
  ///
  /// In ru, this message translates to:
  /// **'Пришли'**
  String get ui_1327;

  /// No description provided for @ui_1328.
  ///
  /// In ru, this message translates to:
  /// **'Ушли'**
  String get ui_1328;

  /// No description provided for @ui_1329.
  ///
  /// In ru, this message translates to:
  /// **'Летнее окно'**
  String get ui_1329;

  /// No description provided for @ui_1330.
  ///
  /// In ru, this message translates to:
  /// **'Зимнее окно'**
  String get ui_1330;

  /// No description provided for @ui_1331.
  ///
  /// In ru, this message translates to:
  /// **'Вне окна'**
  String get ui_1331;

  /// No description provided for @ui_1332.
  ///
  /// In ru, this message translates to:
  /// **'Фильтры'**
  String get ui_1332;

  /// No description provided for @ui_1333.
  ///
  /// In ru, this message translates to:
  /// **'до {p0}'**
  String ui_1333(String p0);

  /// No description provided for @teamTalkReactionsTitle.
  ///
  /// In ru, this message translates to:
  /// **'РЕАКЦИЯ КОМАНДЫ'**
  String get teamTalkReactionsTitle;

  /// No description provided for @teamTalkEffectsTitle.
  ///
  /// In ru, this message translates to:
  /// **'ЧТО ИЗМЕНИЛОСЬ'**
  String get teamTalkEffectsTitle;

  /// No description provided for @teamTalkPreparationTitle.
  ///
  /// In ru, this message translates to:
  /// **'НАСТРОЙ КОМАНДЫ'**
  String get teamTalkPreparationTitle;

  /// No description provided for @pressConsequencesTitle.
  ///
  /// In ru, this message translates to:
  /// **'ПОСЛЕДСТВИЯ'**
  String get pressConsequencesTitle;

  /// No description provided for @pressHeadlinesTitle.
  ///
  /// In ru, this message translates to:
  /// **'ВЕРОЯТНЫЕ ЗАГОЛОВКИ'**
  String get pressHeadlinesTitle;

  /// No description provided for @pressPromisesTitle.
  ///
  /// In ru, this message translates to:
  /// **'АКТИВНЫЕ ОБЕЩАНИЯ'**
  String get pressPromisesTitle;

  /// No description provided for @clubEventChoiceTitle.
  ///
  /// In ru, this message translates to:
  /// **'ВАШЕ РЕШЕНИЕ'**
  String get clubEventChoiceTitle;

  /// No description provided for @inboxCategoryBoard.
  ///
  /// In ru, this message translates to:
  /// **'Совет'**
  String get inboxCategoryBoard;

  /// No description provided for @inboxCategoryTransfer.
  ///
  /// In ru, this message translates to:
  /// **'Трансферы'**
  String get inboxCategoryTransfer;

  /// No description provided for @inboxCategoryMedia.
  ///
  /// In ru, this message translates to:
  /// **'Пресса'**
  String get inboxCategoryMedia;

  /// No description provided for @newsThreadTitle.
  ///
  /// In ru, this message translates to:
  /// **'ПРОДОЛЖЕНИЕ СЮЖЕТА'**
  String get newsThreadTitle;

  /// No description provided for @hubPressPreButton.
  ///
  /// In ru, this message translates to:
  /// **'Пресса до'**
  String get hubPressPreButton;

  /// No description provided for @hubPressPostButton.
  ///
  /// In ru, this message translates to:
  /// **'Пресса после'**
  String get hubPressPostButton;

  /// No description provided for @hubSimulateHint.
  ///
  /// In ru, this message translates to:
  /// **'Быстрая симуляция пропустит установку и прессу.'**
  String get hubSimulateHint;

  /// No description provided for @hubPostPressPending.
  ///
  /// In ru, this message translates to:
  /// **'Пресса после прошлого матча ожидает ответа'**
  String get hubPostPressPending;

  /// No description provided for @financeForecastBreakdown.
  ///
  /// In ru, this message translates to:
  /// **'Доходы в месяц: ТВ {p0}, коммерция {p1}, матчдэй {p2}, спонсор {p3}. Зарплаты: {p4}. Итог: {p5}{p6}/мес.'**
  String financeForecastBreakdown(
    Object p0,
    Object p1,
    Object p2,
    Object p3,
    Object p4,
    Object p5,
    Object p6,
  );

  /// No description provided for @financeForecastBalance.
  ///
  /// In ru, this message translates to:
  /// **'Баланс сейчас: {p0} → прогноз через 3 месяца: {p1}.'**
  String financeForecastBalance(Object p0, Object p1);

  /// No description provided for @financeForecastWarning.
  ///
  /// In ru, this message translates to:
  /// **'Совет: {p0}'**
  String financeForecastWarning(Object p0);

  /// No description provided for @transferNegotiate.
  ///
  /// In ru, this message translates to:
  /// **'Торговаться'**
  String get transferNegotiate;

  /// No description provided for @transferCounterTitle.
  ///
  /// In ru, this message translates to:
  /// **'Встречное предложение · {p0}'**
  String transferCounterTitle(String p0);

  /// No description provided for @transferCounterSubmit.
  ///
  /// In ru, this message translates to:
  /// **'Отправить встречное'**
  String get transferCounterSubmit;

  /// No description provided for @transferCounterInvalidAmount.
  ///
  /// In ru, this message translates to:
  /// **'Введите корректную сумму.'**
  String get transferCounterInvalidAmount;

  /// No description provided for @transferCounterInvalidShare.
  ///
  /// In ru, this message translates to:
  /// **'Доля зарплаты должна быть от 20% до 100%.'**
  String get transferCounterInvalidShare;

  /// No description provided for @matchViewSection.
  ///
  /// In ru, this message translates to:
  /// **'Вид матча'**
  String get matchViewSection;

  /// No description provided for @replayUnavailable.
  ///
  /// In ru, this message translates to:
  /// **'Повтор недоступен'**
  String get replayUnavailable;

  /// No description provided for @matchViewHint.
  ///
  /// In ru, this message translates to:
  /// **'Вид поля и камера. Матч всегда идёт в 2.5D: камера, зум и качество эффектов.'**
  String get matchViewHint;

  /// No description provided for @matchCameraTitle.
  ///
  /// In ru, this message translates to:
  /// **'Камера в 3D'**
  String get matchCameraTitle;

  /// No description provided for @matchCameraAuto.
  ///
  /// In ru, this message translates to:
  /// **'Авто'**
  String get matchCameraAuto;

  /// No description provided for @matchCameraFollow.
  ///
  /// In ru, this message translates to:
  /// **'За мячом'**
  String get matchCameraFollow;

  /// No description provided for @matchCameraWide.
  ///
  /// In ru, this message translates to:
  /// **'Весь матч'**
  String get matchCameraWide;

  /// No description provided for @matchCameraHint.
  ///
  /// In ru, this message translates to:
  /// **'Авто — весь матч на широком экране и приближение на телефоне.'**
  String get matchCameraHint;

  /// No description provided for @matchReduceMotionTitle.
  ///
  /// In ru, this message translates to:
  /// **'Меньше движения камеры'**
  String get matchReduceMotionTitle;

  /// No description provided for @matchReduceMotionHint.
  ///
  /// In ru, this message translates to:
  /// **'Отключает тряску камеры и резкие режиссёрские переключения ракурсов.'**
  String get matchReduceMotionHint;

  /// No description provided for @matchZoomTitle.
  ///
  /// In ru, this message translates to:
  /// **'Приближение 3D'**
  String get matchZoomTitle;

  /// No description provided for @matchZoomHint.
  ///
  /// In ru, this message translates to:
  /// **'Крупнее игроки в 3D-матче. Камеру также можно приблизить щипком двумя пальцами и кнопками на поле.'**
  String get matchZoomHint;

  /// No description provided for @matchZoomIn.
  ///
  /// In ru, this message translates to:
  /// **'Приблизить'**
  String get matchZoomIn;

  /// No description provided for @matchZoomOut.
  ///
  /// In ru, this message translates to:
  /// **'Отдалить'**
  String get matchZoomOut;

  /// No description provided for @matchZoomReset.
  ///
  /// In ru, this message translates to:
  /// **'Сбросить приближение'**
  String get matchZoomReset;

  /// No description provided for @matchFullscreenEnter.
  ///
  /// In ru, this message translates to:
  /// **'Во весь экран'**
  String get matchFullscreenEnter;

  /// No description provided for @matchFullscreenExit.
  ///
  /// In ru, this message translates to:
  /// **'Выйти из полноэкранного режима'**
  String get matchFullscreenExit;

  /// No description provided for @matchAssistantIndicator.
  ///
  /// In ru, this message translates to:
  /// **'Помощник: {p0}'**
  String matchAssistantIndicator(String p0);

  /// No description provided for @matchAssistantUnread.
  ///
  /// In ru, this message translates to:
  /// **'Есть сообщение помощника'**
  String get matchAssistantUnread;

  /// No description provided for @matchCameraBehindGoal.
  ///
  /// In ru, this message translates to:
  /// **'За воротами'**
  String get matchCameraBehindGoal;

  /// No description provided for @matchCameraTactical.
  ///
  /// In ru, this message translates to:
  /// **'Тактическая 2.5D'**
  String get matchCameraTactical;

  /// No description provided for @matchEffectsTitle.
  ///
  /// In ru, this message translates to:
  /// **'Эффекты'**
  String get matchEffectsTitle;

  /// No description provided for @matchEffectsHint.
  ///
  /// In ru, this message translates to:
  /// **'Авто подстраивает частицы и толпу под FPS. Высокие — максимум деталей, низкие — для слабых устройств.'**
  String get matchEffectsHint;

  /// No description provided for @matchEffectsAuto.
  ///
  /// In ru, this message translates to:
  /// **'Авто'**
  String get matchEffectsAuto;

  /// No description provided for @matchEffectsHigh.
  ///
  /// In ru, this message translates to:
  /// **'Высокие'**
  String get matchEffectsHigh;

  /// No description provided for @matchEffectsLow.
  ///
  /// In ru, this message translates to:
  /// **'Низкие'**
  String get matchEffectsLow;

  /// No description provided for @matchAutoReplayTitle.
  ///
  /// In ru, this message translates to:
  /// **'Автоповтор голов'**
  String get matchAutoReplayTitle;

  /// No description provided for @matchAutoReplayHint.
  ///
  /// In ru, this message translates to:
  /// **'После гола автоматически показывать короткий повтор эпизода. Повтор можно закрыть в любой момент.'**
  String get matchAutoReplayHint;

  /// No description provided for @matchReplayCamera.
  ///
  /// In ru, this message translates to:
  /// **'Камера повтора'**
  String get matchReplayCamera;

  /// No description provided for @matchMiniReplay.
  ///
  /// In ru, this message translates to:
  /// **'Повтор эпизода'**
  String get matchMiniReplay;

  /// No description provided for @matchMiniReplayClose.
  ///
  /// In ru, this message translates to:
  /// **'Закрыть повтор'**
  String get matchMiniReplayClose;

  /// No description provided for @matchTacticalToggle.
  ///
  /// In ru, this message translates to:
  /// **'Тактические подсказки'**
  String get matchTacticalToggle;

  /// No description provided for @matchPenaltyShootout.
  ///
  /// In ru, this message translates to:
  /// **'Серия пенальти'**
  String get matchPenaltyShootout;

  /// No description provided for @playerModeShort.
  ///
  /// In ru, this message translates to:
  /// **'Игрок'**
  String get playerModeShort;

  /// No description provided for @playerModeSelectTitle.
  ///
  /// In ru, this message translates to:
  /// **'Выберите режим карьеры'**
  String get playerModeSelectTitle;

  /// No description provided for @playerModeSelectSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Можно начать карьеру главного тренера или создать собственного футболиста.'**
  String get playerModeSelectSubtitle;

  /// No description provided for @playerModeCoachTitle.
  ///
  /// In ru, this message translates to:
  /// **'Карьера тренера'**
  String get playerModeCoachTitle;

  /// No description provided for @playerModeCoachBody.
  ///
  /// In ru, this message translates to:
  /// **'Выберите страну, лигу и клуб, руководите составом, тактикой и трансферами.'**
  String get playerModeCoachBody;

  /// No description provided for @playerModePlayerTitle.
  ///
  /// In ru, this message translates to:
  /// **'Карьера игрока'**
  String get playerModePlayerTitle;

  /// No description provided for @playerModePlayerBody.
  ///
  /// In ru, this message translates to:
  /// **'Создайте футболиста, получите слабый клуб лиги и играйте матчи в 2.5D.'**
  String get playerModePlayerBody;

  /// No description provided for @playerCreateTitle.
  ///
  /// In ru, this message translates to:
  /// **'Создание игрока'**
  String get playerCreateTitle;

  /// No description provided for @playerCreateSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Задайте данные футболиста. Случайный слабый клуб выбранной лиги будет назначен на следующем шаге.'**
  String get playerCreateSubtitle;

  /// No description provided for @playerCreateName.
  ///
  /// In ru, this message translates to:
  /// **'Имя и фамилия'**
  String get playerCreateName;

  /// No description provided for @playerCreateNationality.
  ///
  /// In ru, this message translates to:
  /// **'Национальность'**
  String get playerCreateNationality;

  /// No description provided for @playerCreateAge.
  ///
  /// In ru, this message translates to:
  /// **'Возраст'**
  String get playerCreateAge;

  /// No description provided for @playerCreatePosition.
  ///
  /// In ru, this message translates to:
  /// **'Позиция'**
  String get playerCreatePosition;

  /// No description provided for @playerCreateHeight.
  ///
  /// In ru, this message translates to:
  /// **'Рост, см'**
  String get playerCreateHeight;

  /// No description provided for @playerCreateWeight.
  ///
  /// In ru, this message translates to:
  /// **'Вес, кг'**
  String get playerCreateWeight;

  /// No description provided for @playerCreateFoot.
  ///
  /// In ru, this message translates to:
  /// **'Рабочая нога'**
  String get playerCreateFoot;

  /// No description provided for @playerCreateArchetype.
  ///
  /// In ru, this message translates to:
  /// **'Архетип'**
  String get playerCreateArchetype;

  /// No description provided for @playerCreateNumber.
  ///
  /// In ru, this message translates to:
  /// **'Желаемый номер (необязательно)'**
  String get playerCreateNumber;

  /// No description provided for @playerCreateNext.
  ///
  /// In ru, this message translates to:
  /// **'Далее'**
  String get playerCreateNext;

  /// No description provided for @playerCreateBack.
  ///
  /// In ru, this message translates to:
  /// **'Назад'**
  String get playerCreateBack;

  /// No description provided for @playerCreateInvalidName.
  ///
  /// In ru, this message translates to:
  /// **'Введите имя длиной от 2 до 24 символов'**
  String get playerCreateInvalidName;

  /// No description provided for @playerCreateInvalidAge.
  ///
  /// In ru, this message translates to:
  /// **'Возраст должен быть от 16 до 21 года'**
  String get playerCreateInvalidAge;

  /// No description provided for @playerCreateInvalidHeight.
  ///
  /// In ru, this message translates to:
  /// **'Рост должен быть от 155 до 205 см'**
  String get playerCreateInvalidHeight;

  /// No description provided for @playerCreateInvalidWeight.
  ///
  /// In ru, this message translates to:
  /// **'Вес должен быть от 45 до 110 кг'**
  String get playerCreateInvalidWeight;

  /// No description provided for @playerCreateInvalidPosition.
  ///
  /// In ru, this message translates to:
  /// **'Выберите полевую позицию'**
  String get playerCreateInvalidPosition;

  /// No description provided for @playerCreateInvalidFoot.
  ///
  /// In ru, this message translates to:
  /// **'Выберите рабочую ногу'**
  String get playerCreateInvalidFoot;

  /// No description provided for @playerCreateInvalidArchetype.
  ///
  /// In ru, this message translates to:
  /// **'Выберите архетип'**
  String get playerCreateInvalidArchetype;

  /// No description provided for @playerFootRight.
  ///
  /// In ru, this message translates to:
  /// **'Правая'**
  String get playerFootRight;

  /// No description provided for @playerFootLeft.
  ///
  /// In ru, this message translates to:
  /// **'Левая'**
  String get playerFootLeft;

  /// No description provided for @playerFootBoth.
  ///
  /// In ru, this message translates to:
  /// **'Обе'**
  String get playerFootBoth;

  /// No description provided for @playerArchetypeFinisher.
  ///
  /// In ru, this message translates to:
  /// **'Нападающий-завершитель'**
  String get playerArchetypeFinisher;

  /// No description provided for @playerArchetypePlaymaker.
  ///
  /// In ru, this message translates to:
  /// **'Плеймейкер'**
  String get playerArchetypePlaymaker;

  /// No description provided for @playerArchetypeWinger.
  ///
  /// In ru, this message translates to:
  /// **'Вингер'**
  String get playerArchetypeWinger;

  /// No description provided for @playerArchetypeDestroyer.
  ///
  /// In ru, this message translates to:
  /// **'Разрушитель'**
  String get playerArchetypeDestroyer;

  /// No description provided for @playerArchetypeUniversal.
  ///
  /// In ru, this message translates to:
  /// **'Универсал'**
  String get playerArchetypeUniversal;

  /// No description provided for @playerClubConfirmTitle.
  ///
  /// In ru, this message translates to:
  /// **'Ваш клуб'**
  String get playerClubConfirmTitle;

  /// No description provided for @playerClubConfirmSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Клуб выбран случайно из слабейших команд лиги по сиду карьеры.'**
  String get playerClubConfirmSubtitle;

  /// No description provided for @playerClubConfirmClub.
  ///
  /// In ru, this message translates to:
  /// **'Клуб'**
  String get playerClubConfirmClub;

  /// No description provided for @playerClubConfirmLeague.
  ///
  /// In ru, this message translates to:
  /// **'Лига'**
  String get playerClubConfirmLeague;

  /// No description provided for @playerClubConfirmPosition.
  ///
  /// In ru, this message translates to:
  /// **'Позиция'**
  String get playerClubConfirmPosition;

  /// No description provided for @playerClubConfirmNumber.
  ///
  /// In ru, this message translates to:
  /// **'Номер'**
  String get playerClubConfirmNumber;

  /// No description provided for @playerClubConfirmOverall.
  ///
  /// In ru, this message translates to:
  /// **'Стартовый overall'**
  String get playerClubConfirmOverall;

  /// No description provided for @playerClubConfirmContract.
  ///
  /// In ru, this message translates to:
  /// **'Контракт до'**
  String get playerClubConfirmContract;

  /// No description provided for @playerClubConfirmStart.
  ///
  /// In ru, this message translates to:
  /// **'Начать карьеру игрока'**
  String get playerClubConfirmStart;

  /// No description provided for @playerClubConfirmRegenerateHint.
  ///
  /// In ru, this message translates to:
  /// **'Повторный вход в лигу даст другой случайный клуб.'**
  String get playerClubConfirmRegenerateHint;

  /// No description provided for @playerHubNextMatch.
  ///
  /// In ru, this message translates to:
  /// **'Ближайший матч'**
  String get playerHubNextMatch;

  /// No description provided for @playerHubNoNextMatch.
  ///
  /// In ru, this message translates to:
  /// **'Матчей больше нет'**
  String get playerHubNoNextMatch;

  /// No description provided for @playerHubCoachDecision.
  ///
  /// In ru, this message translates to:
  /// **'Решение тренера'**
  String get playerHubCoachDecision;

  /// No description provided for @playerHubDecisionStarter.
  ///
  /// In ru, this message translates to:
  /// **'В стартовом составе'**
  String get playerHubDecisionStarter;

  /// No description provided for @playerHubDecisionBench.
  ///
  /// In ru, this message translates to:
  /// **'На скамейке'**
  String get playerHubDecisionBench;

  /// No description provided for @playerHubDecisionOut.
  ///
  /// In ru, this message translates to:
  /// **'Вне заявки'**
  String get playerHubDecisionOut;

  /// No description provided for @playerHubLastMatch.
  ///
  /// In ru, this message translates to:
  /// **'Последний матч'**
  String get playerHubLastMatch;

  /// No description provided for @playerHubNoLastMatch.
  ///
  /// In ru, this message translates to:
  /// **'Матчей ещё не было'**
  String get playerHubNoLastMatch;

  /// No description provided for @playerHubSeasonStats.
  ///
  /// In ru, this message translates to:
  /// **'Статистика сезона'**
  String get playerHubSeasonStats;

  /// No description provided for @playerHubProfile.
  ///
  /// In ru, this message translates to:
  /// **'Профиль'**
  String get playerHubProfile;

  /// No description provided for @playerHubTeam.
  ///
  /// In ru, this message translates to:
  /// **'Команда'**
  String get playerHubTeam;

  /// No description provided for @playerHubCalendar.
  ///
  /// In ru, this message translates to:
  /// **'Турниры'**
  String get playerHubCalendar;

  /// No description provided for @playerHubNews.
  ///
  /// In ru, this message translates to:
  /// **'Новости'**
  String get playerHubNews;

  /// No description provided for @playerHubPlay.
  ///
  /// In ru, this message translates to:
  /// **'Играть'**
  String get playerHubPlay;

  /// No description provided for @playerHubSimulate.
  ///
  /// In ru, this message translates to:
  /// **'Симулировать'**
  String get playerHubSimulate;

  /// No description provided for @playerHubPress.
  ///
  /// In ru, this message translates to:
  /// **'Дать интервью'**
  String get playerHubPress;

  /// No description provided for @playerHubEndSeason.
  ///
  /// In ru, this message translates to:
  /// **'Завершить сезон'**
  String get playerHubEndSeason;

  /// No description provided for @playerHubStartNextSeason.
  ///
  /// In ru, this message translates to:
  /// **'Следующий сезон'**
  String get playerHubStartNextSeason;

  /// No description provided for @playerHubNoDecision.
  ///
  /// In ru, this message translates to:
  /// **'Тренер ещё не определил состав'**
  String get playerHubNoDecision;

  /// No description provided for @playerProfileTitle.
  ///
  /// In ru, this message translates to:
  /// **'Профиль игрока'**
  String get playerProfileTitle;

  /// No description provided for @playerProfileBio.
  ///
  /// In ru, this message translates to:
  /// **'Биография'**
  String get playerProfileBio;

  /// No description provided for @playerProfileAttributes.
  ///
  /// In ru, this message translates to:
  /// **'Атрибуты'**
  String get playerProfileAttributes;

  /// No description provided for @playerProfileStats.
  ///
  /// In ru, this message translates to:
  /// **'Статистика'**
  String get playerProfileStats;

  /// No description provided for @playerProfileContract.
  ///
  /// In ru, this message translates to:
  /// **'Контракт и стоимость'**
  String get playerProfileContract;

  /// No description provided for @playerProfileAge.
  ///
  /// In ru, this message translates to:
  /// **'Возраст'**
  String get playerProfileAge;

  /// No description provided for @playerProfileHeight.
  ///
  /// In ru, this message translates to:
  /// **'Рост'**
  String get playerProfileHeight;

  /// No description provided for @playerProfileWeight.
  ///
  /// In ru, this message translates to:
  /// **'Вес'**
  String get playerProfileWeight;

  /// No description provided for @playerProfileFoot.
  ///
  /// In ru, this message translates to:
  /// **'Рабочая нога'**
  String get playerProfileFoot;

  /// No description provided for @playerProfileBirth.
  ///
  /// In ru, this message translates to:
  /// **'Дата рождения'**
  String get playerProfileBirth;

  /// No description provided for @playerProfileNationality.
  ///
  /// In ru, this message translates to:
  /// **'Национальность'**
  String get playerProfileNationality;

  /// No description provided for @playerProfileClub.
  ///
  /// In ru, this message translates to:
  /// **'Клуб'**
  String get playerProfileClub;

  /// No description provided for @playerProfileNumber.
  ///
  /// In ru, this message translates to:
  /// **'Номер'**
  String get playerProfileNumber;

  /// No description provided for @playerProfileOverall.
  ///
  /// In ru, this message translates to:
  /// **'Overall'**
  String get playerProfileOverall;

  /// No description provided for @playerProfilePotential.
  ///
  /// In ru, this message translates to:
  /// **'Потенциал'**
  String get playerProfilePotential;

  /// No description provided for @playerProfileMarketValue.
  ///
  /// In ru, this message translates to:
  /// **'Рыночная стоимость'**
  String get playerProfileMarketValue;

  /// No description provided for @playerProfileContractUntil.
  ///
  /// In ru, this message translates to:
  /// **'Контракт до'**
  String get playerProfileContractUntil;

  /// No description provided for @playerProfileWage.
  ///
  /// In ru, this message translates to:
  /// **'Зарплата'**
  String get playerProfileWage;

  /// No description provided for @playerProfileTrust.
  ///
  /// In ru, this message translates to:
  /// **'Доверие тренера'**
  String get playerProfileTrust;

  /// No description provided for @playerProfileFans.
  ///
  /// In ru, this message translates to:
  /// **'Болельщики'**
  String get playerProfileFans;

  /// No description provided for @playerProfileMedia.
  ///
  /// In ru, this message translates to:
  /// **'Медиа'**
  String get playerProfileMedia;

  /// No description provided for @playerProfileAppearances.
  ///
  /// In ru, this message translates to:
  /// **'Матчи'**
  String get playerProfileAppearances;

  /// No description provided for @playerProfileGoals.
  ///
  /// In ru, this message translates to:
  /// **'Голы'**
  String get playerProfileGoals;

  /// No description provided for @playerProfileAssists.
  ///
  /// In ru, this message translates to:
  /// **'Ассисты'**
  String get playerProfileAssists;

  /// No description provided for @playerProfileMinutes.
  ///
  /// In ru, this message translates to:
  /// **'Минуты'**
  String get playerProfileMinutes;

  /// No description provided for @playerProfileAverageRating.
  ///
  /// In ru, this message translates to:
  /// **'Средняя оценка'**
  String get playerProfileAverageRating;

  /// No description provided for @playerProfileAchievements.
  ///
  /// In ru, this message translates to:
  /// **'Достижения'**
  String get playerProfileAchievements;

  /// No description provided for @playerProfileMatchHistory.
  ///
  /// In ru, this message translates to:
  /// **'История матчей'**
  String get playerProfileMatchHistory;

  /// No description provided for @playerProfileNoHistory.
  ///
  /// In ru, this message translates to:
  /// **'Истории пока нет'**
  String get playerProfileNoHistory;

  /// No description provided for @playerProfileAgent.
  ///
  /// In ru, this message translates to:
  /// **'Агент'**
  String get playerProfileAgent;

  /// No description provided for @playerTeamTitle.
  ///
  /// In ru, this message translates to:
  /// **'Команда'**
  String get playerTeamTitle;

  /// No description provided for @playerTeamSquad.
  ///
  /// In ru, this message translates to:
  /// **'Состав'**
  String get playerTeamSquad;

  /// No description provided for @playerTeamTable.
  ///
  /// In ru, this message translates to:
  /// **'Таблица'**
  String get playerTeamTable;

  /// No description provided for @playerTrainingTitle.
  ///
  /// In ru, this message translates to:
  /// **'Тренировки'**
  String get playerTrainingTitle;

  /// No description provided for @playerTrainingFocus.
  ///
  /// In ru, this message translates to:
  /// **'Индивидуальный фокус'**
  String get playerTrainingFocus;

  /// No description provided for @playerTrainingBalanced.
  ///
  /// In ru, this message translates to:
  /// **'Сбалансированный'**
  String get playerTrainingBalanced;

  /// No description provided for @playerTrainingFinishing.
  ///
  /// In ru, this message translates to:
  /// **'Завершение'**
  String get playerTrainingFinishing;

  /// No description provided for @playerTrainingPassing.
  ///
  /// In ru, this message translates to:
  /// **'Пас и видение'**
  String get playerTrainingPassing;

  /// No description provided for @playerTrainingDribbling.
  ///
  /// In ru, this message translates to:
  /// **'Дриблинг'**
  String get playerTrainingDribbling;

  /// No description provided for @playerTrainingPhysical.
  ///
  /// In ru, this message translates to:
  /// **'Физика'**
  String get playerTrainingPhysical;

  /// No description provided for @playerTrainingTactical.
  ///
  /// In ru, this message translates to:
  /// **'Тактика и позиционирование'**
  String get playerTrainingTactical;

  /// No description provided for @playerTrainingSaved.
  ///
  /// In ru, this message translates to:
  /// **'Фокус тренировок сохранён'**
  String get playerTrainingSaved;

  /// No description provided for @playerPressTitle.
  ///
  /// In ru, this message translates to:
  /// **'Пресс-конференция'**
  String get playerPressTitle;

  /// No description provided for @playerPressGiveInterview.
  ///
  /// In ru, this message translates to:
  /// **'Дать интервью'**
  String get playerPressGiveInterview;

  /// No description provided for @playerPressSkip.
  ///
  /// In ru, this message translates to:
  /// **'Пропустить'**
  String get playerPressSkip;

  /// No description provided for @playerPressFinish.
  ///
  /// In ru, this message translates to:
  /// **'Готово'**
  String get playerPressFinish;

  /// No description provided for @playerPressQuestionCount.
  ///
  /// In ru, this message translates to:
  /// **'Вопрос {current} из {total}'**
  String playerPressQuestionCount(Object current, Object total);

  /// No description provided for @playerPressJournalist.
  ///
  /// In ru, this message translates to:
  /// **'{outlet}'**
  String playerPressJournalist(Object outlet);

  /// No description provided for @playerPressOutcomeTitle.
  ///
  /// In ru, this message translates to:
  /// **'Итог интервью'**
  String get playerPressOutcomeTitle;

  /// No description provided for @playerPressHeadline.
  ///
  /// In ru, this message translates to:
  /// **'Заголовок'**
  String get playerPressHeadline;

  /// No description provided for @playerPressTrustDelta.
  ///
  /// In ru, this message translates to:
  /// **'Доверие тренера: {delta}'**
  String playerPressTrustDelta(Object delta);

  /// No description provided for @playerPressFansDelta.
  ///
  /// In ru, this message translates to:
  /// **'Болельщики: {delta}'**
  String playerPressFansDelta(Object delta);

  /// No description provided for @playerPressMediaDelta.
  ///
  /// In ru, this message translates to:
  /// **'Медиа: {delta}'**
  String playerPressMediaDelta(Object delta);

  /// No description provided for @playerPressMoraleDelta.
  ///
  /// In ru, this message translates to:
  /// **'Мораль: {delta}'**
  String playerPressMoraleDelta(Object delta);

  /// No description provided for @playerPressSkipped.
  ///
  /// In ru, this message translates to:
  /// **'Вы отказались от интервью'**
  String get playerPressSkipped;

  /// No description provided for @playerPressNoQuestions.
  ///
  /// In ru, this message translates to:
  /// **'Вопросов нет'**
  String get playerPressNoQuestions;

  /// No description provided for @playerPressOfferTitle.
  ///
  /// In ru, this message translates to:
  /// **'Пресса ждёт вас'**
  String get playerPressOfferTitle;

  /// No description provided for @playerPressOfferBody.
  ///
  /// In ru, this message translates to:
  /// **'Дайте интервью после матча или пропустите его.'**
  String get playerPressOfferBody;

  /// No description provided for @playerPressRecorded.
  ///
  /// In ru, this message translates to:
  /// **'Интервью записано'**
  String get playerPressRecorded;

  /// No description provided for @playerMatchPlay.
  ///
  /// In ru, this message translates to:
  /// **'Играть'**
  String get playerMatchPlay;

  /// No description provided for @playerMatchSimulate.
  ///
  /// In ru, this message translates to:
  /// **'Симулировать'**
  String get playerMatchSimulate;

  /// No description provided for @playerMatchControlPass.
  ///
  /// In ru, this message translates to:
  /// **'Пас'**
  String get playerMatchControlPass;

  /// No description provided for @playerMatchControlShoot.
  ///
  /// In ru, this message translates to:
  /// **'Удар'**
  String get playerMatchControlShoot;

  /// No description provided for @playerMatchControlTackle.
  ///
  /// In ru, this message translates to:
  /// **'Отбор'**
  String get playerMatchControlTackle;

  /// No description provided for @playerMatchControlCall.
  ///
  /// In ru, this message translates to:
  /// **'Попросить пас'**
  String get playerMatchControlCall;

  /// No description provided for @playerMatchSubbedOff.
  ///
  /// In ru, this message translates to:
  /// **'Тренер заменил вас'**
  String get playerMatchSubbedOff;

  /// No description provided for @playerMatchRedCard.
  ///
  /// In ru, this message translates to:
  /// **'Вы удалены с поля'**
  String get playerMatchRedCard;

  /// No description provided for @playerMatchInjured.
  ///
  /// In ru, this message translates to:
  /// **'Вы получили травму'**
  String get playerMatchInjured;

  /// No description provided for @playerMatchFinish.
  ///
  /// In ru, this message translates to:
  /// **'Доиграть матч'**
  String get playerMatchFinish;

  /// No description provided for @playerMatchWatch.
  ///
  /// In ru, this message translates to:
  /// **'Смотреть без управления'**
  String get playerMatchWatch;

  /// No description provided for @playerMatchBenchWaiting.
  ///
  /// In ru, this message translates to:
  /// **'Ожидание выхода на поле…'**
  String get playerMatchBenchWaiting;

  /// No description provided for @playerMatchSkipToEntry.
  ///
  /// In ru, this message translates to:
  /// **'Ускорить до выхода'**
  String get playerMatchSkipToEntry;

  /// No description provided for @playerMatchBenchNotUsed.
  ///
  /// In ru, this message translates to:
  /// **'Вы не вышли на поле в этом матче'**
  String get playerMatchBenchNotUsed;

  /// No description provided for @playerMatchOnPitch.
  ///
  /// In ru, this message translates to:
  /// **'Вы на поле'**
  String get playerMatchOnPitch;

  /// No description provided for @playerMatchOutOfSquad.
  ///
  /// In ru, this message translates to:
  /// **'Игрок вне заявки — матч будет симулирован'**
  String get playerMatchOutOfSquad;

  /// No description provided for @playerMatchSpectator.
  ///
  /// In ru, this message translates to:
  /// **'Вы вне заявки — смотрите матч без управления'**
  String get playerMatchSpectator;

  /// No description provided for @playerMatchSeasonOver.
  ///
  /// In ru, this message translates to:
  /// **'Сезон завершён'**
  String get playerMatchSeasonOver;

  /// No description provided for @playerMatchCareerEnded.
  ///
  /// In ru, this message translates to:
  /// **'Карьера завершена'**
  String get playerMatchCareerEnded;

  /// No description provided for @playerContractTitle.
  ///
  /// In ru, this message translates to:
  /// **'Контракт и агент'**
  String get playerContractTitle;

  /// No description provided for @playerContractRenew.
  ///
  /// In ru, this message translates to:
  /// **'Продлить контракт'**
  String get playerContractRenew;

  /// No description provided for @playerContractRequestTransfer.
  ///
  /// In ru, this message translates to:
  /// **'Запросить трансфер'**
  String get playerContractRequestTransfer;

  /// No description provided for @playerContractOffers.
  ///
  /// In ru, this message translates to:
  /// **'Предложения'**
  String get playerContractOffers;

  /// No description provided for @playerContractNoOffers.
  ///
  /// In ru, this message translates to:
  /// **'Предложений пока нет'**
  String get playerContractNoOffers;

  /// No description provided for @playerContractAccept.
  ///
  /// In ru, this message translates to:
  /// **'Принять'**
  String get playerContractAccept;

  /// No description provided for @playerContractDecline.
  ///
  /// In ru, this message translates to:
  /// **'Отклонить'**
  String get playerContractDecline;

  /// No description provided for @playerContractAccepted.
  ///
  /// In ru, this message translates to:
  /// **'Предложение принято'**
  String get playerContractAccepted;

  /// No description provided for @playerContractDeclined.
  ///
  /// In ru, this message translates to:
  /// **'Предложение отклонено'**
  String get playerContractDeclined;

  /// No description provided for @playerContractTransferRequested.
  ///
  /// In ru, this message translates to:
  /// **'Вы запросили трансфер'**
  String get playerContractTransferRequested;

  /// No description provided for @playerContractFreeAgent.
  ///
  /// In ru, this message translates to:
  /// **'Вы свободный агент'**
  String get playerContractFreeAgent;

  /// No description provided for @playerContractWait.
  ///
  /// In ru, this message translates to:
  /// **'Ждать предложения'**
  String get playerContractWait;

  /// No description provided for @playerCareerEnd.
  ///
  /// In ru, this message translates to:
  /// **'Завершить карьеру'**
  String get playerCareerEnd;

  /// No description provided for @playerCareerEndConfirm.
  ///
  /// In ru, this message translates to:
  /// **'Завершить карьеру игрока?'**
  String get playerCareerEndConfirm;

  /// No description provided for @playerCareerEnded.
  ///
  /// In ru, this message translates to:
  /// **'Карьера завершена'**
  String get playerCareerEnded;

  /// No description provided for @playerCareerEndReasonRetired.
  ///
  /// In ru, this message translates to:
  /// **'Вы решили завершить карьеру'**
  String get playerCareerEndReasonRetired;

  /// No description provided for @playerCareerAgeOffer.
  ///
  /// In ru, this message translates to:
  /// **'Вам 38 лет. Можно завершить карьеру или продолжить.'**
  String get playerCareerAgeOffer;

  /// No description provided for @playerCareerSummary.
  ///
  /// In ru, this message translates to:
  /// **'Итоги карьеры'**
  String get playerCareerSummary;

  /// No description provided for @playerCareerBestSeason.
  ///
  /// In ru, this message translates to:
  /// **'Лучший сезон'**
  String get playerCareerBestSeason;

  /// No description provided for @playerCareerTrophies.
  ///
  /// In ru, this message translates to:
  /// **'Трофеи'**
  String get playerCareerTrophies;

  /// No description provided for @playerCareerClubs.
  ///
  /// In ru, this message translates to:
  /// **'Клубы'**
  String get playerCareerClubs;

  /// No description provided for @playerHubAutoAdvance.
  ///
  /// In ru, this message translates to:
  /// **'Идёт автопрогон до следующего матча…'**
  String get playerHubAutoAdvance;

  /// No description provided for @playerHubForm.
  ///
  /// In ru, this message translates to:
  /// **'Форма'**
  String get playerHubForm;

  /// No description provided for @playerHubBackToMenu.
  ///
  /// In ru, this message translates to:
  /// **'В главное меню'**
  String get playerHubBackToMenu;

  /// No description provided for @playerMatchHome.
  ///
  /// In ru, this message translates to:
  /// **'Домашний матч'**
  String get playerMatchHome;

  /// No description provided for @playerMatchAway.
  ///
  /// In ru, this message translates to:
  /// **'Гостевой матч'**
  String get playerMatchAway;

  /// No description provided for @playerMatchStamina.
  ///
  /// In ru, this message translates to:
  /// **'Выносливость / фитнес'**
  String get playerMatchStamina;

  /// No description provided for @playerMatchMorale.
  ///
  /// In ru, this message translates to:
  /// **'Мораль'**
  String get playerMatchMorale;

  /// No description provided for @liveBroadcast.
  ///
  /// In ru, this message translates to:
  /// **'ПРЯМОЙ ЭФИР'**
  String get liveBroadcast;

  /// No description provided for @loadingStageSquads.
  ///
  /// In ru, this message translates to:
  /// **'Составы'**
  String get loadingStageSquads;

  /// No description provided for @loadingStageCalendar.
  ///
  /// In ru, this message translates to:
  /// **'Календарь'**
  String get loadingStageCalendar;

  /// No description provided for @loadingStageLeagues.
  ///
  /// In ru, this message translates to:
  /// **'Лиги'**
  String get loadingStageLeagues;

  /// No description provided for @uiSoundToggle.
  ///
  /// In ru, this message translates to:
  /// **'Звук интерфейса'**
  String get uiSoundToggle;

  /// No description provided for @hapticsToggle.
  ///
  /// In ru, this message translates to:
  /// **'Вибрация'**
  String get hapticsToggle;

  /// No description provided for @uiFeedbackSection.
  ///
  /// In ru, this message translates to:
  /// **'Отклик интерфейса'**
  String get uiFeedbackSection;

  /// No description provided for @hubMatchdayMode.
  ///
  /// In ru, this message translates to:
  /// **'ДЕНЬ МАТЧА'**
  String get hubMatchdayMode;

  /// No description provided for @hubUrgentBadge.
  ///
  /// In ru, this message translates to:
  /// **'СРОЧНО'**
  String get hubUrgentBadge;

  /// No description provided for @matchBestPlayer.
  ///
  /// In ru, this message translates to:
  /// **'Лучший игрок матча'**
  String get matchBestPlayer;

  /// No description provided for @teamTalkCharge.
  ///
  /// In ru, this message translates to:
  /// **'Заряд команды'**
  String get teamTalkCharge;

  /// No description provided for @transferStageInterest.
  ///
  /// In ru, this message translates to:
  /// **'Интерес'**
  String get transferStageInterest;

  /// No description provided for @transferStageOffer.
  ///
  /// In ru, this message translates to:
  /// **'Предложение'**
  String get transferStageOffer;

  /// No description provided for @transferStageBargain.
  ///
  /// In ru, this message translates to:
  /// **'Торг'**
  String get transferStageBargain;

  /// No description provided for @transferStageMedical.
  ///
  /// In ru, this message translates to:
  /// **'Медосмотр'**
  String get transferStageMedical;

  /// No description provided for @transferStageSign.
  ///
  /// In ru, this message translates to:
  /// **'Подписание'**
  String get transferStageSign;

  /// No description provided for @transferDealCloseness.
  ///
  /// In ru, this message translates to:
  /// **'Близость к соглашению'**
  String get transferDealCloseness;

  /// No description provided for @boardAgendaTitle.
  ///
  /// In ru, this message translates to:
  /// **'Повестка заседания'**
  String get boardAgendaTitle;

  /// No description provided for @seasonCeremonyTitle.
  ///
  /// In ru, this message translates to:
  /// **'Церемония сезона'**
  String get seasonCeremonyTitle;

  /// No description provided for @seasonCeremonySubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Итоги сезона и награды'**
  String get seasonCeremonySubtitle;

  /// No description provided for @trainingWeekBoard.
  ///
  /// In ru, this message translates to:
  /// **'Недельная доска'**
  String get trainingWeekBoard;

  /// No description provided for @transferDeadlineTitle.
  ///
  /// In ru, this message translates to:
  /// **'ДЕДЛАЙН-ДЕНЬ'**
  String get transferDeadlineTitle;

  /// No description provided for @transferDeadlineDays.
  ///
  /// In ru, this message translates to:
  /// **'Дней до закрытия окна'**
  String get transferDeadlineDays;

  /// No description provided for @academyStageU18.
  ///
  /// In ru, this message translates to:
  /// **'Академия U18'**
  String get academyStageU18;

  /// No description provided for @academyStageU21.
  ///
  /// In ru, this message translates to:
  /// **'Резерв U21'**
  String get academyStageU21;

  /// No description provided for @academyStageFirst.
  ///
  /// In ru, this message translates to:
  /// **'Основная команда'**
  String get academyStageFirst;

  /// No description provided for @boardLetterTitle.
  ///
  /// In ru, this message translates to:
  /// **'Письмо совета'**
  String get boardLetterTitle;

  /// No description provided for @boardLetterSignature.
  ///
  /// In ru, this message translates to:
  /// **'С уважением, совет директоров'**
  String get boardLetterSignature;

  /// No description provided for @ceremonyMoments.
  ///
  /// In ru, this message translates to:
  /// **'Лучшие моменты сезона'**
  String get ceremonyMoments;

  /// No description provided for @pressLiveBadge.
  ///
  /// In ru, this message translates to:
  /// **'LIVE'**
  String get pressLiveBadge;

  /// No description provided for @pressSummaryBadge.
  ///
  /// In ru, this message translates to:
  /// **'ИТОГИ'**
  String get pressSummaryBadge;

  /// No description provided for @pressStageTitle.
  ///
  /// In ru, this message translates to:
  /// **'ПРЕСС-ЦЕНТР'**
  String get pressStageTitle;

  /// No description provided for @pressIntensityLabel.
  ///
  /// In ru, this message translates to:
  /// **'Накал'**
  String get pressIntensityLabel;

  /// No description provided for @pressOutletNew.
  ///
  /// In ru, this message translates to:
  /// **'новое издание'**
  String get pressOutletNew;

  /// No description provided for @pressYourAnswer.
  ///
  /// In ru, this message translates to:
  /// **'ВАШ ОТВЕТ'**
  String get pressYourAnswer;

  /// No description provided for @pressReactionTitle.
  ///
  /// In ru, this message translates to:
  /// **'РЕАКЦИЯ ЗАЛА'**
  String get pressReactionTitle;

  /// No description provided for @pressFollowUpBadge.
  ///
  /// In ru, this message translates to:
  /// **'ЖУРНАЛИСТ ПЕРЕБИВАЕТ'**
  String get pressFollowUpBadge;

  /// No description provided for @pressFollowUpHint.
  ///
  /// In ru, this message translates to:
  /// **'Журналист готов задать уточняющий вопрос.'**
  String get pressFollowUpHint;

  /// No description provided for @pressPreviewPromise.
  ///
  /// In ru, this message translates to:
  /// **'Обещание: {p0}'**
  String pressPreviewPromise(String p0);

  /// No description provided for @pressPreviewCancelPromise.
  ///
  /// In ru, this message translates to:
  /// **'Снятие обещания'**
  String get pressPreviewCancelPromise;

  /// No description provided for @pressPreviewMoraleUp.
  ///
  /// In ru, this message translates to:
  /// **'Мораль команды ↑'**
  String get pressPreviewMoraleUp;

  /// No description provided for @pressPreviewMoraleDown.
  ///
  /// In ru, this message translates to:
  /// **'Мораль команды ↓'**
  String get pressPreviewMoraleDown;

  /// No description provided for @pressPreviewPlayerMoraleUp.
  ///
  /// In ru, this message translates to:
  /// **'Настроение игрока ↑'**
  String get pressPreviewPlayerMoraleUp;

  /// No description provided for @pressPreviewPlayerMoraleDown.
  ///
  /// In ru, this message translates to:
  /// **'Настроение игрока ↓'**
  String get pressPreviewPlayerMoraleDown;

  /// No description provided for @pressPreviewPressureUp.
  ///
  /// In ru, this message translates to:
  /// **'Давление СМИ ↑'**
  String get pressPreviewPressureUp;

  /// No description provided for @pressPreviewPressureDown.
  ///
  /// In ru, this message translates to:
  /// **'Давление СМИ ↓'**
  String get pressPreviewPressureDown;

  /// No description provided for @pressPreviewFollowUp.
  ///
  /// In ru, this message translates to:
  /// **'Возможен уточняющий вопрос'**
  String get pressPreviewFollowUp;

  /// No description provided for @pressPreviewNeutral.
  ///
  /// In ru, this message translates to:
  /// **'Без резких последствий'**
  String get pressPreviewNeutral;

  /// No description provided for @pressSummaryKicker.
  ///
  /// In ru, this message translates to:
  /// **'ПРЕСС-ЦЕНТР · ИТОГИ ЭФИРА'**
  String get pressSummaryKicker;

  /// No description provided for @pressFrontPage.
  ///
  /// In ru, this message translates to:
  /// **'ПЕРВАЯ ПОЛОСА'**
  String get pressFrontPage;

  /// No description provided for @pressAnswerHint.
  ///
  /// In ru, this message translates to:
  /// **'Выберите тон ответа'**
  String get pressAnswerHint;

  /// No description provided for @pressSummaryPressure.
  ///
  /// In ru, this message translates to:
  /// **'Медиадавление: {p0}%'**
  String pressSummaryPressure(String p0);

  /// No description provided for @playerProfileOverallSeasonDelta.
  ///
  /// In ru, this message translates to:
  /// **'Рейтинг за сезон'**
  String get playerProfileOverallSeasonDelta;

  /// No description provided for @playerProfilePotentialSeasonDelta.
  ///
  /// In ru, this message translates to:
  /// **'Потенциал за сезон'**
  String get playerProfilePotentialSeasonDelta;

  /// No description provided for @playerProfileValueSeasonDelta.
  ///
  /// In ru, this message translates to:
  /// **'Стоимость за сезон'**
  String get playerProfileValueSeasonDelta;

  /// No description provided for @transferWindowRecapTitle.
  ///
  /// In ru, this message translates to:
  /// **'Итоги трансферного окна'**
  String get transferWindowRecapTitle;

  /// No description provided for @transferWindowRecapTop.
  ///
  /// In ru, this message translates to:
  /// **'Топ-15 трансферов по цене'**
  String get transferWindowRecapTop;

  /// No description provided for @transferWindowRecapSummer.
  ///
  /// In ru, this message translates to:
  /// **'Летнее окно'**
  String get transferWindowRecapSummer;

  /// No description provided for @transferWindowRecapWinter.
  ///
  /// In ru, this message translates to:
  /// **'Зимнее окно'**
  String get transferWindowRecapWinter;

  /// No description provided for @transferWindowRecapEmpty.
  ///
  /// In ru, this message translates to:
  /// **'В этом окне не было завершённых трансферов.'**
  String get transferWindowRecapEmpty;

  /// No description provided for @transferWindowRecapLoan.
  ///
  /// In ru, this message translates to:
  /// **'Аренда'**
  String get transferWindowRecapLoan;

  /// No description provided for @ui_1334.
  ///
  /// In ru, this message translates to:
  /// **'Личность: {p0}'**
  String ui_1334(String p0);

  /// No description provided for @ui_1335.
  ///
  /// In ru, this message translates to:
  /// **'Капитан'**
  String get ui_1335;

  /// No description provided for @ui_1336.
  ///
  /// In ru, this message translates to:
  /// **'Цель сезона: {p0}'**
  String ui_1336(String p0);

  /// No description provided for @ui_1337.
  ///
  /// In ru, this message translates to:
  /// **'Друзья: {p0}'**
  String ui_1337(String p0);

  /// No description provided for @ui_1338.
  ///
  /// In ru, this message translates to:
  /// **'Конфликты: {p0}'**
  String ui_1338(String p0);

  /// No description provided for @journalTitle.
  ///
  /// In ru, this message translates to:
  /// **'Дневник'**
  String get journalTitle;

  /// No description provided for @journalScreenTitle.
  ///
  /// In ru, this message translates to:
  /// **'Дневник карьеры'**
  String get journalScreenTitle;

  /// No description provided for @journalEmpty.
  ///
  /// In ru, this message translates to:
  /// **'Дневник пока пуст: сыграйте матчи и примите решения.'**
  String get journalEmpty;

  /// No description provided for @hubStoryCardTitle.
  ///
  /// In ru, this message translates to:
  /// **'Сюжеты карьеры'**
  String get hubStoryCardTitle;

  /// No description provided for @journalSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'{p0} · {p1} событий'**
  String journalSubtitle(String p0, String p1);

  /// No description provided for @journalSeason.
  ///
  /// In ru, this message translates to:
  /// **'Сезон {p0}'**
  String journalSeason(String p0);

  /// No description provided for @playerStoryChip.
  ///
  /// In ru, this message translates to:
  /// **'Сюжет: {p0}'**
  String playerStoryChip(String p0);

  /// No description provided for @cutsceneSkip.
  ///
  /// In ru, this message translates to:
  /// **'Пропустить'**
  String get cutsceneSkip;

  /// No description provided for @cutsceneContinue.
  ///
  /// In ru, this message translates to:
  /// **'Продолжить'**
  String get cutsceneContinue;

  /// No description provided for @cutscenePlayerFallback.
  ///
  /// In ru, this message translates to:
  /// **'Игрок'**
  String get cutscenePlayerFallback;

  /// No description provided for @cutsceneClubFallback.
  ///
  /// In ru, this message translates to:
  /// **'Клуб'**
  String get cutsceneClubFallback;

  /// No description provided for @cutsceneSigningTitle.
  ///
  /// In ru, this message translates to:
  /// **'Подписание новичка'**
  String get cutsceneSigningTitle;

  /// No description provided for @cutsceneSigningKicker.
  ///
  /// In ru, this message translates to:
  /// **'Трансфер'**
  String get cutsceneSigningKicker;

  /// No description provided for @cutsceneTrophyTitle.
  ///
  /// In ru, this message translates to:
  /// **'Трофей'**
  String get cutsceneTrophyTitle;

  /// No description provided for @cutsceneChampions.
  ///
  /// In ru, this message translates to:
  /// **'Чемпионы!'**
  String get cutsceneChampions;

  /// No description provided for @cutsceneAwardsTitle.
  ///
  /// In ru, this message translates to:
  /// **'Награды сезона'**
  String get cutsceneAwardsTitle;

  /// No description provided for @cutsceneAwardPlayer.
  ///
  /// In ru, this message translates to:
  /// **'Игрок сезона'**
  String get cutsceneAwardPlayer;

  /// No description provided for @cutsceneAwardScorer.
  ///
  /// In ru, this message translates to:
  /// **'Лучший бомбардир'**
  String get cutsceneAwardScorer;

  /// No description provided for @cutsceneAwardYoung.
  ///
  /// In ru, this message translates to:
  /// **'Молодой игрок'**
  String get cutsceneAwardYoung;

  /// No description provided for @cutsceneAwardsPride.
  ///
  /// In ru, this message translates to:
  /// **'Гордость клуба'**
  String get cutsceneAwardsPride;

  /// No description provided for @cutsceneBoardTitle.
  ///
  /// In ru, this message translates to:
  /// **'Совет директоров'**
  String get cutsceneBoardTitle;

  /// No description provided for @cutsceneBoardUltimatum.
  ///
  /// In ru, this message translates to:
  /// **'Ультиматум'**
  String get cutsceneBoardUltimatum;

  /// No description provided for @cutsceneBoardDemand.
  ///
  /// In ru, this message translates to:
  /// **'Совет требует результата в ближайших матчах.'**
  String get cutsceneBoardDemand;

  /// No description provided for @cutsceneBoardTime.
  ///
  /// In ru, this message translates to:
  /// **'Время на исправление'**
  String get cutsceneBoardTime;

  /// No description provided for @cutsceneSeasonTitle.
  ///
  /// In ru, this message translates to:
  /// **'Старт сезона'**
  String get cutsceneSeasonTitle;

  /// No description provided for @cutsceneDerbyTitle.
  ///
  /// In ru, this message translates to:
  /// **'Дерби'**
  String get cutsceneDerbyTitle;

  /// No description provided for @cutsceneMatchdayTitle.
  ///
  /// In ru, this message translates to:
  /// **'Матч дня'**
  String get cutsceneMatchdayTitle;

  /// No description provided for @cutsceneOpponentFallback.
  ///
  /// In ru, this message translates to:
  /// **'соперник'**
  String get cutsceneOpponentFallback;

  /// No description provided for @cutsceneKickoffTime.
  ///
  /// In ru, this message translates to:
  /// **'Игра начинается'**
  String get cutsceneKickoffTime;

  /// No description provided for @cutsceneComebackTitle.
  ///
  /// In ru, this message translates to:
  /// **'Возвращение'**
  String get cutsceneComebackTitle;

  /// No description provided for @cutsceneFarewellTitle.
  ///
  /// In ru, this message translates to:
  /// **'Прощание'**
  String get cutsceneFarewellTitle;

  /// No description provided for @cutsceneFarewellKicker.
  ///
  /// In ru, this message translates to:
  /// **'Последний матч'**
  String get cutsceneFarewellKicker;

  /// No description provided for @cutsceneFarewellThanks.
  ///
  /// In ru, this message translates to:
  /// **'Спасибо за всё!'**
  String get cutsceneFarewellThanks;

  /// No description provided for @cutsceneDebutTitle.
  ///
  /// In ru, this message translates to:
  /// **'Дебют'**
  String get cutsceneDebutTitle;

  /// No description provided for @cutsceneDebutSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Первый матч за основу'**
  String get cutsceneDebutSubtitle;

  /// No description provided for @cutsceneDeadlineTitle.
  ///
  /// In ru, this message translates to:
  /// **'Окно закрыто'**
  String get cutsceneDeadlineTitle;

  /// No description provided for @cutsceneDeadlineKicker.
  ///
  /// In ru, this message translates to:
  /// **'Дедлайн-день'**
  String get cutsceneDeadlineKicker;

  /// No description provided for @cutscenePlayerDebutTitle.
  ///
  /// In ru, this message translates to:
  /// **'Первый матч'**
  String get cutscenePlayerDebutTitle;

  /// No description provided for @cutscenePlayerDebutSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Начало пути'**
  String get cutscenePlayerDebutSubtitle;

  /// No description provided for @cutsceneFilmTitle.
  ///
  /// In ru, this message translates to:
  /// **'Фильм карьеры'**
  String get cutsceneFilmTitle;

  /// No description provided for @cutsceneFilmStart.
  ///
  /// In ru, this message translates to:
  /// **'История одного тренера'**
  String get cutsceneFilmStart;

  /// No description provided for @cutsceneCoachFallback.
  ///
  /// In ru, this message translates to:
  /// **'Тренер'**
  String get cutsceneCoachFallback;

  /// No description provided for @cutsceneTakeoverTitle.
  ///
  /// In ru, this message translates to:
  /// **'Смена владельца'**
  String get cutsceneTakeoverTitle;

  /// No description provided for @cutsceneTakeoverSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'У клуба новый владелец'**
  String get cutsceneTakeoverSubtitle;

  /// No description provided for @cutsceneStadiumTitle.
  ///
  /// In ru, this message translates to:
  /// **'Открытие стадиона'**
  String get cutsceneStadiumTitle;

  /// No description provided for @cutscenePromotionTitle.
  ///
  /// In ru, this message translates to:
  /// **'Повышение в классе'**
  String get cutscenePromotionTitle;

  /// No description provided for @cutsceneLeagueFallback.
  ///
  /// In ru, this message translates to:
  /// **'высший дивизион'**
  String get cutsceneLeagueFallback;

  /// No description provided for @cutsceneTifoTitle.
  ///
  /// In ru, this message translates to:
  /// **'Дерби'**
  String get cutsceneTifoTitle;

  /// No description provided for @cutsceneTifoLine.
  ///
  /// In ru, this message translates to:
  /// **'Трибуны в цветах клуба'**
  String get cutsceneTifoLine;

  /// No description provided for @cutsceneDefaultTitle.
  ///
  /// In ru, this message translates to:
  /// **'Событие'**
  String get cutsceneDefaultTitle;

  /// No description provided for @cutsceneDefaultKicker.
  ///
  /// In ru, this message translates to:
  /// **'Живой мир'**
  String get cutsceneDefaultKicker;

  /// No description provided for @cutsceneOverall.
  ///
  /// In ru, this message translates to:
  /// **'Рейтинг {p0}'**
  String cutsceneOverall(String p0);

  /// No description provided for @cutsceneSigningWelcome.
  ///
  /// In ru, this message translates to:
  /// **'Добро пожаловать в {p0}!'**
  String cutsceneSigningWelcome(String p0);

  /// No description provided for @cutsceneContractYears.
  ///
  /// In ru, this message translates to:
  /// **'Контракт: {p0} сез.'**
  String cutsceneContractYears(String p0);

  /// No description provided for @cutsceneTrophyThanks.
  ///
  /// In ru, this message translates to:
  /// **'Спасибо за сезон, {p0}!'**
  String cutsceneTrophyThanks(String p0);

  /// No description provided for @cutsceneAwardsSeason.
  ///
  /// In ru, this message translates to:
  /// **'Сезон {p0}'**
  String cutsceneAwardsSeason(String p0);

  /// No description provided for @cutsceneGoalsCount.
  ///
  /// In ru, this message translates to:
  /// **'мячей: {p0}'**
  String cutsceneGoalsCount(String p0);

  /// No description provided for @cutsceneBoardTrust.
  ///
  /// In ru, this message translates to:
  /// **'Доверие совета: {p0}%'**
  String cutsceneBoardTrust(String p0);

  /// No description provided for @cutsceneSeasonLabel.
  ///
  /// In ru, this message translates to:
  /// **'Сезон {p0}'**
  String cutsceneSeasonLabel(String p0);

  /// No description provided for @cutsceneObjective.
  ///
  /// In ru, this message translates to:
  /// **'Цель: {p0}'**
  String cutsceneObjective(String p0);

  /// No description provided for @cutsceneForward.
  ///
  /// In ru, this message translates to:
  /// **'Вперёд, {p0}!'**
  String cutsceneForward(String p0);

  /// No description provided for @cutsceneWeeksOut.
  ///
  /// In ru, this message translates to:
  /// **'Недель вне игры: {p0}'**
  String cutsceneWeeksOut(String p0);

  /// No description provided for @cutsceneComebackWelcome.
  ///
  /// In ru, this message translates to:
  /// **'С возвращением, {p0}!'**
  String cutsceneComebackWelcome(String p0);

  /// No description provided for @cutsceneFarewellLegend.
  ///
  /// In ru, this message translates to:
  /// **'{p0} — легенда клуба'**
  String cutsceneFarewellLegend(String p0);

  /// No description provided for @cutsceneAge.
  ///
  /// In ru, this message translates to:
  /// **'{p0} лет'**
  String cutsceneAge(String p0);

  /// No description provided for @cutsceneDeadlineDeals.
  ///
  /// In ru, this message translates to:
  /// **'Сделок за окно: {p0}'**
  String cutsceneDeadlineDeals(String p0);

  /// No description provided for @cutsceneFilmSeason.
  ///
  /// In ru, this message translates to:
  /// **'Сезон {p0}'**
  String cutsceneFilmSeason(String p0);

  /// No description provided for @cutsceneFilmFinal.
  ///
  /// In ru, this message translates to:
  /// **'Наследие: {p0}'**
  String cutsceneFilmFinal(String p0);

  /// No description provided for @cutsceneFilmTotals.
  ///
  /// In ru, this message translates to:
  /// **'Сезонов: {p0} · Трофеев: {p1}'**
  String cutsceneFilmTotals(String p0, String p1);

  /// No description provided for @cutsceneTakeoverInvest.
  ///
  /// In ru, this message translates to:
  /// **'Инвестиции: {p0}'**
  String cutsceneTakeoverInvest(String p0);

  /// No description provided for @cutsceneStadiumCapacity.
  ///
  /// In ru, this message translates to:
  /// **'Вместимость: {p0}'**
  String cutsceneStadiumCapacity(String p0);

  /// No description provided for @cutscenePromotionLine.
  ///
  /// In ru, this message translates to:
  /// **'Выход в {p0}!'**
  String cutscenePromotionLine(String p0);

  /// No description provided for @cutsceneTifoAgainst.
  ///
  /// In ru, this message translates to:
  /// **'Против: {p0}'**
  String cutsceneTifoAgainst(String p0);

  /// No description provided for @hubMomentPending.
  ///
  /// In ru, this message translates to:
  /// **'Кат-сцена ждёт просмотра'**
  String get hubMomentPending;

  /// No description provided for @cutsceneSettingsSection.
  ///
  /// In ru, this message translates to:
  /// **'Кат-сцены'**
  String get cutsceneSettingsSection;

  /// No description provided for @cutsceneSettingsHint.
  ///
  /// In ru, this message translates to:
  /// **'Сюжетные сцены между турами: подписания, титулы, награды, ультиматумы, прощания.'**
  String get cutsceneSettingsHint;

  /// No description provided for @cutsceneModeKey.
  ///
  /// In ru, this message translates to:
  /// **'Ключевые'**
  String get cutsceneModeKey;

  /// No description provided for @cutsceneModeAll.
  ///
  /// In ru, this message translates to:
  /// **'Все'**
  String get cutsceneModeAll;

  /// No description provided for @cutsceneModeOff.
  ///
  /// In ru, this message translates to:
  /// **'Выключить'**
  String get cutsceneModeOff;

  /// No description provided for @hubWorldFeedTitle.
  ///
  /// In ru, this message translates to:
  /// **'Мир в движении'**
  String get hubWorldFeedTitle;

  /// No description provided for @newspaperTitle.
  ///
  /// In ru, this message translates to:
  /// **'Газета сезона'**
  String get newspaperTitle;

  /// No description provided for @almanacTitle.
  ///
  /// In ru, this message translates to:
  /// **'Зал славы'**
  String get almanacTitle;

  /// No description provided for @almanacEmpty.
  ///
  /// In ru, this message translates to:
  /// **'Зал славы пока пуст. Завершите сезон или карьеру — и ваша эпоха появится здесь.'**
  String get almanacEmpty;

  /// No description provided for @almanacPoints.
  ///
  /// In ru, this message translates to:
  /// **'очков'**
  String get almanacPoints;

  /// No description provided for @almanacWatchFilm.
  ///
  /// In ru, this message translates to:
  /// **'Фильм'**
  String get almanacWatchFilm;

  /// No description provided for @startScenarioTitle.
  ///
  /// In ru, this message translates to:
  /// **'Сценарий мира'**
  String get startScenarioTitle;

  /// No description provided for @startDensityTitle.
  ///
  /// In ru, this message translates to:
  /// **'Плотность событий'**
  String get startDensityTitle;

  /// No description provided for @densityCalm.
  ///
  /// In ru, this message translates to:
  /// **'Спокойно'**
  String get densityCalm;

  /// No description provided for @densityStandard.
  ///
  /// In ru, this message translates to:
  /// **'Стандарт'**
  String get densityStandard;

  /// No description provided for @densityDramatic.
  ///
  /// In ru, this message translates to:
  /// **'Драматично'**
  String get densityDramatic;

  /// No description provided for @mainMenuChallengeTitle.
  ///
  /// In ru, this message translates to:
  /// **'Сценарий недели'**
  String get mainMenuChallengeTitle;

  /// No description provided for @mainMenuAlmanac.
  ///
  /// In ru, this message translates to:
  /// **'Зал славы'**
  String get mainMenuAlmanac;

  /// No description provided for @challengeScreenTitle.
  ///
  /// In ru, this message translates to:
  /// **'Сценарий недели'**
  String get challengeScreenTitle;

  /// No description provided for @challengeStartButton.
  ///
  /// In ru, this message translates to:
  /// **'Принять вызов'**
  String get challengeStartButton;

  /// No description provided for @cutsceneFilmChapter.
  ///
  /// In ru, this message translates to:
  /// **'Глава {p0}'**
  String cutsceneFilmChapter(String p0);

  /// No description provided for @almanacSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Эпох: {p0} · Трофеев: {p1}'**
  String almanacSubtitle(String p0, String p1);

  /// No description provided for @almanacRecord.
  ///
  /// In ru, this message translates to:
  /// **'Рекорд: {p0} — {p1} очков (ранг {p2})'**
  String almanacRecord(String p0, String p1, String p2);

  /// No description provided for @almanacSeasons.
  ///
  /// In ru, this message translates to:
  /// **'Сезонов: {p0}'**
  String almanacSeasons(String p0);

  /// No description provided for @almanacTrophies.
  ///
  /// In ru, this message translates to:
  /// **'Трофеев: {p0}'**
  String almanacTrophies(String p0);

  /// No description provided for @newspaperSeason.
  ///
  /// In ru, this message translates to:
  /// **'Сезон {p0}'**
  String newspaperSeason(String p0);

  /// No description provided for @mainMenuChallengeSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'{p0} · челлендж на 6 недель'**
  String mainMenuChallengeSubtitle(String p0);

  /// No description provided for @ui_1339.
  ///
  /// In ru, this message translates to:
  /// **'Сообщение {p0} из {p1}'**
  String ui_1339(String p0, String p1);

  /// No description provided for @ui_1340.
  ///
  /// In ru, this message translates to:
  /// **'Замены на ближайший матч'**
  String get ui_1340;

  /// No description provided for @ui_1341.
  ///
  /// In ru, this message translates to:
  /// **'Добавить'**
  String get ui_1341;

  /// No description provided for @ui_1342.
  ///
  /// In ru, this message translates to:
  /// **'Помощник сам выпустит игрока с замены в указанное время. Если игрок недоступен, выберет другого на ту же позицию.'**
  String get ui_1342;

  /// No description provided for @ui_1343.
  ///
  /// In ru, this message translates to:
  /// **'Замены не запланированы.'**
  String get ui_1343;

  /// No description provided for @ui_1344.
  ///
  /// In ru, this message translates to:
  /// **'Новая замена'**
  String get ui_1344;

  /// No description provided for @ui_1345.
  ///
  /// In ru, this message translates to:
  /// **'Изменить замену'**
  String get ui_1345;

  /// No description provided for @ui_1346.
  ///
  /// In ru, this message translates to:
  /// **'Минута замены'**
  String get ui_1346;

  /// No description provided for @ui_1347.
  ///
  /// In ru, this message translates to:
  /// **'Кого заменить'**
  String get ui_1347;

  /// No description provided for @ui_1348.
  ///
  /// In ru, this message translates to:
  /// **'Кто выйдет со скамейки'**
  String get ui_1348;

  /// No description provided for @ui_1349.
  ///
  /// In ru, this message translates to:
  /// **'Помощник выполнит замену автоматически, даже если вы не будете вмешиваться в матч.'**
  String get ui_1349;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['ru'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'ru':
      return AppLocalizationsRu();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
