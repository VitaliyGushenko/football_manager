// ignore_for_file: deprecated_member_use

// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Russian (`ru`).
class AppLocalizationsRu extends AppLocalizations {
  AppLocalizationsRu([String locale = 'ru']) : super(locale);

  @override
  String get appTitle => 'Coach Career';

  @override
  String get loadingSeason => 'Загрузка данных сезона 2025/26…';

  @override
  String get loadErrorTitle => 'Не удалось загрузить данные игры';

  @override
  String get retry => 'Повторить';

  @override
  String get back => 'Назад';

  @override
  String get cancel => 'Отмена';

  @override
  String get confirm => 'Подтвердить';

  @override
  String get close => 'Закрыть';

  @override
  String get diagnosticsTitle => 'Журнал ошибок';

  @override
  String get diagnosticsHint =>
      'Последние ошибки приложения сохраняются локально. Пришлите журнал разработчику, если игра работает нестабильно.';

  @override
  String get diagnosticsOpen => 'Открыть журнал ошибок';

  @override
  String get diagnosticsEmpty => 'Ошибок пока нет.';

  @override
  String get diagnosticsCopy => 'Копировать';

  @override
  String get diagnosticsCopied => 'Журнал скопирован в буфер обмена.';

  @override
  String get diagnosticsClear => 'Очистить';

  @override
  String get diagnosticsCleared => 'Журнал ошибок очищен.';

  @override
  String get diagnosticsUnavailable => 'Журнал недоступен на этом устройстве.';

  @override
  String get continueGame => 'Продолжить';

  @override
  String get loadingSave => 'Загрузка сохранения…';

  @override
  String get noSavesYet => 'Сохранений пока нет';

  @override
  String get newGame => 'Новая игра';

  @override
  String get newGameSubtitle => 'Выбрать страну, лигу и клуб';

  @override
  String get loadGame => 'Загрузить';

  @override
  String get loadGameSubtitle => 'Продолжить сохранённую карьеру';

  @override
  String get settings => 'Настройки';

  @override
  String get settingsSubtitle => 'Оформление интерфейса';

  @override
  String get mainMenu => 'Главное меню';

  @override
  String brandSubtitle(String season) {
    return 'Футбольный менеджер · сезон $season';
  }

  @override
  String get brandTagline =>
      'Возглавьте клуб, постройте тактику, пройдите путь от тура к туру и впишите своё имя в историю футбола.';

  @override
  String get statLeagues => 'Лиги';

  @override
  String get statClubs => 'Клубы';

  @override
  String get statPlayers => 'Игроки';

  @override
  String get statSeason => 'Сезон';

  @override
  String get featuresLine =>
      'Реальные составы 2025/26 · 2D-матч · тактика · трансферы · еврокубки';

  @override
  String datasetVersion(String version) {
    return 'Версия датасета $version';
  }

  @override
  String get couldNotLoadSave => 'Не удалось загрузить сохранение.';

  @override
  String get savesTitle => 'Сохранения';

  @override
  String get savesSaveSubtitle =>
      'Выберите слот для сохранения текущей карьеры';

  @override
  String get savesLoadSubtitle => 'Выберите карьеру для продолжения';

  @override
  String get autosave => 'Автосохранение';

  @override
  String get autoUpdated => 'обновляется автоматически';

  @override
  String get emptySlot => 'Пусто';

  @override
  String seasonSaved(String season, String date, String savedAt) {
    return 'Сезон $season · $date · сохранено $savedAt';
  }

  @override
  String get saveButton => 'Сохранить';

  @override
  String get overwriteButton => 'Перезаписать';

  @override
  String get loadSaveTooltip => 'Загрузить сохранение';

  @override
  String get deleteSaveTooltip => 'Удалить сохранение';

  @override
  String get importSave => 'Импортировать сохранение';

  @override
  String get importSaveTitle => 'Импорт сохранения';

  @override
  String get importSaveHint =>
      'Вставьте код сохранения (начинается с CCSAVE1: или содержит base64).';

  @override
  String get slotLabel => 'Слот:';

  @override
  String slotName(int slot) {
    return 'Слот $slot';
  }

  @override
  String get importConfirm => 'Импортировать';

  @override
  String importSuccess(int slot) {
    return 'Сохранение импортировано в слот $slot.';
  }

  @override
  String get importFailed => 'Не удалось импортировать сохранение.';

  @override
  String get exportSave => 'Экспортировать сохранение';

  @override
  String get exportSuccess => 'Код сохранения скопирован в буфер обмена.';

  @override
  String get exportFailed => 'Не удалось экспортировать сохранение.';

  @override
  String get refresh => 'Обновить';

  @override
  String saveOverwriteTitle(int slot) {
    return 'Перезаписать слот $slot?';
  }

  @override
  String saveOverwriteBody(String club, String date) {
    return 'Текущее сохранение ($club, $date) будет заменено.';
  }

  @override
  String saveSaved(int slot) {
    return 'Карьера сохранена в слот $slot';
  }

  @override
  String deleteSlotTitle(int slot) {
    return 'Удалить слот $slot?';
  }

  @override
  String get deleteSlotBody =>
      'Сохранение будет удалено без возможности восстановления.';

  @override
  String saveFailed(String error) {
    return 'Не удалось сохранить: $error';
  }

  @override
  String get loadFailed => 'Не удалось загрузить сохранение';

  @override
  String boardCupObjective(String text) {
    return 'Кубок: $text';
  }

  @override
  String boardEuroObjective(String text) {
    return 'Еврокубки: $text';
  }

  @override
  String get checkUpdates => 'Проверить обновления';

  @override
  String get updatesChannel => 'Канал обновлений';

  @override
  String updateAvailable(String version) {
    return 'Доступно обновление $version';
  }

  @override
  String get downloadUpdate => 'Скачать';

  @override
  String get cancelDownload => 'Отменить';

  @override
  String get later => 'Позже';

  @override
  String get downloading => 'Загрузка…';

  @override
  String get themeSection => 'Тема оформления';

  @override
  String get themeHint =>
      'Выберите яркость и оттенок — изменения применяются сразу ко всему приложению.';

  @override
  String get followSystemTheme => 'Следовать системной теме';

  @override
  String get activeThemeSection => 'Активная тема';

  @override
  String get themeCardSample => 'Пример карточки';

  @override
  String get themeCardBody => 'Основной текст и подпись';

  @override
  String get themeCardButton => 'Кнопка';

  @override
  String get soundSection => 'Звук';

  @override
  String get backgroundMusic => 'Фоновая музыка';

  @override
  String get soundEffects => 'Звуковые эффекты';

  @override
  String get stadiumAtmosphere => 'Атмосфера стадиона';

  @override
  String themesCount(int count) {
    return 'Комбинаций тем: $count';
  }

  @override
  String get cloudSectionTitle => 'Облачные сохранения';

  @override
  String get cloudSectionHint =>
      'Опционально: WebDAV (Nextcloud, Яндекс.Диск, собственный сервер). Сохранения выгружаются и загружаются из экрана сохранений.';

  @override
  String get cloudUrlHint =>
      'https://cloud.example.com/remote.php/dav/files/user/';

  @override
  String get cloudLoginHint => 'Логин';

  @override
  String get cloudPasswordHint => 'Пароль приложения';

  @override
  String get cloudSaveButton => 'Сохранить';

  @override
  String get cloudTestButton => 'Проверить';

  @override
  String get cloudSaved =>
      'Настройки облака сохранены. Кнопки облака появятся в слотах сохранений.';

  @override
  String get cloudDisabled => 'Облако отключено: укажите адрес WebDAV и логин.';

  @override
  String cloudSaveFailed(String error) {
    return 'Не удалось сохранить настройки облака: $error';
  }

  @override
  String get cloudConnected => 'Соединение с облаком установлено.';

  @override
  String cloudError(String message) {
    return 'Ошибка облака: $message';
  }

  @override
  String cloudConnectFailed(String error) {
    return 'Не удалось подключиться к облаку: $error';
  }

  @override
  String get cloudUploadTooltip => 'Выгрузить в облако';

  @override
  String get cloudDownloadTooltip => 'Загрузить из облака';

  @override
  String cloudUploaded(int slot) {
    return 'Сохранение выгружено в облако (слот $slot).';
  }

  @override
  String cloudUploadFailed(String error) {
    return 'Не удалось выгрузить сохранение: $error';
  }

  @override
  String cloudDownloaded(int slot) {
    return 'Сохранение загружено из облака в слот $slot.';
  }

  @override
  String get cloudEmpty => 'В облаке нет сохранения для этого слота.';

  @override
  String cloudDownloadFailed(String error) {
    return 'Не удалось загрузить сохранение из облака: $error';
  }

  @override
  String cloudConfirmTitle(int slot) {
    return 'Загрузить сохранение из облака в слот $slot?';
  }

  @override
  String get cloudConfirmBody =>
      'Текущее содержимое слота будет заменено версией из облака.';

  @override
  String get ui_1 => 'Тёмные';

  @override
  String get ui_2 => 'Светлые';

  @override
  String get ui_3 => 'Необычные';

  @override
  String get ui_4 => 'Изумруд';

  @override
  String get ui_5 => 'Фирменная тёмная зелень Coach Career';

  @override
  String get ui_6 => 'Океан';

  @override
  String get ui_7 => 'Глубокий синий и прохладный бирюзовый';

  @override
  String get ui_8 => 'Графит';

  @override
  String get ui_9 => 'Сдержанный стальной и ледяной';

  @override
  String get ui_10 => 'День';

  @override
  String get ui_11 => 'Светлый дневной интерфейс с зелёными акцентами';

  @override
  String get ui_12 => 'Бумага';

  @override
  String get ui_13 => 'Тёплая кремовая бумага и кирпично-синие чернила';

  @override
  String get ui_14 => 'Лаванда';

  @override
  String get ui_15 => 'Светлая сирень и глубокий фиолетовый';

  @override
  String get ui_16 => 'Неон';

  @override
  String get ui_17 => 'Киберпанк: кислотный розовый и электрик на ночном фоне';

  @override
  String get ui_18 => 'Контраст';

  @override
  String get ui_19 => 'Резкий чёрно-белый интерфейс с оранжевым акцентом';

  @override
  String get ui_20 => 'Матч ещё не сегодня и не завтра — сначала пройдите дни.';

  @override
  String get ui_21 => 'Матч уже завершён или не найден.';

  @override
  String get ui_22 => 'Предложение больше не действительно.';

  @override
  String get ui_23 => 'Вы решили завершить карьеру.';

  @override
  String get ui_24 => 'Слот пуст';

  @override
  String get ui_25 => 'Штаб помощников';

  @override
  String get ui_26 => 'Состав и потребности';

  @override
  String get ui_27 => 'Позиции укомплектованы — явных дефицитов нет.';

  @override
  String get ui_28 =>
      'Скауты и клубы ИИ считают потребности состава по этой же модели.';

  @override
  String get ui_29 => 'Рекомендации скаутов';

  @override
  String get ui_30 => 'Рынок';

  @override
  String get ui_31 => 'Кого продать или отдать в аренду';

  @override
  String get ui_32 =>
      'Явных кандидатов на выход нет: состав сбалансирован по глубине, возрасту и зарплатам.';

  @override
  String get ui_33 =>
      'Список учитывает глубину позиции, возраст, зарплату и игровое время.';

  @override
  String get ui_34 => 'Мои игроки';

  @override
  String get ui_35 => 'Тренировки';

  @override
  String get ui_36 => 'Открыть тренировки';

  @override
  String get ui_37 => 'Совет директоров и финансы';

  @override
  String get ui_38 => 'Открыть совет';

  @override
  String get ui_39 =>
      'Модель не нашла заметных улучшений — план сбалансирован.';

  @override
  String get ui_40 =>
      'Варианты ниже проверены тактической моделью: xG, владение и риски пересчитаны.';

  @override
  String get ui_41 => 'Открыть тактику';

  @override
  String get ui_42 => 'Последние матчи и уроки';

  @override
  String get ui_43 => 'Данных по матчам пока нет.';

  @override
  String get ui_44 => 'Цель сезона';

  @override
  String get ui_45 => 'Цель не назначена';

  @override
  String get ui_46 => 'Место сейчас';

  @override
  String get ui_47 => 'Матчей сыграно';

  @override
  String get ui_48 => 'Цель';

  @override
  String get ui_49 => 'Репутация';

  @override
  String get ui_50 => 'Финансы и доверие';

  @override
  String get ui_51 => 'Баланс клуба';

  @override
  String get ui_52 => 'Зарплатная ведомость';

  @override
  String get ui_53 => 'Зарплатный бюджет';

  @override
  String get ui_54 => 'Трансферный бюджет';

  @override
  String get ui_55 =>
      'Зарплатная ведомость превышает бюджет — совет недоволен расточительностью.';

  @override
  String get ui_56 =>
      'Отрицательный баланс клуба снижает доверие совета директоров.';

  @override
  String get ui_57 =>
      'Финансы под контролем: бюджет соблюдается, баланс положительный.';

  @override
  String get ui_58 => 'Прогноз бюджета';

  @override
  String get ui_59 => 'Ежемесячные доходы';

  @override
  String get ui_60 => 'Ежемесячные зарплаты';

  @override
  String get ui_61 => 'Итог за месяц';

  @override
  String get ui_62 => 'Баланс через 3 месяца';

  @override
  String get ui_63 => 'нет';

  @override
  String get ui_64 => 'минус';

  @override
  String get ui_65 => 'превышает';

  @override
  String get ui_66 => 'Последние изменения доверия';

  @override
  String get ui_67 => 'Пока изменений доверия не было.';

  @override
  String get ui_68 => 'Как меняется доверие';

  @override
  String get ui_69 => 'Победа в матче: +2…+3, ничья: 0, поражение: −2…−3.';

  @override
  String get ui_70 =>
      'Еженедельный обзор: позиция в таблице относительно цели.';

  @override
  String get ui_71 =>
      'Финансы: отрицательный баланс или превышение зарплатного бюджета — минус.';

  @override
  String get ui_72 =>
      'Итоги сезона: выполнение цели +8…+10, провал — снижение доверия.';

  @override
  String get ui_73 => 'Совет директоров';

  @override
  String get ui_74 => 'Полная поддержка совета';

  @override
  String get ui_75 => 'Совет доверяет тренеру';

  @override
  String get ui_76 => 'Под пристальным вниманием';

  @override
  String get ui_77 => 'На грани увольнения';

  @override
  String get ui_78 => 'Критическое недоверие';

  @override
  String get ui_79 => 'Без клуба';

  @override
  String get ui_80 => 'Наследие';

  @override
  String get ui_81 => 'Сезонов';

  @override
  String get ui_82 => 'Матчей';

  @override
  String get ui_83 => 'Побед';

  @override
  String get ui_84 => 'Процент побед';

  @override
  String get ui_85 => 'Титулов';

  @override
  String get ui_86 => 'Доверие совета';

  @override
  String get ui_87 => 'Лучшее место';

  @override
  String get ui_88 => 'Карьера тренера';

  @override
  String get ui_89 => 'Чемпионства';

  @override
  String get ui_90 => 'Кубки';

  @override
  String get ui_91 => 'Еврокубки';

  @override
  String get ui_92 => 'Ничьи';

  @override
  String get ui_93 => 'Поражения';

  @override
  String get ui_94 => 'Карьера только начинается.';

  @override
  String get ui_95 =>
      'Пока нет выигранных титулов. Первый трофей откроет коллекцию.';

  @override
  String get ui_96 => 'титул';

  @override
  String get ui_97 => 'титула';

  @override
  String get ui_98 => 'титулов';

  @override
  String get ui_99 => 'сезон';

  @override
  String get ui_100 => 'сезона';

  @override
  String get ui_101 => 'сезонов';

  @override
  String get ui_102 => 'Англия';

  @override
  String get ui_103 => 'Испания';

  @override
  String get ui_104 => 'Германия';

  @override
  String get ui_105 => 'Франция';

  @override
  String get ui_106 => 'Италия';

  @override
  String get ui_107 => 'Португалия';

  @override
  String get ui_108 => 'Нидерланды';

  @override
  String get ui_109 => 'Бельгия';

  @override
  String get ui_110 => 'Турция';

  @override
  String get ui_111 => 'Австрия';

  @override
  String get ui_112 => 'Шотландия';

  @override
  String get ui_113 => 'янв';

  @override
  String get ui_114 => 'фев';

  @override
  String get ui_115 => 'мар';

  @override
  String get ui_116 => 'апр';

  @override
  String get ui_117 => 'мая';

  @override
  String get ui_118 => 'июн';

  @override
  String get ui_119 => 'июл';

  @override
  String get ui_120 => 'авг';

  @override
  String get ui_121 => 'сен';

  @override
  String get ui_122 => 'окт';

  @override
  String get ui_123 => 'ноя';

  @override
  String get ui_124 => 'дек';

  @override
  String get ui_125 => 'января';

  @override
  String get ui_126 => 'февраля';

  @override
  String get ui_127 => 'марта';

  @override
  String get ui_128 => 'апреля';

  @override
  String get ui_129 => 'июня';

  @override
  String get ui_130 => 'июля';

  @override
  String get ui_131 => 'августа';

  @override
  String get ui_132 => 'сентября';

  @override
  String get ui_133 => 'октября';

  @override
  String get ui_134 => 'ноября';

  @override
  String get ui_135 => 'декабря';

  @override
  String get ui_136 => 'год';

  @override
  String get ui_137 => 'года';

  @override
  String get ui_138 => 'лет';

  @override
  String get ui_139 => 'Левая';

  @override
  String get ui_140 => 'Правая';

  @override
  String get ui_141 => 'Обе';

  @override
  String get ui_142 => 'Отличное';

  @override
  String get ui_143 => 'Хорошее';

  @override
  String get ui_144 => 'Нормальное';

  @override
  String get ui_145 => 'Плохое';

  @override
  String get ui_146 => 'Критическое';

  @override
  String get ui_147 => 'Отличная';

  @override
  String get ui_148 => 'Хорошая';

  @override
  String get ui_149 => 'Средняя';

  @override
  String get ui_150 => 'Плохая';

  @override
  String get ui_151 => 'Очень плохая';

  @override
  String get ui_152 => 'Стыковые матчи';

  @override
  String get ui_153 => '1/8 финала';

  @override
  String get ui_154 => '1/4 финала';

  @override
  String get ui_155 => '1/2 финала';

  @override
  String get ui_156 => 'Финал';

  @override
  String get ui_157 => ' · пен.';

  @override
  String get ui_158 => 'Кубок';

  @override
  String get ui_159 => 'Турнир';

  @override
  String get ui_160 =>
      'Розыгрыш кубка для вашего клуба начнётся в следующем сезоне.';

  @override
  String get ui_161 => 'Ваш клуб вступает в борьбу со следующего раунда.';

  @override
  String get ui_162 => 'Сетка ещё не сформирована';

  @override
  String get ui_163 => 'Кубок недоступен';

  @override
  String get ui_164 => 'Для вашего клуба нет национального кубка.';

  @override
  String get ui_165 => 'Кубок ещё не стартовал';

  @override
  String get ui_166 => 'Обладатель кубка!';

