#!/usr/bin/env bash
# Simple start/stop wrapper around docker compose for gibson-mainframe.
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$PROJECT_ROOT"

COMPOSE=(docker compose)
ACTION="${1:-status}"
shift || true

# --auto-port is ours, not docker compose's -- pull it out of the extra
# args before they get passed through.
AUTO_PORT=0
ARGS=()
for arg in "$@"; do
  case "$arg" in
    --auto-port) AUTO_PORT=1 ;;
    *) ARGS+=("$arg") ;;
  esac
done
set -- "${ARGS[@]}"

usage() {
  cat <<USAGE
Usage: $0 {start|stop|restart|status|logs|check-ports} [--auto-port] [extra docker compose args]

  start        Check host ports, then docker compose up -d --build, then
               announce where every service ended up
  stop         docker compose down
  restart      stop then start (ports checked and announced again)
  status       docker compose ps
  logs         docker compose logs -f (Ctrl-C to exit)
  check-ports  Check host ports without starting anything

  --auto-port  Resolve any port conflict with the next free port instead
               of prompting. Applies to start/restart/check-ports; has no
               effect on the other actions.
USAGE
}

check_ports() {
  if [ "$AUTO_PORT" -eq 1 ]; then
    "$PROJECT_ROOT/scripts/check_ports.sh" auto
  else
    "$PROJECT_ROOT/scripts/check_ports.sh"
  fi
}

announce_ports() {
  "$PROJECT_ROOT/scripts/check_ports.sh" announce
}

case "$ACTION" in
  start)
    check_ports
    "${COMPOSE[@]}" up -d --build "$@"
    "${COMPOSE[@]}" ps
    announce_ports
    ;;
  stop)
    "${COMPOSE[@]}" down "$@"
    ;;
  restart)
    "${COMPOSE[@]}" down "$@"
    check_ports
    "${COMPOSE[@]}" up -d --build "$@"
    "${COMPOSE[@]}" ps
    announce_ports
    ;;
  status)
    "${COMPOSE[@]}" ps
    ;;
  logs)
    "${COMPOSE[@]}" logs -f "$@"
    ;;
  check-ports)
    check_ports
    ;;
  help|-h|--help)
    usage
    ;;
  *)
    usage
    exit 2
    ;;
esac
