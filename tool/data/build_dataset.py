#!/usr/bin/env python3
"""Собирает игровой датасет Coach Career из FC 26 CSV и календаря openfootball.

Запуск:
    py tool/data/build_dataset.py

Вход:
    tool/data/raw/fc26/FC26_20250921.csv
    tool/data/raw/fixtures/*.json
    tool/data/club_aliases.json
    tool/data/nationalities.json

Выход:
    assets/data/manifest.json
    assets/data/countries.json
    assets/data/leagues.json
    assets/data/clubs.json
    assets/data/players/<league>.json
    assets/data/fixtures/<league>.json
    tool/data/report.md
"""

from __future__ import annotations

import csv
import hashlib
import json
import math
import random
import re
import sys
import unicodedata
from collections import Counter, defaultdict
from datetime import datetime, timezone
from pathlib import Path

sys.stdout.reconfigure(encoding='utf-8')

ROOT = Path(__file__).resolve().parents[2]
RAW = ROOT / 'tool' / 'data' / 'raw'
OUT = ROOT / 'assets' / 'data'
CSV_PATH = RAW / 'fc26' / 'FC26_20250921.csv'
FIX_DIR = RAW / 'fixtures'

ALIASES = json.loads((ROOT / 'tool' / 'data' / 'club_aliases.json').read_text(encoding='utf-8'))
NATIONALITIES = json.loads((ROOT / 'tool' / 'data' / 'nationalities.json').read_text(encoding='utf-8'))

SEASON = '2025/26'
DATASET_VERSION = '2025.26.4'

LEAGUES = [
    {
        'id': 'league:eng_premier', 'file': 'premier_league', 'fixture': 'en.1.json',
        'fc_league': 'Premier League', 'fc_level': '1', 'country': 'ENG',
        'name': 'Английская Премьер-лига', 'shortName': 'АПЛ', 'tier': 1,
        'promotionSpots': 0, 'relegationSpots': 3, 'tvRevenueEurPerSeason': 120_000_000,
        'budgetFactor': 0.12,
    },
    {
        'id': 'league:eng_championship', 'file': 'championship', 'fixture': 'en.2.json',
        'fc_league': 'Championship', 'fc_level': '2', 'country': 'ENG',
        'name': 'Чемпионшип', 'shortName': 'Чемпионшип', 'tier': 2,
        'promotionSpots': 3, 'relegationSpots': 0, 'tvRevenueEurPerSeason': 12_000_000,
        'budgetFactor': 0.08,
    },
    {
        'id': 'league:esp_la_liga', 'file': 'la_liga', 'fixture': 'es.1.json',
        'fc_league': 'La Liga', 'fc_level': '1', 'country': 'ESP',
        'name': 'Ла Лига', 'shortName': 'Ла Лига', 'tier': 1,
        'promotionSpots': 0, 'relegationSpots': 3, 'tvRevenueEurPerSeason': 70_000_000,
        'budgetFactor': 0.10,
    },
    {
        'id': 'league:esp_la_liga_2', 'file': 'la_liga_2', 'fixture': 'es.2.json',
        'fc_league': 'La Liga 2', 'fc_level': '2', 'country': 'ESP',
        'name': 'Ла Лига 2', 'shortName': 'Ла Лига 2', 'tier': 2,
        'promotionSpots': 3, 'relegationSpots': 0, 'tvRevenueEurPerSeason': 8_000_000,
        'budgetFactor': 0.07,
    },
    {
        'id': 'league:ger_bundesliga', 'file': 'bundesliga', 'fixture': 'de.1.json',
        'fc_league': 'Bundesliga', 'fc_level': '1', 'country': 'GER',
        'name': 'Бундеслига', 'shortName': 'Бундеслига', 'tier': 1,
        'promotionSpots': 0, 'relegationSpots': 0, 'tvRevenueEurPerSeason': 65_000_000,
        'budgetFactor': 0.10,
    },
    {
        'id': 'league:fra_ligue_1', 'file': 'ligue_1', 'fixture': 'fr.1.json',
        'fc_league': 'Ligue 1', 'fc_level': '1', 'country': 'FRA',
        'name': 'Лига 1', 'shortName': 'Лига 1', 'tier': 1,
        'promotionSpots': 0, 'relegationSpots': 0, 'tvRevenueEurPerSeason': 45_000_000,
        'budgetFactor': 0.08,
    },
    {
        'id': 'league:ita_serie_a', 'file': 'serie_a', 'fixture': 'it.1.json',
        'fc_league': 'Serie A', 'fc_level': '1', 'country': 'ITA',
        'name': 'Серия A', 'shortName': 'Серия A', 'tier': 1,
        'promotionSpots': 0, 'relegationSpots': 0, 'tvRevenueEurPerSeason': 65_000_000,
        'budgetFactor': 0.09,
    },
    {
        'id': 'league:por_primeira', 'file': 'primeira_liga', 'fixture': 'pt.1.json',
        'fc_league': 'Primeira Liga', 'fc_level': '1', 'country': 'POR',
        'name': 'Примейра-лига', 'shortName': 'Примейра', 'tier': 1,
        'promotionSpots': 0, 'relegationSpots': 0, 'tvRevenueEurPerSeason': 25_000_000,
        'budgetFactor': 0.06,
    },
    {
        'id': 'league:ned_eredivisie', 'file': 'eredivisie', 'fixture': 'nl.1.json',
        'fc_league': 'Eredivisie', 'fc_level': '1', 'country': 'NED',
        'name': 'Эредивизи', 'shortName': 'Эредивизи', 'tier': 1,
        'promotionSpots': 0, 'relegationSpots': 0, 'tvRevenueEurPerSeason': 25_000_000,
        'budgetFactor': 0.06,
    },
    {
        'id': 'league:bel_pro_league', 'file': 'pro_league', 'fixture': 'be.1.json',
        'fc_league': 'Pro League', 'fc_level': '1', 'country': 'BEL',
        'name': 'Про-лига', 'shortName': 'Про-лига', 'tier': 1,
        'promotionSpots': 0, 'relegationSpots': 0, 'tvRevenueEurPerSeason': 15_000_000,
        'budgetFactor': 0.05,
    },
    {
        'id': 'league:tur_super_lig', 'file': 'super_lig', 'fixture': 'tr.1.json',
        'fc_league': 'Süper Lig', 'fc_level': '1', 'country': 'TUR',
        'name': 'Суперлига Турции', 'shortName': 'Суперлига', 'tier': 1,
        'promotionSpots': 0, 'relegationSpots': 0, 'tvRevenueEurPerSeason': 20_000_000,
        'budgetFactor': 0.05,
    },
    {
        'id': 'league:aut_bundesliga', 'file': 'bundesliga_austria', 'fixture': 'at.1.json',
        'fc_league': 'Bundesliga', 'fc_level': '1', 'country': 'AUT',
        'name': 'Бундеслига Австрии', 'shortName': 'Бундеслига Австрии', 'tier': 1,
        'promotionSpots': 0, 'relegationSpots': 0, 'tvRevenueEurPerSeason': 8_000_000,
        'budgetFactor': 0.04,
    },
    {
        'id': 'league:sco_premiership', 'file': 'premiership', 'fixture': 'sco.1.json',
        'fc_league': 'Premiership', 'fc_level': '1', 'country': 'SCO',
        'name': 'Шотландский Премьершип', 'shortName': 'Премьершип', 'tier': 1,
        'promotionSpots': 0, 'relegationSpots': 0, 'tvRevenueEurPerSeason': 6_000_000,
        'budgetFactor': 0.04,
    },
]

