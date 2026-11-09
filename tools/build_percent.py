#!/usr/bin/env python3
"""Package the Percent workflow. Run from anywhere."""
from alfredkit import Workflow, CMD

wf = Workflow('percent', 'com.phylyp.percent', 'Percent', 'Natural-language percent calculator')
wf.compile('Percent.swift', 'percent')
wf.render_icons('percent')
wf.script_filter('FILTER', '%', 'Percent calculator', 'Try “20% of 150”, “100 to 120”, “150 - 15%”, “30 of 150”',
                 './percent "$1"')
wf.clipboard('COPY')
wf.connect('FILTER', 'COPY')
wf.connect('FILTER', 'COPY', CMD, text='Copy the whole sentence')
wf.package()
