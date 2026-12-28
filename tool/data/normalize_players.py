#!/usr/bin/env python3
"""Нормализует датасет игроков: убирает смешанные латиницу+кириллицу имена
и истёкшие на старт сезона контракты. Идемпотентен.

Запуск:
    py tool/data/normalize_players.py
"""

from __future__ import annotations

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DATA = ROOT / 'assets' / 'data'
CYRILLIC = re.compile(r'[\u0400-\u04FF]')
LATIN = re.compile(r'[A-Za-z]')
MIN_VALID_CONTRACT = '2026-06-30'


def dump(path: Path, payload) -> None:
    path.write_text(json.dumps(payload, ensure_ascii=False, separators=(',', ':')), encoding='utf-8')


def clean_name(value: str) -> str:
    if not (CYRILLIC.search(value) and LATIN.search(value)):
        return value.strip()
    latin_only = CYRILLIC.sub(' ', value)
    latin_only = re.sub(r'\s+', ' ', latin_only).strip(' -')
    return latin_only if LATIN.search(latin_only) else value.strip()


def fix_players(players: list[dict]) -> tuple[int, int]:
    renamed = 0
    contracts = 0
    for p in players:
        for key in ('name', 'shortName'):
            raw = p.get(key)
            if isinstance(raw, str):
                cleaned = clean_name(raw)
                if cleaned != raw:
                    p[key] = cleaned
                    if key == 'name':
                        renamed += 1
        until = p.get('contractUntil')
        if isinstance(until, str) and until < MIN_VALID_CONTRACT:
            p['contractUntil'] = MIN_VALID_CONTRACT
            contracts += 1
    return renamed, contracts


def main() -> None:
    total_renamed = 0
    total_contracts = 0
    files = sorted((DATA / 'players').glob('*.json')) + [DATA / 'free_agents.json']
    for path in files:
        payload = json.loads(path.read_text(encoding='utf-8'))
        renamed, contracts = fix_players(payload.get('players', []))
        if renamed or contracts:
            dump(path, payload)
            total_renamed += renamed
            total_contracts += contracts
            print(f'{path.name}: имён исправлено {renamed}, контрактов {contracts}')
    print(f'Итого: имён {total_renamed}, контрактов {total_contracts}')
    sys.exit(0)


if __name__ == '__main__':
    main()
