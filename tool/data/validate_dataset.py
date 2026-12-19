#!/usr/bin/env python3
"""Проверяет целостность собранного датасета Coach Career.

Запуск:
    py tool/data/validate_dataset.py
Код возврата 0 — ошибок нет, 1 — есть.
"""

from __future__ import annotations

import json
import re
import sys
from collections import Counter, defaultdict
from pathlib import Path

sys.stdout.reconfigure(encoding='utf-8')

ROOT = Path(__file__).resolve().parents[2]
DATA = ROOT / 'assets' / 'data'
FLAGS = ROOT / 'assets' / 'flags'

OUTFIELD_ATTRS = [
    'finishing', 'passing', 'dribbling', 'firstTouch', 'crossing', 'tackling', 'marking',
    'heading', 'technique', 'longShots', 'anticipation', 'composure', 'concentration',
    'decisions', 'determination', 'offTheBall', 'positioning', 'teamwork', 'vision',
    'acceleration', 'pace', 'stamina', 'strength', 'agility', 'balance',
]
GK_ATTRS = [
    'reflexes', 'handling', 'oneOnOnes', 'aerialReach', 'commandOfArea', 'kicking',
    'rushingOut', 'communication', 'throwing',
]
GROUPS = {
    'GK': {'GK'},
    'DEF': {'CB', 'LB', 'RB'},
    'MID': {'DM', 'CM', 'AM'},
    'FWD': {'LW', 'RW', 'ST'},
}
EXPECTED = {
    'league:eng_premier': (20, 380),
    'league:eng_championship': (24, 552),
    'league:esp_la_liga': (20, 380),
    'league:esp_la_liga_2': (22, 462),
    'league:ger_bundesliga': (18, 306),
    'league:fra_ligue_1': (18, 306),
    'league:ita_serie_a': (20, 380),
    'league:por_primeira': (18, 306),
    'league:ned_eredivisie': (18, 306),
    'league:bel_pro_league': (16, 240),
    'league:tur_super_lig': (18, 306),
    'league:aut_bundesliga': (12, 132),
    'league:sco_premiership': (12, 198),
}

errors: list[str] = []
warnings: list[str] = []


def err(msg: str) -> None:
    errors.append(msg)


def warn(msg: str) -> None:
    warnings.append(msg)


def load(path: Path):
    return json.loads(path.read_text(encoding='utf-8'))


