#!/usr/bin/env bash
#
# check_ports.sh
#
# Pre-flight host-port check for docker-ctl.sh start/restart (and its own
# check-ports action), plus the after-the-fact announcement of where
# every service actually ended up. docker-compose.yml's 11 published
# host ports are common defaults (8080, 8443, 3270, 9080, ...) that
# plenty of other dev tools and other mainframe-simulator containers also
# reach for, so a collision is a routine occurrence, not an edge case --
# without this, `docker compose up` just fails with a raw "address
# already in use" and no guidance on which of the 11 ports it was, or
# what to do about it, and even on a clean start there was previously no
# single place that told you all 11 URLs/ports at once.
#
# Usage: scripts/check_ports.sh [auto|announce]
#   (no arg)  Any conflict is reported and, on a terminal, you're asked
#             whether to resolve it with the suggested free port.
#             Non-interactively (no tty) a conflict exits 1 with guidance
#             instead of guessing.
#   auto      Resolve every conflict with the next free port, no prompts.
#             This is what --auto-port on docker-ctl.sh passes through.
#   announce  Print where every service ended up (no checking, no writing).
#             This is what docker-ctl.sh runs right after start/restart
#             succeeds.
#
# What's actually published is read from `docker compose config
# --format json` -- Compose's own fully-merged view (docker-compose.yml's
# GIBSON_HOST_PORT_* defaults, any .env, AND a docker-compose.override.yml
# if one exists) -- rather than re-implementing that precedence by hand.
# That distinction matters: an override.yml that does `ports: !override`
# (replacing the whole list, not merging into it -- exactly what this
# project's own README recommends, to avoid keeping both the old and new
# entries and still colliding) wins over .env entirely for the ports it
# touches. Asking Compose directly is the only way to be right about that
# instead of quietly checking/"fixing" a port that was never going to be
# published to begin with.
#
# Resolution is written to .env (upserting only the GIBSON_HOST_PORT_*
# keys this script owns, leaving anything else in that file alone) --
# never to docker-compose.override.yml, and never blindly trusted either:
# after writing, this script asks Compose again and tells you plainly if
# an override.yml (or anything else) is pinning a port such that the
# .env write had no effect, rather than claiming success either way.
#
# Pattern mirrors DVCA's start.sh/dvca-common.sh (port_open/port_in_use/
# next_free_port, --auto-port, the same "ask on a tty, refuse-with-
# guidance otherwise" split) -- same problem, same author's already-
# established answer to it, just adapted for one compose service with
# several ports instead of one `docker run` with a handful of flags.
#
# set -u only, deliberately not -e: the interactive `read -r -p` prompts
# below are expected to occasionally hit EOF/bad input, which needs to be
# handled in place rather than aborting the whole script (same reasoning
# as DVCA's start.sh, which is -u only for the same construct).
set -u

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$PROJECT_ROOT" || exit 1

MODE="${1:-check}"

# target_port:env_var:label:scheme -- target is the container-side port,
# stable regardless of how the host side gets resolved (env default,
# .env, or a full override.yml replacement), so it's what this script
# keys everything off. scheme is only for the announce display
# (http/https get a clickable URL, tcp is a bare host:port for a
# 3270/FTP/raw-protocol client). https-if-secure is for the one service
# (the dashboard) whose actual scheme depends on GIBSON_SECURITY_MODE at
# runtime, not on which port it's published on.
PORT_SPECS=(
    "80:GIBSON_HOST_PORT_WELCOME:Welcome site:http"
    "2022:GIBSON_HOST_PORT_USS:USS shell:tcp"
    "2023:GIBSON_HOST_PORT_TSO:TSO / VTAM telnet:tcp"
    "3270:GIBSON_HOST_PORT_TN3270:TN3270 dedicated listener:tcp"
    "2111:GIBSON_HOST_PORT_FTP:FTP:tcp"
    "8023:GIBSON_HOST_PORT_WEBTERM:Browser terminal:http"
    "8080:GIBSON_HOST_PORT_CBSA:CBSA / DVCA REST API:http"
    "8443:GIBSON_HOST_PORT_DASHBOARD:Dashboard:https-if-secure"
    "9080:GIBSON_HOST_PORT_FIBS:FIBS Bank web:http"
    "50000:GIBSON_HOST_PORT_DB2DAS:DB2 DAS:tcp"
    "50001:GIBSON_HOST_PORT_DB2WS:DB2 WebSocket:ws"
)

