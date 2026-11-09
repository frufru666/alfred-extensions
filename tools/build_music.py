#!/usr/bin/env python3
"""Package the Music Search workflow (Discogs + Bandcamp)."""
from alfredkit import Workflow, CMD, ALT

wf = Workflow('music-search', 'com.phylyp.music-search', 'Music Search', 'Search Discogs and Bandcamp with cover art')
wf.compile('Music.swift', 'music')
wf.render_icons('music')
wf.textfield('discogs_token', 'Discogs personal token',
             'Optional. Adds cover art and a higher rate limit. Create one at discogs.com/settings/developers.')
wf.open_url('OPEN')
for uid, kw, mode, title in [('ALL', 'music', 'all', 'Search Discogs and Bandcamp'),
                             ('DG', 'dg', 'discogs', 'Search Discogs'),
                             ('BC', 'bc', 'bandcamp', 'Search Bandcamp')]:
    wf.script_filter(uid, kw, title, 'Artist, album, track or label', f'./music {mode} "$1"',
                     delay=True, running='Searching…')
    wf.connect(uid, 'OPEN')
    wf.connect(uid, 'OPEN', CMD, text='Search the other site')
    wf.connect(uid, 'OPEN', ALT, text='Marketplace / open')
    wf.next_row()
wf.package()
