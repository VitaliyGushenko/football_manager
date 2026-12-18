# Геоданные для 3D-глобуса

`globe_geometry.json` — упрощённые контуры суши и играбельных стран для глобуса выбора клуба.

- Источник: [Natural Earth](https://www.naturalearthdata.com/) (public domain):
  - `ne_50m_land` — суша;
  - `ne_50m_admin_0_countries` — страны;
  - `ne_10m_admin_1_states_provinces` — Англия и Шотландия (отдельные части Великобритании).
- Генератор: `tool/geo/build_globe_data.py`; он пишет `globe_geometry.json` и
  встроенный Dart-файл `lib/features/start/globe_geometry_data.dart` (используется приложением
  без асинхронной загрузки).
- Формат: `land` — список внешних колец `[[lon, lat], ...]`; `countries` — словарь
  `код страны -> список колец`. Заморские территории играбельных стран за пределами
  Европы отфильтрованы.
