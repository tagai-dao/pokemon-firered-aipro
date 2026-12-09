"""Check fixed NPC and trainer dialogue in JSON and authored Godot scenes."""
import json
import re
from pathlib import Path

project = Path(__file__).resolve().parents[1] / 'project'
data = project / 'data'
fields = {'intro', 'defeat', 'after', 'lose', 'lines', 'dialogue', 'text_lines'}


def canonical(s):
    return ' '.join(re.sub(r'\\[nlp]', ' ', s).replace('’', "'").replace('‘', "'").lower().split())


def strings(tree):
    if isinstance(tree, dict):
        for key, value in tree.items():
            if key in fields:
                for item in value if isinstance(value, list) else [value]:
                    if isinstance(item, str):
                        yield item
            yield from strings(value)
    elif isinstance(tree, list):
        for item in tree:
            yield from strings(item)


catalog = {}
for name in ('zh_CN_draft', 'zh_CN_dialogue', 'zh_CN', 'zh_CN_upstream_072'):
    catalog.update({canonical(k): v for k, v in json.loads((data / 'i18n' / (name + '.json')).read_text()).items()})
lines = set()
# Combat HUDs look up names independently of NPC dialogue.
for move in json.loads((data / 'moves.json').read_text())['moves']:
    lines.add(move['name'])
for ability in json.loads((data / 'abilities.json').read_text()).values():
    if isinstance(ability, dict) and 'name' in ability:
        lines.add(ability['name'])
for path in data.rglob('*.json'):
    if 'i18n' not in path.parts:
        lines.update(strings(json.loads(path.read_text())))
for path in (project / 'scenes').rglob('*.tscn'):
    for match in re.finditer(r'^(?:lines|dialogue|text_lines) = PackedStringArray\((.*?)\)\s*$', path.read_text(), re.M):
        for token in re.findall(r'"(?:[^"\\]|\\.)*"', match[1]):
            lines.add(json.loads(token.replace("\\'", "'")))
# Literal messages sent directly to the HUD or a scripted dialogue box.
quoted = r'("(?:\\.|[^"\\])*")'
sinks = [r'\b(?:Dialogue\.(?:msg|notice)|_msg|show_toast|show_message|fill_text)\(\s*',
         r'\b(?:ask_yes_no|ask_choice|open_dialog|say)\(\s*[^\n,]+,\s*\[?']
for path in (project / 'scripts').rglob('*.gd'):
    source = path.read_text()
    for sink in sinks:
        for match in re.finditer(sink + quoted + r'\s*[,\])]', source):
            literal = match[1].replace("\\'", "'")
            lines.add(json.loads(literal))
    # Dialogue arrays can contain multiple pages after the speaker argument.
    for group in re.finditer(r'\b(?:_say|say|open_dialog)\([^\n]*?,\s*\[((?:\s*"(?:\\.|[^"\\\n])*"\s*,?)+)\]', source):
        for literal in re.findall(quoted, group[1]):
            lines.add(json.loads(literal.replace("\\'", "'")))


def needs_translation(s):
    return re.search('[a-zA-Z]{2}', s) and not re.search('[\u3400-\u9fff]', s) and s not in {'AIPRO NFT', 'TagAI'}

missing = sorted(s for s in lines if needs_translation(s) and canonical(s) not in catalog)
for s in missing:
    print(repr(s))
print(f'{len(lines)} distinct source strings checked; {len(missing)} missing catalog entries.')
raise SystemExit(bool(missing))
