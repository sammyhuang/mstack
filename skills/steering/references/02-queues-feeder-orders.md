# 2. Queues, the feeder, and orders

## Queues
One text file per session; one item per line; the first line is next. Each item is self-contained: a verb first, what to do, where to post the result, what "done" is, and a time cap for anything long. Items never say "wait for the owner": if it needs the owner, the steerer asks.

Keep a **durable copy** of any important order at the top of the queue: a pasted order that arrives in the middle of a long tool call can be treated as noise.

## The feeder
A small loop that watches each session and, when one has been idle long enough, takes the first queue line, wraps it in the standing rules and sends it.
- Idle threshold about 3 minutes (4 if the session has background tasks), and at least 4 minutes between two dispatches to the same session.
- After a dispatch the line is removed from the queue.
- A stale lock must expire (90 seconds), or a restart of the watcher can freeze the feeder forever.
- Alerts: queue empty while idle (refill), queue not changing for 12 minutes (feeder stalled).

## Refilling
Refill at one item or fewer. Prefer one long item to many short ones for builders. When the project is winding down, stop inventing filler: an empty queue on purpose is correct, and "queue empty" alerts are then noise.

## Orders (direct messages)
- **Same host** as the steerer: paste into the terminal multiplexer pane, press Enter, then read the pane to confirm it arrived.
- **Another host**: use the remote helper (ssh), and only for sessions on that host. A helper aimed at the wrong host reports success and does nothing: always confirm arrival.
- If a session is mid-tool-call, interrupt first, or rely on the durable copy in its queue.
- An order says who it is from, what to do, why, what "done" looks like, and what not to touch.
- A decision that changes scope or code is told to every affected session in the same turn, and written to the memory so it is not asked twice.
- Never message a session the owner has paused.

## Reading a session's state
Read its pane. "Working" shows a spinner or a running agent; "idle" shows an empty prompt. Quirks:
- A grayed suggestion in the prompt box looks like unsent text; it is not, and pressing Enter on it is the only danger.
- A rating prompt blocks nothing but looks idle.
- Background shells and monitors make a session "busy" in the status bar while its turn is idle: the feeder waits a little longer for those.
