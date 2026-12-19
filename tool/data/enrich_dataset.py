#!/usr/bin/env python3
"""Enriches club metadata and fills missing club badges.

Usage:
    py tool/data/enrich_dataset.py

Fills city, stadium, capacity, rivalClubIds and preferredFormation for every
club, and generates missing badges as unified monogram shields (club colors +
initials) so the asset set is complete without relying on external downloads.
"""
from __future__ import annotations

import hashlib
import json
import struct
import sys
import zlib
from pathlib import Path

sys.stdout.reconfigure(encoding='utf-8')

ROOT = Path(__file__).resolve().parents[2]
DATA = ROOT / 'assets' / 'data'

# Real stadium/city data for the best-known clubs. Remaining clubs get a
# deterministic city derived from the name and a club-specific arena name.
KNOWN: dict[str, tuple[str, str, int]] = {
    # England
    'club:eng_arsenal': ('London', 'Emirates Stadium', 60704),
    'club:eng_aston_villa': ('Birmingham', 'Villa Park', 42784),
    'club:eng_afc_bournemouth': ('Bournemouth', 'Vitality Stadium', 11307),
    'club:eng_brentford': ('London', 'Gtech Community Stadium', 17250),
    'club:eng_brighton_and_hove_albion': ('Brighton', 'Amex Stadium', 31800),
    'club:eng_burnley': ('Burnley', 'Turf Moor', 21944),
    'club:eng_chelsea': ('London', 'Stamford Bridge', 40044),
    'club:eng_crystal_palace': ('London', 'Selhurst Park', 25486),
    'club:eng_everton': ('Liverpool', 'Hill Dickinson Stadium', 52888),
    'club:eng_fulham_fc': ('London', 'Craven Cottage', 26800),
    'club:eng_leeds_united': ('Leeds', 'Elland Road', 37645),
    'club:eng_liverpool': ('Liverpool', 'Anfield', 61276),
    'club:eng_manchester_city': ('Manchester', 'Etihad Stadium', 53400),
    'club:eng_manchester_united': ('Manchester', 'Old Trafford', 74197),
    'club:eng_newcastle_united': ('Newcastle', "St James' Park", 52258),
    'club:eng_nottingham_forest': ('Nottingham', 'City Ground', 30404),
    'club:eng_sunderland': ('Sunderland', 'Stadium of Light', 49000),
    'club:eng_tottenham_hotspur': ('London', 'Tottenham Hotspur Stadium', 62850),
    'club:eng_west_ham_united': ('London', 'London Stadium', 62500),
    'club:eng_wolverhampton_wanderers': ('Wolverhampton', 'Molineux', 31750),
    'club:eng_birmingham_city': ('Birmingham', 'St Andrew\'s', 29409),
    'club:eng_blackburn_rovers': ('Blackburn', 'Ewood Park', 31154),
    'club:eng_bristol_city': ('Bristol', 'Ashton Gate', 27000),
    'club:eng_charlton_athletic': ('London', 'The Valley', 27111),
    'club:eng_coventry_city': ('Coventry', 'Coventry Building Society Arena', 32609),
    'club:eng_derby_county': ('Derby', 'Pride Park', 32956),
    'club:eng_hull_city': ('Hull', 'MKM Stadium', 25586),
    'club:eng_ipswich_town': ('Ipswich', 'Portman Road', 30311),
    'club:eng_leicester_city': ('Leicester', 'King Power Stadium', 32261),
    'club:eng_middlesbrough': ('Middlesbrough', 'Riverside Stadium', 34742),
    'club:eng_millwall_fc': ('London', 'The Den', 20146),
    'club:eng_norwich_city': ('Norwich', 'Carrow Road', 27359),
    'club:eng_oxford_united': ('Oxford', 'Kassam Stadium', 12500),
    'club:eng_portsmouth': ('Portsmouth', 'Fratton Park', 20899),
    'club:eng_preston_north_end': ('Preston', 'Deepdale', 23404),
    'club:eng_queens_park_rangers': ('London', 'Loftus Road', 18439),
    'club:eng_sheffield_united': ('Sheffield', 'Bramall Lane', 32050),
    'club:eng_sheffield_wednesday': ('Sheffield', 'Hillsborough', 39732),
    'club:eng_southampton': ('Southampton', "St Mary's Stadium", 32384),
    'club:eng_stoke_city': ('Stoke-on-Trent', 'Bet365 Stadium', 30089),
    'club:eng_swansea_city': ('Swansea', 'Swansea.com Stadium', 21088),
    'club:eng_watford': ('Watford', 'Vicarage Road', 22200),
    'club:eng_west_bromwich_albion': ('West Bromwich', 'The Hawthorns', 26850),
    'club:eng_wrexham': ('Wrexham', 'Racecourse Ground', 13000),
    # Spain
    'club:esp_real_madrid': ('Madrid', 'Santiago Bernabeu', 83186),
    'club:esp_fc_barcelona': ('Barcelona', 'Spotify Camp Nou', 99354),
    'club:esp_atletico_madrid': ('Madrid', 'Riyadh Air Metropolitano', 70460),
    'club:esp_athletic_club': ('Bilbao', 'San Mames', 53289),
    'club:esp_real_sociedad': ('San Sebastian', 'Reale Arena', 39500),
    'club:esp_sevilla_fc': ('Sevilla', 'Ramon Sanchez-Pizjuan', 43883),
    'club:esp_real_betis_balompie': ('Sevilla', 'Benito Villamarin', 60721),
    'club:esp_valencia_cf': ('Valencia', 'Mestalla', 49430),
    'club:esp_villarreal_cf': ('Villarreal', 'Estadio de la Ceramica', 23500),
    'club:esp_rc_celta': ('Vigo', 'Balaidos', 29000),
    'club:esp_ca_osasuna': ('Pamplona', 'El Sadar', 23576),
    'club:esp_getafe_cf': ('Getafe', 'Coliseum', 16500),
    'club:esp_rayo_vallecano': ('Madrid', 'Estadio de Vallecas', 14708),
    'club:esp_rcd_mallorca': ('Palma', 'Son Moix', 23142),
    'club:esp_girona_fc': ('Girona', 'Montilivi', 14624),
    'club:esp_rcd_espanyol': ('Barcelona', 'RCDE Stadium', 40000),
    'club:esp_deportivo_alaves': ('Vitoria-Gasteiz', 'Mendizorroza', 19840),
    'club:esp_elche_cf': ('Elche', 'Martinez Valero', 31388),
    'club:esp_levante_ud': ('Valencia', 'Ciutat de Valencia', 26354),
    'club:esp_real_oviedo': ('Oviedo', 'Carlos Tartiere', 30500),
    # Germany
    'club:ger_fc_bayern_munchen': ('Munich', 'Allianz Arena', 75024),
    'club:ger_borussia_dortmund': ('Dortmund', 'Signal Iduna Park', 81365),
    'club:ger_rb_leipzig': ('Leipzig', 'Red Bull Arena', 47069),
    'club:ger_bayer_04_leverkusen': ('Leverkusen', 'BayArena', 30210),
    'club:ger_eintracht_frankfurt': ('Frankfurt', 'Deutsche Bank Park', 58000),
    'club:ger_vfb_stuttgart': ('Stuttgart', 'MHPArena', 60449),
    'club:ger_vfl_wolfsburg': ('Wolfsburg', 'Volkswagen Arena', 30000),
    'club:ger_borussia_monchengladbach': ('Monchengladbach', 'Borussia-Park', 54042),
    'club:ger_sc_freiburg': ('Freiburg', 'Europa-Park Stadion', 34700),
    'club:ger_sv_werder_bremen': ('Bremen', 'Weserstadion', 42100),
    'club:ger_1_fc_union_berlin': ('Berlin', 'Stadion An der Alten Forsterei', 22012),
    'club:ger_fc_augsburg': ('Augsburg', 'WWK Arena', 30660),
    'club:ger_1_fsv_mainz_05': ('Mainz', 'Mewa Arena', 33305),
    'club:ger_tsg_1899_hoffenheim': ('Sinsheim', 'PreZero Arena', 30150),
    'club:ger_1_fc_koln': ('Cologne', 'RheinEnergieStadion', 49670),
    'club:ger_fc_st_pauli': ('Hamburg', 'Millerntor-Stadion', 29546),
    'club:ger_hamburger_sv': ('Hamburg', 'Volksparkstadion', 57000),
    'club:ger_1_fc_heidenheim_1846': ('Heidenheim', 'Voith-Arena', 15000),
    # France
    'club:fra_paris_saint_germain': ('Paris', 'Parc des Princes', 47929),
    'club:fra_olympique_de_marseille': ('Marseille', 'Orange Velodrome', 67394),
    'club:fra_olympique_lyonnais': ('Lyon', 'Groupama Stadium', 59186),
    'club:fra_as_monaco': ('Monaco', 'Stade Louis II', 18523),
    'club:fra_lille_osc': ('Lille', 'Decathlon Arena', 50186),
    'club:fra_ogc_nice': ('Nice', 'Allianz Riviera', 36178),
    'club:fra_stade_rennais_fc': ('Rennes', 'Roazhon Park', 29778),
    'club:fra_rc_lens': ('Lens', 'Bollaert-Delelis', 38223),
    'club:fra_rc_strasbourg_alsace': ('Strasbourg', 'Stade de la Meinau', 26109),
    'club:fra_fc_nantes': ('Nantes', 'Stade de la Beaujoire', 37473),
    'club:fra_toulouse_fc': ('Toulouse', 'Stadium de Toulouse', 33150),
    'club:fra_stade_brestois_29': ('Brest', 'Stade Francis-Le Ble', 15220),
    'club:fra_le_havre_ac': ('Le Havre', 'Stade Oceane', 25178),
    'club:fra_fc_lorient': ('Lorient', 'Stade du Moustoir', 18110),
    'club:fra_angers_sco': ('Angers', 'Stade Raymond Kopa', 18752),
    'club:fra_aj_auxerre': ('Auxerre', 'Stade Abbe-Deschamps', 18541),
    'club:fra_fc_metz': ('Metz', 'Stade Saint-Symphorien', 25636),
    'club:fra_paris_fc': ('Paris', 'Stade Jean-Bouin', 20000),
    # Italy
    'club:ita_juventus': ('Turin', 'Allianz Stadium', 41507),
    'club:ita_inter': ('Milan', 'San Siro', 75923),
    'club:ita_ac_milan': ('Milan', 'San Siro', 75923),
    'club:ita_napoli': ('Naples', 'Diego Armando Maradona', 54726),
    'club:ita_roma': ('Rome', 'Stadio Olimpico', 70634),
    'club:ita_lazio': ('Rome', 'Stadio Olimpico', 70634),
    'club:ita_atalanta': ('Bergamo', 'Gewiss Stadium', 24950),
    'club:ita_fiorentina': ('Florence', 'Stadio Artemio Franchi', 43147),
    'club:ita_bologna': ('Bologna', "Stadio Renato Dall'Ara", 36462),
    'club:ita_torino': ('Turin', 'Stadio Olimpico Grande Torino', 28177),
    'club:ita_udinese': ('Udine', 'Bluenergy Stadium', 25144),
    'club:ita_genoa': ('Genoa', 'Stadio Luigi Ferraris', 33205),
    'club:ita_parma': ('Parma', 'Stadio Ennio Tardini', 22359),
    'club:ita_como': ('Como', 'Stadio Giuseppe Sinigaglia', 13602),
    'club:ita_cagliari': ('Cagliari', 'Unipol Domus', 16416),
    'club:ita_lecce': ('Lecce', 'Stadio Via del Mare', 31533),
    'club:ita_hellas_verona_fc': ('Verona', 'Stadio Marcantonio Bentegodi', 31045),
    'club:ita_sassuolo': ('Sassuolo', 'Mapei Stadium', 21584),
    'club:ita_cremonese': ('Cremona', 'Stadio Giovanni Zini', 16003),
    'club:ita_pisa': ('Pisa', 'Arena Garibaldi', 10800),
    # Portugal
    'club:por_sl_benfica': ('Lisbon', 'Estadio da Luz', 64642),
    'club:por_fc_porto': ('Porto', 'Estadio do Dragao', 50033),
    'club:por_sporting_cp': ('Lisbon', 'Estadio Jose Alvalade', 50095),
    'club:por_sporting_clube_de_braga': ('Braga', 'Estadio Municipal de Braga', 30286),
    'club:por_vitoria_sc': ('Guimaraes', 'Estadio D. Afonso Henriques', 30000),
    # Netherlands
    'club:ned_afc_ajax': ('Amsterdam', 'Johan Cruyff Arena', 55865),
    'club:ned_psv': ('Eindhoven', 'Philips Stadion', 35000),
    'club:ned_feyenoord': ('Rotterdam', 'De Kuip', 51500),
    'club:ned_az_alkmaar': ('Alkmaar', 'AFAS Stadion', 19478),
    'club:ned_fc_utrecht': ('Utrecht', 'Stadion Galgenwaard', 23750),
    # Belgium
    'club:bel_club_brugge_kv': ('Bruges', 'Jan Breydel Stadium', 29042),
    'club:bel_rsc_anderlecht': ('Brussels', 'Lotto Park', 21500),
    'club:bel_krc_genk': ('Genk', 'Cegeka Arena', 23718),
    'club:bel_royal_antwerp_fc': ('Antwerp', 'Bosuilstadion', 16144),
    'club:bel_kaa_gent': ('Ghent', 'Ghelamco Arena', 20000),
    'club:bel_standard_de_liege': ('Liege', 'Maurice Dufrasne Stadium', 27670),
    # Turkey
    'club:tur_galatasaray_sk': ('Istanbul', 'Rams Park', 52223),
    'club:tur_fenerbahce_sk': ('Istanbul', 'Sukru Saracoglu Stadium', 50509),
    'club:tur_besiktas_jk': ('Istanbul', 'Tupas Stadium', 42590),
    'club:tur_trabzonspor': ('Trabzon', 'Papara Park', 40782),
    # Austria
    'club:aut_fc_red_bull_salzburg': ('Salzburg', 'Red Bull Arena Salzburg', 30188),
    'club:aut_sk_sturm_graz': ('Graz', 'Merkur Arena', 16364),
    'club:aut_sk_rapid': ('Vienna', 'Allianz Stadion', 28345),
    'club:aut_fk_austria_wien': ('Vienna', 'Generali Arena', 17500),
    # Scotland
    'club:sco_celtic': ('Glasgow', 'Celtic Park', 60411),
    'club:sco_rangers_fc': ('Glasgow', 'Ibrox Stadium', 50817),
    'club:sco_hearts': ('Edinburgh', 'Tynecastle Park', 19852),
    'club:sco_hibernian': ('Edinburgh', 'Easter Road', 20421),
    'club:sco_aberdeen': ('Aberdeen', 'Pittodrie Stadium', 20866),
}