COUNTRIES = {
    'ENG': {'nameRu': 'Англия', 'flag': 'GBR'},
    'ESP': {'nameRu': 'Испания', 'flag': 'ESP'},
    'GER': {'nameRu': 'Германия', 'flag': 'DEU'},
    'FRA': {'nameRu': 'Франция', 'flag': 'FRA'},
    'ITA': {'nameRu': 'Италия', 'flag': 'ITA'},
    'POR': {'nameRu': 'Португалия', 'flag': 'PRT'},
    'NED': {'nameRu': 'Нидерланды', 'flag': 'NLD'},
    'BEL': {'nameRu': 'Бельгия', 'flag': 'BEL'},
    'TUR': {'nameRu': 'Турция', 'flag': 'TUR'},
    'AUT': {'nameRu': 'Австрия', 'flag': 'AUT'},
    'SCO': {'nameRu': 'Шотландия', 'flag': 'GBR'},
}

CLUB_COLORS = {
    'Arsenal': ('#EF0107', '#FFFFFF'),
    'Aston Villa': ('#670E36', '#95BFE5'),
    'Chelsea': ('#034694', '#FFFFFF'),
    'Liverpool': ('#C8102E', '#F6EB61'),
    'Manchester City': ('#6CABDD', '#1C2C5B'),
    'Manchester United': ('#DA291C', '#FBE122'),
    'Newcastle United': ('#241F20', '#FFFFFF'),
    'Tottenham Hotspur': ('#132257', '#FFFFFF'),
    'West Ham United': ('#7A263A', '#1BB1E7'),
    'Everton': ('#003399', '#FFFFFF'),
    'Real Madrid': ('#FEBE10', '#FFFFFF'),
    'FC Barcelona': ('#A50044', '#004D98'),
    'Atlético Madrid': ('#CB3524', '#272A6B'),
    'Sevilla FC': ('#D00027', '#FFFFFF'),
    'Valencia CF': ('#F18E00', '#000000'),
    'Athletic Club': ('#EE2523', '#FFFFFF'),
    'Real Sociedad': ('#0067B1', '#FFFFFF'),
    'Villarreal CF': ('#FFE667', '#005187'),
    'Real Betis Balompié': ('#00954C', '#FFFFFF'),
    'FC Bayern München': ('#DC052D', '#0066B2'),
    'Borussia Dortmund': ('#FDE100', '#000000'),
    'Bayer 04 Leverkusen': ('#E32221', '#000000'),
    'RB Leipzig': ('#DD0741', '#001F47'),
    'Eintracht Frankfurt': ('#E1000F', '#000000'),
    'VfB Stuttgart': ('#E32219', '#FFFFFF'),
    'SV Werder Bremen': ('#1D9053', '#FFFFFF'),
    'Paris Saint-Germain': ('#004170', '#DA291C'),
    'Olympique de Marseille': ('#2FAEE0', '#FFFFFF'),
    'Olympique Lyonnais': ('#DA001A', '#004A97'),
    'AS Monaco': ('#CE1126', '#FFFFFF'),
    'Lille OSC': ('#E01E13', '#003DA5'),
    'OGC Nice': ('#A50034', '#000000'),
    'RC Lens': ('#FFD100', '#E30613'),
    'Juventus': ('#000000', '#FFFFFF'),
    'Inter': ('#0068A8', '#000000'),
    'AC Milan': ('#FB090B', '#000000'),
    'Roma': ('#8E1F2F', '#F0BC42'),
    'Lazio': ('#87D8F7', '#FFFFFF'),
    'Napoli': ('#12A0D7', '#003C82'),
    'Atalanta': ('#1D71B8', '#000000'),
    'Fiorentina': ('#482E92', '#FFFFFF'),
    'Torino': ('#8A1E03', '#FFFFFF'),
    'Bologna': ('#1A2F48', '#A21C25'),
    'Udinese': ('#000000', '#FFFFFF'),
    'Genoa': ('#A21C25', '#002F6C'),
    'Hellas Verona FC': ('#FFD200', '#003DA5'),
    'Leicester City': ('#003090', '#FDBE11'),
    'Southampton': ('#D71920', '#FFFFFF'),
    'Leeds United': ('#FFCD00', '#1D428A'),
    'Sunderland': ('#EB172B', '#FFFFFF'),
    'Burnley': ('#6C1D45', '#99D6EA'),
    'Wolverhampton Wanderers': ('#FDB913', '#231F20'),
    'Crystal Palace': ('#1B458F', '#C4122E'),
    'Brighton & Hove Albion': ('#0057B8', '#FFFFFF'),
    'Brentford': ('#E30613', '#FFFFFF'),
    'Fulham FC': ('#000000', '#FFFFFF'),
    'Nottingham Forest': ('#DD0000', '#FFFFFF'),
    'AFC Bournemouth': ('#DA291C', '#000000'),
    'Ipswich Town': ('#3A64A3', '#FFFFFF'),
    'Sheffield United': ('#EE2737', '#000000'),
    'West Bromwich Albion': ('#122F67', '#FFFFFF'),
    'Norwich City': ('#FFF200', '#00A650'),
    'Watford': ('#FBEE23', '#ED2127'),
    'Middlesbrough': ('#E11B22', '#FFFFFF'),
    'Coventry City': ('#66CCFF', '#1F2A44'),
    'Preston North End': ('#FFFFFF', '#1B458F'),
    'Stoke City': ('#E03A3E', '#FFFFFF'),
    'Derby County': ('#FFFFFF', '#000000'),
    'Portsmouth': ('#001489', '#FFFFFF'),
    'Queens Park Rangers': ('#1D5BA4', '#FFFFFF'),
    'Millwall FC': ('#001D5E', '#FFFFFF'),
    'Hull City': ('#F5A12D', '#000000'),
    'Wrexham': ('#E31B23', '#FFFFFF'),
    'Charlton Athletic': ('#E30613', '#FFFFFF'),
    'Blackburn Rovers': ('#009EE0', '#FFFFFF'),
    'Bristol City': ('#E31B23', '#FFFFFF'),
    'Oxford United': ('#FFD700', '#002147'),
    'Sheffield Wednesday': ('#0067B1', '#FFFFFF'),
    'Swansea City': ('#FFFFFF', '#000000'),
    'Birmingham City': ('#0000FF', '#FFFFFF'),
    'FC Porto': ('#003DA5', '#FFFFFF'),
    'SL Benfica': ('#E00000', '#FFFFFF'),
    'Sporting CP': ('#008047', '#FFFFFF'),
    'Ajax': ('#D2122E', '#FFFFFF'),
    'PSV': ('#ED1C24', '#FFFFFF'),
    'Feyenoord': ('#E32219', '#FFFFFF'),
    'Club Brugge KV': ('#0055A4', '#000000'),
    'RSC Anderlecht': ('#5E2B97', '#FFFFFF'),
    'Galatasaray SK': ('#A90432', '#FDB912'),
    'Fenerbahçe SK': ('#163A6B', '#FFED00'),
    'Beşiktaş JK': ('#000000', '#FFFFFF'),
    'Celtic': ('#018749', '#FFFFFF'),
    'Rangers FC': ('#1B458F', '#E4002B'),
    'FC Red Bull Salzburg': ('#D2001E', '#FFFFFF'),
    'SK Rapid': ('#007A3D', '#FFFFFF'),
}