  @override
  String get ui_167 => 'Клуб выиграл турнир и получил призовые €2,50 млн.';

  @override
  String get ui_168 => 'Клуб выбыл из борьбы';

  @override
  String get ui_169 => 'В борьбе за кубок';

  @override
  String get ui_170 =>
      'Следующий раунд ещё не сформирован — следите за сеткой.';

  @override
  String get ui_171 => 'Еврокубки УЕФА';

  @override
  String get ui_172 => 'Открыть турнир';

  @override
  String get ui_173 => 'Таблица';

  @override
  String get ui_174 => 'Плей-офф';

  @override
  String get ui_175 => 'Общий этап ещё не сформирован';

  @override
  String get ui_176 => 'Таблица появится после матчей общего этапа';

  @override
  String get ui_177 => 'Клуб';

  @override
  String get ui_178 => 'И';

  @override
  String get ui_179 => 'О';

  @override
  String get ui_180 =>
      '1–8 — напрямую в 1/8 финала · 9–24 — стыковые матчи · 25–36 — вылет';

  @override
  String get ui_181 => 'Плей-офф начнётся после завершения общего этапа.';

  @override
  String get ui_182 => 'Турнир ещё не стартовал';

  @override
  String get ui_183 => 'Клуб не участвует';

  @override
  String get ui_184 => 'В этом сезоне команда не пробилась в этот еврокубок.';

  @override
  String get ui_185 => 'Клуб завершил выступление';

  @override
  String get ui_186 => 'В борьбе за титул';

  @override
  String get ui_187 => 'Общий этап';

  @override
  String get ui_188 => 'Финансы';

  @override
  String get ui_189 => 'Бюджеты';

  @override
  String get ui_190 => 'Свободные средства клуба';

  @override
  String get ui_191 => 'Доступно на покупку игроков';

  @override
  String get ui_192 => 'Игроков';

  @override
  String get ui_193 => 'Стоимость состава';

  @override
  String get ui_194 => 'Рассрочки трансферов';

  @override
  String get ui_195 => 'Инфраструктура';

  @override
  String get ui_196 => 'Спонсоры';

  @override
  String get ui_197 => 'Предложений спонсоров пока нет.';

  @override
  String get ui_198 => 'Подписать';

  @override
  String get ui_199 => 'МАКС';

  @override
  String get ui_200 => 'Операций пока нет';

  @override
  String get ui_201 => 'Трансферы';

  @override
  String get ui_202 => 'Зарплаты';

  @override
  String get ui_203 => 'Доходы';

  @override
  String get ui_204 => 'Призовые';

  @override
  String get ui_205 => 'Бюджет';

  @override
  String get ui_206 => 'Контракты';

  @override
  String get ui_207 => 'Матчей у клуба больше нет.';

  @override
  String get ui_208 => 'Сезон завершён. Итоговые таблицы готовы.';

  @override
  String get ui_209 => 'Доиграть сезон?';

  @override
  String get ui_210 =>
      'Оставшиеся матчи всех лиг будут симулированы автоматически. Это может занять несколько секунд.';

  @override
  String get ui_211 => 'Начать новый сезон?';

  @override
  String get ui_212 => 'Вы уволены';

  @override
  String get ui_213 => 'К предложениям';

  @override
  String get ui_214 => 'текущий клуб';

  @override
  String get ui_215 => 'Завершить карьеру?';

  @override
  String get ui_216 =>
      'Вы откажетесь от всех предложений клубов, и текущая карьера тренера будет завершена.';

  @override
  String get ui_217 => 'Карьера тренера завершена.';

  @override
  String get ui_218 => 'Карьера завершена';

  @override
  String get ui_219 => 'В главное меню';

  @override
  String get ui_220 => 'Завершить карьеру';

  @override
  String get ui_221 => 'Предложения клубов';

  @override
  String get ui_222 =>
      'Предложений пока нет. Завершите карьеру, чтобы вернуться в меню.';

  @override
  String get ui_223 => 'Возглавить';

  @override
  String get ui_224 => 'Клуб не найден';

  @override
  String get ui_225 => 'Симуляция…';

  @override
  String get ui_226 => 'Выйти в меню';

  @override
  String get ui_227 => 'Профиль тренера';

  @override
  String get ui_228 => 'Турниры';

  @override
  String get ui_229 => 'Входящие';

  @override
  String get ui_230 => 'Следующий матч';

  @override
  String get ui_231 => 'Сезон завершён';

  @override
  String get ui_232 => 'Матчей у клуба больше нет';

  @override
  String get ui_233 =>
      'Совет директоров расторг контракт. Начните новую карьеру в главном меню.';

  @override
  String get ui_234 =>
      'Нажмите «Доиграть сезон», чтобы завершить чемпионаты всех лиг.';

  @override
  String get ui_235 => 'Остановить';

  @override
  String get ui_236 => 'К матчу';

  @override
  String get ui_237 => 'Играть';

  @override
  String get ui_238 => 'Доиграть сезон';

  @override
  String get ui_239 => 'Начать новый сезон';

  @override
  String get ui_240 =>
      'План на ближайший матч сохранён в подготовке — нажмите «К матчу», чтобы вернуться к нему.';

  @override
  String get ui_241 => 'Главная новость';

  @override
  String get ui_242 => 'Все новости';

  @override
  String get ui_243 => 'Новостей пока нет';

  @override
  String get ui_244 => 'Открыть входящие';

  @override
  String get ui_245 => 'день матча';

  @override
  String get ui_246 =>
      'Симуляция остановлена вручную. Нажмите «Играть», чтобы продолжить.';

  @override
  String get ui_247 => 'Сезон завершён — симуляция остановлена.';

  @override
  String get ui_248 => 'Карьера завершена.';

  @override
  String get ui_249 => 'Ошибка симуляции дня.';

  @override
  String get ui_250 => 'соперник';

  @override
  String get ui_251 => 'СОВЕТ ДИРЕКТОРОВ';

  @override
  String get ui_252 => 'ШТАБ ПОМОЩНИКОВ';

  @override
  String get ui_253 =>
      'Почему тактика не работает, кого купить и что поправить в тренировках';

  @override
  String get ui_254 => 'История трофеев клуба и витрина кубков';

  @override
  String get ui_255 => 'ПРЕДЛОЖЕНИЯ КЛУБОВ';

  @override
  String get ui_256 => 'Отклонить';

  @override
  String get ui_257 => 'Все турниры';

  @override
  String get ui_258 => 'Таблица недоступна';

  @override
  String get ui_259 => 'ДОМА';

  @override
  String get ui_260 => 'В ГОСТЯХ';

  @override
  String get ui_261 => 'В';

  @override
  String get ui_262 => 'Н';

  @override
  String get ui_263 => 'П';

  @override
  String get ui_264 => 'РМ';

  @override
  String get ui_265 => 'Форма';

  @override
  String get ui_266 => 'ПОСЛЕДНИЙ МАТЧ';

  @override
  String get ui_267 => 'Отчёт и разбор';

  @override
  String get ui_268 => 'Входящих пока нет';

  @override
  String get ui_269 => 'МАТЧ';

  @override
  String get ui_270 => 'КЛУБ';

  @override
  String get ui_271 => 'СОСТАВ';

  @override
  String get ui_272 => 'ТРАВМА';

  @override
  String get ui_273 => 'Читать →';

  @override
  String get ui_274 => '1-й тайм';

  @override
  String get ui_275 => 'Перерыв';

  @override
  String get ui_276 => '2-й тайм';

  @override
  String get ui_277 => 'Матч завершён';

  @override
  String get ui_278 => 'Выйти из матча';

  @override
  String get ui_279 => 'Сетка зон';

  @override
  String get ui_280 => 'Тактика';

  @override
  String get ui_281 => 'Замена';

  @override
  String get ui_282 => 'Матч';

  @override
  String get ui_283 => 'Анализ';

  @override
  String get ui_284 => 'Состав';

  @override
  String get ui_285 => 'Помощник';

  @override
  String get ui_286 => 'Открыть';

  @override
  String get ui_287 => 'Применить';

  @override
  String get ui_288 => 'КОММЕНТАРИЙ';

  @override
  String get ui_289 => 'Матч начинается…';

  @override
  String get ui_290 =>
      'xG — ожидаемые голы (качество моментов). Цифры берутся из метрик движка после завершённых тактов.';

  @override
  String get ui_291 => 'КАРТА АКТИВНОСТИ · 5 КАНАЛОВ × 3 ТРЕТИ';

  @override
  String get ui_292 => 'Чужая';

  @override
  String get ui_293 => 'Своя';

  @override
  String get ui_294 => 'Соперник пока не входил в финальную треть.';

  @override
  String get ui_295 => 'Разобрать';

  @override
  String get ui_296 => 'Пауза на важных';

  @override
  String get ui_297 =>
      'Помощник пока не видит устойчивых проблем. Он сообщит, если заметит провал зоны, слабый фланг соперника, усталость или риск карточки.';

  @override
  String get ui_298 => 'Понятно';

  @override
  String get ui_299 => 'Показать в анализе';

  @override
  String get ui_300 => 'ОСНОВНОЙ ВАРИАНТ';

  @override
  String get ui_301 => 'ЧТО ИЗМЕНИТСЯ';

  @override
  String get ui_302 => 'ОЖИДАЕМЫЙ ЭФФЕКТ';

  @override
  String get ui_303 => 'ЧЕМ РИСКУЕМ';

  @override
  String get ui_304 => 'ПЕРЕРЫВ';

  @override
  String get ui_305 => 'Разбор';

  @override
  String get ui_306 => 'ПРЕДЛОЖЕНИЯ НА ВТОРОЙ ТАЙМ';

  @override
  String get ui_307 =>
      'Внесите коррективы в тактику или сделайте замены, затем начните второй тайм.';

  @override
  String get ui_308 => 'Начать второй тайм';

  @override
  String get ui_309 => 'Тактика по ходу матча не менялась.';

  @override
  String get ui_310 => 'Разбор матча';

  @override
  String get ui_311 => 'Повтор матча';

  @override
  String get ui_312 => 'Сделать эту тактику основной';

  @override
  String get ui_313 => 'Пауза';

  @override
  String get ui_314 => 'До события';

  @override
  String get ui_315 => 'Пропустить тайм';

  @override
  String get ui_316 => 'Пропустить матч';

  @override
  String get ui_317 => 'Выйти из матча?';

  @override
  String get ui_318 =>
      'Матч не будет доигран, а результат не засчитается в карьере.';

  @override
  String get ui_319 => 'Остаться';

  @override
  String get ui_320 => 'Выйти';

  @override
  String get ui_321 => 'ВЫ';

  @override
  String get ui_322 => 'Голы';

  @override
  String get ui_323 => 'Удары';

  @override
  String get ui_324 => 'В створ';

  @override
  String get ui_325 => 'Владение';

  @override
  String get ui_326 => 'Входы в финальную треть: левый';

  @override
  String get ui_327 => 'Входы в финальную треть: центр';

  @override
  String get ui_328 => 'Входы в финальную треть: правый';

  @override
  String get ui_329 => 'Потери в своей трети';

  @override
  String get ui_330 => 'Фолы';

  @override
  String get ui_331 => 'Жёлтые';

  @override
  String get ui_332 => 'Красные';

  @override
  String get ui_333 => 'Угловые';

  @override
  String get ui_334 => 'Запас сил';

  @override
  String get ui_335 => 'Тактика на матч';

  @override
  String get ui_336 => 'АТАКА ↑';

  @override
  String get ui_337 => 'Стрелки';

  @override
  String get ui_338 => 'Связи';

  @override
  String get ui_339 => 'Модель: новое лучше';

  @override
  String get ui_340 => 'Модель: новое хуже';

  @override
  String get ui_341 => 'Модель: без заметной разницы';

  @override
  String get ui_342 => 'СХЕМА';

  @override
  String get ui_343 => 'МЕНТАЛЬНОСТЬ';

  @override
  String get ui_344 => 'ЛИНИЯ ОБОРОНЫ';

  @override
  String get ui_345 => 'АКЦЕНТ АТАКИ';

  @override
  String get ui_346 => 'ПРЕССИНГ';

  @override
  String get ui_347 => 'ТЕМП';

  @override
  String get ui_348 => 'ШИРИНА';

  @override
  String get ui_349 => 'СТИЛЬ ПАСА';

  @override
  String get ui_350 => 'Изменения вступят в силу с ближайшего возобновления.';

  @override
  String get ui_351 => 'Замены недоступны: лимит исчерпан или скамейка пуста.';

  @override
  String get ui_352 => 'НА ПОЛЕ — КОГО ЗАМЕНИТЬ';

  @override
  String get ui_353 => 'СКАМЕЙКА — КТО ВЫЙДЕТ';

  @override
  String get ui_354 => 'Выберите игрока на поле и игрока со скамейки.';

  @override
  String get ui_355 => 'Сделать замену';

  @override
  String get ui_356 => 'по команде тренера';

  @override
  String get ui_357 => 'красная карточка';

  @override
  String get ui_358 => 'помощник просит внимание';

  @override
  String get ui_359 => 'важный сигнал помощника';

  @override
  String get ui_360 => 'открыто меню';

  @override
  String get ui_361 => 'приложение было свёрнуто';

  @override
  String get ui_362 => 'ключевой момент матча';

  @override
  String get ui_363 => 'начало';

  @override
  String get ui_364 => 'розыгрыш';

  @override
  String get ui_365 => 'продвижение';

  @override
  String get ui_366 => 'вход в треть';

  @override
  String get ui_367 => 'удар';

  @override
  String get ui_368 => 'гол';

  @override
  String get ui_369 => 'фол';

  @override
  String get ui_370 => 'карточка';

  @override
  String get ui_371 => 'травма';

  @override
  String get ui_372 => 'замена';

  @override
  String get ui_373 => 'тактика';

  @override
  String get ui_374 => 'перерыв';

  @override
  String get ui_375 => 'конец матча';

  @override
  String get ui_376 => 'ПОВТОР МАТЧА';

  @override
  String get ui_377 =>
      'Перетаскивайте таймлайн или прогресс такта, чтобы остановить нужный кадр.';

  @override
  String get ui_378 => 'В этом такте нет текстовых событий';

  @override
  String get ui_379 => 'Прогресс такта';

  @override
  String get ui_380 => 'Эпизод';

  @override
  String get ui_381 => 'Такт';

  @override
  String get ui_382 => 'Отчёт';

  @override
  String get ui_383 => 'События';

  @override
  String get ui_384 => 'Статистика';

  @override
  String get ui_385 => 'Передачи';

  @override
  String get ui_386 => 'Длинные передачи';

  @override
  String get ui_387 => 'Дриблинг';

  @override
  String get ui_388 => 'Перехваты';

  @override
  String get ui_389 => 'Оценки';

  @override
  String get ui_390 =>
      'Тактических изменений и вердиктов помощника не было — матч прошёл по исходному плану.';

  @override
  String get ui_391 => 'Выводы';

  @override
  String get ui_392 =>
      'Изменение внесено вручную — без автоматической проверки эффекта.';

  @override
  String get ui_393 => 'Стандарт';

  @override
  String get ui_394 => 'Наша атака →';

  @override
  String get ui_395 => 'Атака соперника ←';

  @override
  String get ui_396 => 'Легенда поля';

  @override
  String get ui_397 => 'Легенда';

  @override
  String get ui_398 => '— короткий пас   --- длинная передача   ━ удар';

  @override
  String get ui_399 => 'Вспышка у мяча — гол, сейв, блок, фол или карточка.';

  @override
  String get ui_400 => 'Что скажете команде?';

  @override
  String get ui_401 => 'Выбор повлияет на мораль и форму игроков команды.';

  @override
  String get ui_402 => 'К списку новостей';

  @override
  String get ui_403 => 'Новости';

  @override
  String get ui_404 => 'В этой рубрике пока нет материалов';

  @override
  String get ui_405 => 'СЛУХ';

  @override
  String get ui_406 => 'УПОМЯНУТЫ В МАТЕРИАЛЕ';

  @override
  String get ui_407 => 'Все';

  @override
  String get ui_408 => 'Матчи';

  @override
  String get ui_409 => 'Бомбардиры';

  @override
  String get ui_410 => 'Обзоры';

  @override
  String get ui_411 => 'Пресса';

  @override
  String get ui_412 => 'Слухи';

  @override
  String get ui_413 => 'ПРОГНОЗ';

  @override
  String get ui_414 => 'ГОНКА';

  @override
  String get ui_415 => 'ГОНКА БОМБАРДИРОВ';

  @override
  String get ui_416 => 'СЕНСАЦИЯ';

  @override
  String get ui_417 => 'КРИЗИС';

  @override
  String get ui_418 => 'ВЫЖИВАНИЕ';

  @override
  String get ui_419 => 'ИТОГИ СЕЗОНА';

  @override
  String get ui_420 => 'ОБЗОР ТУРА';

  @override
  String get ui_421 => 'ТРАНСФЕРЫ';

  @override
  String get ui_422 => 'КУБОК';

  @override
  String get ui_423 => 'КОНТРАКТЫ';

  @override
  String get ui_424 => 'СЕЗОН';

  @override
  String get ui_425 => 'ТРЕНИРОВКИ';

  @override
  String get ui_426 => 'АКАДЕМИЯ';

  @override
  String get ui_427 => 'ПРЕССА';

  @override
  String get ui_428 => 'ЛИГА';

  @override
  String get ui_429 => 'ГЛАВНОЕ';

  @override
  String get ui_430 => 'Читать полностью →';

  @override
  String get ui_431 => 'материал';

  @override
  String get ui_432 => 'материала';

  @override
  String get ui_433 => 'материалов';

  @override
  String get ui_434 => 'Пропустить';

  @override
  String get ui_435 => 'Уточняющий вопрос';

  @override
  String get ui_436 => 'Уточнить';

  @override
  String get ui_437 => 'Готово';

  @override
  String get ui_438 => 'Далее';

  @override
  String get ui_439 => 'Пресс-конференция пропущена';

  @override
  String get ui_440 => 'Вы досрочно завершили общение с прессой';

  @override
  String get ui_441 => 'Пресс-конференция завершена';

  @override
  String get ui_442 =>
      'Пресса обязательно отметит, что тренер не стал отвечать на все вопросы.';

  @override
  String get ui_443 =>
      'Пресса отреагирует на это завтра: в ленте появятся заметки и разные взгляды на ваши слова.';

  @override
  String get ui_444 => 'План возвращён к исходной тактике.';

  @override
  String get ui_445 => 'Тактика сохранена в карьеру.';

  @override
  String get ui_446 => 'План применяется только на этот матч.';

  @override
  String get ui_447 => 'Тактика изменена — прогноз пересчитан.';

  @override
  String get ui_448 => 'Выйти в хаб?';

  @override
  String get ui_449 => 'Матч останется несыгранным, вернётесь к подготовке.';

  @override
  String get ui_450 => 'Выйти в хаб';

  @override
  String get ui_451 => 'Не удалось построить анализ матча';

  @override
  String get ui_452 => 'Вернуться в хаб';

  @override
  String get ui_453 => 'Начать матч без анализа';

  @override
  String get ui_454 => 'ПРОГНОЗ НА МАТЧ';

