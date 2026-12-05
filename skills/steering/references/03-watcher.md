# 3. The watcher

A loop that prints one block of events at a time into the steerer's session. It is the steerer's eyes; the steerer reads it, acts, and answers in one or two lines.

## What it reports
New pull request; a verdict ready at the exact head but no gate armed; a failed check; a red tip; a session idle with a queue (usually feeder lag), a long turn, no progress, an empty queue; infrastructure (machine load, runners offline, disk); spend over a cap; review requests waiting too long; a flake fixed by one automatic rerun; the fleet state every half hour.

## How it runs
- Streamed through a monitor that expires about every 30 minutes: when the expiry notice comes, kill the old one (and its feeder), clear its lock, and start it again. Never run it with a bare background `&`; gates started detached survive restarts.
- A heartbeat file proves it is alive; more than 5 minutes old means hung. A slow step (a long query) must never run inline in the loop; refresh caches in a detached job.
- It has its own tests; run them every cycle. All must print zero failures.
- A periodic backstop (about every 40 minutes) repeats the health checks even if events stop.

## What to do with an event
| Event | Action |
|---|---|
| New PR | Read its verdict when it appears; if READY, read the findings (chapter 4) |
| READY, no gate | Read findings; arm the gate or hold it and order the fix |
| Check failed | Read the log; classify (flake in the registry, infrastructure, real); never rerun to green |
| Idle with a queue | Normal for a few minutes (feeder lag); act only past 12 minutes |
| Empty queue | Refill with real work; none left is fine |
| Long turn / no progress | Read the pane; ask only if it is truly stuck |
| Machine load or disk | Look at the top processes; act on the cause, not the symptom |
| Session needs an answer | Decide it; send the answer as an order; log it |

## Noise to recognize
- A verdict file revised a few seconds after the first read: wait for it to settle (about 20 seconds old) before arming.
- A parked CI leg (the queue governor cancels waiting legs by design) shows up as a red merge-gate check: not a failure.
- "Unsent text" from a grayed suggestion.
- A pane that cannot be read for one cycle.

## Verify, never assume
Read the pane before calling a session busy or stuck. Read the log before calling a failure a flake. Read the findings before calling a review clean.
