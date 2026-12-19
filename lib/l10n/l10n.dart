import 'package:flutter/widgets.dart';

import 'app_localizations.dart';

export 'app_localizations.dart';

/// Доступ к строкам интерфейса. Если тест или превью открывают экран в
/// собственном `MaterialApp` без делегатов локализации, используется русская
/// локаль по умолчанию, поэтому виджет не падает.
extension AppLocalizationsX on BuildContext {
  AppLocalizations get l10n =>
      Localizations.of<AppLocalizations>(this, AppLocalizations) ??
      lookupAppLocalizations(const Locale('ru'));
}