  @override
  String get ui_455 => 'Мы';

  @override
  String get ui_456 => 'Соперник';

  @override
  String get ui_457 => 'Входы в финальную треть';

  @override
  String get ui_458 => 'СВОЯ ТАКТИКА';

  @override
  String get ui_459 => 'Изменить тактику';

  @override
  String get ui_460 => 'Только на этот матч';

  @override
  String get ui_461 => 'Сохранить в карьеру';

  @override
  String get ui_462 => 'ИЗ ПРОШЛОГО ОПЫТА';

  @override
  String get ui_463 => 'План на матч';

  @override
  String get ui_464 => 'Почему';

  @override
  String get ui_465 => 'Состав соперника';

  @override
  String get ui_466 => 'лидер атак';

  @override
  String get ui_467 => 'ЧТО ПРЕДЛАГАЕМ ИЗМЕНИТЬ';

  @override
  String get ui_468 =>
      'Модель не видит изменений, которые дали бы устойчивый выигрыш относительно текущего плана. Это нормально: план уже близок к оптимальному под этого соперника.';

  @override
  String get ui_469 => 'КЛЮЧЕВЫЕ ДУЭЛИ';

  @override
  String get ui_470 => 'СИЛЬНАЯ СТОРОНА';

  @override
  String get ui_471 => 'СЛАБОЕ МЕСТО';

  @override
  String get ui_472 => 'НЕЙТРАЛЬНО';

  @override
  String get ui_473 => 'Левый';

  @override
  String get ui_474 => 'Центр';

  @override
  String get ui_475 => 'Правый';

  @override
  String get ui_476 => 'СХЕМА ПРОТИВ СХЕМЫ';

  @override
  String get ui_477 => 'КЛЮЧЕВЫЕ ИГРОКИ';

  @override
  String get ui_478 => 'СЛАБЫЕ МЕСТА';

  @override
  String get ui_479 =>
      'Явных кадровых слабостей не видно — играйте от своей модели.';

  @override
  String get ui_480 => 'ВЕРОЯТНЫЙ СОСТАВ';

  @override
  String get ui_481 => 'завершение';

  @override
  String get ui_482 => 'пас';

  @override
  String get ui_483 => 'дриблинг';

  @override
  String get ui_484 => 'скорость';

  @override
  String get ui_485 => 'отбор';

  @override
  String get ui_486 => 'игра головой';

  @override
  String get ui_487 => 'План на матч изменён';

  @override
  String get ui_488 => 'Вернуть исходный';

  @override
  String get ui_489 => 'План на матч не изменён';

  @override
  String get ui_490 => 'Начать матч';

  @override
  String get ui_491 => 'Не удалось прочитать сохранение.';

  @override
  String get ui_492 => 'Расторгнуть';

  @override
  String get ui_493 => 'Игрок больше не в вашем клубе';

  @override
  String get ui_494 => 'Разговор и контракт';

  @override
  String get ui_495 => 'Мораль';

  @override
  String get ui_496 => 'Зарплата';

  @override
  String get ui_497 => 'Контракт';

  @override
  String get ui_498 => 'Обещание';

  @override
  String get ui_499 => 'Место в основе';

  @override
  String get ui_500 => 'Травма';

  @override
  String get ui_501 => 'Дисквал.';

  @override
  String get ui_502 => 'Разговор';

  @override
  String get ui_503 => 'Похвалить';

  @override
  String get ui_504 => 'Поддержать';

  @override
  String get ui_505 => 'Покритиковать';

  @override
  String get ui_506 => 'Пообещать основу';

  @override
  String get ui_507 => 'Обсудить продление';

  @override
  String get ui_508 => 'Расторгнуть контракт';

  @override
  String get ui_509 =>
      'Разговоры с игроком доступны раз в неделю. Переговоры по контракту можно начинать в любой момент.';

  @override
  String get ui_510 => 'Сейчас';

  @override
  String get ui_511 => 'Контракт до';

  @override
  String get ui_512 => 'Запрос';

  @override
  String get ui_513 => 'Срок';

  @override
  String get ui_514 => 'Ваше предложение';

  @override
  String get ui_515 => 'Уменьшить зарплату';

  @override
  String get ui_516 => 'Увеличить зарплату';

  @override
  String get ui_517 => 'Предложить требуемое';

  @override
  String get ui_518 => 'Предложить контракт';

  @override
  String get ui_519 => 'Вратари';

  @override
  String get ui_520 => 'Защита';

  @override
  String get ui_521 => 'Полузащита';

  @override
  String get ui_522 => 'Атака';

  @override
  String get ui_523 => 'Поиск игрока';

  @override
  String get ui_524 => 'По рейтингу';

  @override
  String get ui_525 => 'По имени';

  @override
  String get ui_526 => 'По возрасту';

  @override
  String get ui_527 => 'По стоимости';

  @override
  String get ui_528 => 'По зарплате';

  @override
  String get ui_529 => 'По контракту';

  @override
  String get ui_530 => 'Поз';

  @override
  String get ui_531 => 'Игрок';

  @override
  String get ui_532 => 'Возр';

  @override
  String get ui_533 => 'Рейт';

  @override
  String get ui_534 => 'Стоим.';

  @override
  String get ui_535 => 'З/п';

  @override
  String get ui_536 => 'Нет игроков по фильтру';

  @override
  String get ui_537 => 'Выберите игрока';

  @override
  String get ui_538 => 'Вратарские навыки';

  @override
  String get ui_539 => 'Техника';

  @override
  String get ui_540 => 'Ментальность';

  @override
  String get ui_541 => 'Физика';

  @override
  String get ui_542 => 'Потенциал';

  @override
  String get ui_543 => 'Сгенерирован';

  @override
  String get ui_544 => 'В аренде';

  @override
  String get ui_545 => 'Контракт истекает';

  @override
  String get ui_546 => 'Обещание: основа';

  @override
  String get ui_547 => 'Позиция';

  @override
  String get ui_548 => 'Стоимость';

  @override
  String get ui_549 => 'Статус контракта';

  @override
  String get ui_550 => 'Рост';

  @override
  String get ui_551 => 'Вес';

  @override
  String get ui_552 => 'Нога';

  @override
  String get ui_553 => 'Номер';

  @override
  String get ui_554 => 'В основе';

  @override
  String get ui_555 => 'Минуты';

  @override
  String get ui_556 => 'Ср. рейтинг';

  @override
  String get ui_557 => 'Ассисты';

  @override
  String get ui_558 => 'ЖК';

  @override
  String get ui_559 => 'КК';

  @override
  String get ui_560 => 'Действия';

  @override
  String get ui_561 => 'Россия';

  @override
  String get ui_562 => 'Бразилия';

  @override
  String get ui_563 => 'Аргентина';

  @override
  String get ui_564 => 'Хорватия';

  @override
  String get ui_565 => 'Сербия';

  @override
  String get ui_566 => 'США';

  @override
  String get ui_567 => 'Япония';

  @override
  String get ui_568 => 'Марокко';

  @override
  String get ui_569 => 'Сенегал';

  @override
  String get ui_570 => 'Тренер';

  @override
  String get ui_571 => 'Сбросить ракурс';

  @override
  String get ui_572 => 'Глобус Европы';

  @override
  String get ui_573 =>
      'Вращайте глобус перетаскиванием и нажмите на страну, чтобы выбрать лигу и клуб';

  @override
  String get ui_574 => 'Назад в главное меню';

  @override
  String get ui_575 => 'Выберите страну, лигу и клуб для начала карьеры';

  @override
  String get ui_576 => 'Страны';

  @override
  String get ui_577 => '1 лига · выберите турнир';

  @override
  String get ui_578 => 'Другая страна';

  @override
  String get ui_579 => 'Для этой страны пока нет лиг';

  @override
  String get ui_580 => 'Назад к выбору лиги';

  @override
  String get ui_581 => 'Имя тренера';

  @override
  String get ui_582 => 'Случайный клуб';

  @override
  String get ui_583 => 'Поиск клуба';

  @override
  String get ui_584 => 'По репутации';

  @override
  String get ui_585 => 'По составу';

  @override
  String get ui_586 => 'По бюджету';

  @override
  String get ui_587 => 'По названию';

  @override
  String get ui_588 => 'Клубы не найдены';

  @override
  String get ui_589 => 'Выберите клуб';

  @override
  String get ui_590 => 'Любой из 120 клубов — старт карьеры без ограничений';

  @override
  String get ui_591 => 'репутация';

  @override
  String get ui_592 => 'Лучшие игроки';

  @override
  String get ui_593 => 'Начать карьеру';

  @override
  String get ui_594 => 'бюджет';

  @override
  String get ui_595 => 'Вратарю доступно одно указание.';

  @override
  String get ui_596 =>
      'Можно выбрать не больше двух указаний. Снимите одно из активных.';

  @override
  String get ui_597 =>
      'Персональная опека настраивается перед конкретным матчем: соперник ещё не определён.';

  @override
  String get ui_598 => 'Кого персонально опекать?';

  @override
  String get ui_599 => 'открывает возможности и цену указаний';

  @override
  String get ui_600 => 'РОЛЬ В СХЕМЕ';

  @override
  String get ui_601 => 'Ввод: короткий';

  @override
  String get ui_602 => 'Ввод: длинный';

  @override
  String get ui_603 =>
      'Наведите на указание, чтобы увидеть эффект и цену. Активные указания отмечаются на поле.';

  @override
  String get ui_604 => 'Переставить';

  @override
  String get ui_605 => 'Защ';

  @override
  String get ui_606 => 'Под';

  @override
  String get ui_607 => 'Атк';

  @override
  String get ui_608 => 'Сбалансированный';

  @override
  String get ui_609 => 'Высокий прессинг';

  @override
  String get ui_610 => 'Низкий блок';

  @override
  String get ui_611 => 'Быстрый фланговый футбол';

  @override
  String get ui_612 =>
      'Выберите игрока из запаса или резерва, чтобы занять слот.';

  @override
  String get ui_613 =>
      'Выберите игрока из списка справа, чтобы поставить его на скамейку.';

  @override
  String get ui_614 =>
      'Нельзя оставить стартовый состав из 10 игроков: нет доступной замены.';

  @override
  String get ui_615 =>
      'Состав подобран автоматически с учётом пригодности и свежести.';

  @override
  String get ui_616 => 'Заполните стартовый состав: нужно 11 игроков.';

  @override
  String get ui_617 => 'В составе или на скамейке есть повторяющиеся игроки.';

  @override
  String get ui_618 =>
      'Игрок не может быть одновременно в составе и на скамейке.';

  @override
  String get ui_619 =>
      'Уберите травмированных или дисквалифицированных игроков.';

  @override
  String get ui_620 => 'Тактика сохранена.';

  @override
  String get ui_621 => 'Автоподбор состава';

  @override
  String get ui_622 => 'Применить к матчу';

  @override
  String get ui_623 => 'Установки';

  @override
  String get ui_624 => 'Штаб';

  @override
  String get ui_625 => 'Сравнение';

  @override
  String get ui_626 => 'СТАРТОВЫЙ СОСТАВ';

  @override
  String get ui_627 =>
      'Нажмите на игрока на поле — откроется карточка с ролью и указаниями. Перетаскивайте игроков или выбирайте их нажатием.';

  @override
  String get ui_628 => 'Вр';

  @override
  String get ui_629 => 'Пз';

  @override
  String get ui_630 => 'Нап';

  @override
  String get ui_631 => 'Все доступные игроки — в стартовом составе.';

  @override
  String get ui_632 => 'скам.';

  @override
  String get ui_633 => 'запас';

  @override
  String get ui_634 => 'Модель не нашла заметных улучшений для текущего плана.';

  @override
  String get ui_635 =>
      'Рекомендации ниже проверены тактической моделью — состав и установки можно применить сразу.';

  @override
  String get ui_636 => 'Применить вариант';

  @override
  String get ui_637 =>
      'Тактика соответствует составу: критичных несоответствий ролей и качеств нет.';

  @override
  String get ui_638 => 'сейчас';

  @override
  String get ui_639 => 'текущей тактики';

  @override
  String get ui_640 => 'Текущая тактика';

  @override
  String get ui_641 => '+ Сохранить черновик';

  @override
  String get ui_642 => 'Удалить';

  @override
  String get ui_643 => 'Схема';

  @override
  String get ui_644 => 'Прессинг';

  @override
  String get ui_645 => 'Темп';

  @override
  String get ui_646 => 'Ширина';

  @override
  String get ui_647 => 'Стиль паса';

  @override
  String get ui_648 => 'Линия обороны';

  @override
  String get ui_649 => 'Акцент атаки';

  @override
  String get ui_650 => 'xG за матч';

  @override
  String get ui_651 => 'xG соперника';

  @override
  String get ui_652 => 'Владение, %';

  @override
  String get ui_653 => 'Шанс победы, %';

  @override
  String get ui_654 => 'Знакомство с тактикой, %';

  @override
  String get ui_655 => 'Модель: разница в пределах погрешности';

  @override
  String get ui_656 => 'Черновик сброшен к текущей тактике.';

  @override
  String get ui_657 => 'Сбросить к текущей';

  @override
  String get ui_658 => 'Сохранить как основную';

  @override
  String get ui_659 => 'ПРЕСЕТЫ';

  @override
  String get ui_660 => 'Сохранить вариант тактики';

  @override
  String get ui_661 => 'Название варианта';

  @override
  String get ui_662 => 'Сохранить вариант';

  @override
  String get ui_663 => 'Перетащите или нажмите';

  @override
  String get ui_664 => 'Как в команде';

  @override
  String get ui_665 => 'Игрок тренируется по общему фокусу команды.';

  @override
  String get ui_666 =>
      'Лёгкая нагрузка: игроки быстрее восстанавливают физику, но прогрессируют медленнее.';

  @override
  String get ui_667 =>
      'Интенсивная нагрузка: тренировочный прогресс выше, но физика снижается быстрее.';

  @override
  String get ui_668 =>
      'Обычная нагрузка: сбалансированное соотношение прогресса и восстановления.';

  @override
  String get ui_669 => 'Академия';

  @override
  String get ui_670 => 'Скауты';

  @override
  String get ui_671 => 'Фокус тренировок';

  @override
  String get ui_672 => 'Интенсивность';

  @override
  String get ui_673 => 'Совет штаба';

  @override
  String get ui_674 => 'Академия и молодёжь';

  @override
  String get ui_675 => 'Игроков до 20';

  @override
  String get ui_676 => 'Выпускников академии';

  @override
  String get ui_677 => 'Лучший потенциал';

  @override
  String get ui_678 => 'Молодёжная лига';

  @override
  String get ui_679 =>
      'Нажмите на игрока справа, чтобы выбрать индивидуальную программу развития.';

  @override
  String get ui_680 => 'В клубе нет игроков до 20 лет';

  @override
  String get ui_681 => 'Миссия не нашла подходящих целей.';

  @override
  String get ui_682 => 'БЫСТРЫЙ ОБЗОР ШТАБА';

  @override
  String get ui_683 =>
      'Скауты не нашли доступных усилений под текущие задачи и бюджет.';

  @override
  String get ui_684 => 'Свободный агент';

  @override
  String get ui_685 => 'В команде нет игроков';

  @override
  String get ui_686 => 'Заявка';

  @override
  String get ui_687 => 'Рекомендации';

  @override
  String get ui_688 => 'Предложения';

  @override
  String get ui_689 => 'История';

  @override
  String get ui_690 => 'Свободно в зарплатах';

  @override
  String get ui_691 => 'ВРТ';

  @override
  String get ui_692 => 'ЗАЩ';

  @override
  String get ui_693 => 'ПОЛ';

  @override
  String get ui_694 => 'НАП';

  @override
  String get ui_695 => 'Свободные';

  @override
  String get ui_696 => 'Наблюдение';

  @override
  String get ui_697 => 'Игроки не найдены';

  @override
  String get ui_698 =>
      'Поиск и фильтры слева. Свободных агентов можно подписывать даже при закрытом окне.';

  @override
  String get ui_699 => 'В НАБЛЮДЕНИИ';

  @override
  String get ui_700 => 'Рейтинг';

  @override
  String get ui_701 => 'Цена';

  @override
  String get ui_702 => 'Цена клуба';

  @override
  String get ui_703 => 'бесплатно';

  @override
  String get ui_704 => 'Запросит';

  @override
  String get ui_705 =>
      'Игрок находится в аренде — переход невозможен до окончания аренды.';

  @override
  String get ui_706 =>
      'Трансферное окно закрыто. Доступны только свободные агенты.';

  @override
  String get ui_707 =>
      'Заявка заполнена (30 игроков). Сначала продайте или отпустите игрока.';

  @override
  String get ui_708 => 'Купить';

  @override
  String get ui_709 => 'Арендовать';

  @override
  String get ui_710 => 'Обмен';

  @override
  String get ui_711 => 'Открыть профиль игрока';

  @override
  String get ui_712 => 'Убрать из наблюдения';

  @override
  String get ui_713 => 'В список наблюдения';

  @override
  String get ui_714 => 'Лучше искать более подходящую цель на эту позицию.';

  @override
  String get ui_715 => 'Сделка станет возможной после устранения причин выше.';

  @override
  String get ui_716 =>
      'Игрок сразу займёт место в основе и поднимет уровень позиции.';

  @override
  String get ui_717 => 'Добавит конкуренцию и глубину состава на позиции.';

  @override
  String get ui_718 =>
      'Вложение в будущее: со временем может вырасти в основного игрока.';

  @override
  String get ui_719 => 'Управление игроком доступно в разделе «Состав».';

  @override
  String get ui_720 => 'В клубе нет игроков';

  @override
  String get ui_721 =>
      'Выставляйте игроков на трансфер или в аренду — клубы пришлют предложения во вкладке «Предложения».';

  @override
  String get ui_722 => 'НА ТРАНСФЕРЕ';

  @override
  String get ui_723 => 'В АРЕНДУ';

  @override
  String get ui_724 => 'В АРЕНДЕ';

  @override
  String get ui_725 => 'Снять с трансфера';

  @override
  String get ui_726 => 'Выставить на трансфер';

  @override
  String get ui_727 => 'Снять с аренды';

  @override
  String get ui_728 => 'Выставить в аренду';

  @override
  String get ui_729 =>
      'Трансферное окно закрыто. Выставить игрока можно, но предложения клубов появятся после открытия окна.';

  @override
  String get ui_730 => 'Предложений пока нет';

  @override
  String get ui_731 =>
      'Выставьте игроков на трансфер или в аренду во вкладке «Мои игроки» и продвигайте дни — клубы сделают предложения.';

  @override
  String get ui_732 =>
      'Трансферное окно закрыто. Предложения появятся после открытия окна (1 января).';

  @override
  String get ui_733 => 'Сделок пока нет';

  @override
  String get ui_734 => 'Аренда';

  @override
  String get ui_735 => 'без доплаты';

  @override
  String get ui_736 => 'без компенсации';

  @override
  String get ui_737 => 'Свободный';

  @override
  String get ui_738 => 'АР';

  @override
  String get ui_739 => ' без доплаты';

  @override
  String get ui_740 => 'ОБМЕН';

