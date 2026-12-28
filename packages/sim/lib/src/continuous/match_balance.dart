/// Централизованные константы «живого» матча (Часть II плана).
///
/// Держим здесь параметры, которые чаще всего тюнятся на плейтесте, чтобы
/// менять числа, а не архитектуру. Все значения детерминированы и не зависят
/// от реального времени.
class MatchBalance {
  const MatchBalance._();

  /// Фиксированный шаг симуляции (20 Гц) и подшаг физики мяча (120 Гц).
  static const double simStep = 0.05;
  static const double physicsStep = 1.0 / 120.0;

  // --- Физика игрока -------------------------------------------------------
  /// Разгон/торможение AI-игрока (м/с²) подмешиваются к `agility`.
  static const double aiAccelBase = 7.5;
  static const double aiAccelAgility = 3.5;
  static const double aiBrakeBase = 12.0;
  static const double aiBrakeAgility = 4.0;
  static const double manualAccel = 14.0;
  static const double manualBrake = 18.0;

  /// Скорость поворота корпуса (рад/с) = base + agility * agilityScale.
  static const double turnRateBase = 5.5;
  static const double turnRateAgility = 5.0;

  /// Резкий разворот на скорости: порог угла и потеря темпа.
  static const double sharpTurnAngle = 2.0;
  static const double sharpTurnMinSpeed = 5.0;
  static const double sharpTurnSpeedLoss = 0.72;
  static const double offBalanceDuration = 0.26;

  /// Множители скорости при беге спиной/боком.
  static const double backpedalSpeedFactor = 0.55;
  static const double strafeSpeedFactor = 0.72;

  /// Мягкие столкновения: радиус плеч и упругость расталкивания.
  static const double contactRadius = 0.78;
  static const double contactImpulse = 0.22;

  // --- Единоборства --------------------------------------------------------
  /// Дистанция попытки отбора и радиус подбора свободного мяча.
  static const double tackleRange = 2.6;
  static const double pickupRange = 2.0;
  static const double pickupRangeGk = 2.6;

  /// Доля чистых отборов, после которых мяч остаётся у защитника.
  /// Остальные успешные отборы выбивают мяч в свободную борьбу (рикошет).
  static const double tackleCleanWinShare = 0.76;

  /// Доля заблокированных ударов, которые остаются в игре рикошетом
  /// (остальные уходят на угловой — сохраняет баланс стандартов).
  static const double blockLooseShare = 0.10;

  /// Вероятность ошибки первого касания при приёме свободного мяча.
  static const double looseControlBaseError = 0.08;

  // --- Правила -------------------------------------------------------------
  /// Длительность окна преимущества после фола.
  static const double advantageWindow = 1.8;

  /// Доля фолов вне штрафной, где судья даёт преимущество.
  static const double advantageChance = 0.28;

  // --- Восприятие и решения ------------------------------------------------
  /// Интервал обновления снимка восприятия (с) и задержка реакции.
  static const double perceptionMinInterval = 0.10;
  static const double perceptionMaxInterval = 0.30;
  static const double reactionBase = 0.10;
  static const double reactionAnticipationScale = 0.14;
  static const double reactionMax = 0.28;

  /// Радиусы обзора: полный обзор рядом и конус впереди.
  static const double visionNearRadius = 7.0;
  static const double visionFarRadius = 34.0;
  static const double visionConeCos = -0.17; // ~±100°

  /// Фиксация решения (commitment time) для владельца мяча.
  static const double commitmentMin = 0.15;
  static const double commitmentMax = 0.40;

  /// Масштаб ошибки наблюдения других игроков (0 — идеальный обзор).
  static const double perceptionErrorScale = 0.55;

  /// Память о других игроках: после этого возраста растёт риск брака паса.
  static const double perceptionStaleAge = 0.28;

  // --- Командная тактика ---------------------------------------------------
  /// Минимальная длительность фазы перед переключением (гистерезис).
  static const double phaseMinDwell = 0.9;

  /// Триггер контрпрессинга после потери мяча (с).
  static const double counterPressWindow = 3.5;

  // --- Вратарь -------------------------------------------------------------
  /// Радиус выхода на навес/прострел и высота, которую вратарь забирает.
  static const double gkClaimRadius = 3.5;
  static const double gkClaimHeight = 2.6;

  // --- Контекст матча ------------------------------------------------------
  /// Последние минуты, когда растёт навал/навесы.
  static const double lateGameMinute = 78.0;
  static const double lateGameCrossBonus = 1.1;
  static const double trailingRiskBonus = 0.45;
}