FALLBACK_COLORS = [
    ('#C8102E', '#FFFFFF'), ('#034694', '#FFFFFF'), ('#FDB913', '#231F20'),
    ('#00954C', '#FFFFFF'), ('#6CABDD', '#1C2C5B'), ('#8E1F2F', '#F0BC42'),
    ('#482E92', '#FFFFFF'), ('#E32221', '#000000'), ('#004170', '#DA291C'),
    ('#FFCD00', '#1D428A'), ('#000000', '#FFFFFF'), ('#1D9053', '#FFFFFF'),
]

REPUTATION_OVERRIDES = {
    'Real Madrid': 95, 'FC Barcelona': 93, 'Manchester City': 94, 'FC Bayern München': 92,
    'Paris Saint-Germain': 91, 'Liverpool': 91, 'Arsenal': 89, 'Chelsea': 88,
    'Manchester United': 87, 'Tottenham Hotspur': 84, 'Atlético Madrid': 86,
    'Juventus': 85, 'Inter': 85, 'AC Milan': 84, 'Borussia Dortmund': 84,
    'Bayer 04 Leverkusen': 83, 'RB Leipzig': 82, 'Napoli': 84, 'Roma': 82,
    'Lazio': 80, 'Atalanta': 81, 'Newcastle United': 82, 'Aston Villa': 81,
    'Sevilla FC': 80, 'Real Betis Balompié': 79, 'Villarreal CF': 79, 'Athletic Club': 79,
    'Real Sociedad': 78, 'Valencia CF': 77, 'Olympique de Marseille': 80,
    'Olympique Lyonnais': 79, 'AS Monaco': 79, 'Lille OSC': 77, 'OGC Nice': 75,
    'RC Lens': 75, 'Eintracht Frankfurt': 79, 'VfB Stuttgart': 78, 'SV Werder Bremen': 74,
    'Leicester City': 72, 'Southampton': 70, 'Leeds United': 73, 'Sunderland': 72,
    'Burnley': 69, 'Wolverhampton Wanderers': 74, 'Crystal Palace': 75,
    'Brighton & Hove Albion': 76, 'Brentford': 74, 'Fulham FC': 74,
    'Nottingham Forest': 76, 'AFC Bournemouth': 73, 'Everton': 74, 'West Ham United': 76,
    'Ipswich Town': 68, 'Sheffield United': 68, 'West Bromwich Albion': 66,
    'Norwich City': 66, 'Watford': 65, 'Middlesbrough': 65, 'Coventry City': 66,
    'Stoke City': 63, 'Derby County': 63, 'Portsmouth': 63, 'Wrexham': 64,
    'Birmingham City': 64, 'Hull City': 65, 'Preston North End': 62,
    'Bristol City': 64, 'Millwall FC': 63, 'Queens Park Rangers': 62,
    'Charlton Athletic': 61, 'Blackburn Rovers': 62, 'Oxford United': 61,
    'Sheffield Wednesday': 62, 'Swansea City': 63,
    'FC Porto': 84, 'SL Benfica': 84, 'Sporting CP': 82, 'Sporting Clube de Braga': 75,
    'Ajax': 82, 'PSV': 81, 'Feyenoord': 80, 'AZ Alkmaar': 74, 'FC Twente': 72, 'FC Utrecht': 70,
    'Club Brugge KV': 79, 'RSC Anderlecht': 74, 'KRC Genk': 73, 'KAA Gent': 72, 'Union Saint-Gilloise': 74,
    'Galatasaray SK': 82, 'Fenerbahçe SK': 81, 'Beşiktaş JK': 78, 'Trabzonspor': 74, 'Medipol Başakşehir FK': 70,
    'FC Red Bull Salzburg': 78, 'SK Rapid': 73, 'SK Sturm Graz': 72, 'FK Austria Wien': 71, 'LASK Linz': 70,
    'Celtic': 79, 'Rangers FC': 76, 'Hearts': 68, 'Hibernian': 67, 'Aberdeen': 67,
}

POSITION_MAP = {
    'GK': 'GK',
    'CB': 'CB', 'LCB': 'CB', 'RCB': 'CB',
    'LB': 'LB', 'LWB': 'LB',
    'RB': 'RB', 'RWB': 'RB',
    'CDM': 'DM', 'LDM': 'DM', 'RDM': 'DM',
    'CM': 'CM', 'LCM': 'CM', 'RCM': 'CM',
    'CAM': 'AM', 'LAM': 'AM', 'RAM': 'AM',
    'LM': 'LW', 'RM': 'RW',
    'LW': 'LW', 'LF': 'LW', 'RW': 'RW', 'RF': 'RW',
    'CF': 'ST', 'ST': 'ST', 'LS': 'ST', 'RS': 'ST',
}

GROUPS = {
    'GK': {'GK'},
    'DEF': {'CB', 'LB', 'RB'},
    'MID': {'DM', 'CM', 'AM'},
    'FWD': {'LW', 'RW', 'ST'},
}
GROUP_MIN = {'GK': 2, 'DEF': 7, 'MID': 7, 'FWD': 3}