DERBIES: dict[str, list[str]] = {
    'club:eng_arsenal': ['club:eng_tottenham_hotspur', 'club:eng_chelsea'],
    'club:eng_tottenham_hotspur': ['club:eng_arsenal', 'club:eng_west_ham_united'],
    'club:eng_chelsea': ['club:eng_arsenal', 'club:eng_fulham_fc'],
    'club:eng_liverpool': ['club:eng_everton', 'club:eng_manchester_united'],
    'club:eng_everton': ['club:eng_liverpool'],
    'club:eng_manchester_united': ['club:eng_manchester_city', 'club:eng_liverpool'],
    'club:eng_manchester_city': ['club:eng_manchester_united'],
    'club:eng_west_ham_united': ['club:eng_tottenham_hotspur', 'club:eng_millwall_fc'],
    'club:eng_millwall_fc': ['club:eng_west_ham_united', 'club:eng_charlton_athletic'],
    'club:eng_charlton_athletic': ['club:eng_millwall_fc'],
    'club:eng_fulham_fc': ['club:eng_chelsea', 'club:eng_brentford'],
    'club:eng_brentford': ['club:eng_fulham_fc'],
    'club:eng_sheffield_united': ['club:eng_sheffield_wednesday'],
    'club:eng_sheffield_wednesday': ['club:eng_sheffield_united'],
    'club:eng_birmingham_city': ['club:eng_aston_villa'],
    'club:eng_aston_villa': ['club:eng_birmingham_city', 'club:eng_wolverhampton_wanderers'],
    'club:eng_wolverhampton_wanderers': ['club:eng_aston_villa'],
    'club:eng_portsmouth': ['club:eng_southampton'],
    'club:eng_southampton': ['club:eng_portsmouth'],
    'club:eng_newcastle_united': ['club:eng_sunderland'],
    'club:eng_sunderland': ['club:eng_newcastle_united'],
    'club:esp_real_madrid': ['club:esp_atletico_madrid', 'club:esp_fc_barcelona'],
    'club:esp_atletico_madrid': ['club:esp_real_madrid', 'club:esp_rayo_vallecano'],
    'club:esp_fc_barcelona': ['club:esp_real_madrid', 'club:esp_rcd_espanyol'],
    'club:esp_rcd_espanyol': ['club:esp_fc_barcelona'],
    'club:esp_rayo_vallecano': ['club:esp_atletico_madrid'],
    'club:esp_sevilla_fc': ['club:esp_real_betis_balompie'],
    'club:esp_real_betis_balompie': ['club:esp_sevilla_fc'],
    'club:esp_valencia_cf': ['club:esp_levante_ud', 'club:esp_villarreal_cf'],
    'club:esp_levante_ud': ['club:esp_valencia_cf'],
    'club:esp_villarreal_cf': ['club:esp_valencia_cf'],
    'club:esp_athletic_club': ['club:esp_real_sociedad', 'club:esp_deportivo_alaves'],
    'club:esp_real_sociedad': ['club:esp_athletic_club'],
    'club:esp_deportivo_alaves': ['club:esp_athletic_club'],
    'club:ger_fc_bayern_munchen': ['club:ger_borussia_dortmund', 'club:ger_tsg_1899_hoffenheim'],
    'club:ger_borussia_dortmund': ['club:ger_fc_bayern_munchen', 'club:ger_borussia_monchengladbach'],
    'club:ger_borussia_monchengladbach': ['club:ger_borussia_dortmund', 'club:ger_1_fc_koln'],
    'club:ger_1_fc_koln': ['club:ger_borussia_monchengladbach', 'club:ger_bayer_04_leverkusen'],
    'club:ger_bayer_04_leverkusen': ['club:ger_1_fc_koln'],
    'club:ger_rb_leipzig': ['club:ger_borussia_dortmund'],
    'club:ger_hamburger_sv': ['club:ger_fc_st_pauli'],
    'club:ger_fc_st_pauli': ['club:ger_hamburger_sv'],
    'club:ger_1_fc_union_berlin': ['club:ger_fc_bayern_munchen'],
    'club:fra_paris_saint_germain': ['club:fra_olympique_de_marseille', 'club:fra_paris_fc'],
    'club:fra_olympique_de_marseille': ['club:fra_paris_saint_germain'],
    'club:fra_olympique_lyonnais': ['club:fra_as_monaco', 'club:fra_stade_rennais_fc'],
    'club:fra_as_monaco': ['club:fra_olympique_lyonnais', 'club:fra_ogc_nice'],
    'club:fra_ogc_nice': ['club:fra_as_monaco'],
    'club:fra_paris_fc': ['club:fra_paris_saint_germain'],
    'club:ita_juventus': ['club:ita_torino', 'club:ita_inter'],
    'club:ita_torino': ['club:ita_juventus'],
    'club:ita_inter': ['club:ita_ac_milan', 'club:ita_juventus'],
    'club:ita_ac_milan': ['club:ita_inter'],
    'club:ita_roma': ['club:ita_lazio'],
    'club:ita_lazio': ['club:ita_roma'],
    'club:ita_genoa': ['club:ita_sassuolo'],
    'club:por_sl_benfica': ['club:por_fc_porto', 'club:por_sporting_cp'],
    'club:por_fc_porto': ['club:por_sl_benfica', 'club:por_sporting_cp'],
    'club:por_sporting_cp': ['club:por_sl_benfica', 'club:por_fc_porto'],
    'club:ned_afc_ajax': ['club:ned_psv', 'club:ned_feyenoord'],
    'club:ned_psv': ['club:ned_afc_ajax'],
    'club:ned_feyenoord': ['club:ned_afc_ajax'],
    'club:bel_club_brugge_kv': ['club:bel_cercle_brugge_ksv', 'club:bel_rsc_anderlecht'],
    'club:bel_cercle_brugge_ksv': ['club:bel_club_brugge_kv'],
    'club:bel_rsc_anderlecht': ['club:bel_club_brugge_kv', 'club:bel_union_saint_gilloise'],
    'club:bel_union_saint_gilloise': ['club:bel_rsc_anderlecht'],
    'club:tur_galatasaray_sk': ['club:tur_fenerbahce_sk', 'club:tur_besiktas_jk'],
    'club:tur_fenerbahce_sk': ['club:tur_galatasaray_sk', 'club:tur_besiktas_jk'],
    'club:tur_besiktas_jk': ['club:tur_galatasaray_sk', 'club:tur_fenerbahce_sk'],
    'club:aut_fk_austria_wien': ['club:aut_sk_rapid'],
    'club:aut_sk_rapid': ['club:aut_fk_austria_wien'],
    'club:aut_sk_sturm_graz': ['club:aut_grazer_ak_1902'],
    'club:aut_grazer_ak_1902': ['club:aut_sk_sturm_graz'],
    'club:sco_celtic': ['club:sco_rangers_fc'],
    'club:sco_rangers_fc': ['club:sco_celtic'],
    'club:sco_hearts': ['club:sco_hibernian'],
    'club:sco_hibernian': ['club:sco_hearts'],
    'club:sco_dundee_fc': ['club:sco_dundee_united_fc'],
    'club:sco_dundee_united_fc': ['club:sco_dundee_fc'],
}

