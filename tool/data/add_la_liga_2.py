#!/usr/bin/env python3
"""Добавляет второй дивизион Испании (Ла Лига 2) в игровой датасет.

Игроки и клубы берутся из FC26 CSV (league_name == 'La Liga 2'), календарь
строится круговым методом (2 круга, 42 тура), история титулов генерируется
детерминированно. Скрипт идемпотентен: если лига уже добавлена, ничего не делает.
"""
from __future__ import annotations

import csv
import hashlib
import io
import json
import random
import sys
from collections import Counter, defaultdict
from datetime import date, timedelta
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DATA = ROOT / 'assets' / 'data'
TOOL_DATA = ROOT / 'tool' / 'data'
sys.path.insert(0, str(TOOL_DATA))
import build_dataset as bd  # noqa: E402

LEAGUE_ID = 'league:esp_la_liga_2'
LEAGUE_FILE = 'la_liga_2'
LEAGUE_CONFIG = {
    'id': LEAGUE_ID,
    'file': LEAGUE_FILE,
    'fixture': 'es.2.json',
    'fc_league': 'La Liga 2',
    'fc_level': '2',
    'country': 'ESP',
    'name': 'Ла Лига 2',
    'shortName': 'Ла Лига 2',
    'tier': 2,
    'promotionSpots': 3,
    'relegationSpots': 0,
    'tvRevenueEurPerSeason': 8_000_000,
    'budgetFactor': 0.07,
}


def load_json(path: Path):
    return json.loads(path.read_text(encoding='utf-8'))


def save_json(path: Path, value, compact: bool = False) -> None:
    if compact:
        path.write_text(json.dumps(value, ensure_ascii=False, separators=(',', ':')), encoding='utf-8')
    else:
        path.write_text(json.dumps(value, ensure_ascii=False, indent=2), encoding='utf-8')


