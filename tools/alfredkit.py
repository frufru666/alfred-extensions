"""Shared build helpers for this repo's Alfred workflows.

Each workflow has a folder at the repo root (the unpacked workflow), a Swift helper in
tools/<Name>.swift compiled together with tools/AlfredKit.swift, and a tools/build_<name>.py
that declares the Alfred objects and packages dist/<Name>.alfredworkflow.
"""
import pathlib, plistlib, shutil, subprocess, tempfile, zipfile

ROOT = pathlib.Path(__file__).resolve().parents[1]
TOOLS = ROOT / 'tools'
KIT = TOOLS / 'AlfredKit.swift'


def native_arch():
    """The Mac's real CPU, even when this Python runs under Rosetta (platform.machine() lies then)."""
    r = subprocess.run(['sysctl', '-n', 'hw.optional.arm64'], capture_output=True, text=True)
    return 'arm64' if r.stdout.strip() == '1' else 'x86_64'


def compile_swift(source, out, kit=True, extra=()):
    """Compile tools/<source> (plus AlfredKit and any `extra` tools/ files) for this Mac's native architecture."""
    out = pathlib.Path(out)
    with tempfile.TemporaryDirectory() as d:
        main = pathlib.Path(d) / 'main.swift'          # top-level code is only allowed in main.swift
        shutil.copy(TOOLS / source, main)
        files = [str(main)] + ([str(KIT)] if kit else []) + [str(TOOLS / e) for e in extra]
        subprocess.run(['swiftc', '-O', '-target', native_arch() + '-apple-macosx12.0',
                        '-module-cache-path', tempfile.gettempdir() + '/alfredkit-swift-cache',
                        *files, '-o', str(out)], check=True)
    return out


def edge(dst, mod=0, close=False, text=''):
    return dict(destinationuid=dst, modifiers=mod, modifiersubtext=text, vitoclose=close)


CMD, ALT, CTRL, SHIFT = 1048576, 524288, 262144, 131072


# Highest object versions Alfred 5.8 accepts (from its bundled example workflows). A higher version
# makes Alfred refuse the whole workflow with "incompatible, please update".
MAX_VERSIONS = {'input.scriptfilter': 3, 'input.keyword': 1, 'action.script': 2, 'output.clipboard': 3,
                'output.notification': 1, 'output.largetype': 2, 'trigger.external': 1, 'trigger.universalaction': 1,
                'trigger.hotkey': 2, 'utility.argument': 1, 'utility.filter': 1, 'userinterface.grid': 1}