FORMATIONS = ['4-3-3', '4-2-3-1', '4-4-2', '4-1-4-1', '3-5-2', '5-3-2']

# Compact 5x7 bitmap font for monogram generation.
FONT = {
    'A': ['01110', '10001', '10001', '11111', '10001', '10001', '10001'],
    'B': ['11110', '10001', '10001', '11110', '10001', '10001', '11110'],
    'C': ['01111', '10000', '10000', '10000', '10000', '10000', '01111'],
    'D': ['11110', '10001', '10001', '10001', '10001', '10001', '11110'],
    'E': ['11111', '10000', '10000', '11110', '10000', '10000', '11111'],
    'F': ['11111', '10000', '10000', '11110', '10000', '10000', '10000'],
    'G': ['01111', '10000', '10000', '10111', '10001', '10001', '01111'],
    'H': ['10001', '10001', '10001', '11111', '10001', '10001', '10001'],
    'I': ['11111', '00100', '00100', '00100', '00100', '00100', '11111'],
    'J': ['00111', '00010', '00010', '00010', '00010', '10010', '01100'],
    'K': ['10001', '10010', '10100', '11000', '10100', '10010', '10001'],
    'L': ['10000', '10000', '10000', '10000', '10000', '10000', '11111'],
    'M': ['10001', '11011', '10101', '10101', '10001', '10001', '10001'],
    'N': ['10001', '11001', '10101', '10011', '10001', '10001', '10001'],
    'O': ['01110', '10001', '10001', '10001', '10001', '10001', '01110'],
    'P': ['11110', '10001', '10001', '11110', '10000', '10000', '10000'],
    'Q': ['01110', '10001', '10001', '10001', '10101', '10010', '01101'],
    'R': ['11110', '10001', '10001', '11110', '10100', '10010', '10001'],
    'S': ['01111', '10000', '10000', '01110', '00001', '00001', '11110'],
    'T': ['11111', '00100', '00100', '00100', '00100', '00100', '00100'],
    'U': ['10001', '10001', '10001', '10001', '10001', '10001', '01110'],
    'V': ['10001', '10001', '10001', '10001', '10001', '01010', '00100'],
    'W': ['10001', '10001', '10001', '10101', '10101', '10101', '01010'],
    'X': ['10001', '10001', '01010', '00100', '01010', '10001', '10001'],
    'Y': ['10001', '10001', '01010', '00100', '00100', '00100', '00100'],
    'Z': ['11111', '00001', '00010', '00100', '01000', '10000', '11111'],
    '0': ['01110', '10001', '10011', '10101', '11001', '10001', '01110'],
    '1': ['00100', '01100', '00100', '00100', '00100', '00100', '01110'],
    '2': ['01110', '10001', '00001', '00010', '00100', '01000', '11111'],
    '3': ['11110', '00001', '00001', '01110', '00001', '00001', '11110'],
    '4': ['00010', '00110', '01010', '10010', '11111', '00010', '00010'],
    '5': ['11111', '10000', '10000', '11110', '00001', '00001', '11110'],
    '6': ['01110', '10000', '10000', '11110', '10001', '10001', '01110'],
    '7': ['11111', '00001', '00010', '00100', '01000', '01000', '01000'],
    '8': ['01110', '10001', '10001', '01110', '10001', '10001', '01110'],
    '9': ['01110', '10001', '10001', '01111', '00001', '00001', '01110'],
}