def round_robin(teams: list[str]):
    arr = list(teams)
    if len(arr) % 2 == 1:
        arr.append('__BYE__')
    n = len(arr)
    rounds = []
    for r in range(n - 1):
        pairs = []
        for i in range(n // 2):
            a = arr[i]
            b = arr[n - 1 - i]
            if a == '__BYE__' or b == '__BYE__':
                continue
            if (r + i) % 2 == 0:
                pairs.append((a, b))
            else:
                pairs.append((b, a))
        rounds.append(pairs)
        arr = [arr[0], arr[-1], *arr[1:-1]]
    second = [[(b, a) for a, b in pairs] for pairs in rounds]
    return rounds + second


def main() -> None:
    leagues_doc = load_json(DATA / 'leagues.json')
    if any(l['id'] == LEAGUE_ID for l in leagues_doc['leagues']):
        print('La Liga 2 already present')
        return

    rows_by_club: dict[str, list[dict]] = defaultdict(list)
    with (bd.CSV_PATH).open(encoding='utf-8-sig', newline='') as f:
        for row in csv.DictReader(f):
            if row.get('league_name') == 'La Liga 2' and (row.get('club_name') or '').strip():
                rows_by_club[row['club_name'].strip()].append(row)
    names = sorted(rows_by_club.keys())
    assert len(names) == 22, f'expected 22 clubs, got {len(names)}'

    if all(l['id'] != LEAGUE_ID for l in bd.LEAGUES):
        bd.LEAGUES.append(LEAGUE_CONFIG)

    # Клубы и игроки
    clubs_doc = load_json(DATA / 'clubs.json')
    existing_club_ids = {c['id'] for c in clubs_doc['clubs']}
    new_clubs = []
    new_players = []
    club_id_by_name: dict[str, str] = {}
    for name in names:
        club_slug = bd.slugify(name)
        club_id = f'club:esp_{club_slug}'
        assert club_id not in existing_club_ids, club_id
        club_id_by_name[name] = club_id
        colors = bd.CLUB_COLORS.get(name)
        if not colors:
            h = int(hashlib.sha1(club_id.encode()).hexdigest()[:8], 16)
            colors = bd.FALLBACK_COLORS[h % len(bd.FALLBACK_COLORS)]
        club = {
            'id': club_id,
            'name': name,
            'shortName': name,
            'country': 'ESP',
            'leagueId': LEAGUE_ID,
            'city': None,
            'stadium': None,
            'capacity': None,
            'colors': {'primary': colors[0], 'secondary': colors[1]},
            'reputation': 60,
            'transferBudgetEur': 0,
            'wageBudgetEurPerWeek': 0,
            'balanceEur': 0,
            'squadValueEur': 0,
            'wageBillEur': 0,
            'squadOverall': 0,
            'badgeAsset': f'assets/badges/esp_{club_slug}.png',
            'preferredFormation': '4-3-3',
            'preferredStyle': 'balanced',
            'rivalClubIds': [],
        }
        players = [bd.build_real_player(r) for r in rows_by_club[name]]
        players = bd.ensure_squad(club, players)
        for p in players:
            p['clubId'] = club_id
        fwd = sum(1 for p in players if p['primaryPosition'] in ('LW', 'RW', 'ST'))
        cbs = sum(1 for p in players if p['primaryPosition'] == 'CB')
        if cbs >= 3 and fwd >= 3:
            club['preferredFormation'] = '4-2-3-1'
        elif fwd >= 4:
            club['preferredFormation'] = '4-3-3'
        else:
            club['preferredFormation'] = '4-4-2'
        bd.compute_club_finances(club, players)
        if club['reputation'] >= 80:
            club['preferredStyle'] = 'possession'
        elif club['reputation'] >= 64:
            club['preferredStyle'] = 'balanced'
        else:
            club['preferredStyle'] = 'counter'
        new_clubs.append(club)
        new_players.extend(players)

    # Календарь: 2 круга, 42 тура
    schedule = round_robin(names)
    assert len(schedule) == 42, len(schedule)
    start = date(2025, 8, 16)
    fixtures = []
    idx = 1
    for r, pairs in enumerate(schedule):
        saturday = start + timedelta(days=7 * r)
        for m, (home_name, away_name) in enumerate(pairs):
            match_day = saturday if m % 2 == 0 else saturday + timedelta(days=1)
            fixtures.append({
                'id': f'fixture:{LEAGUE_FILE}_2526_{idx:04d}',
                'leagueId': LEAGUE_ID,
                'season': '2025/26',
                'round': r + 1,
                'roundLabel': f'Matchday {r + 1}',
                'date': match_day.isoformat(),
                'time': '18:00' if m % 2 == 0 else '20:00',
                'homeClubId': club_id_by_name[home_name],
                'awayClubId': club_id_by_name[away_name],
                'status': 'scheduled',
                'homeScore': None,
                'awayScore': None,
            })
            idx += 1
    assert len(fixtures) == 22 * 42 // 2 == 462

    # Пишем players/fixtures
    (DATA / 'players').mkdir(parents=True, exist_ok=True)
    (DATA / 'fixtures').mkdir(parents=True, exist_ok=True)
    save_json(DATA / 'players' / f'{LEAGUE_FILE}.json', {'leagueId': LEAGUE_ID, 'players': new_players}, compact=True)
    save_json(
        DATA / 'fixtures' / f'{LEAGUE_FILE}.json',
        {'leagueId': LEAGUE_ID, 'season': '2025/26', 'fixtures': fixtures},
        compact=True,
    )

    # Обновляем leagues.json / clubs.json
    for league in leagues_doc['leagues']:
        if league['id'] == 'league:esp_la_liga':
            league['relegationSpots'] = 3
    league_entry = {
        'id': LEAGUE_ID,
        'name': LEAGUE_CONFIG['name'],
        'shortName': LEAGUE_CONFIG['shortName'],
        'country': 'ESP',
        'tier': 2,
        'season': '2025/26',
        'clubIds': [club_id_by_name[n] for n in names],
        'promotionSpots': 3,
        'relegationSpots': 0,
        'tvRevenueEurPerSeason': LEAGUE_CONFIG['tvRevenueEurPerSeason'],
    }
    leagues_doc['leagues'].append(league_entry)
    save_json(DATA / 'leagues.json', leagues_doc)
    clubs_doc['clubs'].extend(new_clubs)
    save_json(DATA / 'clubs.json', clubs_doc)

    # История титулов для новых клубов
    honours = load_json(DATA / 'honours.json')
    for club in new_clubs:
        h = int(hashlib.sha1(club['id'].encode()).hexdigest()[:8], 16)
        entries = {LEAGUE_ID: 1 + h % 3}
        if h % 4 == 0:
            entries['cup:esp_copa'] = 1
        honours['clubs'][club['id']] = entries
    if 'description' in honours:
        honours['description'] = honours['description'].replace('214 клубов', f'{len(clubs_doc["clubs"])} клубов')
    save_json(DATA / 'honours.json', honours)

    # manifest
    manifest = load_json(DATA / 'manifest.json')
    files = manifest['files']
    files['players'][LEAGUE_FILE] = f'assets/data/players/{LEAGUE_FILE}.json'
    files['fixtures'][LEAGUE_FILE] = f'assets/data/fixtures/{LEAGUE_FILE}.json'
    old_players = manifest['counts']['players']
    old_real = manifest['counts']['realPlayers']
    old_gen = manifest['counts']['generatedPlayers']
    new_real = sum(1 for p in new_players if not p['isGenerated'])
    new_gen = sum(1 for p in new_players if p['isGenerated'])
    manifest['datasetVersion'] = '2025.26.4'
    manifest['counts']['leagues'] = len(leagues_doc['leagues'])
    manifest['counts']['clubs'] = len(clubs_doc['clubs'])
    manifest['counts']['players'] = old_players + len(new_players)
    manifest['counts']['realPlayers'] = old_real + new_real
    manifest['counts']['generatedPlayers'] = old_gen + new_gen
    manifest['counts']['fixtures'] = manifest['counts']['fixtures'] + len(fixtures)
    save_json(DATA / 'manifest.json', manifest)

    # Сырой календарь и алиасы для воспроизводимости build_dataset.py
    raw_matches = [
        {
            'round': f'Matchday {f["round"]}',
            'date': f['date'],
            'time': f['time'],
            'team1': next(n for n, cid in club_id_by_name.items() if cid == f['homeClubId']),
            'team2': next(n for n, cid in club_id_by_name.items() if cid == f['awayClubId']),
        }
        for f in fixtures
    ]
    save_json(TOOL_DATA / 'raw' / 'fixtures' / 'es.2.json', {'name': 'La Liga 2 2025/26', 'matches': raw_matches})
    aliases = load_json(TOOL_DATA / 'club_aliases.json')
    for name in names:
        aliases.setdefault(name, name)
    save_json(TOOL_DATA / 'club_aliases.json', aliases)

    print(f'added {LEAGUE_ID}: clubs={len(new_clubs)} players={len(new_players)} fixtures={len(fixtures)}')
    print(f'counts: {manifest["counts"]}')


if __name__ == '__main__':
    main()
