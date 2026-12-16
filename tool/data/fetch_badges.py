#!/usr/bin/env python3
"""Скачивает эмблемы 120 клубов из паков FCLOGO 2025/26 и сохраняет в assets/badges.

Запуск:
    py tool/data/fetch_badges.py
"""

from __future__ import annotations

import json
import re
import sys
import time
import urllib.request
from pathlib import Path

sys.stdout.reconfigure(encoding='utf-8')

ROOT = Path(__file__).resolve().parents[2]
RAW = ROOT / 'tool' / 'data' / 'raw' / 'fclogo'
OUT = ROOT / 'assets' / 'badges'
CLUBS = ROOT / 'assets' / 'data' / 'clubs.json'
BADGE_MAP = json.loads((ROOT / 'tool' / 'data' / 'badge_map.json').read_text(encoding='utf-8'))

PACKS = [
    ('premier_league', 'https://fclogo.top/pack/25-26-Premier-League', 20),
    ('championship', 'https://fclogo.top/pack/25-26-efl-championship', 24),
    ('la_liga', 'https://fclogo.top/pack/25-26-laliga-primera-division', 20),
    ('bundesliga', 'https://fclogo.top/pack/25-26-bundesliga', 18),
    ('ligue_1', 'https://fclogo.top/pack/25-26-ligue-1', 18),
    ('serie_a', 'https://fclogo.top/pack/25-26-Serie-A', 20),
    ('eredivisie', 'https://fclogo.top/pack/25-26-eredivisie', 18),
]


def fetch(url: str, timeout: int = 40) -> bytes:
    req = urllib.request.Request(url, headers={'User-Agent': 'Mozilla/5.0 (CoachCareer data pipeline)'})
    return urllib.request.urlopen(req, timeout=timeout).read()


def norm_slug(url_part: str) -> str:
    slug = url_part.split('/club/')[-1]
    slug = re.sub(r'-v\d+(-minor)?$', '', slug, flags=re.I)
    return slug.lower()


def main() -> None:
    clubs = json.loads(CLUBS.read_text(encoding='utf-8'))['clubs']
    club_by_name = {c['name']: c for c in clubs}
    OUT.mkdir(parents=True, exist_ok=True)
    RAW.mkdir(parents=True, exist_ok=True)
    sources_path = ROOT / 'tool' / 'data' / 'badge_sources.json'
    sources = json.loads(sources_path.read_text(encoding='utf-8')) if sources_path.exists() else {}
    errors = []

    for pack, url, expected in PACKS:
        html_path = RAW / f'{pack}.html'
        if html_path.exists():
            html = html_path.read_text(encoding='utf-8')
        else:
            html = fetch(url).decode('utf-8', 'replace')
            html_path.write_text(html, encoding='utf-8')

        items = re.findall(r'<a[^>]+href="([^"]*/club/[^"]+)"[^>]*>(.*?)</a>', html, re.S)
        found = []
        for href, inner in items:
            m = re.search(r'<img[^>]+src="(https://cdn\.sanity\.io/[^"]+)"', inner)
            if m:
                found.append((norm_slug(href), m.group(1).replace('&amp;', '&')))
        if len(found) != expected:
            errors.append(f'{pack}: найдено {len(found)} логотипов, ожидалось {expected}')
        mapping = BADGE_MAP.get(pack, {})
        for slug, img_url in found:
            fc_name = mapping.get(slug)
            if not fc_name:
                errors.append(f'{pack}: нет маппинга для {slug}')
                continue
            club = club_by_name.get(fc_name)
            if not club:
                errors.append(f'{pack}: клуб {fc_name!r} не найден в clubs.json')
                continue
            target = ROOT / club['badgeAsset']
            if target.exists() and target.stat().st_size > 500:
                continue
            png_url = re.sub(r'\?.*$', '?w=256&fm=png&q=95', img_url)
            try:
                data = fetch(png_url)
            except Exception as e:
                errors.append(f'{pack}: не скачан {fc_name}: {e}')
                continue
            if not data.startswith(b'\x89PNG'):
                errors.append(f'{pack}: {fc_name} — не PNG ({len(data)} байт)')
                continue
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(data)
            sources[club['id']] = {'pack': pack, 'packPage': url, 'slug': slug, 'imageUrl': png_url}
            time.sleep(0.05)

    sources_path.write_text(json.dumps(sources, ensure_ascii=False, indent=2), encoding='utf-8')
    files = list(OUT.glob('*.png'))
    print(f'эмблем скачано: {len(files)} / {len(clubs)}')
    print(f'ошибок: {len(errors)}')
    for e in errors[:30]:
        print('  ERROR', e)
    if errors:
        sys.exit(1)


if __name__ == '__main__':
    main()