FIRST_NAMES = {
    'ENG': ['Harry', 'Jack', 'Oliver', 'George', 'Charlie', 'Jacob', 'Thomas', 'Alfie', 'Oscar', 'James', 'Ethan', 'Leo'],
    'ESP': ['Alejandro', 'Daniel', 'Pablo', 'Hugo', 'Adrián', 'Sergio', 'Javier', 'Diego', 'Marco', 'Álvaro', 'Iván', 'Rubén'],
    'GER': ['Lukas', 'Leon', 'Finn', 'Jonas', 'Paul', 'Max', 'Felix', 'Tim', 'Nico', 'Jan', 'Moritz', 'Elias'],
    'FRA': ['Lucas', 'Hugo', 'Théo', 'Nathan', 'Louis', 'Gabriel', 'Adam', 'Raphaël', 'Jules', 'Léo', 'Enzo', 'Mathis'],
    'ITA': ['Lorenzo', 'Matteo', 'Alessandro', 'Andrea', 'Davide', 'Simone', 'Federico', 'Riccardo', 'Tommaso', 'Marco', 'Luca', 'Nicolò'],
    'POR': ['João', 'Tiago', 'Diogo', 'Rúben', 'Francisco', 'Pedro', 'André', 'Gonçalo', 'Rafael', 'Bruno', 'Miguel', 'Duarte'],
    'NED': ['Daan', 'Sem', 'Lars', 'Bram', 'Thijs', 'Jesse', 'Luuk', 'Stijn', 'Finn', 'Milan', 'Ruben', 'Noah'],
    'BEL': ['Arthur', 'Noah', 'Louis', 'Lucas', 'Liam', 'Milan', 'Victor', 'Hugo', 'Emile', 'Jules', 'Wout', 'Senne'],
    'TUR': ['Mehmet', 'Emre', 'Mert', 'Kerem', 'Yusuf', 'Berkay', 'Cengiz', 'Hakan', 'Arda', 'Ozan', 'Umut', 'Furkan'],
    'AUT': ['Lukas', 'David', 'Philipp', 'Christoph', 'Marcel', 'Stefan', 'Leon', 'Florian', 'Fabian', 'Tobias', 'Julian', 'Maximilian'],
    'SCO': ['Callum', 'Lewis', 'Ryan', 'Finlay', 'Scott', 'Euan', 'Kieran', 'Fraser', 'Jamie', 'Liam', 'Ross', 'Grant'],
}
LAST_NAMES = {
    'ENG': ['Smith', 'Johnson', 'Williams', 'Brown', 'Taylor', 'Davies', 'Wilson', 'Evans', 'Thomas', 'Roberts', 'Walker', 'Wright'],
    'ESP': ['García', 'Martínez', 'López', 'Sánchez', 'Pérez', 'Gómez', 'Martín', 'Jiménez', 'Ruiz', 'Hernández', 'Torres', 'Navarro'],
    'GER': ['Müller', 'Schmidt', 'Schneider', 'Fischer', 'Weber', 'Meyer', 'Wagner', 'Becker', 'Schulz', 'Hoffmann', 'Koch', 'Richter'],
    'FRA': ['Martin', 'Bernard', 'Dubois', 'Thomas', 'Robert', 'Richard', 'Petit', 'Durand', 'Leroy', 'Moreau', 'Simon', 'Laurent'],
    'ITA': ['Rossi', 'Russo', 'Ferrari', 'Esposito', 'Bianchi', 'Romano', 'Colombo', 'Ricci', 'Marino', 'Greco', 'Bruno', 'Gallo'],
    'POR': ['Silva', 'Santos', 'Ferreira', 'Pereira', 'Oliveira', 'Costa', 'Rodrigues', 'Martins', 'Sousa', 'Fernandes', 'Gonçalves', 'Gomes'],
    'NED': ['de Vries', 'van Dijk', 'Bakker', 'Janssen', 'Visser', 'Smit', 'Meijer', 'de Boer', 'Mulder', 'de Groot', 'Bos', 'Vos'],
    'BEL': ['Peeters', 'Janssens', 'Maes', 'Jacobs', 'Mertens', 'Willems', 'Claes', 'Goossens', 'Wouters', 'De Smet', 'Lambert', 'Dupont'],
    'TUR': ['Yılmaz', 'Kaya', 'Demir', 'Şahin', 'Çelik', 'Yıldız', 'Yıldırım', 'Öztürk', 'Aydın', 'Özdemir', 'Arslan', 'Doğan'],
    'AUT': ['Gruber', 'Huber', 'Bauer', 'Wagner', 'Müller', 'Pichler', 'Steiner', 'Moser', 'Mayer', 'Hofer', 'Leitner', 'Berger'],
    'SCO': ['Smith', 'Brown', 'Wilson', 'Campbell', 'Stewart', 'Robertson', 'Thomson', 'Anderson', 'Murray', 'MacDonald', 'Fraser', 'Reid'],
}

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


def slugify(text: str) -> str:
    text = unicodedata.normalize('NFKD', text).encode('ascii', 'ignore').decode()
    text = text.lower().replace('&', ' and ')
    text = re.sub(r'[^a-z0-9]+', '_', text).strip('_')
    return text or 'x'


def clamp(v: float, lo: float, hi: float) -> float:
    return max(lo, min(hi, v))


def to_int(value: str | None, default: int = 0) -> int:
    if value is None or value == '':
        return default
    try:
        return int(float(value))
    except ValueError:
        return default


def to_num(value: str | None, default: float = 0.0) -> float:
    if value is None or value == '':
        return default
    try:
        return float(value)
    except ValueError:
        return default


def avg(*values: float) -> float:
    return sum(values) / len(values)


def attr(row: dict[str, str], key: str, default: float = 50.0) -> float:
    return to_num(row.get(key), default)


def work_rate_bonus(row: dict[str, str]) -> int:
    wr = (row.get('work_rate') or '').lower()
    if 'high' in wr and 'medium' in wr:
        return 10
    if 'high' in wr:
        return 14
    if 'medium' in wr:
        return 4
    if 'low' in wr:
        return -8
    return 0


def map_positions(raw: str) -> list[str]:
    positions: list[str] = []
    for part in (raw or '').split(','):
        mapped = POSITION_MAP.get(part.strip().upper())
        if mapped and mapped not in positions:
            positions.append(mapped)
    return positions or ['CM']


