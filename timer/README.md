# Timer

`timer` — countdown timers with an Alfred notification and a sound.

- `timer 5m tea` · `timer 1h30 laundry` · `timer 25` (minutes) · `timer 1:30` · `timer 90s`
- `timer at 14:30 call` · `timer at 9pm`
- `timer pomo` (25 min) · `timer break` (5 min)
- `timer` alone shows running timers with a live countdown; Return cancels one.
- Sound is set in Configure Workflow. For notifications that stay on screen, set Alfred's notification style to Alerts in System Settings → Notifications.

Build: `python3 tools/build_timer.py`
