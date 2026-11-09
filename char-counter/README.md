# Character Counter

`cc` — counts characters (emoji and accents count as one), characters without spaces, words, sentences, lines, paragraphs and bytes.

- `cc some text` counts exactly what you typed, including leading and trailing spaces, quotes and symbols.
- `cc` with nothing typed counts the clipboard.
- Select text anywhere → Universal Action **Count Characters** (keeps newlines).
- Return copies the number, ⌘Return copies all counts.

Build: `python3 tools/build_counter.py`
