#!/usr/bin/env python3
"""Rebuild every workflow into dist/. Emoji Picker artwork is reused unless --refresh-artwork."""
import pathlib, subprocess, sys
TOOLS = pathlib.Path(__file__).resolve().parent
for script in sorted(TOOLS.glob('build*.py')):
    if script.name == 'build_all.py': continue
    print('→', script.name, flush=True)
    subprocess.run([sys.executable, str(script)] + (sys.argv[1:] if script.name == 'build.py' else []), check=True, cwd=TOOLS.parent)