  @override
  String get ui_741 => 'АРЕНДА';

  @override
  String get ui_742 => 'ТРАНСФЕР';

  @override
  String get ui_743 => 'Принять';

  @override
  String get ui_744 => 'Введите корректную сумму и зарплату цифрами.';

  @override
  String get ui_745 => 'Сумма трансфера';

  @override
  String get ui_746 => 'Уменьшить сумму';

  @override
  String get ui_747 => 'Сумма';

  @override
  String get ui_748 => 'Увеличить сумму';

  @override
  String get ui_749 => 'Зарплата в неделю';

  @override
  String get ui_750 => 'Оплата сразу';

  @override
  String get ui_751 => 'Селл-он: нет';

  @override
  String get ui_752 => 'Бонус: нет';

  @override
  String get ui_753 => 'Подписать контракт';

  @override
  String get ui_754 => 'Предложить';

  @override
  String get ui_755 => 'Возраст';

  @override
  String get ui_756 => 'Зарплата игрока';

  @override
  String get ui_757 => 'Ваша доля';

  @override
  String get ui_758 => 'Свободно';

  @override
  String get ui_759 => 'Доля зарплаты';

  @override
  String get ui_760 => 'Запросить аренду';

  @override
  String get ui_761 => 'млн';

  @override
  String get ui_762 => 'тыс';

  @override
  String get ui_763 => 'Выберите своего игрока для обмена.';

  @override
  String get ui_764 => 'Введите корректную сумму доплаты.';

  @override
  String get ui_765 => 'Ваш игрок на выход';

  @override
  String get ui_766 => 'В составе нет игроков для обмена';

  @override
  String get ui_767 => 'Доплата';

  @override
  String get ui_768 => 'Доплачиваете вы';

  @override
  String get ui_769 => 'Доплачивают вам';

  @override
  String get ui_770 => 'Без доплаты';

  @override
  String get ui_771 => 'Сумма доплаты';

  @override
  String get ui_772 => 'Рассчитать по стоимости игроков';

  @override
  String get ui_773 => 'Предложить обмен';

  @override
  String get ui_774 => 'Финалов';

  @override
  String get ui_775 => 'Поражений в финалах';

  @override
  String get ui_776 => 'Текущий сезон';

  @override
  String get ui_777 => 'победа';

  @override
  String get ui_778 => 'Годы побед';

  @override
  String get ui_779 => 'Пока нет побед в этом турнире.';

  @override
  String get ui_780 => 'Финалы';

  @override
  String get ui_781 => 'Финалов пока не было.';

  @override
  String get ui_782 =>
      'Годы до старта карьеры — восстановленная базовая история клуба.';

  @override
  String get ui_783 => 'Всего трофеев';

  @override
  String get ui_784 => 'Лучшее место в лиге';

  @override
  String get ui_785 => 'Крупнейшая победа';

  @override
  String get ui_786 => 'Крупнейшее поражение';

  @override
  String get ui_787 => 'Лучший бомбардир';

  @override
  String get ui_788 =>
      'Большие победы и поражения считаются по матчам текущего сезона; лучший бомбардир и место — с учётом архива карьеры.';

  @override
  String get ui_789 => 'Трофеи клуба';

  @override
  String get ui_790 => 'Ваши трофеи';

  @override
  String get ui_791 => 'В этом сезоне';

  @override
  String get ui_792 => 'Рекорды';

  @override
  String get ui_793 =>
      'Только трофеи вашего клуба: реальная история на начало сезона 2025/26 и победы в вашей карьере.';

  @override
  String get ui_794 => 'Изображения трофеев: Images by Woopicx.com';

  @override
  String get ui_795 => 'Трофейная комната';

  @override
  String get ui_796 => 'У клуба пока нет трофеев';

  @override
  String get ui_797 =>
      'Выиграйте чемпионат, национальный кубок или еврокубок — и они появятся здесь.';

  @override
  String get ui_798 => 'Пока без титулов';

  @override
  String get ui_799 => 'В ЭТОМ СЕЗОНЕ';

  @override
  String get ui_800 => 'У вас уже установлена последняя версия.';

  @override
  String get ui_801 => 'Не удалось проверить обновления.';

  @override
  String get ui_802 => 'Скачать обновление?';

  @override
  String get ui_803 => 'Загрузка завершена. Запускаю установщик…';

  @override
  String get ui_804 => 'Подтвердите установку в системном окне Android.';

  @override
  String get ui_805 => 'Загрузка обновления отменена.';

  @override
  String get ui_806 => 'Обновления и приложение';

  @override
  String get ui_807 => 'Подготовка обновления…';

  @override
  String get ui_808 =>
      'Проверьте наличие новой версии на GitHub Releases. APK загружается с проверкой размера и SHA-256.';

  @override
  String get ui_809 => 'Проверка…';

  @override
  String get ui_810 => 'Календарь';

  @override
  String get ui_811 => 'Трофеи';

  @override
  String get ui_812 => 'Совет';

  @override
  String get ui_813 => 'Тренировки сохранены';

  @override
  String get ui_814 => 'МОЙ КЛУБ';

  @override
  String get ui_815 => 'Место';

  @override
  String get ui_816 => 'Очки';

  @override
  String get ui_817 => 'Игры';

  @override
  String get ui_818 => 'Сила состава';

  @override
  String get ui_819 => 'Матчей в этом сезоне нет';

  @override
  String get ui_820 => 'Статистика клуба за сезон';

  @override
  String get ui_821 => 'Игроков с матчами';

  @override
  String get ui_822 => 'Выходов';

  @override
  String get ui_823 => 'Лучшие игроки по среднему рейтингу';

  @override
  String get ui_824 => 'Игроки ещё не выходили на поле в этом сезоне';

  @override
  String get ui_825 => 'Сделок в этой карьере не было';

  @override
  String get ui_826 => 'История появится после завершения первого сезона.';

  @override
  String get ui_827 => 'Клуб не попал в призовые строки архива.';

  @override
  String get ui_828 => 'гола';

  @override
  String get ui_829 => 'голов';

  @override
  String get ui_830 => 'ассист';

  @override
  String get ui_831 => 'ассиста';

  @override
  String get ui_832 => 'ассистов';

  @override
  String get ui_833 => 'ПОЗ';

  @override
  String get ui_834 => 'ИГРОК';

  @override
  String get ui_835 => 'РЕЙТ';

  @override
  String get ui_836 => 'Г';

  @override
  String get ui_837 => 'А';

  @override
  String get ui_838 => 'Турнир не найден';

  @override
  String get ui_839 => 'Сетка';

  @override
  String get ui_840 => 'Ассистенты';

  @override
  String get ui_841 => 'Таблица общего этапа';

  @override
  String get ui_842 => 'Турнирная таблица';

  @override
  String get ui_843 => 'Таблица пока недоступна';

  @override
  String get ui_844 => 'Календарь турнира пока не сформирован';

  @override
  String get ui_845 => 'Сетка пока не сформирована';

  @override
  String get ui_846 => 'Статистика появится после первых матчей турнира.';

  @override
  String get ui_847 => 'голы';

  @override
  String get ui_848 => 'ассисты';

  @override
  String get ui_849 => 'М';

  @override
  String get ui_850 => 'Матч не найден';

  @override
  String get ui_851 => 'Матч ещё не сыгран';

  @override
  String get ui_852 => 'Ход матча';

  @override
  String get ui_853 => 'Подробности матча недоступны — сохранён только счёт.';

  @override
  String get ui_854 => 'Составы';

  @override
  String get ui_855 => 'Составы сохраняются для матчей вашего клуба.';

  @override
  String get ui_856 => 'Голов и карточек не было';

  @override
  String get ui_857 => 'Профиль игрока';

  @override
  String get ui_858 => 'Игрок не найден в текущей карьере';

  @override
  String get ui_859 =>
      'Молодёжная команда: игрок ещё не переведён в основной состав.';

  @override
  String get ui_860 => 'В основу';

  @override
  String get ui_861 => 'Предложить трансфер';

  @override
  String get ui_862 => 'Статистика по турнирам';

  @override
  String get ui_863 =>
      'Разбивка по турнирам появится после матчей в этой карьере. Ниже — суммарная статистика.';

  @override
  String get ui_864 => 'Итого';

  @override
  String get ui_865 => 'Матчей в этом сезоне пока нет.';

  @override
  String get ui_866 => 'Переходов в этой карьере не было.';

  @override
  String get ui_867 =>
      'Игрок ещё не накопил совместных минут с партнёрами — сыгранность появится по ходу сезона.';

  @override
  String get ui_868 => 'ТУРНИР';

  @override
  String get ui_869 => 'МИН';

  @override
  String get ui_870 => 'Чемпионат';

  @override
  String get ui_871 => 'Национальный кубок';

  @override
  String get ui_872 => 'Еврокубок';

  @override
  String get ui_873 => 'Европа';

  @override
  String get ui_874 => 'Турниры и мир';

  @override
  String get ui_875 => 'Поиск клуба или игрока по всей Европе';

  @override
  String get ui_876 => 'Очистить';

  @override
  String get ui_877 => 'Национальные кубки';

  @override
  String get ui_878 =>
      'Сегодня матчей нет — вернитесь в главное меню карьеры и нажмите «Играть».';

  @override
  String get ui_879 => 'К турниру';

  @override
  String get ui_880 => 'Голов пока нет — сыграйте первые туры.';

  @override
  String get ui_881 => 'Ассистов пока нет — сыграйте первые туры.';

  @override
  String get ui_882 => 'Лучшие бомбардиры Европы (все турниры)';

  @override
  String get ui_883 => 'Главные новости';

  @override
  String get ui_884 => 'Бомбардиры появятся после первых туров.';

  @override
  String get ui_885 => 'Новостей пока нет.';

  @override
  String get ui_886 =>
      'История чемпионов появится после завершения первого сезона.';

  @override
  String get ui_887 => 'Чемпионы';

  @override
  String get ui_888 => 'Не указан адрес облака или логин.';

  @override
  String get ui_889 => 'Основной сейв повреждён, загружена резервная копия.';

  @override
  String get ui_890 =>
      'Не удалось прочитать сохранение: файл не найден или повреждён.';

  @override
  String get ui_891 => 'Не удалось импортировать сохранение: повреждённый код.';

  @override
  String get ui_892 => 'GitHub API временно ограничил запросы';

  @override
  String get ui_893 => 'Не удалось разобрать список релизов GitHub';

  @override
  String get ui_894 => 'В ленте GitHub нет релизов game-v*';

  @override
  String get ui_895 => 'В релизе нет корректного update.json';

  @override
  String get ui_896 =>
      'В манифесте обновления отсутствует корректный SHA-256 — загрузка запрещена.';

  @override
  String get ui_897 =>
      'Файл слишком мал — похоже, скачалась страница вместо APK';

  @override
  String get ui_898 => 'SHA-256 не совпал: файл повреждён или подменён';

  @override
  String get ui_899 =>
      'Разрешите установку из этого источника и нажмите «Установить» ещё раз.';

  @override
  String get ui_900 => 'Таймаут соединения с GitHub';

  @override
  String get ui_901 => 'Нет соединения с интернетом';

  @override
  String ui_902(String p0) {
    return 'Ошибка симуляции дня: $p0';
  }

  @override
  String ui_903(String p0) {
    return 'Ошибка симуляции сезона: $p0';
  }

  @override
  String ui_904(String p0) {
    return 'Ошибка подготовки дня матча: $p0';
  }

  @override
  String ui_905(String p0) {
    return 'Ошибка завершения матча: $p0';
  }

  @override
  String ui_906(String p0) {
    return 'Ошибка перехода сезона: $p0';
  }

  @override
  String ui_907(String p0) {
    return 'Не удалось принять предложение: $p0';
  }

  @override
  String ui_908(String p0) {
    return 'Не удалось сохранить: $p0';
  }

  @override
  String ui_909(String p0) {
    return 'Автосохранение не удалось: $p0';
  }

  @override
  String ui_910(String p0) {
    return 'Тактика обновлена: $p0';
  }

  @override
  String ui_911(String p0) {
    return 'Фокус тренировок: $p0';
  }

  @override
  String ui_912(String p0, String p1, String p2) {
    return '$p0 · $p1 · доверие совета $p2%';
  }

  @override
  String ui_913(String p0, String p1, String p2) {
    return 'Уровень команды $p0, игроков в заявке $p1, трансферный бюджет $p2.';
  }

  @override
  String ui_914(String p0, String p1, String p2) {
    return 'Свободно в зарплатном бюджете $p0/нед (ведомость $p1 из $p2).';
  }

  @override
  String ui_915(String p0, String p1, String p2, String p3) {
    return '$p0 ($p1): $p2. Совет: $p3.';
  }

  @override
  String ui_916(String p0, String p1) {
    return 'Совет: $p0 — $p1';
  }

  @override
  String ui_917(String p0) {
    return 'Текущий фокус: $p0.';
  }

  @override
  String ui_918(String p0) {
    return 'Включить «$p0»';
  }

  @override
  String ui_919(String p0, String p1, String p2) {
    return 'Доверие совета: $p0%. Цель: $p1 (не ниже $p2-го места).';
  }

  @override
  String ui_920(String p0, String p1, String p2) {
    return 'Прогноз: через 3 месяца баланс $p0 ($p1$p2/мес).';
  }

  @override
  String ui_921(String p0) {
    return 'Тактика: $p0';
  }

  @override
  String ui_922(String p0, String p1) {
    return 'Оценка против $p0$p1.';
  }

  @override
  String ui_923(String p0, String p1, String p2, String p3) {
    return 'Прогноз модели: xG $p0 — $p1, владение $p2%, победа $p3%.';
  }

  @override
  String ui_924(String p0) {
    return 'Сильно: $p0';
  }

  @override
  String ui_925(String p0) {
    return 'Слабо: $p0';
  }

  @override
  String ui_926(String p0, String p1, String p2, String p3) {
    return 'Вариант $p0: $p1 — $p2 $p3';
  }

  @override
  String ui_927(String p0) {
    return 'Применить вариант $p0';
  }

  @override
  String ui_928(String p0) {
    return 'Итоговое место — не ниже $p0-го.';
  }

  @override
  String ui_929(String p0) {
    return '$p0-е';
  }

  @override
  String ui_930(String p0) {
    return 'Топ-$p0';
  }

  @override
  String ui_931(String p0) {
    return 'Доверие совета · $p0%';
  }

  @override
  String get ui_932 =>
      'В конце сезона совет оценивает итоговое место относительно цели. Выполнение цели повышает доверие и приносит бонус к трансферному бюджету. Невыполнение цели снижает доверие; при низком доверии, провале сезона или вылете тренер может быть уволен.';

  @override
  String ui_933(String p0) {
    return '$p0/нед';
  }

  @override
  String ui_934(String p0, String p1, String p2, String p3) {
    return 'Зал славы Coach Career: $p0 $p1 и $p2 $p3 во главе клубов.';
  }

  @override
  String ui_935(String p0) {
    return 'Клубы в карьере · $p0';
  }

  @override
  String ui_936(String p0, String p1) {
    return 'Завершено сезонов: $p0. Текущий сезон: $p1.';
  }

  @override
  String ui_937(String p0) {
    return 'Трофеи тренера · $p0';
  }

  @override
  String ui_938(String p0, String p1) {
    return 'Достижения · $p0/$p1';
  }

  @override
  String ui_939(String p0) {
    return '$p0 см';
  }

  @override
  String ui_940(String p0) {
    return 'Раунд $p0';
  }

  @override
  String ui_941(String p0, String p1) {
    return ' · пен. $p0:$p1';
  }

  @override
  String ui_942(String p0, String p1) {
    return '$p0 · сумма$p1';
  }

  @override
  String ui_943(String p0) {
    return '$p0 · первый матч';
  }

  @override
  String ui_944(String p0) {
    return 'Рейтинг $p0';
  }

  @override
  String ui_945(String p0) {
    return 'Путь к финалу · $p0';
  }

  @override
  String ui_946(String p0) {
    return 'Сетка кубка · $p0';
  }

  @override
  String ui_947(String p0) {
    return 'В этом сохранении розыгрыш $p0 начнётся в следующем сезоне.';
  }

  @override
  String ui_948(String p0, String p1, String p2) {
    return '$p0 (пен. $p1:$p2)';
  }

  @override
  String ui_949(String p0) {
    return 'Розыгрыш $p0 в этом сохранении начнётся в следующем сезоне.';
  }

  @override
  String ui_950(String p0, String p1, String p2) {
    return '$p0 не участвует в $p1 в сезоне $p2.';
  }

  @override
  String ui_951(String p0) {
    return 'Победитель $p0!';
  }

  @override
  String ui_952(String p0) {
    return 'Клуб выиграл турнир и получил призовые €$p0 млн.';
  }

  @override
  String ui_953(String p0) {
    return 'Общий этап: $p0-е место — в плей-офф не попали.';
  }

  @override
  String ui_954(String p0, String p1) {
    return ' (пен. $p0:$p1)';
  }

  @override
  String ui_955(String p0, String p1) {
    return ' · сумма $p0:$p1';
  }

  @override
  String ui_956(String p0, String p1) {
    return 'Бюджет $p0/нед · свободно $p1/нед';
  }

  @override
  String ui_957(String p0, String p1, String p2, String p3, String p4) {
    return 'Стадион: $p0 из $p1 зрителей · матчевый день $p2/мес · прогноз $p3$p4/мес';
  }

  @override
  String ui_958(String p0, String p1, String p2, String p3) {
    return '$p0 · $p1 $p2 до $p3';
  }

  @override
  String get ui_959 =>
      'Доходы: ТВ, спонсоры и коммерция. Расходы: зарплаты (ежемесячно), трансферы и компенсации. Модернизация инфраструктуры оплачивается с баланса клуба.';

  @override
  String ui_960(String p0, String p1) {
    return '$p0/год · осталось сезонов: $p1';
  }

  @override
  String ui_961(String p0, String p1, String p2) {
    return '$p0/год · $p1 сез. · бонус $p2';
  }

  @override
  String ui_962(String p0, String p1, String p2) {
    return '$p0 · ур. $p1/$p2';
  }

  @override
  String ui_963(String p0) {
    return 'Леджер операций · $p0';
  }

  @override
  String get ui_964 =>
      'Будут обновлены составы лиг, календарь, аренды, контракты, бюджеты и развитие игроков. Совет директоров оценит итоги сезона.';

  @override
  String ui_965(String p0) {
    return 'Сезон $p0';
  }

  @override
  String ui_966(String p0) {
    return 'Возглавить $p0?';
  }

  @override
  String ui_967(String p0, String p1, String p2) {
    return 'Вы покинете $p0 и возглавите $p1 ($p2). Состав, тактика, трансферный список и задачи совета будут сброшены под новый клуб.';
  }

  @override
  String ui_968(String p0) {
    return 'Вы возглавили $p0';
  }

  @override
  String ui_969(String p0) {
    return 'Предложение от $p0 отклонено';
  }

  @override
  String ui_970(String p0, String p1) {
    return '$p0 · репутация тренера $p1%';
  }

  @override
  String ui_971(String p0, String p1, String p2) {
    return '$p0 · репутация тренера $p1% · $p2';
  }

