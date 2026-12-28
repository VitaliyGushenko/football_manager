# Пайплайн данных Coach Career

Все команды выполняются из корня проекта. Нужен Python 3.12+ (стандартная библиотека, без pandas).

## Шаги

```bash
py tool/data/fetch_raw.py
py tool/data/fetch_badges.py
py tool/data/make_dataset.py   # build -> add_la_liga_2 -> enrich -> normalize -> validate
```

Либо те же шаги вручную (именно в таком порядке):

```bash
py tool/data/build_dataset.py
py tool/data/add_la_liga_2.py
py tool/data/enrich_dataset.py
py tool/data/normalize_players.py
py tool/data/validate_dataset.py
```

`make_dataset.py` — единый оркестратор: останавливается на первом шаге с ошибкой,
поэтому датасет нельзя собрать «наполовину». `normalize_players.py` идемпотентно
убирает смешанные латиницу+кириллицу имена и истёкшие на старт сезона контракты.

### `enrich_dataset.py`

Дополняет клубы городом, стадионом, вместимостью, предпочтительной схемой и
принципиальными соперниками, пересчитывает `wageBillEur`/`squadOverall` и
поднимает версию датасета (`2025.26.5`). Обязателен после `build_dataset.py` и
`add_la_liga_2.py`.

### `fetch_raw.py`

Скачивает:

- `tool/data/raw/fc26.zip` → `tool/data/raw/fc26/FC26_20250921.csv`
  (Kaggle `rovnez/fc-26-fifa-26-player-data`, CC BY 4.0);
- `tool/data/raw/fixtures/{en.1,en.2,es.1,de.1,fr.1,it.1,pt.1,nl.1,be.1,tr.1,at.1,sco.1}.json`
  (openfootball/football.json, сезон 2025/26, CC0).

Флаг `--force` перекачивает файлы заново.

### `build_dataset.py`

Собирает:

- `assets/data/manifest.json`
- `assets/data/countries.json`
- `assets/data/leagues.json`
- `assets/data/clubs.json`
- `assets/data/players/<league>.json`
- `assets/data/fixtures/<league>.json`
- `tool/data/report.md`

Использует ручные справочники:

- `club_aliases.json` — сопоставление названий команд openfootball с названиями клубов в FC 26;
- `nationalities.json` — национальность → ISO3 для флага и русское название;
- встроенные таблицы в `build_dataset.py` — цвета, репутация, бюджеты, генерация молодёжи,
  маппинг атрибутов.

### `fetch_badges.py`

Берёт HTML паков FCLOGO 2025/26 из `tool/data/raw/fclogo/` (или скачивает страницы заново),
находит ссылки на изображения Sanity CDN, скачивает PNG 256×256 в `assets/badges/` и пишет
`tool/data/badge_sources.json`. Соответствие слагов паков и клубов — в `badge_map.json`.

### `validate_dataset.py`

Проверяет:

- 13 лиг, 236 клубов, 4 254 матча, количество игроков совпадает с манифестом;
- размеры лиг (20/24/22/20/18/18/20/18/18/16/18/12/12; у шотландского Премьершипа 33 тура);
- 25–30 игроков в клубе и минимумы по позициям (2 GK, 7 DEF, 7 MID, 3 FWD);
- уникальность ID, диапазоны атрибутов, overall/potential, стоимость/зарплату, контракт
  (не истёкший до старта сезона), возраст относительно даты рождения, отсутствие
  смешанных латиницы+кириллицы имён;
- календарь: каждый клуб играет 2×(N−1) матчей (Шотландия — 33), в каждом туре N/2 матчей,
  стартовый статус;
- свободные агенты (`free_agents.json`): уникальные id, отсутствие клуба, контракты;
- `honours.json`: структура «клуб → соревнование → количество»;
- совпадение счётчиков манифеста (лиги, клубы, игроки, свободные агенты);
- наличие эмблем (для части новых клубов допускается монограмма) и флагов.

Код возврата 0 — ошибок нет.

## Файлы

| Файл | Назначение |
|---|---|
| `fetch_raw.py` | загрузка сырых данных |
| `build_dataset.py` | сборка игрового датасета |
| `add_la_liga_2.py` | добавление Ла Лиги 2 (22 клуба, 629 игроков, 462 матча) |
| `enrich_dataset.py` | обогащение клубов и пересчёт бюджетов |
| `normalize_players.py` | нормализация имён и контрактов |
| `make_dataset.py` | оркестратор всех шагов сборки |
| `fetch_badges.py` | загрузка эмблем |
| `validate_dataset.py` | валидация |
| `club_aliases.json` | алиасы клубов |
| `nationalities.json` | национальности и флаги |
| `badge_map.json` | слаги эмблем → клубы |
| `badge_sources.json` | исходные ссылки эмблем (генерируется) |
| `report.md` | отчёт по составам и бюджетам (генерируется) |
| `raw/` | сырые источники (gitignored) |