def map_outfield_attributes(row: dict[str, str], rng: random.Random) -> dict[str, int]:
    overall = to_int(row.get('overall'), 60)
    potential = to_int(row.get('potential'), overall)
    age = to_int(row.get('age'), 25)
    wb = work_rate_bonus(row)

    def noise(scale: int = 2) -> int:
        return rng.randint(-scale, scale)

    def val(expr: float) -> int:
        return int(round(clamp(expr, 1, 99)))

    return {
        'finishing': val(avg(attr(row, 'attacking_finishing', overall), attr(row, 'shooting', overall), 0.2 * attr(row, 'mentality_composure', overall))),
        'passing': val(avg(attr(row, 'attacking_short_passing', overall), attr(row, 'skill_long_passing', overall), attr(row, 'mentality_vision', overall))),
        'dribbling': val(attr(row, 'skill_dribbling', overall)),
        'firstTouch': val(attr(row, 'skill_ball_control', overall)),
        'crossing': val(attr(row, 'attacking_crossing', overall)),
        'tackling': val(avg(attr(row, 'defending_standing_tackle', overall), attr(row, 'defending_sliding_tackle', overall))),
        'marking': val(attr(row, 'defending_marking_awareness', overall)),
        'heading': val(attr(row, 'attacking_heading_accuracy', overall)),
        'technique': val(avg(attr(row, 'skill_curve', overall), attr(row, 'skill_fk_accuracy', overall), attr(row, 'skill_ball_control', overall), attr(row, 'skill_dribbling', overall))),
        'longShots': val(avg(attr(row, 'power_long_shots', overall), attr(row, 'power_shot_power', overall), attr(row, 'attacking_volleys', overall))),
        'anticipation': val(attr(row, 'movement_reactions', overall)),
        'composure': val(attr(row, 'mentality_composure', overall)),
        'concentration': val(avg(attr(row, 'mentality_composure', overall), attr(row, 'movement_reactions', overall)) + noise(2)),
        'decisions': val(avg(attr(row, 'mentality_composure', overall), attr(row, 'mentality_vision', overall), attr(row, 'movement_reactions', overall))),
        'determination': val(52 + (potential - overall) * 1.6 + wb + max(0, age - 24) * 0.6 + noise(5)),
        'offTheBall': val(attr(row, 'mentality_positioning', overall)),
        'positioning': val(avg(attr(row, 'defending_marking_awareness', overall), attr(row, 'mentality_positioning', overall))),
        'teamwork': val(58 + wb + noise(8)),
        'vision': val(attr(row, 'mentality_vision', overall)),
        'acceleration': val(attr(row, 'movement_acceleration', overall)),
        'pace': val(attr(row, 'movement_sprint_speed', overall)),
        'stamina': val(attr(row, 'power_stamina', overall)),
        'strength': val(attr(row, 'power_strength', overall)),
        'agility': val(attr(row, 'movement_agility', overall)),
        'balance': val(attr(row, 'movement_balance', overall)),
    }


def map_goalkeeper_attributes(row: dict[str, str], rng: random.Random) -> dict[str, int]:
    overall = to_int(row.get('overall'), 60)
    age = to_int(row.get('age'), 25)
    height = to_int(row.get('height_cm'), 185)

    def noise(scale: int = 2) -> int:
        return rng.randint(-scale, scale)

    def val(expr: float) -> int:
        return int(round(clamp(expr, 1, 99)))

    height_factor = clamp((height - 175) * 0.8, -8, 12)
    age_factor = clamp((age - 20) * 1.2, 0, 14)
    return {
        'reflexes': val(attr(row, 'goalkeeping_reflexes', overall)),
        'handling': val(attr(row, 'goalkeeping_handling', overall)),
        'oneOnOnes': val(avg(attr(row, 'goalkeeping_reflexes', overall), attr(row, 'goalkeeping_positioning', overall)) - 2 + noise(2)),
        'aerialReach': val(avg(attr(row, 'goalkeeping_positioning', overall), attr(row, 'power_jumping', overall), 70 + height_factor)),
        'commandOfArea': val(avg(attr(row, 'goalkeeping_positioning', overall), attr(row, 'mentality_composure', overall), 62 + age_factor)),
        'kicking': val(attr(row, 'goalkeeping_kicking', overall)),
        'rushingOut': val(avg(attr(row, 'goalkeeping_speed', overall), attr(row, 'movement_acceleration', overall))),
        'communication': val(avg(attr(row, 'mentality_composure', overall), 62 + age_factor, 55 + to_int(row.get('international_reputation'), 1) * 5)),
        'throwing': val(avg(attr(row, 'goalkeeping_handling', overall), attr(row, 'power_strength', overall))),
    }


def contract_until(row: dict[str, str]) -> str:
    year = to_int(row.get('club_contract_valid_until_year'), 0)
    age = to_int(row.get('age'), 25)
    if year <= 0:
        year = 2026 + (2 if age <= 24 else 1 if age <= 30 else 0)
    return f'{year:04d}-06-30'


def nationality_info(name: str) -> dict[str, str]:
    info = NATIONALITIES.get(name) or NATIONALITIES.get(name.replace('ü', 'u'))
    if info:
        return {'name': name, 'nameRu': info['nameRu'], 'iso3': info['iso3']}
    return {'name': name or 'Unknown', 'nameRu': name or 'Неизвестно', 'iso3': ''}


def estimate_value(overall: int, potential: int, age: int) -> int:
    base = 200_000 * (2 ** ((overall - 50) / 4.5))
    potential_factor = 1 + max(0, potential - overall) * 0.03
    if age <= 21:
        age_factor = 1.25
    elif age <= 24:
        age_factor = 1.15
    elif age <= 28:
        age_factor = 1.0
    elif age <= 30:
        age_factor = 0.78
    elif age <= 32:
        age_factor = 0.55
    elif age <= 34:
        age_factor = 0.32
    else:
        age_factor = 0.12
    value = base * potential_factor * age_factor
    step = 100_000 if value >= 10_000_000 else (10_000 if value >= 1_000_000 else 5_000)
    value = int(round(value / step) * step)
    return int(clamp(value, 50_000, 250_000_000))


def estimate_wage(overall: int, age: int) -> int:
    base = max(overall - 40, 1) ** 2 * 30
    if age <= 21:
        base *= 0.65
    elif age <= 24:
        base *= 0.85
    elif age >= 33:
        base *= 0.75
    return int(round(clamp(base, 1_000, 350_000) / 500) * 500)


def build_real_player(row: dict[str, str]) -> dict:
    pid = row['player_id']
    rng = random.Random(int(pid))
    positions = map_positions(row.get('player_positions', ''))
    primary = positions[0]
    overall = to_int(row.get('overall'), 60)
    potential = max(overall, to_int(row.get('potential'), overall))
    age = to_int(row.get('age'), 25)
    name = (row.get('long_name') or row.get('short_name') or 'Unknown').strip()
    short = (row.get('short_name') or name).strip()
    is_gk = primary == 'GK'
    attributes = map_outfield_attributes(row, rng)
    value = to_int(row.get('value_eur'), 0)
    if value <= 0:
        value = estimate_value(overall, potential, age)
    wage = to_int(row.get('wage_eur'), 0)
    if wage <= 0:
        wage = estimate_wage(overall, age)
    player = {
        'id': f'player:fc26_{pid}',
        'sourceId': pid,
        'name': name,
        'shortName': short,
        'nationality': nationality_info(row.get('nationality_name', '')),
        'age': age,
        'dateOfBirth': (row.get('dob') or None),
        'heightCm': to_int(row.get('height_cm'), 0),
        'weightKg': to_int(row.get('weight_kg'), 0),
        'preferredFoot': (row.get('preferred_foot') or 'Right').lower(),
        'positions': positions,
        'primaryPosition': primary,
        'overall': overall,
        'potential': potential,
        'attributes': attributes,
        'marketValueEur': value,
        'weeklyWageEur': wage,
        'contractUntil': contract_until(row),
        'morale': clamp(65 + rng.randint(-10, 10), 35, 90),
        'fitness': 100,
        'form': 0.0,
        'isGenerated': False,
        'isLoanedIn': bool((row.get('club_loaned_from') or '').strip()),
        'squadNumber': None,
    }
    if is_gk:
        player['goalkeeping'] = map_goalkeeper_attributes(row, rng)
    return player


