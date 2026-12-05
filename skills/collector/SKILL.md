---
name: collector
description: Build or read a light dashboard of an AI-session fleet and its CI lanes: a roster-driven exporter that writes one status file atomically, and a static page that refreshes itself and never shows stale or guessed data as live. Use when the owner wants to see sessions, queues and CI at a glance, or when a dashboard's numbers look wrong.
---

# The collector (a light fleet dashboard)

The code lives in `tools/collector/`. This chapter is the design and how to read it.

## Design
- **Roster-driven.** The exporter reads the roster file and shows only the listed sessions. A session not on the list does not exist for it.
- **One status file, written atomically.** Write to a temporary file and rename it, so the page never reads half a file. The exporter loops every few seconds (sessions) and every minute or two (CI, which is slow data and has its own loop).
- **Never guess.** If a pane cannot be read, if a host is unreachable, if GitHub or the forge is unreadable, the field is `null` with a reason, and the page shows "unknown". Old data is never shown as live: the page compares the file's timestamp to now and shows a red banner when it is stale.
- **Static page.** One HTML file with a little script: it fetches the status file on a timer, redraws in place without flicker, works at phone width and in light and dark mode, and needs no build step.
- **Config re-read every cycle.** Thresholds, model hints, the sections shown and their order, columns, grouping and host colours come from a config file the exporter re-reads each cycle and copies into the status file. The page is adjusted by editing the config, with no restart.
- **Host colours.** A mild colour per host helps scanning a mixed fleet.

## What it shows
- **Sessions table.** Name, host, role, model (marked when it is a hint, not read from the pane), state (working, idle, steering, unknown) with minutes, queue depth and head, last dispatch, background tasks, and a short last-activity line.
- **Alerts strip.** Red before amber: a stale watcher heartbeat, a missing feeder (only after two misses in a row, because a restart of the watcher briefly removes it), an unreadable pane, an idle session with a queue and no dispatch for too long, a host's load.
- **Hosts.** Load average and swap per host.
- **CI lanes panel.** Per lane: runners online of total, busy, queued, longest wait, parked count; each online runner with the job it runs (pull request number and minutes); the first queued jobs; a summary line with hosted minutes and estimated spend and the median leg time of the slowest lane. It has its own freshness rule.

## Reading it honestly
- "Idle" on a session that is waiting for a signal looks the same as "stuck": check the pane before acting.
- Background shells and monitors are not shown by the status bar of an idle turn; show a background-task count if you need them.
- A grayed suggestion in a prompt box is not unsent text.

## Security
The page has **no login**. It binds to the local address and the private-network address only, never to every interface. It shows queue-item titles by default: hide them in the config if the screen can be seen by others. It holds no secrets and the config file is not served.

## Building it
Start from the exporter and the page in `tools/collector/`, with the roster and a sample status file; test the rendering logic without a browser against the sample (group order, column order, the stale rule, "unknown", an empty roster, an unknown column name). Ask for the fields the page needs from the exporter, never invent them in the page.
