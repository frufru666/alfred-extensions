#!/usr/bin/env python3
"""Verify emoji search, usage ranking and the packaged workflow."""
import subprocess, json, tempfile, os, pathlib, zipfile, plistlib
from alfredkit import MAX_VERSIONS
root = pathlib.Path(__file__).resolve().parents[1]
w = root / 'emoji-picker'

def run(*args, env=None):
    return subprocess.check_output([str(w / 'emoji-picker'), *args], cwd=w, env=env).decode()

catalogue = json.loads((w / 'emoji.json').read_text())
with tempfile.TemporaryDirectory() as d:
    env = dict(os.environ, alfred_workflow_data=d, alfred_workflow_cache=d + '/cache')
    everything = json.loads(run('search', '', env=env))
    assert len(everything) == len(catalogue) and len({e['id'] for e in everything}) == len(catalogue)
    for q, uid in [('heart', '2764'), ('cry', '1F62D'), ('thumbs up', '1F44D'), ('horse', '1F434'), ('dark skin', '1F44D-1F3FF'),
                   ('laugh', '1F602'), (':joy:', '1F602'), (':rofl:', '1F923'), ('awkward', '1FAE0'), ('celebrate', '1F389')]:
        assert any(e['id'] == uid for e in json.loads(run('search', q, env=env))), (q, uid)
    assert json.loads(run('search', 'notarealemojiword', env=env)) == []
    print('search OK')
    assert run('record', '🫠', env=env) == '🫠'
    assert run('record', '🫠', env=env) == '🫠'
    assert run('record', '😂', env=env) == '😂'
    top = json.loads(run('search', '', env=env))
    assert top[0]['emoji'] == '🫠' and top[1]['emoji'] == '😂' and top[0]['frequent'] == '1'
    assert json.loads(pathlib.Path(d, 'usage.json').read_text())['🫠']['count'] == 2
    pathlib.Path(d, 'usage.json').write_text('invalid json')
    assert len(json.loads(run('search', '', env=env))) == len(catalogue)
    assert subprocess.run([str(w / 'emoji-picker'), 'record', 'not-an-emoji'], cwd=w, env=env, capture_output=True).returncode == 1
    print('usage ranking and recovery OK')

with zipfile.ZipFile(root / 'dist/Emoji Picker.alfredworkflow') as z:
    assert z.testzip() is None
    p = plistlib.loads(z.read('info.plist'))
    uids = {o['uid'] for o in p['objects']}
    assert all(e['destinationuid'] in uids for v in p['connections'].values() for e in v)
    assert all(o['version'] <= MAX_VERSIONS[o['type'].replace('alfred.workflow.', '')] for o in p['objects'])
    assert not any(n.startswith(('icons/', 'icons-frequent/')) or n in ('grid', 'grid-base.json') for n in z.namelist())
    assert z.getinfo('emoji-picker').external_attr >> 16 & 0o111
print('archive, connections, object versions and executable permission OK')
