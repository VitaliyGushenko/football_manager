#!/usr/bin/env python3
"""Собирает данные для 3D-глобуса выбора страны.

Источник — Natural Earth (public domain): суша 1:50m, страны 1:50m и
административные единицы Великобритании 1:10m (для отдельных Англии и
Шотландии). Скрипт скачивает исходники в tool/geo/raw/, упрощает геометрию
и пишет assets/geo/globe_geometry.json.

Требования: Python 3.10+ и shapely (`py -3 -m pip install shapely`).

Запуск из корня репозитория:
    py -3 tool/geo/build_globe_data.py
"""

from __future__ import annotations

import json
import math
import urllib.request
from pathlib import Path

from shapely.geometry import MultiPolygon, Polygon, shape
from shapely.ops import unary_union

ROOT = Path(__file__).resolve().parents[2]
RAW_DIR = ROOT / "tool" / "geo" / "raw"
OUT_PATH = ROOT / "assets" / "geo" / "globe_geometry.json"
DART_OUT_PATH = ROOT / "lib" / "features" / "start" / "globe_geometry_data.dart"

BASE_URL = "https://raw.githubusercontent.com/nvkelso/natural-earth-vector/master/geojson"
SOURCES = {
    "land": f"{BASE_URL}/ne_50m_land.geojson",
    "countries": f"{BASE_URL}/ne_50m_admin_0_countries.geojson",
    "admin1": f"{BASE_URL}/ne_10m_admin_1_states_provinces.geojson",
}

# Европейская часть мира: отсекаем заморские территории у играбельных стран.
EUROPE_BOX = (-33.0, 24.0, 49.0, 75.0)

# Страны из admin-0: код игры -> имя в Natural Earth.
ADMIN0_COUNTRIES = {
    "ESP": "Spain",
    "POR": "Portugal",
    "FRA": "France",
    "GER": "Germany",
    "NED": "Netherlands",
    "BEL": "Belgium",
    "ITA": "Italy",
    "AUT": "Austria",
    "TUR": "Turkey",
}

# Англия и Шотландия в игре — отдельные страны; собираем их из admin-1.
ADMIN1_COUNTRIES = {
    "ENG": "England",
    "SCO": "Scotland",
}

LAND_TOLERANCE = 0.18
COUNTRY_TOLERANCE = 0.12
MIN_LAND_AREA = 0.015
MIN_COUNTRY_AREA = 0.004


def download(name: str, url: str) -> Path:
    RAW_DIR.mkdir(parents=True, exist_ok=True)
    target = RAW_DIR / f"{name}.geojson"
    if target.exists() and target.stat().st_size > 0:
        return target
    print(f"Скачиваю {url} …")
    req = urllib.request.Request(url, headers={"User-Agent": "coach-career-globe-builder"})
    with urllib.request.urlopen(req, timeout=180) as response:
        target.write_bytes(response.read())
    return target


def polygons_of(geometry) -> list[Polygon]:
    if geometry is None:
        return []
    if isinstance(geometry, Polygon):
        return [geometry]
    if isinstance(geometry, MultiPolygon):
        return list(geometry.geoms)
    return [p for p in getattr(geometry, "geoms", []) if isinstance(p, Polygon)]


def ring_to_list(ring, decimals: int = 3) -> list[list[float]]:
    coords = list(ring.coords)
    if len(coords) > 1 and coords[0] == coords[-1]:
        coords = coords[:-1]
    return [[round(lon, decimals), round(lat, decimals)] for lon, lat in coords]


def simplify_polygons(
    geometry,
    *,
    tolerance: float,
    min_area: float,
    box: tuple[float, float, float, float] | None = None,
) -> list[list[list[float]]]:
    rings: list[list[list[float]]] = []
    for polygon in polygons_of(geometry):
        if polygon.is_empty:
            continue
        if box is not None:
            min_lon, min_lat, max_lon, max_lat = polygon.bounds
            # Оставляем полигоны, пересекающие европейское окно.
            if (
                max_lon < box[0]
                or min_lon > box[2]
                or max_lat < box[1]
                or min_lat > box[3]
            ):
                continue
        simplified = polygon.simplify(tolerance, preserve_topology=True)
        for part in polygons_of(simplified):
            if part.is_empty or part.area < min_area:
                continue
            ring = ring_to_list(part.exterior)
            if len(ring) >= 3:
                rings.append(ring)
    return rings