def position_group(pos: str) -> str:
    for group, members in GROUPS.items():
        if pos in members:
            return group
    return 'MID'


def generate_youth(club: dict, position: str, index: int, rng: random.Random) -> dict:
    country = club['country']
    first = FIRST_NAMES[country]
    last = LAST_NAMES[country]
    name = f'{rng.choice(first)} {rng.choice(last)}'
    short = name
    age = rng.randint(17, 20)
    overall = rng.randint(46, 62)
    potential = rng.randint(max(overall + 5, 60), min(82, overall + 22))
    if position == 'GK':
        overall = min(overall, 58)
        potential = min(max(potential, overall + 4), 78)
    attrs: dict[str, int] = {}
    # position biases: (attribute, delta from overall)
    biases = {
        'GK': {'reflexes': 4, 'handling': 2, 'oneOnOnes': 0, 'aerialReach': 0, 'commandOfArea': -4, 'kicking': -2, 'rushingOut': -3, 'communication': -5, 'throwing': 0},
        'CB': {'tackling': 6, 'marking': 7, 'heading': 6, 'strength': 5, 'positioning': 4, 'finishing': -18, 'dribbling': -12, 'crossing': -12, 'passing': -4},
        'LB': {'crossing': 5, 'tackling': 4, 'marking': 3, 'pace': 5, 'acceleration': 5, 'stamina': 4, 'finishing': -14, 'heading': -8},
        'RB': {'crossing': 5, 'tackling': 4, 'marking': 3, 'pace': 5, 'acceleration': 5, 'stamina': 4, 'finishing': -14, 'heading': -8},
        'DM': {'tackling': 5, 'marking': 4, 'positioning': 5, 'passing': 3, 'teamwork': 5, 'finishing': -12, 'dribbling': -6, 'pace': -4},
        'CM': {'passing': 5, 'vision': 4, 'firstTouch': 4, 'teamwork': 4, 'stamina': 4, 'finishing': -6, 'tackling': 0},
        'AM': {'passing': 5, 'vision': 6, 'firstTouch': 5, 'technique': 5, 'dribbling': 4, 'finishing': 1, 'tackling': -16, 'marking': -18},
        'LW': {'dribbling': 7, 'acceleration': 7, 'pace': 7, 'agility': 6, 'crossing': 4, 'finishing': 0, 'tackling': -18, 'marking': -18, 'strength': -8},
        'RW': {'dribbling': 7, 'acceleration': 7, 'pace': 7, 'agility': 6, 'crossing': 4, 'finishing': 0, 'tackling': -18, 'marking': -18, 'strength': -8},
        'ST': {'finishing': 8, 'offTheBall': 6, 'composure': 5, 'heading': 4, 'acceleration': 4, 'strength': 3, 'tackling': -22, 'marking': -22, 'crossing': -10},
    }[position]
    for a in OUTFIELD_ATTRS:
        base = overall + biases.get(a, 0) + rng.randint(-5, 5)
        attrs[a] = int(round(clamp(base, 20, 88)))
    pid = f'player:gen_{club["id"].split("_", 1)[-1]}_{index:02d}'
    player = {
        'id': pid,
        'sourceId': None,
        'name': name,
        'shortName': short,
        'nationality': nationality_info(rng.choice([club_country_name(country)] * 4 + ['Brazil', 'France', 'Spain', 'England'])),
        'age': age,
        'dateOfBirth': None,
        'heightCm': rng.randint(172, 190),
        'weightKg': rng.randint(62, 84),
        'preferredFoot': rng.choice(['right', 'right', 'left']),
        'positions': [position],
        'primaryPosition': position,
        'overall': overall,
        'potential': potential,
        'attributes': attrs,
        'marketValueEur': estimate_value(overall, potential, age),
        'weeklyWageEur': estimate_wage(overall, age),
        'contractUntil': f'{2025 + rng.randint(3, 5):04d}-06-30',
        'morale': 70,
        'fitness': 100,
        'form': 0.0,
        'isGenerated': True,
        'isLoanedIn': False,
        'squadNumber': None,
    }
    if position == 'GK':
        player['goalkeeping'] = {
            a: int(round(clamp(overall + biases.get(a, 0) + rng.randint(-4, 4), 20, 80)))
            for a in GK_ATTRS
        }
    return player


def club_country_name(country: str) -> str:
    return {
        'ENG': 'England', 'ESP': 'Spain', 'GER': 'Germany', 'FRA': 'France', 'ITA': 'Italy',
        'POR': 'Portugal', 'NED': 'Netherlands', 'BEL': 'Belgium',
        'TUR': 'Türkiye', 'AUT': 'Austria', 'SCO': 'Scotland',
    }[country]


def trim_squad(players: list[dict], max_size: int = 30) -> list[dict]:
    if len(players) <= max_size:
        return players
    kept = list(players)
    while len(kept) > max_size:
        counts = Counter(position_group(p['primaryPosition']) for p in kept)
        candidates = [p for p in kept if counts[position_group(p['primaryPosition'])] > GROUP_MIN[position_group(p['primaryPosition'])]]
        if not candidates:
            break
        worst = min(candidates, key=lambda p: (p['overall'], p['potential'], -p['age']))
        kept.remove(worst)
    return kept


def ensure_squad(club: dict, players: list[dict]) -> list[dict]:
    players = trim_squad(players, 30)
    rng = random.Random(int(hashlib.sha1(club['id'].encode()).hexdigest()[:8], 16))
    counts = Counter(position_group(p['primaryPosition']) for p in players)
    deficit_positions: list[str] = []
    # 1) закрыть минимальные требования по группам
    slot_order = {
        'GK': ['GK', 'GK'],
        'DEF': ['CB', 'CB', 'LB', 'RB', 'CB', 'LB', 'RB'],
        'MID': ['CM', 'CM', 'DM', 'CM', 'AM', 'DM', 'AM'],
        'FWD': ['ST', 'LW', 'RW'],
    }
    for group, minimum in GROUP_MIN.items():
        if counts[group] < minimum:
            existing = Counter(p['primaryPosition'] for p in players)
            for pos in slot_order[group]:
                if counts[group] >= minimum:
                    break
                if existing[pos] >= slot_order[group].count(pos):
                    continue
                deficit_positions.append(pos)
                counts[group] += 1
                existing[pos] += 1
    # 2) добрать до 25 игроков
    filler_cycle = ['CM', 'CB', 'ST', 'LW', 'RW', 'DM', 'AM', 'LB', 'RB', 'CB', 'CM', 'ST']
    i = 0
    while len(players) + len(deficit_positions) < 25:
        deficit_positions.append(filler_cycle[i % len(filler_cycle)])
        i += 1
    for idx, pos in enumerate(deficit_positions, start=1):
        players.append(generate_youth(club, pos, idx, rng))
    players = trim_squad(players, 30)
    players.sort(key=lambda p: (-p['overall'], p['name']))
    # номера: вратари 1/13/25, остальные по порядку
    used: set[int] = set()
    gk_num = 1
    for p in players:
        if p['primaryPosition'] == 'GK':
            while gk_num in used:
                gk_num += 1
            p['squadNumber'] = gk_num
            used.add(gk_num)
            gk_num += 1
    next_num = 2
    for p in players:
        if p['squadNumber'] is not None:
            continue
        while next_num in used:
            next_num += 1
        p['squadNumber'] = next_num
        used.add(next_num)
        next_num += 1
    return players


