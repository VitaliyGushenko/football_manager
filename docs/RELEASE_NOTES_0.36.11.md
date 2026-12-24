# Coach Career 0.36.11 — джойстик правее и выше

Патч-релиз к 0.36.10: джойстик перенесён ближе к центру правой части экрана и
поднят выше от нижнего края.

## Что нового

- **Позиция джойстика.** Отступ слева увеличен: compact `6 → 20` px (`14` на
  экранах `<360 px`), regular `12 → 32` px. Отступ снизу: compact `14 → 24` px
  (`18` на `<360 px`), regular `22 → 36` px.
- **Зона захвата.** `1.45 × base` вместо `1.5 × base`, чтобы после сдвига вправо
  увеличенный джойстик не пересекался с дугой правых кнопок.
- **Проверка раскладки.** Тест дополнительно проверяет отступы джойстика слева и
  снизу и его размер на `640×300`, `360×230`, `320×210`.

## Проверка

- `flutter test --no-pub test/player_career_widget_test.dart --plain-name "player controls: buttons larger, separated and inside panel on different sizes"` — passed.
- `flutter analyze lib/features/match/player_match_controls.dart test/player_career_widget_test.dart` — без замечаний.
- Версия приложения: `0.36.11+3611`.
