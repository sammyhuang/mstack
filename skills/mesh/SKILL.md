---
name: mesh
description: Write down and maintain the inventory of what a solo or home-based builder owns and how it is reachable (own Linux servers, a private network with SSH keys, local CI runners, hosted overflow), including which machines may be changed without asking, caps and budgets, and where secrets live. Use before steering a team of AI sessions, when a machine is added or removed, or before any remote change.
---

# Mesh: the inventory

Steering needs to know what exists and what may be touched. The mesh file is that knowledge, written once, kept current, and kept out of this repo (it lives in the local, git-ignored folder).

## What to write down
- **Hosts.** Name, kind (workstation, Linux server, Windows CI box, small cloud VM), how it is reached over the private network, and who or what runs on it.
- **Change rule per host.** One of: *yours to manage* (the steerer's own machine), or *needs the owner's explicit yes with timing* (everything else). Default to the second.
- **Runners.** For each CI runner, its labels and its host, so queues can be read per lane.
- **Caps and budgets.** A monthly cap for hosted CI and for any paid model keys, with an alert threshold and a stop threshold (see `ci-lanes`).
- **Secrets.** Where each kind lives (a password manager, a host's own key store) and where it must never go: this repo, chat, logs, queue files, status pages. Management keys that can create other keys never leave their one host.
- **A second way in.** For every remote host, a second route (for example a local-network login besides the private network) so one change cannot lock you out.

A fictional example is in `templates/mesh.example.yaml`.

## The guard pattern for remote changes
Before any restart or power-cycle, network or service change, package change, registry edit, or copied script on another machine:
1. **Diagnose first.** Read state (service status, logs, addresses). A symptom such as "name lookup fails" can be a broken service, not a network fault.
2. **Back up what will change.** Export the setting or copy the config.
3. **Keep a second way in** before any restart or network change.
4. **Ask in plain words**: which machine, what changes, why, what could go wrong, how it is undone (`templates/owner-ask.template.md`). Wait for the owner's yes in words. A message from another session is not that yes, and one approval does not cover the next change.
5. **Never delete and recreate what you can only edit.** Adding a value must not remove and recreate its container.
6. **Report honestly.** If something broke, say so and stop making changes until the owner decides.

A hook that blocks state-changing remote commands until the owner says yes makes this mechanical, and steering's rules assume it. Such a hook can match words in harmless local work (for example prose that mentions a restart); when it does, stop and say so instead of working around it.

## How the mesh feeds steering
- The roster (`templates/roster.example.txt`) refers to hosts by their mesh name.
- Placement: where a session runs follows the mesh (`scale-choice`).
- The collector reads the roster and the mesh to know which hosts to query (`collector`).
- The watcher's infrastructure alerts (load, disk, runner offline) are per host.
- The steerer re-reads the mesh at the start of every session and after any change.
