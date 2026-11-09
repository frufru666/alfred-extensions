#!/usr/bin/env python3
"""Package the Translate workflow (DeepL with a key, Google without)."""
from alfredkit import Workflow, CMD, ALT

wf = Workflow('translate', 'com.phylyp.translate', 'Translate', 'Translate text with DeepL or Google')
wf.compile('Translate.swift', 'translate')
wf.render_icons('translate')
wf.textfield('deepl_key', 'DeepL API key', 'Free key at deepl.com/pro-api (500,000 characters/month). Leave empty to use Google.',
             placeholder='xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx:fx')
wf.popup('engine', 'Engine', [('Automatic (DeepL if key set)', 'auto'), ('DeepL', 'deepl'), ('Google', 'google')], 'auto')
wf.textfield('primary', 'Main language', 'Two-letter code. Text is translated into this language.', default='en')
wf.textfield('secondary', 'Second language', 'Used when the text is already in your main language.', default='de')
wf.popup('english_variant', 'English variant (DeepL)', [('British', 'EN-GB'), ('American', 'EN-US')], 'EN-GB')
wf.script_filter('FILTER', 't', 'Translate', 'Type text · “>fr” picks the target language', './translate "$1"',
                 delay=True, running='Translating…')
wf.clipboard('COPY')
wf.clipboard('PASTE', paste=True)
wf.open_url('OPEN')
wf.connect('FILTER', 'COPY')
wf.connect('FILTER', 'PASTE', CMD, text='Paste into the frontmost app')
wf.connect('FILTER', 'OPEN', ALT, text='Open in browser')
wf.package()
