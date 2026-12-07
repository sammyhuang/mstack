#!/bin/bash
# One line per lane problem; prints nothing when all is well. Read-only. Needs gh and jq.
# Usage: lane-events.sh OWNER/REPO   (env: WAIT_AMBER=20 LOAD_WARN=14 SPEND_ALERT=80 SPEND_STOP=120 SPEND_FILE=<file>; default $MS_STATE_DIR/hosted-spend.cache, the private per-user state directory, never a fixed /tmp name)
D=$(dirname "$0"); . "$D/../lib/common.sh"; [ -n "${MS_STATE_DIR:-}" ] || ms_load_config >/dev/null 2>&1
[ -n "${SPEND_FILE:-}" ] || SPEND_FILE="${MS_SPEND_CACHE:-${MS_STATE_DIR:?lane-events: MS_STATE_DIR is not set (copy config.example.sh to config.sh)}/hosted-spend.cache}"
R=${1:?repo}; WA=${WAIT_AMBER:-20}; LW=${LOAD_WARN:-14}; SA=${SPEND_ALERT:-80}; SS=${SPEND_STOP:-120}
now=$(date +%s)
runners=$(gh api "repos/$R/actions/runners?per_page=100" --paginate --jq '.runners[]|[.name,.status,(.busy|tostring),([.labels[].name|ascii_downcase]|join(","))]|@tsv' 2>/dev/null) || { echo "LANE: GitHub runner list unreadable"; exit 0; }
lane() { case ",$1," in *,windows,*) echo windows;; *,macos,*) echo macos;; *,arm64,*) echo linux-arm;; *,linux,*) echo linux-x64;; *) echo other;; esac; }
queued=$(gh api "repos/$R/actions/runs?status=queued&per_page=30" --jq '.workflow_runs[].id' 2>/dev/null)
# a lane is a problem only when it has runners registered and none online (offline extras are normal when VMs are scaled down)
echo "$runners" | while IFS=$'\t' read -r n st b lb; do echo "$(lane "$lb") $st"; done | awk '{t[$1]++; if($2=="online")o[$1]++} END{for(l in t) if(!o[l]) printf "LANE: %s has %d runner(s) registered and none online\n", l, t[l]}'
for id in $queued; do
  gh api "repos/$R/actions/runs/$id/jobs?per_page=100" --jq '.jobs[]|select(.status=="queued")|[(.labels|map(ascii_downcase)|join(",")),.created_at]|@tsv' 2>/dev/null | while IFS=$'\t' read -r lb ca; do
    case "$lb" in *self-hosted*) ;; *) continue;; esac
    l=$(lane "$lb"); w=$(( (now - $(date -j -u -f %Y-%m-%dT%H:%M:%SZ "$ca" +%s 2>/dev/null || date -u -d "$ca" +%s)) / 60 ))
    echo "Q $l $w"; done
done | awk -v wa=$WA '{n[$2]++; if($3>m[$2])m[$2]=$3} END{for(l in n) if(m[l]>=wa) printf "LANE: %s has %d queued, longest wait %d min\n", l, n[l], m[l]}'
up=$(uptime | sed 's/.*averages*: //' | awk -F'[ ,]+' '{print $1}'); awk -v u="$up" -v w=$LW 'BEGIN{if(u+0>w) printf "LANE: this host load %.1f over %d\n",u,w}'
sp=$(grep -o 'est \$[0-9.]*' "$SPEND_FILE" 2>/dev/null | tr -d 'est $'); [ -n "$sp" ] && awk -v s="$sp" -v a=$SA -v t=$SS 'BEGIN{if(s>=t)print "LANE: hosted spend $" s " at/over STOP " t; else if(s>=a)print "LANE: hosted spend $" s " over alert " a}'
exit 0
