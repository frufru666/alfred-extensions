# GIF Search

`gif` — Giphy search in a compact native panel (4 × 3 animated previews). Empty query shows trending.

- Type to search (it waits until you pause). Arrow keys select; the trackpad only scrolls.
- Return copies the GIF as a file (pastes animated in Slack, Messages, Mail…) and pastes it into the app you came from.
- ⌘Return copies the GIF without pasting · ⌥Return copies the link · Esc or clicking elsewhere closes.
- Set a shortcut on the workflow's hotkey to open it without typing `gif`.
- Needs a free Giphy API key (developers.giphy.com → Create an App → API) in Configure Workflow. Pasting uses System Events, so macOS may ask once to let Alfred control it.

Build: `python3 tools/build_gif.py`