# Plain TCP connect, good enough for ports that only a proxy answers.
port_open() { (exec 3<>"/dev/tcp/127.0.0.1/$1") 2>/dev/null; }

port_in_use() {
    if command -v lsof >/dev/null 2>&1; then
        lsof -nP -iTCP:"$1" -sTCP:LISTEN >/dev/null 2>&1 && return 0
    fi
    port_open "$1"
}

# Prints the first free port at or above $1, skipping anything in the
# space-separated list $2 (ports already picked earlier in this run).
next_free_port() {
    local p="$1" taken=" ${2:-} "
    while port_in_use "$p" || [[ "$taken" == *" $p "* ]]; do
        p=$((p + 1))
        [ "$p" -gt 65535 ] && return 1
    done
    echo "$p"
}

# Compose's own fully-merged ports list for the gibson service, as
# "target published" pairs, one per line. Empty output (docker/compose
# missing, daemon unreachable, no compose files, whatever) is handled by
# every caller as "nothing to check" -- this script must never be the
# reason `docker-ctl.sh start` refuses to even try, since the real
# `docker compose up` right after will surface its own clear error if
# something's actually wrong with the Docker setup itself.
resolved_ports() {
    docker compose config --format json 2>/dev/null | python3 -c '
import json, sys
try:
    d = json.load(sys.stdin)
except Exception:
    sys.exit(0)
for p in d.get("services", {}).get("gibson", {}).get("ports", []):
    t, pub = p.get("target"), p.get("published")
    if t is not None and pub:
        print(f"{t} {pub}")
' 2>/dev/null
}

# The dashboard only actually serves HTTPS when GIBSON_SECURITY_MODE is
# "secure" -- otherwise (the "vuln" default, and "noracf") it's plain
# HTTP on the same port. Read straight from Compose's resolved
# environment rather than guessing from docker-compose.yml's own
# default, so this still gets it right if that default ever changes or
# gets overridden.
security_mode() {
    docker compose config --format json 2>/dev/null | python3 -c '
import json, sys
try:
    d = json.load(sys.stdin)
except Exception:
    sys.exit(0)
env = d.get("services", {}).get("gibson", {}).get("environment", {})
print(str(env.get("GIBSON_SECURITY_MODE", "vuln")).strip().lower() or "vuln")
' 2>/dev/null
}

declare -A published
while read -r t p; do published["$t"]="$p"; done < <(resolved_ports)

if [ "${#published[@]}" -eq 0 ]; then
    # Can't resolve anything right now -- let `docker compose up` speak for itself.
    exit 0
fi

if [ "$MODE" = "announce" ]; then
    width=0
    for spec in "${PORT_SPECS[@]}"; do
        IFS=: read -r _ _ label _ <<<"$spec"
        [ "${#label}" -gt "$width" ] && width="${#label}"
    done
    [ "$(security_mode)" = "secure" ] && dashboard_scheme="https" || dashboard_scheme="http"
    echo ""
    echo "Gibson is up. Services:"
    for spec in "${PORT_SPECS[@]}"; do
        IFS=: read -r target _ label scheme <<<"$spec"
        port="${published[$target]:-?}"
        case "$scheme" in
            http) where="http://localhost:$port" ;;
            https) where="https://localhost:$port" ;;
            https-if-secure) where="$dashboard_scheme://localhost:$port" ;;
            ws) where="ws://localhost:$port" ;;
            *) where="localhost:$port" ;;
        esac
        printf '  %-*s  %s\n' "$width" "$label" "$where"
    done
    echo ""
    echo "(a port that doesn't match docker-compose.yml's default was"
    echo "either auto-resolved into .env, or set by docker-compose.override.yml)"
    exit 0
