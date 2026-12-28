#!/usr/bin/env python3
"""Единый оркестратор сборки датасета Coach Career.

Запускает шаги в правильном порядке:
    build_dataset.py -> add_la_liga_2.py -> enrich_dataset.py ->
    normalize_players.py -> validate_dataset.py

Запуск (из корня проекта):
    py tool/data/make_dataset.py
    py tool/data/make_dataset.py --skip-la-liga-2
"""

from __future__ import annotations

import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
TOOL = Path(__file__).resolve().parent


def run(script: str, *args: str) -> None:
    cmd = [sys.executable, str(TOOL / script), *args]
    print('>>', ' '.join(cmd))
    result = subprocess.run(cmd, cwd=ROOT)
    if result.returncode != 0:
        raise SystemExit(result.returncode)


def main() -> None:
    args = set(sys.argv[1:])
    run('build_dataset.py')
    if '--skip-la-liga-2' not in args:
        run('add_la_liga_2.py')
    run('enrich_dataset.py')
    run('normalize_players.py')
    run('validate_dataset.py')
    print('Датасет собран и проверен.')


if __name__ == '__main__':
    main()
