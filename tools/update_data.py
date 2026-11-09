#!/usr/bin/env python3
"""Refresh emoji metadata from npm. Use --from-dir DIR for downloaded inputs."""
import argparse, datetime, json, pathlib, urllib.request
ROOT=pathlib.Path(__file__).resolve().parents[1]
p=argparse.ArgumentParser()
p.add_argument('--from-dir',type=pathlib.Path)
p.add_argument('--version',help='Pin an emojibase-data release; defaults to latest')
a=p.parse_args()
def fetch(url):
    with urllib.request.urlopen(url,timeout=30) as r: return json.load(r)
if a.from_dir:
    version=a.version or '17.0.0'
    raw=json.loads((a.from_dir/'emoji-data-17.json').read_text())
    cldr=json.loads((a.from_dir/'emoji-cldr-17.json').read_text())
    github=json.loads((a.from_dir/'emoji-github-17.json').read_text())
else:
    version=a.version or fetch('https://registry.npmjs.org/emojibase-data/latest')['version']
    base='https://cdn.jsdelivr.net/npm/emojibase-data@'+version+'/en/'
    raw=fetch(base+'data.json');cldr=fetch(base+'shortcodes/cldr.json');github=fetch(base+'shortcodes/github.json')
categories=['Smileys & Emotion','People & Body','Component','Animals & Nature','Food & Drink','Travel & Places','Activities','Objects','Symbols','Flags']
aliases=json.loads((ROOT/'tools/context-aliases.json').read_text())
out=[]
def values(source,key):
    v=source.get(key,[])
    return [v] if isinstance(v,str) else v

def add(e):
    if 'group' not in e: return
    shortcodes=list(dict.fromkeys(values(github,e['hexcode'])+values(cldr,e['hexcode'])))
    fallback=e['label'].lower().replace(' ','_').replace(':','').replace(',','')
    shortcode=':'+(shortcodes[0] if shortcodes else fallback)+':'
    terms=e.get('tags',[])+shortcodes+aliases.get(e['hexcode'],[])
    keywords=' '.join(dict.fromkeys(terms))
    keywords+=' '+keywords.replace('_',' ')
    out.append(dict(id=e['hexcode'],emoji=e['emoji'],name=e['label'],shortcode=shortcode,keywords=keywords,category=categories[e['group']]))
for e in raw:
    add(e)
    for v in e.get('skins',[]):
        v=dict(v);v.setdefault('group',e.get('group'));v.setdefault('tags',e.get('tags',[]));add(v)
assert len(out)>3500 and len({e['id'] for e in out})==len(out)
w=ROOT/'emoji-picker'
(w/'emoji.json').write_text(json.dumps(out,ensure_ascii=False))
(w/'dataset.json').write_text(json.dumps(dict(package='emojibase-data',version=version,updated=datetime.date.today().isoformat(),count=len(out)),indent=2)+'\n')
print('Updated to emojibase-data',version,'with',len(out),'emoji. Run python3 tools/build.py next.')