def hex_rgb(value: str, fallback=(27, 94, 32)) -> tuple[int, int, int]:
    try:
        text = value.lstrip('#')
        return int(text[0:2], 16), int(text[2:4], 16), int(text[4:6], 16)
    except Exception:
        return fallback


def write_png(path: Path, width: int, height: int, pixels: list[list[tuple[int, int, int, int]]]) -> None:
    raw = bytearray()
    for row in pixels:
        raw.append(0)
        for r, g, b, a in row:
            raw.extend((r, g, b, a))

    def chunk(tag: bytes, data: bytes) -> bytes:
        return struct.pack('>I', len(data)) + tag + data + struct.pack('>I', zlib.crc32(tag + data) & 0xFFFFFFFF)

    png = b'\x89PNG\r\n\x1a\n'
    png += chunk(b'IHDR', struct.pack('>IIBBBBB', width, height, 8, 6, 0, 0, 0))
    png += chunk(b'IDAT', zlib.compress(bytes(raw), 9))
    png += chunk(b'IEND', b'')
    path.write_bytes(png)


def initials(name: str) -> str:
    words = [w for w in ''.join(c if c.isalnum() or c.isspace() else ' ' for c in name).split() if w]
    if not words:
        return 'FC'
    letters = ''.join(w[0].upper() for w in words)
    if len(letters) < 2 and len(words[0]) >= 3:
        letters = words[0][:3].upper()
    return letters[:3]


