# Percent

`%` — natural-language percent calculator. Type numbers the way you'd say them; every sensible reading is shown, best match first.

- `20% of 150` → 30
- `150 + 20%`, `150 with 21% vat` → add a percentage
- `150 - 20%`, `20% off 150` → subtract (discount)
- `100 to 120`, `from 120 to 100` → percent change
- `30 of 150`, `30/150`, `30 is what % of 150` → share
- `30 is 20% of what` → find the whole
- `121 including 21% vat`, `120 before 20% off` → original value
- `100 vs 120` → percent difference
- `5% to 7%` → percentage points and relative change, `10% then 20%` → compound
- Empty query lists examples (Tab fills one in). Return copies the number, ⌘Return the whole sentence.

Build: `python3 tools/build_percent.py`
