"""Builds the "Alfred Focus" bridge shortcut used by the Focus workflow.

macOS gives third-party code no way to change Focus (the DoNotDisturb XPC services reject unentitled
clients), but Shortcuts' own "Set Focus" App Intent (com.apple.donotdisturb.DoNotDisturbAppIntents,
SetFocusState, macOS 27+) can, and its FocusEntity resolves a plain name through a string query.
So one tiny shortcut does the switching:

    text = Get Text from Shortcut Input
    If text is "off":  Set Focus  enable=false            (no focus given: turns off the active one)
    Otherwise:         Set Focus  enable=true focus=text  (resolved by name, e.g. "Work")
"""
import plistlib, subprocess, uuid

INTENT_BUNDLE = 'com.apple.donotdisturb.DoNotDisturbAppIntents'


def _attachment(output_uuid=None, name='Text'):
    value = {'Type': 'ExtensionInput'} if output_uuid is None else \
        {'Type': 'ActionOutput', 'OutputUUID': output_uuid, 'OutputName': name}
    return {'Value': value, 'WFSerializationType': 'WFTextTokenAttachment'}


def _set_focus(enable, focus=None):
    params = {
        'AppIntentDescriptor': {'AppIntentIdentifier': 'SetFocusState', 'BundleIdentifier': INTENT_BUNDLE,
                                'Name': 'Focus', 'TeamIdentifier': '0000000000'},
        'UUID': str(uuid.uuid4()).upper(),
        'enable': enable,
    }
    if focus is not None:
        params['focus'] = focus
    return {'WFWorkflowActionIdentifier': INTENT_BUNDLE + '.SetFocusState', 'WFWorkflowActionParameters': params}


def _conditional(group, mode, extra=None):
    params = {'GroupingIdentifier': group, 'WFControlFlowMode': mode, 'UUID': str(uuid.uuid4()).upper()}
    params.update(extra or {})
    return {'WFWorkflowActionIdentifier': 'is.workflow.actions.conditional', 'WFWorkflowActionParameters': params}


def shortcut_plist():
    text_id, group = str(uuid.uuid4()).upper(), str(uuid.uuid4()).upper()
    actions = [
        {'WFWorkflowActionIdentifier': 'is.workflow.actions.detect.text',
         'WFWorkflowActionParameters': {'UUID': text_id, 'WFInput': _attachment()}},
        _conditional(group, 0, {'WFCondition': 4, 'WFConditionalActionString': 'off',
                                'WFInput': {'Type': 'Variable', 'Variable': _attachment(text_id)}}),
        _set_focus(False),
        _conditional(group, 1),
        _set_focus(True, _attachment(text_id)),
        _conditional(group, 2),
    ]
    return {
        'WFWorkflowActions': actions,
        'WFWorkflowClientVersion': '3000',
        'WFWorkflowMinimumClientVersion': 900,
        'WFWorkflowMinimumClientVersionString': '900',
        'WFWorkflowHasShortcutInputVariables': True,
        'WFWorkflowIcon': {'WFWorkflowIconStartColor': 2071128575, 'WFWorkflowIconGlyphNumber': 59446},
        'WFWorkflowImportQuestions': [],
        'WFWorkflowInputContentItemClasses': ['WFStringContentItem', 'WFGenericFileContentItem'],
        'WFWorkflowOutputContentItemClasses': [],
        'WFWorkflowTypes': [],
        'WFQuickActionSurfaces': [],
    }


def build(out, tmp):
    """Writes the unsigned plist to `tmp` and a signed, importable copy to `out` (signing needs the network)."""
    with open(tmp, 'wb') as f:
        plistlib.dump(shortcut_plist(), f, fmt=plistlib.FMT_BINARY)
    subprocess.run(['shortcuts', 'sign', '--mode', 'anyone', '--input', str(tmp), '--output', str(out)], check=True)
    return out