fi

AUTO=0
[ "$MODE" = "auto" ] && AUTO=1

conflicts=()
for spec in "${PORT_SPECS[@]}"; do
    target="${spec%%:*}"
    p="${published[$target]:-}"
    [ -n "$p" ] && port_in_use "$p" && conflicts+=("$spec")
done

if [ "${#conflicts[@]}" -eq 0 ]; then
    exit 0
fi

echo "The following Gibson host ports are already in use:" >&2
for spec in "${conflicts[@]}"; do
    IFS=: read -r target _ label _ <<<"$spec"
    echo "  - ${published[$target]} ($label)" >&2
done

if [ "$AUTO" -ne 1 ] && [ ! -t 0 ]; then
    echo "" >&2
    echo "Re-run with --auto-port (docker-ctl.sh) or 'auto' (this script)," >&2
    echo "or set the port yourself, e.g. GIBSON_HOST_PORT_DASHBOARD=8445 ./docker-ctl.sh start" >&2
    echo "(if docker-compose.override.yml sets it, edit that file instead -- it wins over .env)" >&2
    exit 1
fi

# Seed the exclusion set with every Gibson service's own currently
# published port, not just the conflicting ones -- otherwise a
# reassignment can land on another Gibson service's own (unconflicted)
# port instead of something actually free.
picked=""
for spec in "${PORT_SPECS[@]}"; do
    target="${spec%%:*}"
    picked="$picked ${published[$target]:-}"
done

declare -A fix
for spec in "${conflicts[@]}"; do
    IFS=: read -r target var label _ <<<"$spec"
    p="${published[$target]}"
    new="$(next_free_port "$((p + 1))" "$picked")" || {
        echo "No free port found above $p for $label." >&2
        exit 1
    }
    if [ "$AUTO" -eq 1 ]; then
        echo "[*] $label: $p is in use, using $new instead" >&2
    else
        read -r -p "  $label is on $p, already in use. Use $new instead? [Y/n] " reply
        case "$reply" in
            [nN]*)
                echo "    Leaving $var unset -- docker compose up will likely fail on $p." >&2
                continue
                ;;
        esac
    fi
    fix["$var"]="$new"
    picked="$picked $new"
done

[ "${#fix[@]}" -eq 0 ] && exit 0

touch .env
for var in "${!fix[@]}"; do
    val="${fix[$var]}"
    if grep -qE "^$var=" .env 2>/dev/null; then
        tmp="$(mktemp)"
        awk -v k="$var" -v v="$val" -F= 'BEGIN{OFS="="} $1==k{$0=k"="v} {print}' .env >"$tmp" && mv "$tmp" .env
    else
        echo "$var=$val" >>.env
    fi
done

# Confirm the write actually took -- an override.yml (or anything else)
# can pin a port such that .env has no effect, and that's worth saying
# plainly instead of claiming success either way.
declare -A reresolved
while read -r t p; do reresolved["$t"]="$p"; done < <(resolved_ports)
ineffective=0
for spec in "${conflicts[@]}"; do
    IFS=: read -r target var label _ <<<"$spec"
    [ -n "${fix[$var]:-}" ] || continue
    if [ "${reresolved[$target]:-}" != "${fix[$var]}" ]; then
        echo "[!] Set $var=${fix[$var]} in .env, but Compose still resolves $label to ${reresolved[$target]:-unknown}." >&2
        echo "    Something else (docker-compose.override.yml?) is pinning that port -- edit it directly." >&2
        ineffective=1
    fi
done

[ "$ineffective" -eq 1 ] && exit 1
echo "Updated .env with the port(s) above." >&2