  @override
  String ui_972(String p0, String p1) {
    return '$p0 · репутация клуба $p1';
  }

  @override
  String ui_973(String p0) {
    return 'Все матчи сезона $p0 симулированы. Нажмите «Начать новый сезон» — совет директоров оценит итоги, а составы лиг, календарь, аренды и игроки будут обновлены.';
  }

  @override
  String ui_974(String p0, String p1, String p2) {
    return '$p0: сыграно $p1 из $p2 матчей';
  }

  @override
  String ui_975(String p0, String p1) {
    return 'Лучший бомбардир: $p0 ($p1)';
  }

  @override
  String ui_976(String p0) {
    return 'Идёт симуляция дней: $p0. Следующий день — через мгновение…';
  }

  @override
  String ui_977(String p0) {
    return 'Симуляция остановлена: есть непрочитанные входящие ($p0).';
  }

  @override
  String ui_978(String p0) {
    return 'Сегодня матч: $p0. Симуляция остановлена перед матчем.';
  }

  @override
  String ui_979(String p0) {
    return 'Завтра матч: $p0. Симуляция остановлена перед матчем.';
  }

  @override
  String ui_980(String p0) {
    return '$p0 (дома)';
  }

  @override
  String ui_981(String p0) {
    return '$p0 (в гостях)';
  }

  @override
  String ui_982(String p0) {
    return 'Доверие $p0%';
  }

  @override
  String ui_983(String p0, String p1) {
    return 'Цель: $p0 (не ниже $p1-го места)';
  }

  @override
  String ui_984(String p0) {
    return 'ТРОФЕЙНАЯ КОМНАТА · $p0';
  }

  @override
  String ui_985(String p0) {
    return 'В этом сезоне пополнение: +$p0. Открыть витрину кубков';
  }

  @override
  String ui_986(String p0) {
    return 'Возглавить $p0';
  }

  @override
  String ui_987(String p0) {
    return 'Турнирная таблица · $p0';
  }

  @override
  String ui_988(String p0) {
    return 'Тур $p0';
  }

  @override
  String ui_989(String p0) {
    return 'Пауза: $p0';
  }

  @override
  String ui_990(String p0, String p1) {
    return 'ДАННЫЕ ДВИЖКА · $p0 — $p1';
  }

  @override
  String ui_991(String p0, String p1) {
    return 'Соперник чаще входит в финальную треть через $p0 ($p1 раз).';
  }

  @override
  String ui_992(String p0) {
    return 'Мы чаще входим через $p0.';
  }

  @override
  String ui_993(String p0, String p1) {
    return 'СОСТАВ · $p0 · ЗАМЕНЫ $p1/5';
  }

  @override
  String ui_994(String p0) {
    return 'АЛЬТЕРНАТИВА · $p0';
  }

  @override
  String ui_995(String p0) {
    return 'Экспертная оценка · $p0';
  }

  @override
  String ui_996(String p0, String p1) {
    return 'Изменение вступит в силу с ближайшего возобновления. Через $p0 минут помощник проверит эффект по метрике: $p1.';
  }

  @override
  String ui_997(
    String p0,
    String p1,
    String p2,
    String p3,
    String p4,
    String p5,
    String p6,
  ) {
    return 'xG $p0 — $p1, удары $p2 (в створ $p3) — $p4 (в створ $p5), владение $p6%.';
  }

  @override
  String ui_998(String p0, String p1) {
    return 'Входы соперника по коридорам (левый/центр/правый): $p0. Наши потери в своей трети: $p1.';
  }

  @override
  String ui_999(String p0) {
    return 'Уставшие: $p0.';
  }

  @override
  String ui_1000(String p0) {
    return 'С жёлтой: $p0.';
  }

  @override
  String ui_1001(String p0) {
    return 'Уже сработало: $p0.';
  }

  @override
  String ui_1002(String p0, String p1) {
    return 'По ходу матча тактика менялась: $p0 $p1.';
  }

  @override
  String ui_1003(String p0) {
    return 'Сыгранность $p0%';
  }

  @override
  String ui_1004(String p0, String p1) {
    return 'xG соперника: $p0 → $p1';
  }

  @override
  String ui_1005(String p0, String p1, String p2, String p3) {
    return 'Владение: $p0% → $p1% · победа: $p2% → $p3%';
  }

  @override
  String ui_1006(String p0, String p1) {
    return 'Осталось замен: $p0 · $p1';
  }

  @override
  String ui_1007(String p0, String p1, String p2) {
    return '$p0 · силы $p1%$p2';
  }

  @override
  String ui_1008(String p0) {
    return '$p0 уступит место…';
  }

  @override
  String ui_1009(String p0, String p1) {
    return '$p0 → $p1. Замена вступит в силу при возобновлении.';
  }

  @override
  String ui_1010(String p0, String p1) {
    return 'Такт $p0/$p1';
  }

  @override
  String ui_1011(String p0, String p1) {
    return 'ТАКТ $p0 · $p1';
  }

  @override
  String ui_1012(String p0) {
    return 'Матч завершён$p0';
  }

  @override
  String ui_1013(String p0) {
    return 'На следующий матч: $p0';
  }

  @override
  String ui_1014(String p0, String p1, String p2) {
    return 'Силы $p0% · роль: $p1$p2';
  }

  @override
  String ui_1015(String p0) {
    return '$p0 новых';
  }

  @override
  String ui_1016(String p0) {
    return 'СЛУХ · $p0%';
  }

  @override
  String ui_1017(String p0) {
    return 'Другие взгляды на событие · $p0';
  }

  @override
  String ui_1018(String p0, String p1) {
    return 'Ещё $p0 $p1 по теме';
  }

  @override
  String ui_1019(String p0, String p1) {
    return 'Вопрос $p0 из $p1';
  }

  @override
  String ui_1020(String p0, String p1) {
    return 'Тон: $p0 · $p1';
  }

  @override
  String ui_1021(String p0) {
    return 'Ответов дано: $p0';
  }

  @override
  String ui_1022(String p0, String p1) {
    return '$p0 · прессинг: $p1';
  }

  @override
  String ui_1023(String p0) {
    return 'План обновлён: $p0';
  }

  @override
  String ui_1024(String p0, String p1) {
    return 'Подготовка к матчу · $p0 — $p1';
  }

  @override
  String ui_1025(String p0) {
    return 'Подготовка к матчу · Мы — $p0';
  }

  @override
  String ui_1026(String p0) {
    return 'Победа $p0';
  }

  @override
  String ui_1027(String p0) {
    return 'Ничья $p0';
  }

  @override
  String ui_1028(String p0) {
    return 'Поражение $p0';
  }

  @override
  String ui_1029(String p0, String p1, String p2, String p3, String p4) {
    return 'Темп: $p0 · ширина: $p1 · стиль паса: $p2 · линия: $p3 · акцент: $p4';
  }

  @override
  String ui_1030(String p0, String p1) {
    return 'В карьере остаётся $p0$p1.';
  }

  @override
  String ui_1031(String p0, String p1) {
    return 'Главный игрок соперника: $p0 — $p1.';
  }

  @override
  String ui_1032(String p0, String p1, String p2) {
    return 'Ожидаемая картина: наш xG $p0 против $p1, шанс победы $p2.';
  }

  @override
  String ui_1033(String p0, String p1) {
    return '$p0, рейтинг $p1';
  }

  @override
  String ui_1034(String p0) {
    return 'риск: $p0';
  }

  @override
  String ui_1035(String p0, String p1, String p2, String p3) {
    return 'Наш xG: $p0 → $p1 · их xG: $p2 → $p3';
  }

  @override
  String ui_1036(String p0, String p1, String p2, String p3) {
    return 'Шанс победы: $p0 → $p1 · владение: $p2 → $p3';
  }

  @override
  String ui_1037(String p0) {
    return 'Число справа — перевес нашей атаки над их обороной в коридоре (в пунктах рейтинга). $p0';
  }

  @override
  String ui_1038(String p0, String p1) {
    return '$p0 ($p1): травмирован.';
  }

  @override
  String ui_1039(String p0, String p1) {
    return '$p0 ($p1): дисквалифицирован.';
  }

  @override
  String ui_1040(String p0, String p1, String p2) {
    return '$p0 ($p1): устал (запас $p2%).';
  }

  @override
  String ui_1041(String p0, String p1) {
    return 'Вратарь $p0 слабоват в игре на выходах ($p1).';
  }

  @override
  String ui_1042(String p0, String p1) {
    return 'Вратарь $p0 нестабильно обрабатывает мяч ($p1).';
  }

  @override
  String ui_1043(String p0, String p1, String p2) {
    return 'Наименее сильный в обороне: $p0 ($p1, $p2).';
  }

  @override
  String ui_1044(String p0, String p1) {
    return 'сильная сторона — $p0 ($p1)';
  }

  @override
  String ui_1045(String p0, String p1) {
    return 'Уязвимое направление обороны соперника: $p0 (наш перевес $p1).';
  }

  @override
  String ui_1046(String p0) {
    return 'Расторгнуть контракт с $p0?';
  }

  @override
  String ui_1047(String p0) {
    return 'Игрок покинет клуб и станет свободным агентом. Компенсация составит примерно $p0.';
  }

  @override
  String ui_1048(String p0) {
    return '$p0 нед.';
  }

  @override
  String ui_1049(String p0) {
    return '$p0 матч(а)';
  }

  @override
  String ui_1050(String p0) {
    return 'Продление контракта · $p0';
  }

  @override
  String ui_1051(String p0) {
    return '$p0 лет';
  }

  @override
  String ui_1052(String p0, String p1) {
    return '$p0 · Тренер: $p1';
  }

  @override
  String ui_1053(String p0) {
    return 'Истекают: $p0';
  }

  @override
  String ui_1054(String p0) {
    return '$p0 кг';
  }

  @override
  String ui_1055(String p0, String p1) {
    return 'Контракт $p0: до $p1. Стоит обсудить продление в разделе «Действия».';
  }

  @override
  String ui_1056(String p0) {
    return 'Контракт: $p0';
  }

  @override
  String ui_1057(String p0) {
    return 'Страна $p0';
  }

  @override
  String ui_1058(String p0, String p1) {
    return '$p0 лиг · $p1 клубов';
  }

  @override
  String ui_1059(String p0) {
    return 'В игре доступны $p0 стран. Кликните по стране на глобусе или выберите из списка.';
  }

  @override
  String ui_1060(String p0) {
    return '$p0 лиги · выберите турнир';
  }

  @override
  String ui_1061(String p0, String p1) {
    return '$p0 · $p1 клубов';
  }

  @override
  String ui_1062(String p0, String p1, String p2) {
    return 'Сезон $p0 · $p1 лиг · $p2 клубов';
  }

  @override
  String ui_1063(String p0, String p1, String p2) {
    return 'Состав $p0 · Реп. $p1 · $p2';
  }

  @override
  String ui_1064(String p0, String p1) {
    return 'ИНДИВИДУАЛЬНЫЕ УКАЗАНИЯ · $p0/$p1';
  }

  @override
  String ui_1065(String p0, String p1) {
    return '$p0 Риск: $p1';
  }

  @override
  String ui_1066(String p0) {
    return 'Опека: $p0';
  }

  @override
  String ui_1067(String p0) {
    return '$p0: выберите слот на поле или на скамейке.';
  }

  @override
  String ui_1068(String p0) {
    return 'Пресет «$p0» применён к установкам.';
  }

  @override
  String ui_1069(String p0) {
    return 'Разбор штаба: $p0';
  }

  @override
  String ui_1070(String p0, String p1, String p2, String p3) {
    return 'Прогноз: xG $p0 — $p1, владение $p2%, победа $p3%.';
  }

  @override
  String ui_1071(String p0) {
    return 'Изменения: $p0';
  }

  @override
  String ui_1072(String p0) {
    return 'Применён вариант штаба: $p0. Нажмите «Сохранить», чтобы закрепить.';
  }

  @override
  String ui_1073(String p0) {
    return 'Вариант $p0';
  }

  @override
  String ui_1074(String p0) {
    return 'варианта «$p0»';
  }

  @override
  String ui_1075(String p0) {
    return 'Сравнение тактик: $p0 → черновик';
  }

  @override
  String ui_1076(String p0, String p1, String p2) {
    return '$p0 · $p1 · прессинг: $p2';
  }

  @override
  String ui_1077(String p0) {
    return 'Загружен вариант «$p0» в черновик.';
  }

  @override
  String ui_1078(String p0) {
    return 'Модель: черновик лучше $p0';
  }

  @override
  String ui_1079(String p0) {
    return 'Модель: черновик хуже $p0';
  }

  @override
  String ui_1080(String p0, String p1, String p2) {
    return 'Разница xG: $p0$p1 в пользу $p2.';
  }

  @override
  String ui_1081(String p0) {
    return 'Плюс: $p0';
  }

  @override
  String ui_1082(String p0) {
    return 'Минус: $p0';
  }

  @override
  String ui_1083(String p0) {
    return 'СКАМЕЙКА · $p0/7';
  }

  @override
  String ui_1084(String p0) {
    return 'Выбран: $p0';
  }

  @override
  String ui_1085(String p0) {
    return 'Индивидуально: $p0';
  }

  @override
  String ui_1086(String p0) {
    return 'Индивидуальная программа · $p0';
  }

  @override
  String ui_1087(String p0) {
    return '$p0 · обновление каждую неделю, по понедельникам';
  }

  @override
  String ui_1088(String p0, String p1) {
    return 'Рекомендуемый фокус: $p0 — $p1';
  }

  @override
  String ui_1089(String p0) {
    return 'Выбрать «$p0»';
  }

  @override
  String ui_1090(String p0) {
    return 'Прогресс игроков · $p0';
  }

  @override
  String get ui_1091 =>
      'Шкала показывает накопленный прогресс до следующего улучшения атрибута. Травмированные игроки не тренируются. Нажмите на игрока, чтобы назначить индивидуальную программу.';

  @override
  String get ui_1092 =>
      'Игроки до 20 лет — ближайший резерв клуба. Футболисты до 23 лет регулярно набирают игровой опыт в молодёжной команде, даже если редко выходят в основе, и поэтому быстрее прогрессируют. Индивидуальная программа помогает точечно развивать их сильные качества.';

  @override
  String ui_1093(String p0) {
    return '$p0-е место';
  }

  @override
  String get ui_1094 =>
      'И · О — сыгранные матчи и очки. Молодёжная команда играет еженедельно параллельно с основным составом.';

  @override
  String ui_1095(String p0) {
    return 'Молодёжь · $p0';
  }

  @override
  String ui_1096(String p0) {
    return 'Активные миссии: $p0';
  }

  @override
  String ui_1097(String p0, String p1) {
    return 'ОТЧЁТ МИССИИ · $p0 · $p1';
  }

  @override
  String ui_1098(String p0) {
    return 'Отчёт скаутов · $p0';
  }

  @override
  String get ui_1099 =>
      'Цели подобраны под потребности состава, трансферный и зарплатный бюджеты и репутацию клуба. Оценка скаута — примерный диапазон; длительные миссии дают более точный отчёт, но стоят денег и времени.';

  @override
  String ui_1100(String p0) {
    return 'Скаут · $p0';
  }

  @override
  String ui_1101(String p0, String p1, String p2) {
    return 'Стоимость миссии: $p0–$p1; срок $p2 дн.';
  }

  @override
  String ui_1102(String p0, String p1) {
    return 'Оценка скаута: $p0–$p1';
  }

  @override
  String ui_1103(String p0, String p1) {
    return 'Потенциал: $p0–$p1';
  }

  @override
  String ui_1104(String p0) {
    return 'Цена: $p0';
  }

  @override
  String ui_1105(String p0) {
    return 'Зарплата: $p0';
  }

  @override
  String ui_1106(String p0, String p1) {
    return '$p0 л. · пот. $p1';
  }

  @override
  String ui_1107(String p0) {
    return 'Травма $p0 нед.';
  }

  @override
  String ui_1108(String p0) {
    return '$p0 — игрок вашего клуба!';
  }

  @override
  String ui_1109(String p0) {
    return '$p0 переходит в ваш клуб на правах аренды.';
  }

  @override
  String ui_1110(String p0) {
    return 'Обмен с участием $p0 оформлен!';
  }

  @override
  String ui_1111(String p0) {
    return 'Предложения ($p0)';
  }

  @override
  String ui_1112(String p0) {
    return 'Рекомендации штаба · $p0';
  }

  @override
  String get ui_1113 =>
      'Цели подобраны под потребности состава, трансферный и зарплатный бюджеты и репутацию клуба. Оценка скаута — примерный диапазон рейтинга. Нажмите на игрока, чтобы открыть его на рынке.';

  @override
  String ui_1114(String p0) {
    return 'Потенциал: до $p0';
  }

  @override
  String ui_1115(String p0) {
    return 'Рынок · $p0';
  }

  @override
  String ui_1116(String p0, String p1) {
    return 'Желание игрока: $p0$p1.';
  }

  @override
  String ui_1117(String p0) {
    return 'Штаб: $p0';
  }

  @override
  String ui_1118(String p0) {
    return 'Риск: $p0';
  }

  @override
  String ui_1119(String p0) {
    return 'Мои игроки · $p0';
  }

  @override
  String ui_1120(String p0, String p1) {
    return 'Игрок арендован у $p0 до $p1. Выставлять его на трансфер или в аренду нельзя.';
  }

  @override
  String ui_1121(String p0) {
    return 'Травма: $p0 нед.';
  }

  @override
  String ui_1122(String p0) {
    return 'Дисквалификация: $p0 матч(а).';
  }

  @override
  String ui_1123(String p0) {
    return 'Есть предложения по игроку: $p0. Откройте вкладку «Предложения».';
  }

  @override
  String ui_1124(String p0) {
    return 'Окно открыто до $p0. Предложения по выставленным игрокам появляются при продвижении дней.';
  }

  @override
  String ui_1125(String p0) {
    return 'Предложения по вашим игрокам · $p0';
  }

  @override
  String ui_1126(String p0) {
    return 'История трансферов · $p0';
  }

  @override
  String ui_1127(String p0) {
    return 'доплата $p0';
  }

  @override
  String ui_1128(String p0) {
    return '$p0% зарплаты';
  }

  @override
  String ui_1129(String p0) {
    return ' + доплата $p0 от клуба';
  }

  @override
  String ui_1130(String p0) {
    return ' (вы доплачиваете $p0)';
  }

  @override
  String ui_1131(String p0, String p1, String p2, String p3) {
    return '$p0 предлагает $p1$p2 за $p3';
  }

  @override
  String ui_1132(String p0, String p1) {
    return '$p0 берёт в аренду до конца сезона · доля зарплаты $p1%';
  }

  @override
  String ui_1133(String p0, String p1, String p2, String p3) {
    return '$p0 предлагает $p1 · зарплата $p2 · $p3 лет';
  }

  @override
  String ui_1134(String p0, String p1, String p2) {
    return 'Действует до $p0 · роль: $p1$p2';
  }

  @override
  String ui_1135(String p0) {
    return 'Свободный агент · $p0';
  }

  @override
  String ui_1136(String p0) {
    return 'Трансфер · $p0';
  }

