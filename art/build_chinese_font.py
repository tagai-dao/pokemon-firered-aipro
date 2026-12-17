#!/usr/bin/env python3
"""Subset Noto Sans SC for every string in the project's localization catalogs.

Requires fonttools. Supply the full OFL-licensed Google Fonts NotoSansSC[wght].ttf
with --source; a previously subset font cannot supply newly introduced glyphs.
"""
import argparse
import json
from pathlib import Path
from fontTools import subset
from fontTools.varLib.instancer import instantiateVariableFont

ROOT = Path(__file__).resolve().parents[1]


def strings(value):
    if isinstance(value, str):
        yield value
    elif isinstance(value, dict):
        for key, child in value.items():
            yield key
            yield from strings(child)
    elif isinstance(value, list):
        for child in value:
            yield from strings(child)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source', type=Path, required=True)
    args = parser.parse_args()
    chars = set(range(32, 127))
    # Public names need common characters even when absent from authored dialogue.
    # Include both levels of GB2312 Han characters and kana, not the whole CJK font.
    for lead in range(0xB0, 0xF8):
        for trail in range(0xA1, 0xFF):
            chars.update(map(ord, bytes((lead, trail)).decode('gb2312', errors='ignore')))
    chars.update(range(0x3041, 0x3100))
    for path in (ROOT / 'project/data/i18n').glob('*.json'):
        for text in strings(json.loads(path.read_text())):
            chars.update(map(ord, text))
    # Game-authored Chinese also appears directly in menus, scenes and data.
    project = ROOT / 'project'
    for folder, suffix in [('scripts', '*.gd'), ('scenes', '*.tscn'), ('data', '*.json')]:
        for path in (project / folder).rglob(suffix):
            chars.update(ord(c) for c in path.read_text() if ord(c) > 127)
    options = subset.Options()
    options.layout_features = ['*']
    options.name_IDs = ['*']
    options.name_legacy = True
    options.name_languages = ['*']
    font = subset.load_font(str(args.source), options)
    if 'fvar' in font:
        instantiateVariableFont(font, {'wght': 400}, inplace=True)
    subsetter = subset.Subsetter(options=options)
    subsetter.populate(unicodes=chars)
    subsetter.subset(font)
    target = ROOT / 'project/assets/fonts/AiproNotoSansSC.ttf'
    subset.save_font(font, str(target), options)
    print(f'{len(chars)} codepoints; {target.stat().st_size} bytes: {target}')


if __name__ == '__main__':
    main()
