#!/usr/bin/env python3
"""Package the Convert workflow (units + currency)."""
from alfredkit import Workflow, CMD

wf = Workflow('convert', 'com.phylyp.convert', 'Convert', 'Convert units and currencies')
wf.compile('Convert.swift', 'convert')
wf.render_icons('convert')
wf.textfield('currencies', 'Default currencies', 'Shown when you type an amount without a target, e.g. “100 usd”.',
             default='EUR,USD,CZK,GBP')
wf.script_filter('FILTER', 'c', 'Convert', '“5 km in mi”, “100 f”, “72 kg lb”, “$20 to eur”', './convert "$1"')
wf.clipboard('COPY')
wf.connect('FILTER', 'COPY')
wf.connect('FILTER', 'COPY', CMD, text='Copy with unit')
wf.package()
