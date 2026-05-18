#!/usr/bin/env bash
set -uo pipefail

# ═══════════════════════════════════════════════════════
#  Aegis Doctor — Host-Level Diagnostics
#  Checks everything from outside the container
# ═══════════════════════════════════════════════════════

AEGIS_DIR="/opt/aegis"

GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
BOLD='\033[1m'
DIM='\033[2m'
NC='\033[0m'

PASSED=0
FAILED=0
WARNED=0

ok()   { echo -e "  ${GREEN}[✓]${NC} $1"; ((PASSED++)); }
fail() { echo -e "  ${RED}[✗]${NC} $1"; ((FAILED++)); }
warn() { echo -e "  ${YELLOW}[!]${NC} $1"; ((WARNED++)); }
hint() { echo -e "      ${DIM}→ $1${NC}"; }

echo ""
echo -e "${BOLD}Aegis Doctor${NC}"
echo -e "${DIM}Host-level system diagnostics${NC}"
echo ""

# ── 1. Docker ──

if command -v docker &>/dev/null; then
    ok "Docker installed"
else
    fail "Docker not installed"
    hint "Run: curl -fsSL https://get.docker.com | sh"
fi

if docker info &>/dev/null 2>&1; then
    ok "Docker daemon running"
else
    fail "Docker daemon not running"
    hint "Run: systemctl start docker"
fi

# ── 2. Container ──

if docker ps --filter "name=aegis" --filter "status=running" -q 2>/dev/null | grep -q .; then
    ok "Container running"

    # Uptime
    STARTED=$(docker inspect --format='{{.State.StartedAt}}' aegis 2>/dev/null || echo "")
    if [ -n "$STARTED" ]; then
        echo -e "      ${DIM}Started: ${STARTED}${NC}"
    fi
else
    fail "Container NOT running"
    if docker ps -a --filter "name=aegis" -q 2>/dev/null | grep -q .; then
        EXIT_CODE=$(docker inspect --format='{{.State.ExitCode}}' aegis 2>/dev/null || echo "?")
        hint "Container exited with code $EXIT_CODE"
        hint "Check: docker logs --tail 30 aegis"
    else
        hint "Run: cd $AEGIS_DIR && docker compose up -d"
    fi
fi

# ── 3. Health check ──

HEALTH=$(docker inspect --format='{{.State.Health.Status}}' aegis 2>/dev/null || echo "none")
case "$HEALTH" in
    healthy)  ok "Healthcheck: healthy" ;;
    unhealthy)
        fail "Healthcheck: unhealthy"
        hint "Aegis may be stuck — try: docker compose restart"
        ;;
    starting) warn "Healthcheck: starting (container still booting)" ;;
    *)        warn "Healthcheck: not available" ;;
esac

# ── 4. Files ──

if [ -f "$AEGIS_DIR/.env" ]; then
    if grep -q "^BINANCE_API_KEY=.\+" "$AEGIS_DIR/.env" 2>/dev/null; then
        ok "API credentials configured"
    else
        fail "API key empty in .env"
        hint "Edit: nano $AEGIS_DIR/.env"
    fi
else
    fail ".env file missing"
    hint "Run install.sh or create $AEGIS_DIR/.env"
fi

if [ -f "$AEGIS_DIR/config.yaml" ]; then
    MODE=$(grep -o 'mode: *"[^"]*"' "$AEGIS_DIR/config.yaml" 2>/dev/null | head -1 | cut -d'"' -f2)
    ok "Config: mode=${MODE:-unknown}"
else
    fail "config.yaml missing"
fi

# ── 5. State DB ──

if [ -f "$AEGIS_DIR/state/aegis.db" ]; then
    DB_SIZE=$(du -sh "$AEGIS_DIR/state/aegis.db" 2>/dev/null | cut -f1)
    ok "State DB exists ($DB_SIZE)"
else
    warn "No state DB yet (will be created on first run)"
fi

# ── 6. Disk space ──