  @override
  String ui_1137(String p0) {
    return 'свободно $p0/нед';
  }

  @override
  String ui_1138(String p0) {
    return 'Игрок: $p0';
  }

  @override
  String ui_1139(String p0) {
    return 'Роль: $p0';
  }

  @override
  String ui_1140(String p0) {
    return 'Рассрочка: $p0 платежа';
  }

  @override
  String ui_1141(String p0) {
    return 'Селл-он: $p0%';
  }

  @override
  String ui_1142(String p0) {
    return 'Бонус: $p0%';
  }

  @override
  String ui_1143(String p0, String p1, String p2) {
    return 'Сейчас: $p0$p1$p2';
  }

  @override
  String ui_1144(String p0) {
    return 'Аренда · $p0';
  }

  @override
  String ui_1145(String p0) {
    return 'Обмен · $p0';
  }

  @override
  String ui_1146(String p0, String p1, String p2) {
    return 'Ваш клуб отдаёт: $p0 — оценка $p1. Мнение игрока: $p2.';
  }

  @override
  String ui_1147(String p0) {
    return 'Рекорды клуба · $p0';
  }

  @override
  String ui_1148(String p0, String p1) {
    return '$p0-е$p1';
  }

  @override
  String ui_1149(String p0, String p1, String p2, String p3) {
    return '$p0 с $p1 ($p2, $p3)';
  }

  @override
  String ui_1150(String p0, String p1, String p2, String p3) {
    return '$p0 от $p1 ($p2, $p3)';
  }

  @override
  String ui_1151(String p0, String p1, String p2) {
    return '$p0 — $p1 гол.$p2';
  }

  @override
  String ui_1152(String p0) {
    return 'Витрина трофеев · $p0 турниров';
  }

  @override
  String ui_1153(String p0) {
    return 'Трофеи клуба $p0: реальная история на начало сезона 2025/26 и победы в вашей карьере.';
  }

  @override
  String ui_1154(String p0, String p1) {
    return '$p0 · сезон $p1';
  }

  @override
  String ui_1155(String p0, String p1) {
    return 'Будет загружен файл $p0 размером $p1. Рекомендуется подключение к Wi-Fi, если мобильный трафик ограничен.';
  }

  @override
  String ui_1156(String p0) {
    return 'Ошибка обновления: $p0';
  }

  @override
  String ui_1157(String p0) {
    return '$p0 МБ';
  }

  @override
  String ui_1158(String p0) {
    return '$p0 КБ';
  }

  @override
  String ui_1159(String p0) {
    return '$p0 Б';
  }

  @override
  String ui_1160(String p0, String p1, String p2) {
    return 'Coach Career · версия $p0$p1$p2';
  }

  @override
  String ui_1161(String p0) {
    return 'Загрузка APK… $p0%';
  }

  @override
  String get ui_1162 =>
      'Coach Career — неофициальный фанатский проект. Не связан с EA Sports, клубами и лигами. Данные: FC 26 (CC BY 4.0), календарь openfootball (CC0), эмблемы — товарные знаки клубов. Изображения трофеев: Images by Woopicx.com.';

  @override
  String ui_1163(String p0, String p1, String p2) {
    return '$p0 · $p1 · сезон $p2';
  }

  @override
  String ui_1164(String p0) {
    return 'Состав · $p0';
  }

  @override
  String ui_1165(String p0) {
    return 'Календарь и результаты · $p0';
  }

  @override
  String ui_1166(String p0, String p1, String p2, String p3, String p4) {
    return '$p0 матчей · $p1 $p2 · $p3 $p4';
  }

  @override
  String ui_1167(String p0) {
    return 'Трансферы клуба · $p0';
  }

  @override
  String ui_1168(String p0) {
    return 'История клуба · $p0 сезонов';
  }

  @override
  String ui_1169(
    String p0,
    String p1,
    String p2,
    String p3,
    String p4,
    String p5,
    String p6,
    String p7,
  ) {
    return '$p0: $p1-е место, $p2 очк. ($p3–$p4–$p5, мячи $p6:$p7)';
  }

  @override
  String ui_1170(String p0) {
    return 'Победитель: $p0';
  }

  @override
  String ui_1171(String p0) {
    return 'Игрок сезона: $p0';
  }

  @override
  String ui_1172(String p0, String p1) {
    return 'Лучший бомбардир сезона: $p0 ($p1)';
  }

  @override
  String ui_1173(String p0) {
    return 'Молодой игрок сезона: $p0';
  }

  @override
  String ui_1174(String p0) {
    return 'Свободный агент · $p0 матчей';
  }

  @override
  String ui_1175(String p0, String p1) {
    return '$p0 матчей · ср. рейтинг $p1';
  }

  @override
  String ui_1176(String p0, String p1) {
    return 'Пенальти: $p0:$p1';
  }

  @override
  String ui_1177(String p0, String p1) {
    return 'Гол: $p0 ($p1)';
  }

  @override
  String ui_1178(String p0) {
    return 'Ассист: $p0';
  }

  @override
  String ui_1179(String p0, String p1) {
    return 'Игрок в аренде у $p0 до $p1.';
  }

  @override
  String ui_1180(String p0) {
    return 'Журнал матчей · $p0';
  }

  @override
  String ui_1181(String p0) {
    return 'Трансферы игрока · $p0';
  }

  @override
  String ui_1182(String p0) {
    return 'Аренда · $p0% зарплаты';
  }

  @override
  String ui_1183(String p0, String p1) {
    return '$p0 · $p1 лет';
  }

  @override
  String ui_1184(String p0) {
    return 'Связи с партнёрами · $p0';
  }

  @override
  String ui_1185(String p0, String p1) {
    return 'Сыграно вместе: $p0 мин · $p1 матчей';
  }

  @override
  String ui_1186(String p0) {
    return 'Г $p0';
  }

  @override
  String ui_1187(String p0) {
    return 'П $p0';
  }

  @override
  String ui_1188(String p0) {
    return 'ЖК $p0';
  }

  @override
  String ui_1189(String p0) {
    return 'КК $p0';
  }

  @override
  String ui_1190(String p0, String p1) {
    return '$p0 · Победитель: $p1';
  }

  @override
  String ui_1191(String p0, String p1, String p2) {
    return '$p0 · Лидер: $p1 ($p2 очк.)';
  }

  @override
  String ui_1192(String p0, String p1, String p2, String p3) {
    return '$p0 · $p1 клубов · сыграно $p2 из $p3';
  }

  @override
  String ui_1193(String p0, String p1, String p2) {
    return '$p0 · сыграно $p1 из $p2';
  }

  @override
  String ui_1194(String p0, String p1, String p2, String p3) {
    return '$p0 лиг · $p1 кубков · $p2 еврокубков · сезон $p3';
  }

  @override
  String ui_1195(String p0) {
    return 'По запросу «$p0» ничего не найдено';
  }

  @override
  String ui_1196(String p0) {
    return 'Клубы · $p0';
  }

  @override
  String ui_1197(String p0) {
    return 'Игроки · $p0';
  }

  @override
  String ui_1198(String p0) {
    return 'Матчи дня · $p0';
  }

  @override
  String ui_1199(String p0) {
    return 'Бомбардиры · $p0';
  }

  @override
  String ui_1200(String p0) {
    return '$p0 матчей';
  }

  @override
  String ui_1201(String p0) {
    return 'Ассистенты · $p0';
  }

  @override
  String ui_1202(String p0) {
    return 'История сезонов · $p0';
  }

  @override
  String ui_1203(String p0, String p1) {
    return '$p0 в $p1 матчах';
  }

  @override
  String ui_1204(String p0) {
    return 'Клуб: $p0';
  }

  @override
  String ui_1205(String p0) {
    return 'Облако ответило HTTP $p0.';
  }

  @override
  String ui_1206(String p0) {
    return 'Сервер отклонил логин или пароль (HTTP $p0).';
  }

  @override
  String ui_1207(String p0) {
    return 'Сервер облака недоступен (HTTP $p0).';
  }

  @override
  String ui_1208(String p0) {
    return 'Не удалось загрузить данные игры: $p0';
  }

  @override
  String ui_1209(String p0) {
    return 'Файл $p0 имеет неверный формат';
  }

  @override
  String ui_1210(String p0) {
    return 'Не удалось прочитать сохранение: $p0';
  }

  @override
  String ui_1211(String p0) {
    return 'Не удалось импортировать сохранение: $p0';
  }

  @override
  String ui_1212(String p0) {
    return 'Обновление $p0 пока раздаётся поэтапно.';
  }

  @override
  String ui_1213(String p0) {
    return 'GitHub API ответил HTTP $p0';
  }

  @override
  String ui_1214(String p0) {
    return 'github.com ответил HTTP $p0';
  }

  @override
  String ui_1215(String p0, String p1) {
    return 'HTTP $p0 для $p1';
  }

  @override
  String ui_1216(String p0) {
    return 'Сервер вернул HTTP $p0';
  }

  @override
  String ui_1217(String p0, String p1) {
    return 'Размер не совпал: ожидалось $p0, получено $p1';
  }

  @override
  String get ui_1218 => ' (ближайший матч)';

  @override
  String get ui_1219 => ' (типичный соперник лиги)';

  @override
  String get ui_1220 => 'Ваш клуб';

  @override
  String get ui_1221 => 'выплата';

  @override
  String get ui_1222 => 'поступление';

  @override
  String get ui_1223 => 'клуба';

  @override
  String get ui_1224 => 'раз';

  @override
  String get ui_1225 => 'раза';

  @override
  String get ui_1226 => ' · ЖК';

  @override
  String ui_1227(String p0) {
    return ' · Лучший игрок: $p0';
  }

  @override
  String ui_1228(String p0) {
    return ' · ЖК $p0';
  }

  @override
  String get ui_1229 => ' — этот план только на матч';

  @override
  String get ui_1230 => 'истекает';

  @override
  String get ui_1231 => 'Высший дивизион';

  @override
  String get ui_1232 => 'Второй дивизион';

  @override
  String get ui_1233 => 'черновика';

  @override
  String ui_1234(String p0, String p1) {
    return '$p0 ($p1 дн.)';
  }

  @override
  String get ui_1235 => '6 млн';

  @override
  String get ui_1236 => '3 млн';

  @override
  String get ui_1237 => '1 млн';

  @override
  String get ui_1238 => 'другого клуба';

  @override
  String get ui_1239 => 'конца сезона';

  @override
  String get ui_1240 => 'игрока';

  @override
  String ui_1241(String p0) {
    return ' · сейчас $p0';
  }

  @override
  String ui_1242(String p0) {
    return ' · остаток $p0 в рассрочку';
  }

  @override
  String ui_1243(String p0) {
    return ' · селл-он $p0% снижает цену продавца';
  }

  @override
  String get ui_1244 => 'клуб';

  @override
  String ui_1245(String p0) {
    return ' · датасет $p0';
  }

  @override
  String ui_1246(String p0) {
    return ' · сезон $p0';
  }

  @override
  String get ui_1247 => 'воспроизведение';

  @override
  String get ui_1248 => 'пауза';

  @override
  String get ui_1249 => 'чемпионат';

  @override
  String get ui_1250 => 'кубок';

  @override
  String get ui_1251 => 'еврокубок';

  @override
  String get ui_1252 => 'пока без титулов';

  @override
  String get ui_1253 => 'Бета-канал';

  @override
  String get ui_1254 => 'Стабильный релиз';

  @override
  String get ui_1255 => ' · травма';

  @override
  String get ui_1256 => ' · дисквал.';

  @override
  String get ui_1257 => 'Красная карточка';

  @override
  String get ui_1258 => 'Жёлтая карточка';

  @override
  String get ui_1259 => '—';

  @override
  String ui_1260(String p0, String p1) {
    return ' (пен. $p0:$p1)';
  }

  @override
  String ui_1261(String p0, String p1, String p2) {
    return '$p0 · $p1 · $p2';
  }

  @override
  String ui_1262(String p0, String p1, String p2) {
    return '$p0:$p1$p2';
  }

  @override
  String ui_1263(String p0, String p1) {
    return '$p0 · $p1';
  }

  @override
  String ui_1264(String p0, String p1, String p2) {
    return '$p0 · $p1 · $p2×';
  }

  @override
  String ui_1265(String p0, String p1) {
    return '$p0: $p1';
  }

  @override
  String ui_1266(String p0, String p1, String p2) {
    return '$p0: $p1 ($p2)';
  }

  @override
  String ui_1267(String p0, String p1) {
    return '$p0 → $p1';
  }

  @override
  String ui_1268(String p0, String p1, String p2, String p3) {
    return '$p0 · $p1$p2$p3';
  }

  @override
  String get ui_1269 => 'ПРОВЕРЯЕМ ЭФФЕКТ · ';

  @override
  String get ui_1270 => 'Основание (';

  @override
  String get ui_1271 => '◇ сплошное кольцо — владелец мяча';

  @override
  String get ui_1272 => '◇ пунктирное кольцо — адресат передачи или бьющий';

  @override
  String get ui_1273 => 'Стрелка: ';

  @override
  String ui_1274(String p0) {
    return '\\nПоражений в финалах: $p0.';
  }

  @override
  String get helpTitle => 'Справка и глоссарий';

  @override
  String get helpSubtitle => 'Как играть и что означают механики';

  @override
  String get glossaryTitle => 'Глоссарий';

  @override
  String get guideTitle => 'Как играть';

  @override
  String get aboutTitle => 'Об игре';

  @override
  String get aboutSubtitle => 'Версия, данные и лицензии';

  @override
  String get onboardingTitle => 'Добро пожаловать в Coach Career';

  @override
  String get onboardingSkip => 'Пропустить';

  @override
  String get onboardingNext => 'Далее';

  @override
  String get onboardingStart => 'Начать карьеру';

  @override
  String get newGameOverwriteTitle => 'Перезаписать автосохранение?';

  @override
  String get newGameOverwriteBody =>
      'Новая карьера заменит текущее автосохранение. Продолжить?';

  @override
  String get newGameOverwriteConfirm => 'Начать заново';

  @override
  String get saveStatusSaved => 'Сохранено';

  @override
  String get saveStatusError => 'Ошибка сохранения';

  @override
  String get simulationCancelled => 'Симуляция сезона отменена';

  @override
  String get seasonSimulating => 'Симуляция сезона…';

  @override
  String get cancelSimulation => 'Отменить';

  @override
  String get cloudClearButton => 'Удалить настройки облака';

  @override
  String get cloudCleared => 'Настройки облака удалены';

  @override
  String get cloudInvalidUrl =>
      'Укажите адрес WebDAV, начинающийся с https://.';

  @override
  String get promisesTitle => 'Обещания прессы';

  @override
  String get mediaPressureTitle => 'Медиадавление';

  @override
  String get inboxReadAll => 'Прочитать все';

  @override
  String get inboxAction => 'Перейти';

  @override
  String get onboardingPage1Title => 'Выберите клуб';

  @override
  String get onboardingPage1Body =>
      'В новой игре выберите страну, лигу и клуб. Совет директоров сразу поставит цель на сезон.';

  @override
  String get onboardingPage2Title => 'Состав и тактика';

  @override
  String get onboardingPage2Body =>
      'В хабе откройте клуб, чтобы изучить состав, выбрать схему, роли и указания игрокам.';

  @override
  String get onboardingPage3Title => 'День матча';

  @override
  String get onboardingPage3Body =>
      'Перед матчем доступны пресс-конференция, установка и разбор соперника. В live-матче можно менять тактику и делать замены.';

  @override
  String get onboardingPage4Title => 'Финансы и трансферы';

  @override
  String get onboardingPage4Body =>
      'Следите за зарплатной ведомостью, бюджетом и спонсорами. Рассрочки и селл-он помогают в сделках, но учитывайте будущие платежи.';

  @override
  String get onboardingPage5Title => 'Сохранение и прогресс';

  @override
  String get onboardingPage5Body =>
      'Игра автоматически сохраняется после каждого дня. Ручные слоты и облачная копия доступны в разделе сохранений.';

  @override
  String get helpGlossaryBody =>
      'Сыгранность — сыгранность пары игроков влияет на точность пасов и взаимопонимание. Мораль и форма влияют на игру и развитие. Доверие совета растёт от результатов и падает при провале цели. Давление СМИ усиливается после резких заявлений и неудач. Обещания прессы имеют срок и последствия. Рассрочка — оплата трансфера частями в будущих сезонах. Селл-он — процент бывшему клубу с будущей продажи. Скаутинг — миссии по поиску игроков. Аренда — временный переход с долей зарплаты.';

  @override
  String get aboutBody =>
      'Coach Career — футбольный менеджер для Android. Данные игроков основаны на открытом датасете FC 26 (CC BY 4.0), календарь — openfootball/football.json (CC0). Проект не связан с Electronic Arts, EA Sports FC, SoFIFA и клубами; эмблемы и названия используются в информационных целях.';

  @override
  String get helpSearchHint => 'Поиск по глоссарию';

  @override
  String get aboutDatasetLabel => 'Датасет';

  @override
  String get aboutLicensesButton => 'Лицензии open source';

  @override
  String get forcedUpdateTitle => 'Требуется обновление';

  @override
  String get forcedUpdateBody =>
      'Эта версия приложения больше не поддерживается. Установите обновление, чтобы продолжить игру.';

  @override
  String get openSettings => 'Открыть настройки обновления';

  @override
  String get financeInsufficientFunds => 'Не хватает средств';

  @override
  String get ledgerInfrastructure => 'Инфраструктура';

  @override
  String get ledgerScouting => 'Скаутинг';

  @override
  String get ledgerSponsor => 'Спонсоры';

  @override
  String get ledgerOperations => 'Содержание клуба';

  @override
  String get tacticsUnsavedTitle => 'Выйти из тактики без сохранения?';

  @override
  String get tacticsUnsavedBody =>
      'Изменения в тактике не сохранены. Они будут потеряны при выходе.';

  @override
  String get tacticsUnsavedStay => 'Остаться';

  @override
  String get tacticsUnsavedLeave => 'Выйти без сохранения';

  @override
  String tacticsDeletePlanTitle(Object name) {
    return 'Удалить вариант «$name»?';
  }

  @override
  String get tacticsDeletePlanBody =>
      'Сохранённый вариант тактики будет удалён.';

  @override
  String get tacticsDeletePlanConfirm => 'Удалить';

  @override
  String get hubExitTitle => 'Выйти в главное меню?';

  @override
  String get hubExitBody =>
      'Текущий прогресс сохранён в автосохранении. Вы можете продолжить карьеру позже.';

  @override
  String get hubExitConfirm => 'Выйти';

  @override
  String get promiseStatusActive => 'активно';

  @override
  String get promiseStatusFulfilled => 'выполнено';

  @override
  String get promiseStatusBroken => 'провалено';

  @override
  String get promiseUntil => 'до';

  @override
  String get mediaPressureNormal => 'низкое';

  @override
  String get mediaPressureHigh => 'высокое';

  @override
  String get inMatchRolesTitle => 'Роли игроков';

  @override
  String get inMatchInstructionsTitle => 'Указания игроку';

  @override
  String get skipCancel => 'Отменить пропуск';

  @override
  String get matchReportSubstitutes => 'Вышедшие на замену';

