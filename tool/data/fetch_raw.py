#!/usr/bin/env python3
"""Скачивает сырые источники Coach Career в tool/data/raw/.

Запуск:
    py tool/data/fetch_raw.py
    py tool/data/fetch_raw.py --force

Источники:
    - Kaggle rovnez/fc-26-fifa-26-player-data (CC BY 4.0)
    - openfootball/football.json 2025-26 (CC0)
"""

from __future__ import annotations

import io
import sys
import urllib.request
import zipfile
from pathlib import Path

sys.stdout.reconfigure(encoding='utf-8')

ROOT = Path(__file__).resolve().parents[2]
RAW = ROOT / 'tool' / 'data' / 'raw'
FC26_DIR = RAW / 'fc26'
FC26_CSV = FC26_DIR / 'FC26_20250921.csv'
FIXTURES_DIR = RAW / 'fixtures'
FC26_URL = 'https://www.kaggle.com/api/v1/datasets/download/rovnez/fc-26-fifa-26-player-data'
FIXTURE_FILES = ['en.1.json', 'en.2.json', 'es.1.json', 'de.1.json', 'fr.1.json', 'it.1.json', 'pt.1.json', 'nl.1.json', 'be.1.json', 'tr.1.json', 'at.1.json', 'sco.1.json']
FIXTURE_BASE = 'https://raw.githubusercontent.com/openfootball/football.json/master/2025-26/'


def download(url: str) -> bytes:
    req = urllib.request.Request(url, headers={'User-Agent': 'CoachCareer data pipeline'})
    return urllib.request.urlopen(req, timeout=120).read()


def main() -> None:
    force = '--force' in sys.argv
    FC26_DIR.mkdir(parents=True, exist_ok=True)
    FIXTURES_DIR.mkdir(parents=True, exist_ok=True)

    if force or not FC26_CSV.exists():
        print('Скачивание FC 26…')
        archive = download(FC26_URL)
        with zipfile.ZipFile(io.BytesIO(archive)) as zf:
            zf.extractall(FC26_DIR)
        if not FC26_CSV.exists():
            # На случай, если файл лежит во вложенной папке
            matches = list(FC26_DIR.rglob('FC26_20250921.csv'))
            if not matches:
                raise SystemExit('В архиве FC 26 не найден FC26_20250921.csv')
        print(f'  OK: {FC26_CSV.relative_to(ROOT)} ({FC26_CSV.stat().st_size} байт)')
    else:
        print(f'FC 26 уже скачан: {FC26_CSV.relative_to(ROOT)}')

    for name in FIXTURE_FILES:
        target = FIXTURES_DIR / name
        if force or not target.exists():
            data = download(FIXTURE_BASE + name)
            target.write_bytes(data)
            print(f'  скачан {name} ({len(data)} байт)')
        else:
            print(f'  уже есть {name}')
    print('Готово.')


if __name__ == '__main__':
    main()
