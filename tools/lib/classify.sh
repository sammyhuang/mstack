#!/bin/bash
# Pane classifier. Source this file. busy TEXT: true when the session's last screen shows a running turn.
# turn_min TEXT: minutes the running turn has taken (from a spinner like "(7h 49m 6s ..."); turn_tok TEXT: tokens shown.
busy() { echo "$1" | tail -14 | grep -v "· done " | grep -qE '[0-9]+ agents? running|esc to interrupt|queued messages|[0-9]+(m|s)( [0-9]+s)? · [↑↓]|Running…|Working…|Agent Running|⠋|⠙|⠹|⠸|⠼|⠴|⠦|⠧|⠇|⠏|[✻✶✳✽✢·] [A-Za-z]+…' ; }
turn_min() { echo "$1" | tail -14 | grep -E '\([0-9]+(h [0-9]+m|m [0-9]+s|s)' | tail -1 | sed -E 's/.*\(([0-9]+h )?([0-9]+m )?([0-9]+s).*/\1 \2/' | awk '{h=0;m=0; for(i=1;i<=NF;i++){ if($i ~ /h$/){sub(/h/,"",$i);h=$i} else if($i ~ /m$/){sub(/m/,"",$i);m=$i} } print h*60+m}' ; }
turn_tok() { echo "$1" | tail -14 | grep -oE '↓ [0-9.]+k? tokens' | tail -1 | sed -E 's/↓ ([0-9.]+)(k?) tokens/\1 \2/' | awk '{v=$1; if($2=="k") v=v*1000; printf "%d", v}'; }
# has_bg TEXT: the status bar shows shells, monitors or background tasks
has_bg() { echo "$1" | tail -6 | grep -qE '[0-9]+ (shells?|bashes|background tasks?|monitors?)'; }