  @override
  String get routinePassShort => 'короткий пас';

  @override
  String get routinePassLong => 'длинную передачу';

  @override
  String get routineClear => 'выносит мяч';

  @override
  String get routineMisplaced => 'неточная передача';

  @override
  String get ui_1275 => 'Поле';

  @override
  String get ui_1276 => 'АТАКА →';

  @override
  String get hubPressBefore => 'Пресс-конференция перед матчем';

  @override
  String get hubPressAfter => 'Пресс-конференция после матча';

  @override
  String get hubSimulateMatch => 'Симуляция матча';

  @override
  String matchAttendance(String p0) {
    return 'Посещаемость: $p0';
  }

  @override
  String sponsorBonus(String p0, String p1) {
    return 'Бонус: $p0 за место не ниже $p1-го';
  }

  @override
  String get newsSettingsSection => 'Новости';

  @override
  String get newsSettingsHint =>
      'Управляйте тем, что попадает в газету: слухи, громкие трансферы и матчи сильных клубов.';

  @override
  String get newsShowRumors => 'Показывать слухи';

  @override
  String get newsTransferMinTitle => 'Трансферы от суммы';

  @override
  String get newsTransferMinAll => 'Все';

  @override
  String newsTransferMinFrom(String p0) {
    return 'от $p0';
  }

  @override
  String get newsTransferMinHint =>
      'Трансферы и слухи ниже выбранной суммы не попадают в ленту. Ваши сделки и предложения видны всегда.';

  @override
  String get newsStrongClubsTitle => 'Счёт матчей только сильных клубов';

  @override
  String get newsStrongClubsHint =>
      'Матчевые отчёты и обзоры туров — только с участием сильных клубов и вашей команды.';

  @override
  String get newsSettingsOpenTooltip => 'Настройки новостей';

  @override
  String get newsOpinionsTitle => 'Мнения экспертов';

  @override
  String get newsVerdictStrengthen => 'Усилит';

  @override
  String get newsVerdictDoubt => 'Не усилит';

  @override
  String get newsVerdictNeed => 'Закроет проблему';

  @override
  String get newsVerdictUnclear => 'Непонятный трансфер';

  @override
  String get ui_1277 => 'Игрок не найден';

  @override
  String get ui_1278 => 'Сравнение игроков';

  @override
  String ui_1279(String p0) {
    return 'Разница: $p0';
  }

  @override
  String ui_1280(String p0) {
    return 'Перевес: +$p0';
  }

  @override
  String ui_1281(String p0) {
    return 'Почему $p0';
  }

  @override
  String get ui_1282 => 'Риски и слабые места';

  @override
  String ui_1283(String p0) {
    return 'За $p0';
  }

  @override
  String get ui_1284 => 'Ключевые качества на позиции';

  @override
  String get ui_1285 => 'Под текущую тактику';

  @override
  String get ui_1286 => 'Переобучение';

  @override
  String get ui_1287 => 'Сравнить';

  @override
  String get ui_1288 => 'Переквалификация';

  @override
  String get ui_1289 => 'Переобучение отменено.';

  @override
  String ui_1290(String p0) {
    return 'Переквалификация: $p0';
  }

  @override
  String ui_1291(String p0, String p1, String p2) {
    return '$p0 · рейтинг $p1 · позиции: $p2';
  }

  @override
  String ui_1292(String p0) {
    return 'Идёт переобучение на позицию $p0';
  }

  @override
  String ui_1293(String p0) {
    return 'Остался 1 день из $p0.';
  }

  @override
  String ui_1294(String p0, String p1) {
    return 'Осталось $p0 дн. из $p1.';
  }

  @override
  String get ui_1295 => 'Отменить переобучение';

  @override
  String get ui_1296 => 'Выберите новую позицию';

  @override
  String get ui_1297 => 'Начать переобучение';

  @override
  String ui_1298(String p0, String p1) {
    return 'Позиция $p0: $p1';
  }

  @override
  String ui_1299(String p0) {
    return '$p0 дн.';
  }

  @override
  String ui_1300(String p0) {
    return 'Сейчас: $p0';
  }

  @override
  String ui_1301(String p0) {
    return 'На новой: $p0';
  }

  @override
  String ui_1302(String p0, String p1, String p2) {
    return 'Рейтинг: $p0 → $p1 ($p2)';
  }

  @override
  String get ui_1303 => 'Сильные качества для позиции';

  @override
  String get ui_1304 => 'Чего не хватает';

  @override
  String get ui_1305 => 'Тактический контекст';

  @override
  String get ui_1306 => 'Что будет по завершении';

  @override
  String ui_1307(String p0, String p1, String p2, String p3) {
    return 'Игрок освоит позицию $p0. Ожидаемый рейтинг: $p1 ($p2). Пригодность позиции сейчас: $p3%.';
  }

  @override
  String get ui_1308 =>
      'Обучение идёт с учётом возраста, целеустремлённости и уровня тренировочной базы. Прогресс можно отслеживать в списке состава тактики.';

  @override
  String get ui_1309 => 'На этой позиции нет игрока для сравнения.';

  @override
  String get ui_1310 => 'На скамейке нет игрока для сравнения.';

  @override
  String ui_1311(String p0) {
    return 'Сравнение: $p0. Выберите второго игрока на поле, скамейке или в резерве.';
  }

  @override
  String get ui_1312 => 'Выберите другого игрока для сравнения.';

  @override
  String ui_1313(String p0, String p1) {
    return 'Переобучение: $p0 · $p1 дн.';
  }

  @override
  String ui_1314(String p0) {
    return 'Сравнение: $p0 — выберите второго игрока';
  }

  @override
  String get ui_1315 => 'Обучить';

  @override
  String get ui_1316 => 'Составы';

  @override
  String get ui_1317 => 'Сохранить состав';

  @override
  String get ui_1318 => 'Состав сохранён.';

  @override
  String get ui_1319 => 'Усталость перед матчем';

  @override
  String get ui_1320 => 'Совет: сделайте ротацию или планируйте ранние замены.';

  @override
  String get ui_1321 => 'Нельзя начать матч: исправьте состав.';

  @override
  String get ui_1322 => 'Исправить состав';

  @override
  String get ui_1323 =>
      'Травма: игрок не может продолжать — сделайте замену вручную.';

  @override
  String get ui_1324 => 'Фильтры рынка';

  @override
  String get ui_1325 => 'Любой диапазон';

  @override
  String get ui_1326 => 'Сбросить';

  @override
  String get ui_1327 => 'Пришли';

  @override
  String get ui_1328 => 'Ушли';

  @override
  String get ui_1329 => 'Летнее окно';

  @override
  String get ui_1330 => 'Зимнее окно';

  @override
  String get ui_1331 => 'Вне окна';

  @override
  String get ui_1332 => 'Фильтры';

  @override
  String ui_1333(String p0) {
    return 'до $p0';
  }

  @override
  String get teamTalkReactionsTitle => 'РЕАКЦИЯ КОМАНДЫ';

  @override
  String get teamTalkEffectsTitle => 'ЧТО ИЗМЕНИЛОСЬ';

  @override
  String get teamTalkPreparationTitle => 'НАСТРОЙ КОМАНДЫ';

  @override
  String get pressConsequencesTitle => 'ПОСЛЕДСТВИЯ';

  @override
  String get pressHeadlinesTitle => 'ВЕРОЯТНЫЕ ЗАГОЛОВКИ';

  @override
  String get pressPromisesTitle => 'АКТИВНЫЕ ОБЕЩАНИЯ';

  @override
  String get clubEventChoiceTitle => 'ВАШЕ РЕШЕНИЕ';

  @override
  String get inboxCategoryBoard => 'Совет';

  @override
  String get inboxCategoryTransfer => 'Трансферы';

  @override
  String get inboxCategoryMedia => 'Пресса';

  @override
  String get newsThreadTitle => 'ПРОДОЛЖЕНИЕ СЮЖЕТА';

  @override
  String get hubPressPreButton => 'Пресса до';

  @override
  String get hubPressPostButton => 'Пресса после';

  @override
  String get hubSimulateHint =>
      'Быстрая симуляция пропустит установку и прессу.';

  @override
  String get hubPostPressPending =>
      'Пресса после прошлого матча ожидает ответа';

  @override
  String financeForecastBreakdown(
    Object p0,
    Object p1,
    Object p2,
    Object p3,
    Object p4,
    Object p5,
    Object p6,
  ) {
    return 'Доходы в месяц: ТВ $p0, коммерция $p1, матчдэй $p2, спонсор $p3. Зарплаты: $p4. Итог: $p5$p6/мес.';
  }

  @override
  String financeForecastBalance(Object p0, Object p1) {
    return 'Баланс сейчас: $p0 → прогноз через 3 месяца: $p1.';
  }

  @override
  String financeForecastWarning(Object p0) {
    return 'Совет: $p0';
  }

  @override
  String get transferNegotiate => 'Торговаться';

  @override
  String transferCounterTitle(String p0) {
    return 'Встречное предложение · $p0';
  }

  @override
  String get transferCounterSubmit => 'Отправить встречное';

  @override
  String get transferCounterInvalidAmount => 'Введите корректную сумму.';

  @override
  String get transferCounterInvalidShare =>
      'Доля зарплаты должна быть от 20% до 100%.';

  @override
  String get matchViewSection => 'Вид матча';

  @override
  String get replayUnavailable => 'Повтор недоступен';

  @override
  String get matchViewHint =>
      'Вид поля и камера. Матч всегда идёт в 2.5D: камера, зум и качество эффектов.';

  @override
  String get matchCameraTitle => 'Камера в 3D';

  @override
  String get matchCameraAuto => 'Авто';

  @override
  String get matchCameraFollow => 'За мячом';

  @override
  String get matchCameraWide => 'Весь матч';

  @override
  String get matchCameraHint =>
      'Авто — весь матч на широком экране и приближение на телефоне.';

  @override
  String get matchReduceMotionTitle => 'Меньше движения камеры';

  @override
  String get matchReduceMotionHint =>
      'Отключает тряску камеры и резкие режиссёрские переключения ракурсов.';

  @override
  String get matchZoomTitle => 'Приближение 3D';

  @override
  String get matchZoomHint =>
      'Крупнее игроки в 3D-матче. Камеру также можно приблизить щипком двумя пальцами и кнопками на поле.';

  @override
  String get matchZoomIn => 'Приблизить';

  @override
  String get matchZoomOut => 'Отдалить';

  @override
  String get matchZoomReset => 'Сбросить приближение';

  @override
  String get matchFullscreenEnter => 'Во весь экран';

  @override
  String get matchFullscreenExit => 'Выйти из полноэкранного режима';

  @override
  String matchAssistantIndicator(String p0) {
    return 'Помощник: $p0';
  }

  @override
  String get matchAssistantUnread => 'Есть сообщение помощника';

  @override
  String get matchCameraBehindGoal => 'За воротами';

  @override
  String get matchCameraTactical => 'Тактическая 2.5D';

  @override
  String get matchEffectsTitle => 'Эффекты';

  @override
  String get matchEffectsHint =>
      'Авто подстраивает частицы и толпу под FPS. Высокие — максимум деталей, низкие — для слабых устройств.';

  @override
  String get matchEffectsAuto => 'Авто';

  @override
  String get matchEffectsHigh => 'Высокие';

  @override
  String get matchEffectsLow => 'Низкие';

  @override
  String get matchAutoReplayTitle => 'Автоповтор голов';

  @override
  String get matchAutoReplayHint =>
      'После гола автоматически показывать короткий повтор эпизода. Повтор можно закрыть в любой момент.';

  @override
  String get matchReplayCamera => 'Камера повтора';

  @override
  String get matchMiniReplay => 'Повтор эпизода';

  @override
  String get matchMiniReplayClose => 'Закрыть повтор';

  @override
  String get matchTacticalToggle => 'Тактические подсказки';

  @override
  String get matchPenaltyShootout => 'Серия пенальти';

  @override
  String get playerModeShort => 'Игрок';

  @override
  String get playerModeSelectTitle => 'Выберите режим карьеры';

  @override
  String get playerModeSelectSubtitle =>
      'Можно начать карьеру главного тренера или создать собственного футболиста.';

  @override
  String get playerModeCoachTitle => 'Карьера тренера';

  @override
  String get playerModeCoachBody =>
      'Выберите страну, лигу и клуб, руководите составом, тактикой и трансферами.';

  @override
  String get playerModePlayerTitle => 'Карьера игрока';

  @override
  String get playerModePlayerBody =>
      'Создайте футболиста, получите слабый клуб лиги и играйте матчи в 2.5D.';

  @override
  String get playerCreateTitle => 'Создание игрока';

  @override
  String get playerCreateSubtitle =>
      'Задайте данные футболиста. Случайный слабый клуб выбранной лиги будет назначен на следующем шаге.';

  @override
  String get playerCreateName => 'Имя и фамилия';

  @override
  String get playerCreateNationality => 'Национальность';

  @override
  String get playerCreateAge => 'Возраст';

  @override
  String get playerCreatePosition => 'Позиция';

  @override
  String get playerCreateHeight => 'Рост, см';

  @override
  String get playerCreateWeight => 'Вес, кг';

  @override
  String get playerCreateFoot => 'Рабочая нога';

  @override
  String get playerCreateArchetype => 'Архетип';

  @override
  String get playerCreateNumber => 'Желаемый номер (необязательно)';

  @override
  String get playerCreateNext => 'Далее';

  @override
  String get playerCreateBack => 'Назад';

  @override
  String get playerCreateInvalidName =>
      'Введите имя длиной от 2 до 24 символов';

  @override
  String get playerCreateInvalidAge => 'Возраст должен быть от 16 до 21 года';

  @override
  String get playerCreateInvalidHeight => 'Рост должен быть от 155 до 205 см';

  @override
  String get playerCreateInvalidWeight => 'Вес должен быть от 45 до 110 кг';

  @override
  String get playerCreateInvalidPosition => 'Выберите полевую позицию';

  @override
  String get playerCreateInvalidFoot => 'Выберите рабочую ногу';

  @override
  String get playerCreateInvalidArchetype => 'Выберите архетип';

  @override
  String get playerFootRight => 'Правая';

  @override
  String get playerFootLeft => 'Левая';

  @override
  String get playerFootBoth => 'Обе';

  @override
  String get playerArchetypeFinisher => 'Нападающий-завершитель';

  @override
  String get playerArchetypePlaymaker => 'Плеймейкер';

  @override
  String get playerArchetypeWinger => 'Вингер';

  @override
  String get playerArchetypeDestroyer => 'Разрушитель';

  @override
  String get playerArchetypeUniversal => 'Универсал';

  @override
  String get playerClubConfirmTitle => 'Ваш клуб';

  @override
  String get playerClubConfirmSubtitle =>
      'Клуб выбран случайно из слабейших команд лиги по сиду карьеры.';

  @override
  String get playerClubConfirmClub => 'Клуб';

  @override
  String get playerClubConfirmLeague => 'Лига';

  @override
  String get playerClubConfirmPosition => 'Позиция';

  @override
  String get playerClubConfirmNumber => 'Номер';

  @override
  String get playerClubConfirmOverall => 'Стартовый overall';

  @override
  String get playerClubConfirmContract => 'Контракт до';

  @override
  String get playerClubConfirmStart => 'Начать карьеру игрока';

  @override
  String get playerClubConfirmRegenerateHint =>
      'Повторный вход в лигу даст другой случайный клуб.';

  @override
  String get playerHubNextMatch => 'Ближайший матч';

  @override
  String get playerHubNoNextMatch => 'Матчей больше нет';

  @override
  String get playerHubCoachDecision => 'Решение тренера';

  @override
  String get playerHubDecisionStarter => 'В стартовом составе';

  @override
  String get playerHubDecisionBench => 'На скамейке';

  @override
  String get playerHubDecisionOut => 'Вне заявки';

  @override
  String get playerHubLastMatch => 'Последний матч';

  @override
  String get playerHubNoLastMatch => 'Матчей ещё не было';

  @override
  String get playerHubSeasonStats => 'Статистика сезона';

  @override
  String get playerHubProfile => 'Профиль';

  @override
  String get playerHubTeam => 'Команда';

  @override
  String get playerHubCalendar => 'Турниры';

  @override
  String get playerHubNews => 'Новости';

  @override
  String get playerHubPlay => 'Играть';

  @override
  String get playerHubSimulate => 'Симулировать';

  @override
  String get playerHubPress => 'Дать интервью';

  @override
  String get playerHubEndSeason => 'Завершить сезон';

  @override
  String get playerHubStartNextSeason => 'Следующий сезон';

  @override
  String get playerHubNoDecision => 'Тренер ещё не определил состав';

  @override
  String get playerProfileTitle => 'Профиль игрока';

  @override
  String get playerProfileBio => 'Биография';

  @override
  String get playerProfileAttributes => 'Атрибуты';

  @override
  String get playerProfileStats => 'Статистика';

  @override
  String get playerProfileContract => 'Контракт и стоимость';

  @override
  String get playerProfileAge => 'Возраст';

  @override
  String get playerProfileHeight => 'Рост';

  @override
  String get playerProfileWeight => 'Вес';

  @override
  String get playerProfileFoot => 'Рабочая нога';

  @override
  String get playerProfileBirth => 'Дата рождения';

  @override
  String get playerProfileNationality => 'Национальность';

  @override
  String get playerProfileClub => 'Клуб';

  @override
  String get playerProfileNumber => 'Номер';

  @override
  String get playerProfileOverall => 'Overall';

  @override
  String get playerProfilePotential => 'Потенциал';

  @override
  String get playerProfileMarketValue => 'Рыночная стоимость';

  @override
  String get playerProfileContractUntil => 'Контракт до';

  @override
  String get playerProfileWage => 'Зарплата';

  @override
  String get playerProfileTrust => 'Доверие тренера';

  @override
  String get playerProfileFans => 'Болельщики';

  @override
  String get playerProfileMedia => 'Медиа';

  @override
  String get playerProfileAppearances => 'Матчи';

  @override
  String get playerProfileGoals => 'Голы';

  @override
  String get playerProfileAssists => 'Ассисты';

  @override
  String get playerProfileMinutes => 'Минуты';

  @override
  String get playerProfileAverageRating => 'Средняя оценка';

  @override
  String get playerProfileAchievements => 'Достижения';

  @override
  String get playerProfileMatchHistory => 'История матчей';

  @override
  String get playerProfileNoHistory => 'Истории пока нет';

  @override
  String get playerProfileAgent => 'Агент';

  @override
  String get playerTeamTitle => 'Команда';

  @override
  String get playerTeamSquad => 'Состав';

  @override
  String get playerTeamTable => 'Таблица';

  @override
  String get playerTrainingTitle => 'Тренировки';

  @override
  String get playerTrainingFocus => 'Индивидуальный фокус';

  @override
  String get playerTrainingBalanced => 'Сбалансированный';

  @override
  String get playerTrainingFinishing => 'Завершение';

  @override
  String get playerTrainingPassing => 'Пас и видение';

  @override
  String get playerTrainingDribbling => 'Дриблинг';

  @override
  String get playerTrainingPhysical => 'Физика';