def build() -> dict:
    land_src = download("ne_50m_land", SOURCES["land"])
    countries_src = download("ne_50m_admin_0_countries", SOURCES["countries"])
    admin1_src = download("ne_10m_admin_1_states_provinces", SOURCES["admin1"])

    print("Обрабатываю сушу…")
    land_json = json.loads(land_src.read_text(encoding="utf-8"))
    land_geoms = [shape(feature["geometry"]) for feature in land_json["features"] if feature.get("geometry")]
    land = simplify_polygons(
        unary_union(land_geoms),
        tolerance=LAND_TOLERANCE,
        min_area=MIN_LAND_AREA,
    )

    print("Обрабатываю страны…")
    countries_json = json.loads(countries_src.read_text(encoding="utf-8"))
    by_admin = {
        feature["properties"].get("ADMIN"): feature
        for feature in countries_json["features"]
        if feature.get("geometry")
    }
    playable: dict[str, list[list[list[float]]]] = {}
    for code, admin in ADMIN0_COUNTRIES.items():
        feature = by_admin.get(admin)
        if feature is None:
            raise RuntimeError(f"В admin-0 не найдена страна {admin!r} для {code}")
        playable[code] = simplify_polygons(
            shape(feature["geometry"]),
            tolerance=COUNTRY_TOLERANCE,
            min_area=MIN_COUNTRY_AREA,
            box=EUROPE_BOX,
        )

    print("Обрабатываю Англию и Шотландию (admin-1)…")
    admin1_json = json.loads(admin1_src.read_text(encoding="utf-8"))
    parts: dict[str, list] = {geonunit: [] for geonunit in ADMIN1_COUNTRIES.values()}
    for feature in admin1_json["features"]:
        props = feature.get("properties", {})
        if props.get("admin") != "United Kingdom" or not feature.get("geometry"):
            continue
        geonunit = props.get("geonunit")
        if geonunit in parts:
            parts[geonunit].append(shape(feature["geometry"]))
    for code, geonunit in ADMIN1_COUNTRIES.items():
        if not parts[geonunit]:
            raise RuntimeError(f"В admin-1 не найдены единицы для {geonunit!r}")
        union = unary_union(parts[geonunit])
        playable[code] = simplify_polygons(
            union,
            tolerance=COUNTRY_TOLERANCE,
            min_area=MIN_COUNTRY_AREA,
        )

    return {
        "attribution": "Natural Earth (public domain), naturalearthdata.com",
        "land": land,
        "countries": playable,
    }


def main() -> None:
    data = build()
    OUT_PATH.parent.mkdir(parents=True, exist_ok=True)
    # Компактный JSON без лишних пробелов: координаты уже округлены.
    payload = json.dumps(data, ensure_ascii=False, separators=(",", ":"))
    OUT_PATH.write_text(payload, encoding="utf-8")
    DART_OUT_PATH.write_text(
        "// Сгенерировано tool/geo/build_globe_data.py. Не редактировать вручную.\n"
        "// Данные: Natural Earth (public domain).\n\n"
        "const String globeGeometryJson = r'''\n"
        f"{payload}\n"
        "''';\n",
        encoding="utf-8",
    )
    land_points = sum(len(ring) for ring in data["land"])
    print(f"Готово: {OUT_PATH.relative_to(ROOT)}")
    print(f"       {DART_OUT_PATH.relative_to(ROOT)}")
    print(f"  суша: {len(data['land'])} контуров, {land_points} точек")
    for code, rings in data["countries"].items():
        points = sum(len(ring) for ring in rings)
        print(f"  {code}: {len(rings)} контуров, {points} точек")
    print(f"  размер: {OUT_PATH.stat().st_size / 1024:.1f} КБ")


if __name__ == "__main__":
    main()