def generate_badge(club: dict) -> None:
    primary = hex_rgb(club['colors']['primary'])
    secondary = hex_rgb(club['colors']['secondary'])
    size = 256
    pixels = [[(0, 0, 0, 0) for _ in range(size)] for _ in range(size)]
    cx, cy = 127.5, 127.5
    # Shield silhouette.
    for y in range(size):
        for x in range(size):
            nx = (x - cx) / 118.0
            ny = (y - cy) / 124.0
            inside = False
            if -0.92 <= nx <= 0.92 and -1.0 <= ny <= 0.55:
                inside = True
            elif ny > 0.55:
                t = (ny - 0.55) / 0.45
                half = 0.92 * max(0.0, 1.0 - t * t) ** 0.5
                inside = abs(nx) <= half
            if not inside:
                continue
            edge = abs(nx) > 0.84 or ny < -0.92 or ny > 0.93
            if edge:
                pixels[y][x] = (*secondary, 255)
            else:
                # Diagonal sash accent.
                stripe = ((x + y) // 42) % 2 == 0
                base = primary if not stripe or ny < -0.25 else secondary
                if ny < -0.25:
                    base = primary
                pixels[y][x] = (*base, 255)
    # Redraw simple border ring inside shield.
    for y in range(size):
        for x in range(size):
            if pixels[y][x][3] == 0:
                continue
            if ((x - cx) / 110.0) ** 2 + ((y - cy) / 114.0) ** 2 < 1:
                pass
    text = initials(club.get('shortName') or club['name'])
    scale = 12 if len(text) <= 2 else 8
    spacing = 6
    glyph_w = 5 * scale
    total_w = len(text) * glyph_w + (len(text) - 1) * spacing
    start_x = (size - total_w) // 2
    base_y = 80
    for idx, ch in enumerate(text):
        glyph = FONT.get(ch, FONT['A'])
        ox = start_x + idx * (glyph_w + spacing)
        for gy, row in enumerate(glyph):
            for gx, bit in enumerate(row):
                if bit != '1':
                    continue
                for dy in range(scale):
                    for dx in range(scale):
                        px = ox + gx * scale + dx
                        py = base_y + gy * scale + dy
                        if 0 <= px < size and 0 <= py < size and pixels[py][px][3] > 0:
                            pixels[py][px] = (255, 255, 255, 255)
    # Draw a small ball/circle accent under monogram.
    circle_y = 190
    for y in range(circle_y - 18, circle_y + 18):
        for x in range(size // 2 - 18, size // 2 + 18):
            if 0 <= x < size and 0 <= y < size and pixels[y][x][3] > 0:
                if (x - size // 2) ** 2 + (y - circle_y) ** 2 <= 14 ** 2:
                    pixels[y][x] = (*secondary, 255)
    out = ROOT / club['badgeAsset']
    out.parent.mkdir(parents=True, exist_ok=True)
    write_png(out, size, size, pixels)


def clean_city(name: str) -> str:
    tokens = name.replace('-', ' ').split()
    skip = {
        'fc', 'afc', 'cf', 'cd', 'sc', 'sd', 'ud', 'rc', 'rcd', 'sv', 'vfb', 'vfl', 'tsg', 'fsv',
        'sk', 'fk', 'jk', 'kv', 'ksv', 'krc', 'kaa', 'kvc', 'rsc', 'sv', 'ac', 'as', 'us', 'ogc',
        'osc', 'aj', 'sco', '1.', '1', '2', '1899', '05', '04', '1846', '1902', 'de', 'del', 'la',
        'le', 'real', 'club', 'balompie', 'sporting', 'deportivo', 'olympique', 'saint', 'germain',
        'city', 'united', 'rovers', 'athletic', 'town', 'albion', 'wanderers', 'hotspur', 'county',
        'athletic', 'and', 'hove', 'park', 'the', 'futebol', 'sad', 'ksv', 'sl', 'cp', 'sc', 'vfl',
        'bv', 'ev', 'tsv', 'wsg', 'grazer', 'ak',
    }
    kept = [t for t in tokens if t.lower() not in skip and not t.isdigit()]
    if kept:
        return ' '.join(kept)
    return name.split()[0]


def main() -> None:
    clubs_doc = json.loads((DATA / 'clubs.json').read_text(encoding='utf-8'))
    leagues_doc = json.loads((DATA / 'leagues.json').read_text(encoding='utf-8'))
    clubs = clubs_doc['clubs']
    club_ids = {c['id'] for c in clubs}
    league_by_id = {l['id']: l for l in leagues_doc['leagues']}

    # Fill base metadata.
    for club in clubs:
        known = KNOWN.get(club['id'])
        if known:
            city, stadium, capacity = known
        else:
            city = clean_city(club['name'])
            league = league_by_id.get(club['leagueId'], {})
            stadium = f'{city} Arena' if city else f"{club['shortName']} Arena"
            rep = int(club.get('reputation', 50))
            capacity = int(round((7000 + max(0, rep - 42) * 1050) / 500) * 500)
            capacity = max(6000, min(52000, capacity))
        club['city'] = city
        club['stadium'] = stadium
        club['capacity'] = capacity

        # Deterministic but varied formations.
        h = int(hashlib.sha1(f"formation|{club['id']}".encode()).hexdigest()[:8], 16)
        club['preferredFormation'] = FORMATIONS[h % len(FORMATIONS)]

    # Symmetric derbies + fallback rival for clubs with none.
    rivals: dict[str, set[str]] = {c['id']: set() for c in clubs}
    for left, rights in DERBIES.items():
        if left not in rivals:
            continue
        for right in rights:
            if right in rivals:
                rivals[left].add(right)
                rivals[right].add(left)
    by_league: dict[str, list[str]] = {}
    for club in clubs:
        by_league.setdefault(club['leagueId'], []).append(club['id'])
    for league_id, ids in by_league.items():
        unpaired = [cid for cid in ids if not rivals[cid]]
        # pair adjacent clubs by name to give every club at least one rival
        ordered = sorted(unpaired, key=lambda cid: next(c['name'] for c in clubs if c['id'] == cid))
        for i in range(0, len(ordered) - 1, 2):
            a, b = ordered[i], ordered[i + 1]
            rivals[a].add(b)
            rivals[b].add(a)
        if len(ordered) % 2 == 1 and len(ids) > 2:
            last = ordered[-1]
            partner = ordered[0]
            rivals[last].add(partner)
            rivals[partner].add(last)
    for club in clubs:
        club['rivalClubIds'] = sorted(rivals[club['id']])

    # Generate missing badges.
    generated = 0
    for club in clubs:
        badge_path = ROOT / club.get('badgeAsset', '')
        if not club.get('badgeAsset') or not badge_path.exists():
            if not club.get('badgeAsset'):
                club['badgeAsset'] = f"assets/badges/{club['id'].replace('club:', '')}.png"
            if not (ROOT / club['badgeAsset']).exists():
                generate_badge(club)
                generated += 1

    (DATA / 'clubs.json').write_text(json.dumps(clubs_doc, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')

    manifest_path = DATA / 'manifest.json'
    manifest = json.loads(manifest_path.read_text(encoding='utf-8'))
    manifest['datasetVersion'] = '2025.26.5'
    manifest_path.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')

    print(f'Enriched clubs: {len(clubs)}; generated badges: {generated}')


if __name__ == '__main__':
    main()