  @override
  String get playerTrainingTactical => 'Тактика и позиционирование';

  @override
  String get playerTrainingSaved => 'Фокус тренировок сохранён';

  @override
  String get playerPressTitle => 'Пресс-конференция';

  @override
  String get playerPressGiveInterview => 'Дать интервью';

  @override
  String get playerPressSkip => 'Пропустить';

  @override
  String get playerPressFinish => 'Готово';

  @override
  String playerPressQuestionCount(Object current, Object total) {
    return 'Вопрос $current из $total';
  }

  @override
  String playerPressJournalist(Object outlet) {
    return '$outlet';
  }

  @override
  String get playerPressOutcomeTitle => 'Итог интервью';

  @override
  String get playerPressHeadline => 'Заголовок';

  @override
  String playerPressTrustDelta(Object delta) {
    return 'Доверие тренера: $delta';
  }

  @override
  String playerPressFansDelta(Object delta) {
    return 'Болельщики: $delta';
  }

  @override
  String playerPressMediaDelta(Object delta) {
    return 'Медиа: $delta';
  }

  @override
  String playerPressMoraleDelta(Object delta) {
    return 'Мораль: $delta';
  }

  @override
  String get playerPressSkipped => 'Вы отказались от интервью';

  @override
  String get playerPressNoQuestions => 'Вопросов нет';

  @override
  String get playerPressOfferTitle => 'Пресса ждёт вас';

  @override
  String get playerPressOfferBody =>
      'Дайте интервью после матча или пропустите его.';

  @override
  String get playerPressRecorded => 'Интервью записано';

  @override
  String get playerMatchPlay => 'Играть';

  @override
  String get playerMatchSimulate => 'Симулировать';

  @override
  String get playerMatchControlPass => 'Пас';

  @override
  String get playerMatchControlShoot => 'Удар';

  @override
  String get playerMatchControlTackle => 'Отбор';

  @override
  String get playerMatchControlCall => 'Попросить пас';

  @override
  String get playerMatchSubbedOff => 'Тренер заменил вас';

  @override
  String get playerMatchRedCard => 'Вы удалены с поля';

  @override
  String get playerMatchInjured => 'Вы получили травму';

  @override
  String get playerMatchFinish => 'Доиграть матч';

  @override
  String get playerMatchWatch => 'Смотреть без управления';

  @override
  String get playerMatchBenchWaiting => 'Ожидание выхода на поле…';

  @override
  String get playerMatchSkipToEntry => 'Ускорить до выхода';

  @override
  String get playerMatchBenchNotUsed => 'Вы не вышли на поле в этом матче';

  @override
  String get playerMatchOnPitch => 'Вы на поле';

  @override
  String get playerMatchOutOfSquad =>
      'Игрок вне заявки — матч будет симулирован';

  @override
  String get playerMatchSpectator =>
      'Вы вне заявки — смотрите матч без управления';

  @override
  String get playerMatchSeasonOver => 'Сезон завершён';

  @override
  String get playerMatchCareerEnded => 'Карьера завершена';

  @override
  String get playerContractTitle => 'Контракт и агент';

  @override
  String get playerContractRenew => 'Продлить контракт';

  @override
  String get playerContractRequestTransfer => 'Запросить трансфер';

  @override
  String get playerContractOffers => 'Предложения';

  @override
  String get playerContractNoOffers => 'Предложений пока нет';

  @override
  String get playerContractAccept => 'Принять';

  @override
  String get playerContractDecline => 'Отклонить';

  @override
  String get playerContractAccepted => 'Предложение принято';

  @override
  String get playerContractDeclined => 'Предложение отклонено';

  @override
  String get playerContractTransferRequested => 'Вы запросили трансфер';

  @override
  String get playerContractFreeAgent => 'Вы свободный агент';

  @override
  String get playerContractWait => 'Ждать предложения';

  @override
  String get playerCareerEnd => 'Завершить карьеру';

  @override
  String get playerCareerEndConfirm => 'Завершить карьеру игрока?';

  @override
  String get playerCareerEnded => 'Карьера завершена';

  @override
  String get playerCareerEndReasonRetired => 'Вы решили завершить карьеру';

  @override
  String get playerCareerAgeOffer =>
      'Вам 38 лет. Можно завершить карьеру или продолжить.';

  @override
  String get playerCareerSummary => 'Итоги карьеры';

  @override
  String get playerCareerBestSeason => 'Лучший сезон';

  @override
  String get playerCareerTrophies => 'Трофеи';

  @override
  String get playerCareerClubs => 'Клубы';

  @override
  String get playerHubAutoAdvance => 'Идёт автопрогон до следующего матча…';

  @override
  String get playerHubForm => 'Форма';

  @override
  String get playerHubBackToMenu => 'В главное меню';

  @override
  String get playerMatchHome => 'Домашний матч';

  @override
  String get playerMatchAway => 'Гостевой матч';

  @override
  String get playerMatchStamina => 'Выносливость / фитнес';

  @override
  String get playerMatchMorale => 'Мораль';

  @override
  String get liveBroadcast => 'ПРЯМОЙ ЭФИР';

  @override
  String get loadingStageSquads => 'Составы';

  @override
  String get loadingStageCalendar => 'Календарь';

  @override
  String get loadingStageLeagues => 'Лиги';

  @override
  String get uiSoundToggle => 'Звук интерфейса';

  @override
  String get hapticsToggle => 'Вибрация';

  @override
  String get uiFeedbackSection => 'Отклик интерфейса';

  @override
  String get hubMatchdayMode => 'ДЕНЬ МАТЧА';

  @override
  String get hubUrgentBadge => 'СРОЧНО';

  @override
  String get matchBestPlayer => 'Лучший игрок матча';

  @override
  String get teamTalkCharge => 'Заряд команды';

  @override
  String get transferStageInterest => 'Интерес';

  @override
  String get transferStageOffer => 'Предложение';

  @override
  String get transferStageBargain => 'Торг';

  @override
  String get transferStageMedical => 'Медосмотр';

  @override
  String get transferStageSign => 'Подписание';

  @override
  String get transferDealCloseness => 'Близость к соглашению';

  @override
  String get boardAgendaTitle => 'Повестка заседания';

  @override
  String get seasonCeremonyTitle => 'Церемония сезона';

  @override
  String get seasonCeremonySubtitle => 'Итоги сезона и награды';

  @override
  String get trainingWeekBoard => 'Недельная доска';

  @override
  String get transferDeadlineTitle => 'ДЕДЛАЙН-ДЕНЬ';

  @override
  String get transferDeadlineDays => 'Дней до закрытия окна';

  @override
  String get academyStageU18 => 'Академия U18';

  @override
  String get academyStageU21 => 'Резерв U21';

  @override
  String get academyStageFirst => 'Основная команда';

  @override
  String get boardLetterTitle => 'Письмо совета';

  @override
  String get boardLetterSignature => 'С уважением, совет директоров';

  @override
  String get ceremonyMoments => 'Лучшие моменты сезона';

  @override
  String get pressLiveBadge => 'LIVE';

  @override
  String get pressSummaryBadge => 'ИТОГИ';

  @override
  String get pressStageTitle => 'ПРЕСС-ЦЕНТР';

  @override
  String get pressIntensityLabel => 'Накал';

  @override
  String get pressOutletNew => 'новое издание';

  @override
  String get pressYourAnswer => 'ВАШ ОТВЕТ';

  @override
  String get pressReactionTitle => 'РЕАКЦИЯ ЗАЛА';

  @override
  String get pressFollowUpBadge => 'ЖУРНАЛИСТ ПЕРЕБИВАЕТ';

  @override
  String get pressFollowUpHint => 'Журналист готов задать уточняющий вопрос.';

  @override
  String pressPreviewPromise(String p0) {
    return 'Обещание: $p0';
  }

  @override
  String get pressPreviewCancelPromise => 'Снятие обещания';

  @override
  String get pressPreviewMoraleUp => 'Мораль команды ↑';

  @override
  String get pressPreviewMoraleDown => 'Мораль команды ↓';

  @override
  String get pressPreviewPlayerMoraleUp => 'Настроение игрока ↑';

  @override
  String get pressPreviewPlayerMoraleDown => 'Настроение игрока ↓';

  @override
  String get pressPreviewPressureUp => 'Давление СМИ ↑';

  @override
  String get pressPreviewPressureDown => 'Давление СМИ ↓';

  @override
  String get pressPreviewFollowUp => 'Возможен уточняющий вопрос';

  @override
  String get pressPreviewNeutral => 'Без резких последствий';

  @override
  String get pressSummaryKicker => 'ПРЕСС-ЦЕНТР · ИТОГИ ЭФИРА';

  @override
  String get pressFrontPage => 'ПЕРВАЯ ПОЛОСА';

  @override
  String get pressAnswerHint => 'Выберите тон ответа';

  @override
  String pressSummaryPressure(String p0) {
    return 'Медиадавление: $p0%';
  }

  @override
  String get playerProfileOverallSeasonDelta => 'Рейтинг за сезон';

  @override
  String get playerProfilePotentialSeasonDelta => 'Потенциал за сезон';

  @override
  String get playerProfileValueSeasonDelta => 'Стоимость за сезон';

  @override
  String get transferWindowRecapTitle => 'Итоги трансферного окна';

  @override
  String get transferWindowRecapTop => 'Топ-15 трансферов по цене';

  @override
  String get transferWindowRecapSummer => 'Летнее окно';

  @override
  String get transferWindowRecapWinter => 'Зимнее окно';

  @override
  String get transferWindowRecapEmpty =>
      'В этом окне не было завершённых трансферов.';

  @override
  String get transferWindowRecapLoan => 'Аренда';

  @override
  String ui_1334(String p0) {
    return 'Личность: $p0';
  }

  @override
  String get ui_1335 => 'Капитан';

  @override
  String ui_1336(String p0) {
    return 'Цель сезона: $p0';
  }

  @override
  String ui_1337(String p0) {
    return 'Друзья: $p0';
  }

  @override
  String ui_1338(String p0) {
    return 'Конфликты: $p0';
  }

  @override
  String get journalTitle => 'Дневник';

  @override
  String get journalScreenTitle => 'Дневник карьеры';

  @override
  String get journalEmpty =>
      'Дневник пока пуст: сыграйте матчи и примите решения.';

  @override
  String get hubStoryCardTitle => 'Сюжеты карьеры';

  @override
  String journalSubtitle(String p0, String p1) {
    return '$p0 · $p1 событий';
  }

  @override
  String journalSeason(String p0) {
    return 'Сезон $p0';
  }

  @override
  String playerStoryChip(String p0) {
    return 'Сюжет: $p0';
  }

  @override
  String get cutsceneSkip => 'Пропустить';

  @override
  String get cutsceneContinue => 'Продолжить';

  @override
  String get cutscenePlayerFallback => 'Игрок';

  @override
  String get cutsceneClubFallback => 'Клуб';

  @override
  String get cutsceneSigningTitle => 'Подписание новичка';

  @override
  String get cutsceneSigningKicker => 'Трансфер';

  @override
  String get cutsceneTrophyTitle => 'Трофей';

  @override
  String get cutsceneChampions => 'Чемпионы!';

  @override
  String get cutsceneAwardsTitle => 'Награды сезона';

  @override
  String get cutsceneAwardPlayer => 'Игрок сезона';

  @override
  String get cutsceneAwardScorer => 'Лучший бомбардир';

  @override
  String get cutsceneAwardYoung => 'Молодой игрок';

  @override
  String get cutsceneAwardsPride => 'Гордость клуба';

  @override
  String get cutsceneBoardTitle => 'Совет директоров';

  @override
  String get cutsceneBoardUltimatum => 'Ультиматум';

  @override
  String get cutsceneBoardDemand =>
      'Совет требует результата в ближайших матчах.';

  @override
  String get cutsceneBoardTime => 'Время на исправление';

  @override
  String get cutsceneSeasonTitle => 'Старт сезона';

  @override
  String get cutsceneDerbyTitle => 'Дерби';

  @override
  String get cutsceneMatchdayTitle => 'Матч дня';

  @override
  String get cutsceneOpponentFallback => 'соперник';

  @override
  String get cutsceneKickoffTime => 'Игра начинается';

  @override
  String get cutsceneComebackTitle => 'Возвращение';

  @override
  String get cutsceneFarewellTitle => 'Прощание';

  @override
  String get cutsceneFarewellKicker => 'Последний матч';

  @override
  String get cutsceneFarewellThanks => 'Спасибо за всё!';

  @override
  String get cutsceneDebutTitle => 'Дебют';

  @override
  String get cutsceneDebutSubtitle => 'Первый матч за основу';

  @override
  String get cutsceneDeadlineTitle => 'Окно закрыто';

  @override
  String get cutsceneDeadlineKicker => 'Дедлайн-день';

  @override
  String get cutscenePlayerDebutTitle => 'Первый матч';

  @override
  String get cutscenePlayerDebutSubtitle => 'Начало пути';

  @override
  String get cutsceneFilmTitle => 'Фильм карьеры';

  @override
  String get cutsceneFilmStart => 'История одного тренера';

  @override
  String get cutsceneCoachFallback => 'Тренер';

  @override
  String get cutsceneTakeoverTitle => 'Смена владельца';

  @override
  String get cutsceneTakeoverSubtitle => 'У клуба новый владелец';

  @override
  String get cutsceneStadiumTitle => 'Открытие стадиона';

  @override
  String get cutscenePromotionTitle => 'Повышение в классе';

  @override
  String get cutsceneLeagueFallback => 'высший дивизион';

  @override
  String get cutsceneTifoTitle => 'Дерби';

  @override
  String get cutsceneTifoLine => 'Трибуны в цветах клуба';

  @override
  String get cutsceneDefaultTitle => 'Событие';

  @override
  String get cutsceneDefaultKicker => 'Живой мир';

  @override
  String cutsceneOverall(String p0) {
    return 'Рейтинг $p0';
  }

  @override
  String cutsceneSigningWelcome(String p0) {
    return 'Добро пожаловать в $p0!';
  }

  @override
  String cutsceneContractYears(String p0) {
    return 'Контракт: $p0 сез.';
  }

  @override
  String cutsceneTrophyThanks(String p0) {
    return 'Спасибо за сезон, $p0!';
  }

  @override
  String cutsceneAwardsSeason(String p0) {
    return 'Сезон $p0';
  }

  @override
  String cutsceneGoalsCount(String p0) {
    return 'мячей: $p0';
  }

  @override
  String cutsceneBoardTrust(String p0) {
    return 'Доверие совета: $p0%';
  }

  @override
  String cutsceneSeasonLabel(String p0) {
    return 'Сезон $p0';
  }

  @override
  String cutsceneObjective(String p0) {
    return 'Цель: $p0';
  }

  @override
  String cutsceneForward(String p0) {
    return 'Вперёд, $p0!';
  }

  @override
  String cutsceneWeeksOut(String p0) {
    return 'Недель вне игры: $p0';
  }

  @override
  String cutsceneComebackWelcome(String p0) {
    return 'С возвращением, $p0!';
  }

  @override
  String cutsceneFarewellLegend(String p0) {
    return '$p0 — легенда клуба';
  }

  @override
  String cutsceneAge(String p0) {
    return '$p0 лет';
  }

  @override
  String cutsceneDeadlineDeals(String p0) {
    return 'Сделок за окно: $p0';
  }

  @override
  String cutsceneFilmSeason(String p0) {
    return 'Сезон $p0';
  }

  @override
  String cutsceneFilmFinal(String p0) {
    return 'Наследие: $p0';
  }

  @override
  String cutsceneFilmTotals(String p0, String p1) {
    return 'Сезонов: $p0 · Трофеев: $p1';
  }

  @override
  String cutsceneTakeoverInvest(String p0) {
    return 'Инвестиции: $p0';
  }

  @override
  String cutsceneStadiumCapacity(String p0) {
    return 'Вместимость: $p0';
  }

  @override
  String cutscenePromotionLine(String p0) {
    return 'Выход в $p0!';
  }

  @override
  String cutsceneTifoAgainst(String p0) {
    return 'Против: $p0';
  }

  @override
  String get hubMomentPending => 'Кат-сцена ждёт просмотра';

  @override
  String get cutsceneSettingsSection => 'Кат-сцены';

  @override
  String get cutsceneSettingsHint =>
      'Сюжетные сцены между турами: подписания, титулы, награды, ультиматумы, прощания.';

  @override
  String get cutsceneModeKey => 'Ключевые';

  @override
  String get cutsceneModeAll => 'Все';

  @override
  String get cutsceneModeOff => 'Выключить';

  @override
  String get hubWorldFeedTitle => 'Мир в движении';

  @override
  String get newspaperTitle => 'Газета сезона';

  @override
  String get almanacTitle => 'Зал славы';

  @override
  String get almanacEmpty =>
      'Зал славы пока пуст. Завершите сезон или карьеру — и ваша эпоха появится здесь.';

  @override
  String get almanacPoints => 'очков';

  @override
  String get almanacWatchFilm => 'Фильм';

  @override
  String get startScenarioTitle => 'Сценарий мира';

  @override
  String get startDensityTitle => 'Плотность событий';

  @override
  String get densityCalm => 'Спокойно';

  @override
  String get densityStandard => 'Стандарт';

  @override
  String get densityDramatic => 'Драматично';

  @override
  String get mainMenuChallengeTitle => 'Сценарий недели';

  @override
  String get mainMenuAlmanac => 'Зал славы';

  @override
  String get challengeScreenTitle => 'Сценарий недели';

  @override
  String get challengeStartButton => 'Принять вызов';

  @override
  String cutsceneFilmChapter(String p0) {
    return 'Глава $p0';
  }

  @override
  String almanacSubtitle(String p0, String p1) {
    return 'Эпох: $p0 · Трофеев: $p1';
  }

  @override
  String almanacRecord(String p0, String p1, String p2) {
    return 'Рекорд: $p0 — $p1 очков (ранг $p2)';
  }

  @override
  String almanacSeasons(String p0) {
    return 'Сезонов: $p0';
  }

  @override
  String almanacTrophies(String p0) {
    return 'Трофеев: $p0';
  }

  @override
  String newspaperSeason(String p0) {
    return 'Сезон $p0';
  }

  @override
  String mainMenuChallengeSubtitle(String p0) {
    return '$p0 · челлендж на 6 недель';
  }

  @override
  String ui_1339(String p0, String p1) {
    return 'Сообщение $p0 из $p1';
  }

  @override
  String get ui_1340 => 'Замены на ближайший матч';

  @override
  String get ui_1341 => 'Добавить';

  @override
  String get ui_1342 =>
      'Помощник сам выпустит игрока с замены в указанное время. Если игрок недоступен, выберет другого на ту же позицию.';

  @override
  String get ui_1343 => 'Замены не запланированы.';

  @override
  String get ui_1344 => 'Новая замена';

  @override
  String get ui_1345 => 'Изменить замену';

  @override
  String get ui_1346 => 'Минута замены';

  @override
  String get ui_1347 => 'Кого заменить';

  @override
  String get ui_1348 => 'Кто выйдет со скамейки';

  @override
  String get ui_1349 =>
      'Помощник выполнит замену автоматически, даже если вы не будете вмешиваться в матч.';
}