DISK_AVAIL=$(df -h "$AEGIS_DIR" 2>/dev/null | tail -1 | awk '{print $4}')
if [ -n "$DISK_AVAIL" ]; then
    DISK_PCT=$(df "$AEGIS_DIR" 2>/dev/null | tail -1 | awk '{print $5}' | tr -d '%')
    if [ "${DISK_PCT:-0}" -gt 90 ]; then
        fail "Disk usage: ${DISK_PCT}% (critical)"
        hint "Free space or move logs"
    elif [ "${DISK_PCT:-0}" -gt 80 ]; then
        warn "Disk usage: ${DISK_PCT}% (available: $DISK_AVAIL)"
    else
        ok "Disk space: ${DISK_AVAIL} available"
    fi
fi

# ── 7. Time sync ──

if command -v timedatectl &>/dev/null; then
    NTP_SYNC=$(timedatectl show --property=NTPSynchronized --value 2>/dev/null || echo "")
    if [ "$NTP_SYNC" = "yes" ]; then
        ok "System time: NTP synchronized"
    else
        warn "NTP not synchronized — may cause -1021 errors"
        hint "Run: timedatectl set-ntp true"
    fi
else
    warn "Cannot verify NTP (timedatectl not available)"
fi

# ── 8. Memory ──

if command -v free &>/dev/null; then
    MEM_AVAIL=$(free -m | awk '/^Mem:/ {print $7}')
    if [ "${MEM_AVAIL:-0}" -lt 256 ]; then
        warn "Available memory: ${MEM_AVAIL}MB (low)"
    else
        ok "Available memory: ${MEM_AVAIL}MB"
    fi
fi

# ── 9. Recent logs check ──

if docker ps --filter "name=aegis" --filter "status=running" -q 2>/dev/null | grep -q .; then
    LAST_LOG=$(docker logs --tail 1 aegis 2>&1 | head -1)
    if echo "$LAST_LOG" | grep -q '"ts"'; then
        # Extract timestamp and check freshness
        LOG_TS=$(echo "$LAST_LOG" | grep -o '"ts":"[^"]*"' | cut -d'"' -f4 | head -1)
        if [ -n "$LOG_TS" ]; then
            ok "Last log: $LOG_TS"
        fi
    fi

    # Check for errors in recent logs
    ERROR_COUNT=$(docker logs --tail 100 aegis 2>&1 | grep -c '"level":"ERROR"' || true)
    CRITICAL_COUNT=$(docker logs --tail 100 aegis 2>&1 | grep -c '"level":"CRITICAL"' || true)

    if [ "${CRITICAL_COUNT:-0}" -gt 0 ]; then
        warn "Recent CRITICAL events: $CRITICAL_COUNT (check incident reports)"
    fi
    if [ "${ERROR_COUNT:-0}" -gt 5 ]; then
        warn "Recent ERROR events: $ERROR_COUNT"
    fi
fi

# ── 10. Network (Binance reachability) ──

if command -v curl &>/dev/null; then
    if curl -sf --max-time 5 "https://fapi.binance.com/fapi/v1/ping" >/dev/null 2>&1; then
        ok "Binance API reachable"
    elif curl -sf --max-time 5 "https://testnet.binancefuture.com/fapi/v1/ping" >/dev/null 2>&1; then
        ok "Binance Testnet reachable"
    else
        fail "Cannot reach Binance API"
        hint "Check firewall / network / DNS"
    fi
fi

# ═══════════════════════════════════════════════════════
#  SUMMARY
# ═══════════════════════════════════════════════════════

echo ""
echo -e "────────────────────────────────────────"
TOTAL=$((PASSED + FAILED + WARNED))
echo -en "  Checks: $TOTAL total — "
echo -en "${GREEN}${PASSED} passed${NC}"
[ "$WARNED" -gt 0 ] && echo -en ", ${YELLOW}${WARNED} warnings${NC}"
[ "$FAILED" -gt 0 ] && echo -en ", ${RED}${FAILED} failed${NC}"
echo ""
echo ""

if [ "$FAILED" -eq 0 ] && [ "$WARNED" -eq 0 ]; then
    echo -e "  ${GREEN}${BOLD}STATUS: HEALTHY${NC}"
elif [ "$FAILED" -eq 0 ]; then
    echo -e "  ${YELLOW}${BOLD}STATUS: DEGRADED${NC}"
else
    echo -e "  ${RED}${BOLD}STATUS: UNHEALTHY${NC}"
fi
echo ""