class Workflow:
    def __init__(self, folder, bundleid, name, description, version='1.0.0'):
        self.dir = ROOT / folder
        self.dir.mkdir(exist_ok=True)
        self.meta = dict(bundleid=bundleid, name=name, description=description, version=version)
        self.objects, self.connections, self.uidata, self.userconfig = [], {}, {}, []
        self._row = 0

    # --- objects -----------------------------------------------------------------------------
    def obj(self, uid, kind, config, version=1, x=None, y=None, note=None):
        assert kind in MAX_VERSIONS, f'{kind}: unverified Alfred object type, check its version first'
        assert version <= MAX_VERSIONS[kind], f'{kind} v{version} is newer than Alfred 5.8 supports'
        self.objects.append(dict(uid=uid, type='alfred.workflow.' + kind, version=version, config=config))
        col = {'input': 0, 'trigger': 0, 'utility': 1, 'userinterface': 1, 'action': 2, 'output': 3}[kind.split('.')[0]]
        self.uidata[uid] = dict(xpos=x if x is not None else 30 + col * 220, ypos=y if y is not None else 30 + self._row * 140)
        if note: self.uidata[uid]['note'] = note
        return uid

    def next_row(self):
        self._row += 1

    def connect(self, src, dst, mod=0, close=False, text=''):
        self.connections.setdefault(src, []).append(edge(dst, mod, close, text))

    def script_filter(self, uid, keyword, title, subtext, script, *, argtype=1, trim=True, delay=False,
                      running='', alfred_filters=False, withspace=True):
        """Script Filter with input as argv ($1). argtype: 0 required, 1 optional, 2 none."""
        return self.obj(uid, 'input.scriptfilter', dict(
            keyword=keyword, withspace=withspace, argumenttype=argtype, argumenttrimmode=0 if trim else 1,
            argumenttreatemptyqueryasnil=False, title=title, subtext=subtext, runningsubtext=running,
            type=0, scriptargtype=1, script=script, scriptfile='', escaping=102,
            alfredfiltersresults=alfred_filters, alfredfiltersresultsmatchmode=2,
            queuemode=2 if delay else 1, queuedelaymode=1 if delay else 0, queuedelaycustom=3,
            queuedelayimmediatelyinitially=not delay), 3)

    def keyword(self, uid, keyword, title, subtext='', argtype=1):
        """Plain keyword input. argtype: 0 required, 1 optional, 2 none."""
        return self.obj(uid, 'input.keyword', dict(argumenttype=argtype, keyword=keyword, withspace=True,
                                                   text=title, subtext=subtext))

    def grid(self, uid, script_file, columns=5, aspect='square', loading='Loading…', filterable=True):
        """Grid View fed by `script_file` (relative to the workflow, gets the keyword's argument as $1)."""
        return self.obj(uid, 'userinterface.grid', dict(
            columncount=columns, filterable=filterable, fixedorder=True,
            imageaspect={'square': 0, 'portrait': 1, 'landscape': 2}[aspect], inputfile=script_file, inputtype=1,
            loadingtext=loading, showsubtitles=True, showtitles=True, subtitlesinfooter=True, titlesinfooter=True))

    def filter(self, uid, variable, value):
        """Passes only when {var:variable} equals value (Alfred's Filter utility)."""
        return self.obj(uid, 'utility.filter', dict(inputstring='{var:%s}' % variable, matchcasesensitive=True,
                                                    matchmode=0, matchstring=value))

    def run_script(self, uid, script):
        return self.obj(uid, 'action.script', dict(concurrently=False, escaping=102, script=script,
                                                   scriptargtype=1, scriptfile='', type=0), 2)

    def open_url(self, uid):
        """Opens the item's arg (any URL scheme) with macOS `open`. Avoids the Open URL object, whose newer
        versions make Alfred 5.8 reject the workflow as incompatible."""
        return self.run_script(uid, 'open "$1"')

    def clipboard(self, uid, paste=False, text='{query}'):
        return self.obj(uid, 'output.clipboard', dict(autopaste=paste, clipboardtext=text, transient=False), 3)

    def notify(self, uid, title='{var:title}', text='{query}'):
        return self.obj(uid, 'output.notification', dict(lastpathcomponent=False, onlyshowifquerypopulated=True,
                                                         removeextension=False, text=text, title=title), 1)

    def large_type(self, uid, text='{query}'):
        return self.obj(uid, 'output.largetype', dict(largetypetext=text), 2)

    def external_trigger(self, uid, trigger_id):
        return self.obj(uid, 'trigger.external', dict(availableviaurlhandler=False, triggerid=trigger_id), 1)

    def universal_action(self, uid, name, text=True, files=False, urls=False):
        return self.obj(uid, 'trigger.universalaction', dict(acceptsfiles=files, acceptsmulti=0, acceptstext=text,
                                                             acceptsurls=urls, name=name), 1)

    def hotkey(self, uid, note=None):
        """Unassigned hotkey: the user sets a shortcut by double-clicking it in Alfred Preferences."""
        return self.obj(uid, 'trigger.hotkey', dict(action=0, argument=0, hotkey=0, hotmod=0, modsmode=0,
                                                    relatedAppsMode=0), 2, note=note)

    def textfield(self, variable, label, description='', default='', placeholder='', required=False):
        self.userconfig.append(dict(type='textfield', variable=variable, label=label, description=description,
                                    config=dict(default=default, placeholder=placeholder, required=required, trim=True)))

    def checkbox(self, variable, label, text, default=False, description=''):
        """Arrives in the script as "1" or "0"."""
        self.userconfig.append(dict(type='checkbox', variable=variable, label=label, description=description,
                                    config=dict(default=default, required=False, text=text)))

    def popup(self, variable, label, pairs, default, description=''):
        self.userconfig.append(dict(type='popupbutton', variable=variable, label=label, description=description,
                                    config=dict(default=default, pairs=[[k, v] for k, v in pairs])))

    # --- build -------------------------------------------------------------------------------
    def compile(self, source, binary, extra=()):
        return compile_swift(source, self.dir / binary, extra=extra)

    def render_icons(self, binary):
        subprocess.run([str(self.dir / binary), 'render-icons', str(self.dir)], check=True)

    def package(self, readme=None):
        readme_path = self.dir / 'README.md'
        d = dict(self.meta, createdby='Filip', disabled=False, objects=self.objects,
                 connections=self.connections, uidata=self.uidata,
                 readme=readme or (readme_path.read_text() if readme_path.exists() else ''))
        if self.userconfig: d['userconfigurationconfig'] = self.userconfig
        (self.dir / 'info.plist').write_bytes(plistlib.dumps(d))
        out = ROOT / 'dist' / (self.meta['name'] + '.alfredworkflow')
        out.parent.mkdir(exist_ok=True)
        with zipfile.ZipFile(out, 'w', zipfile.ZIP_DEFLATED) as z:
            for p in sorted(self.dir.rglob('*')):
                if p.is_file() and p.name != '.DS_Store':
                    z.write(p, p.relative_to(self.dir))
        print(out)
        return out
