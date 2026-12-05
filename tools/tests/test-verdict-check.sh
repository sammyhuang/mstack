#!/bin/bash
# The merge gate's verdict rule. Each case runs in its OWN done directory.
. "$(dirname "$0")/lib.sh"
H=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa; O=bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb
export VC_NO_REMOTE=1
t() { exp=$1; name=$2; sha=$3; d=$T_TMP/vc/$name; mkdir -p "$d"; cat > "$d/main.md"; [ -n "$EXTRA" ] && printf '%b' "$EXTRA" > "$d/extra.md"
  VC_DIRS=$d "$T_ROOT/gate/verdict-check.sh" "$sha" >/dev/null 2>&1; r=$?; EXTRA=""
  if [ "$exp" = ok ]; then rc "$name" 0 "$r"; else [ "$r" -ne 0 ] && pass || fail "$name: expected refusal"; fi; }
t ok good $H <<< "$(printf 'Requester: x\nSecurity: no\n\nreviewer-1 review (%s): READY\n\nfine\n' $H)"
t ok good-other-reviewer $H <<< "$(printf 'reviewer-2 review (%s): READY\n' $H)"
t no template $H <<< "$(printf 'Rules: Verdict first line: `reviewer-1 review (%s): READY|BLOCKING`\n' $H)"
t no blocking-with-ready-word $H <<< "$(printf 'reviewer-1 review (%s): BLOCKING\n\nThe tests are already ready for the next round.\n' $H)"
t no other-head $H <<< "$(printf 'reviewer-1 review (%s): READY\n' $O)"
t no both-in-one-file $H <<< "$(printf 'reviewer-1 review (%s): READY\nreviewer-1 review (%s): BLOCKING\n' $H $H)"
t no notready $H <<< "$(printf 'reviewer-1 review (%s): NOT READY\n' $H)"
t no prose $H <<< "$(printf 'Review says READY at %s\n' ${H:0:8})"
t no short-sha ${H:0:8} <<< "$(printf 'reviewer-1 review (%s): READY\n' $H)"
t no empty $H <<< "$(printf 'nothing\n')"
EXTRA="reviewer-1 review ($H): BLOCKING\n"; t no ready-here-blocking-in-another-file $H <<< "$(printf 'reviewer-1 review (%s): READY\n' $H)"
EXTRA="reviewer-1 review ($H): READY\n"; t ok two-ready-files $H <<< "$(printf 'reviewer-2 review (%s): READY\n' $H)"
finish verdict-check
