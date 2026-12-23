#!/usr/bin/env python3
"""Builds store/fastlane/{ios,android} (fastlane deliver / supply layout) from store-listing/<lang>.json and the
framed slides in scripts/store-screenshots/v2/out{,-android}/<lang>-cpp-all/ (JPEG, quality 90).
Run from the repo root after render.mjs: python3 store/build_fastlane.py"""
import json, os, shutil, glob
from PIL import Image

# App Store Connect has no az, et, ka, kk, ky, tk, uz listing locale; Google Play has no tk or uz.
IOS = {'ar': 'ar-SA', 'de': 'de-DE', 'en': 'en-US', 'es': 'es-ES', 'fr': 'fr-FR', 'hi': 'hi', 'id': 'id', 'ja': 'ja',
       'ko': 'ko', 'nl': 'nl-NL', 'pl': 'pl', 'pt': 'pt-BR', 'ru': 'ru', 'sv': 'sv', 'tr': 'tr', 'uk': 'uk', 'vi': 'vi',
       'zh': 'zh-Hans'}
PLAY = {'ar': 'ar', 'az': 'az-AZ', 'de': 'de-DE', 'en': 'en-US', 'es': 'es-ES', 'et': 'et', 'fr': 'fr-FR', 'hi': 'hi-IN',
        'id': 'id', 'ja': 'ja-JP', 'ka': 'ka-GE', 'kk': 'kk', 'ko': 'ko-KR', 'ky': 'ky-KG', 'nl': 'nl-NL', 'pl': 'pl-PL',
        'pt': 'pt-BR', 'ru': 'ru-RU', 'sv': 'sv-SE', 'tr': 'tr-TR', 'uk': 'uk', 'vi': 'vi', 'zh': 'zh-CN'}
ROOT = 'store/fastlane'
V2 = 'scripts/store-screenshots/v2'

def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    open(path, 'w').write(text.strip() + '\n')

def shots(src, dst):
    files = sorted(glob.glob(f'{src}/0*.png'))
    assert len(files) == 7, src
    os.makedirs(dst, exist_ok=True)
    for f in files:
        Image.open(f).convert('RGB').save(f'{dst}/{os.path.basename(f)[:-4]}.jpg', 'JPEG', quality=90, optimize=True)

for d in ('ios', 'android'):
    shutil.rmtree(f'{ROOT}/{d}', ignore_errors=True)
# English (U.K.) is the App Store page in AZ, EE, GE, KZ, KG, TM, UZ (no own listing language there)
IOS_EXTRA = {'en-GB': 'en'}
PLAY_EXTRA = {'en-GB': 'en'}
for lang, loc in [*IOS.items(), *((l, c) for c, l in IOS_EXTRA.items())]:
    i = json.load(open(f'store-listing/{lang}.json'))['ios']
    m = f'{ROOT}/ios/metadata/{loc}'
    for key, name in [('name', 'name'), ('subtitle', 'subtitle'), ('promotional_text', 'promotional_text'),
                      ('keywords', 'keywords'), ('description', 'description'), ('whats_new', 'release_notes')]:
        write(f'{m}/{name}.txt', i[key])
    shots(f'{V2}/out/{lang}-cpp-all', f'{ROOT}/ios/screenshots/{loc}')
for lang, loc in [*PLAY.items(), *((l, c) for c, l in PLAY_EXTRA.items())]:
    a = json.load(open(f'store-listing/{lang}.json'))['android']
    m = f'{ROOT}/android/metadata/{loc}'
    write(f'{m}/title.txt', a['title'])
    write(f'{m}/short_description.txt', a['short_description'])
    write(f'{m}/full_description.txt', a['full_description'])
    write(f'{m}/changelogs/default.txt', a['release_notes'])
    shots(f'{V2}/out-android/{lang}-cpp-all', f'{m}/images/phoneScreenshots')
print(f'ios {len(IOS)} locales, android {len(PLAY)} locales')
