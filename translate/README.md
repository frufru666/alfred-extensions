# Translate

`t` — translation with DeepL (when you add an API key) or Google (no key needed).

- `t bonjour` → into your main language; text already in your main language goes into your second language.
- `t good morning >fr` or `t >es where is the station` picks the target.
- Return copies · ⌘Return pastes into the frontmost app · ⌥Return opens DeepL/Google in the browser.
- Configure Workflow: DeepL key (free at deepl.com/pro-api), engine, main and second language.

Build: `python3 tools/build_translate.py`