def main() -> None:
    manifest = load(DATA / 'manifest.json')
    leagues = load(DATA / 'leagues.json')['leagues']
    clubs = load(DATA / 'clubs.json')['clubs']
    fixtures_index = load(DATA / 'manifest.json')['files']['fixtures']

    club_by_id = {}
    for c in clubs:
        if c['id'] in club_by_id:
            err(f'дубль клуба {c["id"]}')
        club_by_id[c['id']] = c
        for key in ('name', 'leagueId', 'country', 'badgeAsset'):
            if not c.get(key):
                err(f'{c["id"]}: пустое поле {key}')
        if not (1 <= c['reputation'] <= 100):
            err(f'{c["id"]}: репутация {c["reputation"]}')
        if c['transferBudgetEur'] <= 0 or c['wageBudgetEurPerWeek'] <= 0:
            err(f'{c["id"]}: бюджет <= 0')
        if c['wageBillEur'] > c['wageBudgetEurPerWeek']:
            err(f'{c["id"]}: ведомость {c["wageBillEur"]} > бюджета {c["wageBudgetEurPerWeek"]}')
        for key in ('city', 'stadium', 'preferredFormation'):
            if not c.get(key):
                err(f'{c["id"]}: пустое поле {key}')
        if not isinstance(c.get('capacity'), int) or c['capacity'] < 1000:
            err(f'{c["id"]}: вместимость {c.get("capacity")}')
        rival_ids = c.get('rivalClubIds') or []
        if not rival_ids:
            err(f'{c["id"]}: нет принципиальных соперников')

    for c in clubs:
        for rival in c.get('rivalClubIds') or []:
            if rival not in club_by_id or rival == c['id']:
                err(f'{c["id"]}: некорректный rival {rival}')

    if len(leagues) != len(EXPECTED):
        err(f'лиг {len(leagues)}, ожидалось {len(EXPECTED)}')
    expected_clubs = sum(v[0] for v in EXPECTED.values())
    if len(clubs) != expected_clubs:
        err(f'клубов {len(clubs)}, ожидалось {expected_clubs}')

    all_players = []
    player_ids = set()
    all_fixtures = []

    for league in leagues:
        lid = league['id']
        exp_clubs, exp_matches = EXPECTED[lid]
        if len(league['clubIds']) != exp_clubs:
            err(f'{lid}: клубов {len(league["clubIds"])}, ожидалось {exp_clubs}')
        for cid in league['clubIds']:
            if cid not in club_by_id:
                err(f'{lid}: ссылка на несуществующий клуб {cid}')
            elif club_by_id[cid]['leagueId'] != lid:
                err(f'{lid}: клуб {cid} приписан к {club_by_id[cid]["leagueId"]}')

        # players
        file_key = next(k for k in manifest['files']['players'] if k in fixtures_index or True)
        # find by leagueId inside players files
        pdata = None
        for fname in manifest['files']['players'].values():
            d = load(ROOT / fname)
            if d.get('leagueId') == lid:
                pdata = d
                break
        if pdata is None:
            err(f'{lid}: не найден файл игроков')
            continue
        for p in pdata['players']:
            all_players.append(p)
            pid = p['id']
            if pid in player_ids:
                err(f'дубль игрока {pid}')
            player_ids.add(pid)
            cid = p.get('clubId')
            if cid not in league['clubIds']:
                err(f'{pid}: clubId {cid} не из лиги {lid}')
            if not (1 <= p['overall'] <= 99):
                err(f'{pid}: overall {p["overall"]}')
            if p['potential'] < p['overall']:
                err(f'{pid}: potential {p["potential"]} < overall {p["overall"]}')
            if p['marketValueEur'] <= 0 or p['weeklyWageEur'] <= 0:
                err(f'{pid}: value/wage <= 0')
            if not re.fullmatch(r'\d{4}-06-30', str(p.get('contractUntil', ''))):
                err(f'{pid}: contractUntil {p.get("contractUntil")}')
            attrs = p.get('attributes') or {}
            for a in OUTFIELD_ATTRS:
                if a not in attrs:
                    err(f'{pid}: нет атрибута {a}')
                    break
                if not (1 <= attrs[a] <= 99):
                    err(f'{pid}: атрибут {a}={attrs[a]}')
            if p['primaryPosition'] == 'GK':
                gk = p.get('goalkeeping') or {}
                for a in GK_ATTRS:
                    if a not in gk:
                        err(f'{pid}: нет вратарского атрибута {a}')
                        break
                    if not (1 <= gk[a] <= 99):
                        err(f'{pid}: вратарский {a}={gk[a]}')
            if not p.get('nationality', {}).get('iso3'):
                warn(f'{pid}: нет iso3 национальности {p.get("nationality", {}).get("name")}')
            elif not (FLAGS / f'{p["nationality"]["iso3"]}.png').exists():
                warn(f'{pid}: нет флага {p["nationality"]["iso3"]}.png')

        # squads
        by_club = defaultdict(list)
        for p in pdata['players']:
            by_club[p['clubId']].append(p)
        for cid in league['clubIds']:
            squad = by_club.get(cid, [])
            if not (25 <= len(squad) <= 30):
                err(f'{cid}: игроков {len(squad)}, нужно 25-30')
            counts = Counter(next(g for g, m in GROUPS.items() if p['primaryPosition'] in m) for p in squad)
            if counts['GK'] < 2:
                err(f'{cid}: вратарей {counts["GK"]}')
            if counts['DEF'] < 7:
                err(f'{cid}: защитников {counts["DEF"]}')
            if counts['MID'] < 7:
                err(f'{cid}: полузащитников {counts["MID"]}')
            if counts['FWD'] < 3:
                err(f'{cid}: форвардов {counts["FWD"]}')
            if len({p['squadNumber'] for p in squad}) != len(squad):
                err(f'{cid}: дубли номеров')

        # fixtures
        fdata = load(ROOT / manifest['files']['fixtures'][next(k for k, v in manifest['files']['fixtures'].items() if load(ROOT / v).get('leagueId') == lid)])
        fixtures = fdata['fixtures']
        all_fixtures.extend(fixtures)
        if len(fixtures) != exp_matches:
            err(f'{lid}: матчей {len(fixtures)}, ожидалось {exp_matches}')
        played = Counter()
        rounds = defaultdict(list)
        for f in fixtures:
            for key in ('homeClubId', 'awayClubId'):
                if f[key] not in league['clubIds']:
                    err(f'{f["id"]}: {key} {f[key]} не из лиги')
            if f['homeClubId'] == f['awayClubId']:
                err(f'{f["id"]}: клуб сам с собой')
            played[f['homeClubId']] += 1
            played[f['awayClubId']] += 1
            rounds[f['round']].append(f)
            if not re.fullmatch(r'2025-\d{2}-\d{2}|2026-\d{2}-\d{2}', str(f['date'])):
                err(f'{f["id"]}: дата {f["date"]}')
            if f['status'] != 'scheduled' or f['homeScore'] is not None:
                err(f'{f["id"]}: стартовый статус/счёт')
        n = len(league['clubIds'])
        games_per_club = 33 if lid == 'league:sco_premiership' else 2 * (n - 1)
        for cid in league['clubIds']:
            if played[cid] != games_per_club:
                err(f'{lid}: {cid} играет {played[cid]}, ожидалось {games_per_club}')
        for rnd, items in rounds.items():
            if len(items) != n // 2:
                err(f'{lid}: тур {rnd} — {len(items)} матчей, ожидалось {n // 2}')

    expected_fixtures = sum(v[1] for v in EXPECTED.values())
    if len(all_fixtures) != expected_fixtures:
        err(f'матчей всего {len(all_fixtures)}, ожидалось {expected_fixtures}')
    if len(all_players) != manifest['counts']['players']:
        err(f'игроков {len(all_players)}, в манифесте {manifest["counts"]["players"]}')

    # badges
    badge_dir = ROOT / 'assets' / 'badges'
    missing_badges = [c['id'] for c in clubs if not (ROOT / c['badgeAsset']).exists()]
    if missing_badges:
        warn(f'нет эмблем {len(missing_badges)} клубов (будут монограммы): {", ".join(missing_badges[:8])}{"..." if len(missing_badges) > 8 else ""}')

    print(f'Лиги: {len(leagues)}')
    print(f'Клубы: {len(clubs)}')
    print(f'Игроки: {len(all_players)} (реальных {sum(1 for p in all_players if not p["isGenerated"])}, сгенерированных {sum(1 for p in all_players if p["isGenerated"])})')
    print(f'Матчи: {len(all_fixtures)}')
    print(f'Эмблемы: {len(clubs) - len(missing_badges)}/{len(clubs)}')
    print(f'Ошибки: {len(errors)}')
    print(f'Предупреждения: {len(warnings)}')
    for w in warnings[:20]:
        print('  WARN', w)
    for e in errors[:50]:
        print('  ERROR', e)
    if errors:
        sys.exit(1)


if __name__ == '__main__':
    main()
