#!/usr/bin/env python3
"""Time catalogue load + search (what the panel does before it can draw)."""
import pathlib, subprocess, tempfile, os, statistics, time
w = pathlib.Path(__file__).resolve().parents[1] / 'emoji-picker'
with tempfile.TemporaryDirectory() as d:
    env = dict(os.environ, alfred_workflow_data=d, alfred_workflow_cache=d + '/cache')
    for label, q in [('All emoji', ''), ('“laugh”', 'laugh')]:
        times = []
        for _ in range(8):
            start = time.perf_counter()
            subprocess.check_output([str(w / 'emoji-picker'), 'search', q], cwd=w, env=env)
            times.append((time.perf_counter() - start) * 1000)
        print(f'{label}: {statistics.median(times):.1f} ms median')
