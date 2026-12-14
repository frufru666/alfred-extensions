# Focus

`focus` switches macOS Focus modes, for a set time if you like. Needs macOS 27.

- `focus`: your Focuses. Return turns one on. ⌘Return turns it on for the default duration (30 min), then off.
- `focus dnd 20m`: Do Not Disturb for 20 minutes, then off. `focus 20m` does the same.
- `focus work 1h then personal`: Work for an hour, then Personal.
- `focus reading until 14:30` (or `at 9pm`): on until that time, then off.
- `focus off`: turn Focus off.
- While a timed Focus runs, the top row shows a live countdown. Return on it cancels the switch and leaves the current Focus on.
- Durations work like the Timer workflow: `20m`, `1h30`, `90s`, `25` (minutes), `1:30`.
- Names match by prefix, word or initials: `dnd`, `do`, `pers`.
- Hotkey: *Toggle Do Not Disturb* is included unassigned. Double-click it in Alfred Preferences to set a shortcut.

## Setup

macOS has no public way for apps to change Focus, so the workflow goes through a one-step shortcut that runs Shortcuts' own **Set Focus** action.

1. Type `focus` and press Return on *Install the “Alfred Focus” shortcut*, then click **Add Shortcut**.
2. The first switch may ask to allow the shortcut to control Focus. Allow it.

## Seeing your Focuses and which one is on

macOS keeps the Focus list and the active Focus in `~/Library/DoNotDisturb/DB`, which only apps with Full Disk Access can read. Give Alfred Full Disk Access (System Settings → Privacy & Security) and the list shows your own Focuses with their icons, and the workflow knows what's on even if you changed it in Control Center. A Focus started by a schedule or an automation doesn't show as on.

Without it, the list comes from *Focus names* in Configure Workflow. Use the names exactly as they appear in System Settings → Focus. "What's on" is then only what you last set from Alfred.

## Timed Focuses

A small background process waits for the end time and makes the switch, checking the clock every few seconds so sleep doesn't throw it off. If the Mac restarts in between, the next `focus` either makes the overdue switch or restarts the wait. Choosing another Focus from Alfred replaces the plan.

Debug: `./focus status` in the workflow folder. Build: `python3 tools/build_focus.py` (signing the shortcut needs the network).