def compute_club_finances(club: dict, players: list[dict]) -> None:
    squad_value = sum(p['marketValueEur'] for p in players)
    wage_bill = sum(p['weeklyWageEur'] for p in players)
    club['squadValueEur'] = squad_value
    club['wageBillEur'] = wage_bill
    rep = REPUTATION_OVERRIDES.get(club['name'])
    if rep is None:
        lo, hi = math.log10(10_000_000), math.log10(1_500_000_000)
        raw = 35 + 55 * (math.log10(max(squad_value, 10_000_000)) - lo) / (hi - lo)
        if club['country'] == 'ENG' and club['leagueId'] == 'league:eng_championship':
            raw -= 8
        rep = int(round(clamp(raw, 35, 92)))
    club['reputation'] = rep
    factor = next(l['budgetFactor'] for l in LEAGUES if l['id'] == club['leagueId'])
    transfer_budget = int(round(clamp(squad_value * factor, 1_000_000, 250_000_000) / 100_000) * 100_000)
    wage_budget = int(round(clamp(wage_bill * 1.2, 100_000, 12_000_000) / 10_000) * 10_000)
    club['transferBudgetEur'] = transfer_budget
    club['wageBudgetEurPerWeek'] = wage_budget
    club['balanceEur'] = int(transfer_budget * 0.5)
    top11 = sorted((p['overall'] for p in players), reverse=True)[:11]
    club['squadOverall'] = int(round(sum(top11) / max(len(top11), 1)))


def parse_round(raw: str) -> int:
    m = re.search(r'(\d+)', raw or '')
    return int(m.group(1)) if m else 0


