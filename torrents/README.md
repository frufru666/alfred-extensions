# Torrents

`tor` — inline torrent search (apibay / The Pirate Bay API), sorted by seeders.

- Sort with a command anywhere in the query: `dune /new` (newest), `/size` (largest), `/small` (smallest), `/peers` (seeders + leechers), `/seeds` (default). Prefixes work (`/n`); a bare `/` lists them.
- Return opens the magnet link in your torrent app · ⌘Return copies the magnet · ⌥Return opens the torrent page.
- Adult results are hidden unless enabled in Configure Workflow.

Build: `python3 tools/build_torrents.py`
