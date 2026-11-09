#!/usr/bin/env python3
"""Package the Color Filters Alfred workflow. Run from the repository root."""
import pathlib, plistlib, subprocess, zipfile
from alfredkit import compile_swift
ROOT = pathlib.Path(__file__).resolve().parents[1]
W = ROOT / 'color-filters'
W.mkdir(exist_ok=True)
BIN = W / 'color-filters'
compile_swift('ColorFilters.swift', BIN)
subprocess.run([str(BIN), 'render-icons', str(W)], check=True)

objects = []
def obj(uid, kind, config, version=1):
    objects.append(dict(uid=uid, type='alfred.workflow.'+kind, version=version, config=config))
def edge(dst, mod=0, close=False, text=''):
    return dict(destinationuid=dst, modifiers=mod, modifiersubtext=text, vitoclose=close)

obj('FILTER', 'input.scriptfilter', dict(
    keyword='cf', withspace=True, argumenttype=1, argumenttrimmode=0, argumenttreatemptyqueryasnil=False,
    title='Color Filters', subtext='Night Shift, red filter and your other color filters',
    runningsubtext='', type=0, scriptargtype=1, script='./color-filters list "$1"', scriptfile='', escaping=102,
    alfredfiltersresults=False, alfredfiltersresultsmatchmode=0,
    queuemode=1, queuedelaymode=0, queuedelaycustom=3, queuedelayimmediatelyinitially=True), 3)
obj('RUN', 'action.script', dict(concurrently=False, escaping=102, script='./color-filters run "$1"', scriptargtype=1, scriptfile='', type=0), 2)

# Unassigned hotkeys: set a shortcut in Alfred Preferences to toggle without opening Alfred.
hotkeys = [('HK-NS', 'nightshift:toggle', 'Toggle Night Shift'), ('HK-RED', 'filter:red', 'Toggle Red filter')]
for uid, action, note in hotkeys:
    obj(uid, 'trigger.hotkey', dict(action=0, argument=0, hotkey=0, hotmod=0, modsmode=0, relatedAppsMode=0), 2)
    obj(uid+'-ARG', 'utility.argument', dict(argument=action, passthroughargument=False, variables={}), 1)

connections = {'FILTER': [edge('RUN')]}
for uid, _, _ in hotkeys:
    connections[uid] = [edge(uid+'-ARG')]
    connections[uid+'-ARG'] = [edge('RUN')]

uidata = {'FILTER': dict(xpos=20, ypos=20), 'RUN': dict(xpos=460, ypos=20)}
for i, (uid, _, note) in enumerate(hotkeys):
    uidata[uid] = dict(xpos=20, ypos=180+i*150, note=note)
    uidata[uid+'-ARG'] = dict(xpos=240, ypos=200+i*150)

d = dict(bundleid='com.phylyp.color-filters', name='Color Filters', createdby='Filip',
         description='Toggle Night Shift, a red color filter or any other color filter',
         disabled=False, version='1.0.0', objects=objects, connections=connections,
         readme=(W/'README.md').read_text(), uidata=uidata)
(W/'info.plist').write_bytes(plistlib.dumps(d))

out = ROOT/'dist/Color Filters.alfredworkflow'
out.parent.mkdir(exist_ok=True)
with zipfile.ZipFile(out, 'w', zipfile.ZIP_DEFLATED) as z:
    for p in sorted(W.rglob('*')):
        if p.is_file() and p.name != '.DS_Store':
            z.write(p, p.relative_to(W))
print(out)