def main() -> None:
    if not CSV_PATH.exists():
        raise SystemExit(f'Нет файла датасета: {CSV_PATH}')
    for l in LEAGUES:
        if not (FIX_DIR / l['fixture']).exists():
            raise SystemExit(f'Нет календаря: {FIX_DIR / l["fixture"]}')

    with CSV_PATH.open(encoding='utf-8-sig', newline='') as f:
        rows = list(csv.DictReader(f))

    by_club_league: dict[tuple[str, str, str], list[dict]] = defaultdict(list)
    for r in rows:
        by_club_league[(r['club_name'], r['league_name'], r['league_level'])].append(r)

    leagues_out: list[dict] = []
    clubs_out: list[dict] = []
    fixtures_out: dict[str, list[dict]] = {}
    players_out: dict[str, list[dict]] = {}
    all_club_ids_by_name: dict[str, str] = {}
    report_lines: list[str] = []
    generated_total = 0
    real_total = 0
    missing_badges: list[str] = []

    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / 'players').mkdir(parents=True, exist_ok=True)
    (OUT / 'fixtures').mkdir(parents=True, exist_ok=True)

    for league in LEAGUES:
        fixture_data = json.loads((FIX_DIR / league['fixture']).read_text(encoding='utf-8'))
        matches = fixture_data.get('matches', [])
        team_names = sorted({m['team1'] for m in matches} | {m['team2'] for m in matches})
        if len(team_names) != (20 if league['file'] in ('premier_league', 'la_liga', 'serie_a') else 24 if league['file'] == 'championship' else 18):
            # не критично, проверим ниже по факту
            pass

        league_club_ids: list[str] = []
        league_players: list[dict] = []
        club_id_by_fixture_name: dict[str, str] = {}

        for fixture_name in team_names:
            fc_name = ALIASES.get(fixture_name)
            if not fc_name:
                raise SystemExit(f'Нет алиаса для {fixture_name!r} в {league["fixture"]}')
            src = by_club_league.get((fc_name, league['fc_league'], league['fc_level']), [])
            if not src:
                raise SystemExit(f'Нет игроков для {fc_name!r} ({league["fc_league"]})')

            club_slug = slugify(fc_name)
            club_id = f'club:{league["country"].lower()}_{club_slug}'
            club_id_by_fixture_name[fixture_name] = club_id
            all_club_ids_by_name[fc_name] = club_id

            colors = CLUB_COLORS.get(fc_name)
            if not colors:
                h = int(hashlib.sha1(club_id.encode()).hexdigest()[:8], 16)
                colors = FALLBACK_COLORS[h % len(FALLBACK_COLORS)]

            club = {
                'id': club_id,
                'name': fc_name,
                'shortName': fc_name,
                'country': league['country'],
                'leagueId': league['id'],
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
                'badgeAsset': f'assets/badges/{league["country"].lower()}_{club_slug}.png',
                'preferredFormation': '4-3-3',
                'preferredStyle': 'balanced',
                'rivalClubIds': [],
            }

            players = [build_real_player(r) for r in src]
            before = len(players)
            players = ensure_squad(club, players)
            for p in players:
                p['clubId'] = club_id
            real_in_club = sum(1 for p in players if not p['isGenerated'])
            gen_in_club = sum(1 for p in players if p['isGenerated'])
            real_total += real_in_club
            generated_total += gen_in_club
            added = gen_in_club
            if added:
                report_lines.append(f'- {club["name"]}: добавлено {added} сгенерированных игроков (было {before})')

            # формация/стиль для ИИ
            fwd = sum(1 for p in players if p['primaryPosition'] in ('LW', 'RW', 'ST'))
            cbs = sum(1 for p in players if p['primaryPosition'] == 'CB')
            if cbs >= 3 and fwd >= 3:
                club['preferredFormation'] = '4-2-3-1'
            elif fwd >= 4:
                club['preferredFormation'] = '4-3-3'
            else:
                club['preferredFormation'] = '4-4-2'

            compute_club_finances(club, players)
            if club['reputation'] >= 80:
                club['preferredStyle'] = 'possession'
            elif club['reputation'] >= 64:
                club['preferredStyle'] = 'balanced'
            else:
                club['preferredStyle'] = 'counter'

            league_club_ids.append(club_id)
            clubs_out.append(club)
            league_players.extend(players)

        # фикстуры
        raw_matches = []
        for m in matches:
            rnd = str(m.get('round') or '')
            if 'playoff' in rnd.lower():
                continue
            home = club_id_by_fixture_name.get(m['team1'])
            away = club_id_by_fixture_name.get(m['team2'])
            if not home or not away:
                raise SystemExit(f'Не сопоставлена команда в {league["fixture"]}: {m["team1"]} / {m["team2"]}')
            raw_matches.append((rnd, m.get('date'), m.get('time'), home, away))
        # проверка: каждый клуб играет одинаковое число матчей.
        # Шотландский Премьершип проводит 33 тура (6 матчей на 12 клубов) из-за сплита.
        n = len(league_club_ids)
        games_per_club = 33 if league['file'] == 'premiership' else 2 * (n - 1)
        expected_matches = n * games_per_club // 2
        if len(raw_matches) != expected_matches:
            raise SystemExit(f'{league["id"]}: матчей {len(raw_matches)}, ожидалось {expected_matches}')
        played = Counter()
        for _, _, _, home, away in raw_matches:
            played[home] += 1
            played[away] += 1
        if any(played[cid] != games_per_club for cid in league_club_ids):
            raise SystemExit(f'{league["id"]}: не у всех клубов по {games_per_club} матчей')
        # сортировка по дате/времени/кругу
        raw_matches.sort(key=lambda x: (x[1] or '', x[2] or '', parse_round(x[0])))
        league_fixtures: list[dict] = []
        for idx, (rnd, date, time, home, away) in enumerate(raw_matches, start=1):
            league_fixtures.append({
                'id': f'fixture:{league["file"]}_2526_{idx:04d}',
                'leagueId': league['id'],
                'season': SEASON,
                'round': parse_round(rnd),
                'roundLabel': rnd,
                'date': date,
                'time': time,
                'homeClubId': home,
                'awayClubId': away,
                'status': 'scheduled',
                'homeScore': None,
                'awayScore': None,
            })
        fixtures_out[league['file']] = league_fixtures
        players_out[league['file']] = league_players

        leagues_out.append({
            'id': league['id'],
            'name': league['name'],
            'shortName': league['shortName'],
            'country': league['country'],
            'tier': league['tier'],
            'season': SEASON,
            'clubIds': league_club_ids,
            'promotionSpots': league['promotionSpots'],
            'relegationSpots': league['relegationSpots'],
            'tvRevenueEurPerSeason': league['tvRevenueEurPerSeason'],
        })

        # запись
        (OUT / 'players' / f'{league["file"]}.json').write_text(
            json.dumps({'leagueId': league['id'], 'players': league_players}, ensure_ascii=False, separators=(',', ':')),
            encoding='utf-8',
        )
        (OUT / 'fixtures' / f'{league["file"]}.json').write_text(
            json.dumps({'leagueId': league['id'], 'season': SEASON, 'fixtures': league_fixtures}, ensure_ascii=False, separators=(',', ':')),
            encoding='utf-8',
        )
        print(f'{league["id"]}: clubs={n} players={len(league_players)} fixtures={len(league_fixtures)}')

    # свободные агенты (реальные игроки FC 26 без клуба)
    free_rows = [r for r in rows if not (r.get('club_name') or '').strip()]
    free_players = []
    for r in free_rows:
        p = build_real_player(r)
        p['clubId'] = None
        p['squadNumber'] = None
        p['isLoanedIn'] = False
        free_players.append(p)
    free_players.sort(key=lambda p: (-p['overall'], p['name']))
    (OUT / 'free_agents.json').write_text(
        json.dumps({'players': free_players}, ensure_ascii=False, separators=(',', ':')),
        encoding='utf-8',
    )
    print(f'free agents: {len(free_players)}')

    # clubs / leagues / countries
    (OUT / 'leagues.json').write_text(json.dumps({'season': SEASON, 'leagues': leagues_out}, ensure_ascii=False, indent=2), encoding='utf-8')
    (OUT / 'clubs.json').write_text(json.dumps({'season': SEASON, 'clubs': clubs_out}, ensure_ascii=False, indent=2), encoding='utf-8')
    (OUT / 'countries.json').write_text(json.dumps({'countries': COUNTRIES}, ensure_ascii=False, indent=2), encoding='utf-8')

    manifest = {
        'datasetVersion': DATASET_VERSION,
        'generatedAt': datetime.now(timezone.utc).isoformat(timespec='seconds').replace('+00:00', 'Z'),
        'season': SEASON,
        'sources': {
            'players': 'Kaggle rovnez/fc-26-fifa-26-player-data (CC BY 4.0), snapshot 2025-09-19',
            'fixtures': 'openfootball/football.json 2025-26 (CC0)',
            'badges': 'football-logos.cc / FCLOGO 2025/26 packs (club trademarks)',
        },
        'counts': {
            'leagues': len(leagues_out),
            'clubs': len(clubs_out),
            'players': real_total + generated_total,
            'realPlayers': real_total,
            'generatedPlayers': generated_total,
            'fixtures': sum(len(v) for v in fixtures_out.values()),
            'freeAgents': len(free_players),
        },
        'files': {
            'leagues': 'assets/data/leagues.json',
            'clubs': 'assets/data/clubs.json',
            'players': {l['file']: f'assets/data/players/{l["file"]}.json' for l in LEAGUES},
            'fixtures': {l['file']: f'assets/data/fixtures/{l["file"]}.json' for l in LEAGUES},
            'freeAgents': 'assets/data/free_agents.json',
        },
    }
    (OUT / 'manifest.json').write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding='utf-8')

    # report
    report = [
        '# Отчёт сборки датасета',
        '',
        f'- Версия: {DATASET_VERSION}',
        f'- Сезон: {SEASON}',
        f'- Лиги: {len(leagues_out)}',
        f'- Клубы: {len(clubs_out)}',
        f'- Игроки: {real_total + generated_total} (реальных {real_total}, сгенерировано {generated_total})',
        f'- Свободные агенты: {len(free_players)}',
        f'- Матчи: {sum(len(v) for v in fixtures_out.values())}',
        '',
        '## Сгенерированные игроки',
        '',
    ] + (report_lines or ['- нет']) + ['', '## Клубы по лигам', '']
    for l in leagues_out:
        report.append(f'### {l["name"]} ({len(l["clubIds"])} клубов)')
        report.append('')
        for c in clubs_out:
            if c['leagueId'] == l['id']:
                report.append(f'- {c["name"]}: состав {c["squadOverall"]}, репутация {c["reputation"]}, стоимость €{c["squadValueEur"] / 1_000_000:.1f}M, трансферный бюджет €{c["transferBudgetEur"] / 1_000_000:.1f}M, зарплаты €{c["wageBillEur"] / 1000:.0f}K/нед')
        report.append('')
    (ROOT / 'tool' / 'data' / 'report.md').write_text('\n'.join(report), encoding='utf-8')
    print('manifest:', manifest['counts'])


if __name__ == '__main__':
    main()
