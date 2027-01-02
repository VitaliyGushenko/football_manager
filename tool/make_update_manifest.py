#!/usr/bin/env python3
"""Собирает update.json для GitHub Release Coach Career.

Запускается из GitHub Actions после сборки APK. Все значения берутся из
переменных окружения, чтобы не хранить версию в двух местах.

Поддерживает split-per-abi: для каждой ABI задаются
`VARIANT_<ABI>_SHA256` и `VARIANT_<ABI>_SIZE` (ABI: ARM64, ARMV7, X64).
Основные поля (`apkAsset`/`apkUrl`/`sha256`/`sizeBytes`) указывают на
основной вариант (`PRIMARY_ABI`, по умолчанию `arm64-v8a`) — для старых
клиентов, которые ещё не знают про `variants`.
"""

from __future__ import annotations

import json
import os
from datetime import datetime, timezone
from pathlib import Path

# Ключ в variants → суффикс переменных окружения.
VARIANTS = (
    ('arm64-v8a', 'ARM64'),
    ('armeabi-v7a', 'ARMV7'),
    ('x86_64', 'X64'),
)

# Flutter при --split-per-abi добавляет к versionCode APK смещение архитектуры
# (+1000 armeabi-v7a, +2000 arm64-v8a, +4000 x86_64). В манифесте храним код
# с максимальным запасом +4000, чтобы обновление видели и старые версии
# приложения, которые сравнивали versionCode манифеста с кодом APK напрямую.
# Новые версии сравнивают versionName и базовый код из имени версии.
LEGACY_ABI_OFFSET = 4000


def required(name: str) -> str:
    value = os.environ.get(name, "").strip()
    if not value:
        raise SystemExit(f"Не задана переменная окружения {name}")
    return value


def main() -> None:
    version = required("VERSION")
    version_code = int(required("VERSION_CODE"))
    tag = required("TAG")
    repository = required("GITHUB_REPOSITORY")
    changelog = os.environ.get("CHANGELOG", "").strip() or "Автоматическая сборка."
    min_supported = int(os.environ.get("MIN_SUPPORTED_VERSION_CODE", "100"))
    channel = "beta" if os.environ.get("PRERELEASE", "").lower() == "true" else "stable"
    base_url = f"https://github.com/{repository}/releases/download/{tag}"

    variants: dict[str, dict] = {}
    for abi, suffix in VARIANTS:
        sha = os.environ.get(f"VARIANT_{suffix}_SHA256", "").strip().lower()
        size_raw = os.environ.get(f"VARIANT_{suffix}_SIZE", "").strip()
        if not sha or not size_raw:
            continue
        asset = f"coach-career-{version}-{abi}.apk"
        variants[abi] = {
            "apkAsset": asset,
            "apkUrl": f"{base_url}/{asset}",
            "sha256": sha,
            "sizeBytes": int(size_raw),
        }

    if variants:
        primary_abi = os.environ.get("PRIMARY_ABI", "arm64-v8a").strip()
        if primary_abi not in variants:
            primary_abi = next(iter(variants))
        primary = variants[primary_abi]
        apk_asset = primary["apkAsset"]
        apk_url = primary["apkUrl"]
        sha256 = primary["sha256"]
        size_bytes = primary["sizeBytes"]
    else:
        # Резервный путь для ручной сборки одним универсальным APK.
        apk_asset = f"coach-career-{version}.apk"
        apk_url = f"{base_url}/{apk_asset}"
        sha256 = required("SHA256").lower()
        size_bytes = int(required("SIZE"))

    manifest = {
        "versionCode": version_code + LEGACY_ABI_OFFSET,
        "versionName": version,
        "channel": channel,
        "apkAsset": apk_asset,
        "apkUrl": apk_url,
        "sha256": sha256,
        "sizeBytes": size_bytes,
        "minSupportedVersionCode": min_supported,
        "force": False,
        "rolloutPercent": 100,
        "changelog": changelog,
        "publishedAt": datetime.now(timezone.utc).isoformat(timespec="seconds").replace("+00:00", "Z"),
    }
    if variants:
        manifest["variants"] = variants

    output = Path("release/update.json")
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(output.read_text(encoding="utf-8"))


if __name__ == "__main__":
    main()
