#!/usr/bin/env bash
set -euo pipefail

# ═══════════════════════════════════════════════════════
#  Aegis — Uninstall Script
# ═══════════════════════════════════════════════════════

AEGIS_DIR="/opt/aegis"

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
BOLD='\033[1m'
DIM='\033[2m'
NC='\033[0m'

info()  { echo -e "  ${CYAN}[*]${NC} $1"; }
ok()    { echo -e "  ${GREEN}[OK]${NC}  $1"; }
warn()  { echo -e "  ${YELLOW}[!]${NC}  $1"; }
fatal() { echo -e "\n  ${RED}${BOLD}FATAL:${NC} $1\n"; exit 1; }

echo ""
echo -e "${BOLD}═══════════════════════════════════════════════════════${NC}"
echo -e "${BOLD}  Aegis Uninstall${NC}"
echo -e "${BOLD}═══════════════════════════════════════════════════════${NC}"
echo ""

if [ "$(id -u)" -ne 0 ]; then
    fatal "Please run as root:  sudo ./uninstall.sh"
fi

if [ ! -d "$AEGIS_DIR" ]; then
    info "Aegis not found at $AEGIS_DIR — nothing to remove."
    exit 0
fi

# ── Show what exists ──

echo -e "  ${BOLD}Current installation:${NC}"
echo ""

if [ -f "$AEGIS_DIR/state/aegis.db" ]; then
    DB_SIZE=$(du -sh "$AEGIS_DIR/state/aegis.db" 2>/dev/null | cut -f1)
    echo -e "    State DB:   $AEGIS_DIR/state/aegis.db ($DB_SIZE)"
else
    echo -e "    State DB:   (none)"
fi

if [ -d "$AEGIS_DIR/logs" ]; then
    LOG_SIZE=$(du -sh "$AEGIS_DIR/logs" 2>/dev/null | cut -f1)
    echo -e "    Logs:       $AEGIS_DIR/logs/ ($LOG_SIZE)"
fi

echo -e "    Config:     $AEGIS_DIR/config.yaml"
echo ""

# ── Ask mode ──

echo -e "  ${BOLD}Choose uninstall mode:${NC}"
echo ""
echo -e "    ${BOLD}1)${NC} Stop container only (keep all data)"
echo -e "    ${BOLD}2)${NC} Remove container + image (keep data)"
echo -e "    ${BOLD}3)${NC} Full wipe (remove everything)"
echo ""
echo -en "  ${BOLD}Choose (1/2/3) [1]:${NC} "
read -r choice
choice="${choice:-1}"

case "$choice" in
    1)
        echo ""
        cd "$AEGIS_DIR"
        if docker ps -q --filter "name=aegis" | grep -q .; then
            docker compose down
            ok "Container stopped"
        else
            info "No running container"
        fi
        echo ""
        echo -e "  ${DIM}Data preserved at $AEGIS_DIR${NC}"
        echo -e "  ${DIM}Restart with: cd $AEGIS_DIR && docker compose up -d${NC}"
        ;;

    2)
        echo ""
        cd "$AEGIS_DIR"
        if docker ps -q --filter "name=aegis" | grep -q .; then
            docker compose down
            ok "Container stopped"
        fi
        docker rmi aegis:latest 2>/dev/null && ok "Image removed" || info "No image to remove"
        docker rmi aegis:rollback 2>/dev/null || true
        echo ""
        echo -e "  ${DIM}Data preserved at $AEGIS_DIR${NC}"
        echo -e "  ${DIM}To reinstall, run install.sh again.${NC}"
        ;;

    3)
        echo ""
        echo -e "  ${RED}${BOLD}WARNING: This will permanently delete:${NC}"
        echo -e "    - All trading state (circuit breakers, positions)"
        echo -e "    - All logs and incident reports"
        echo -e "    - Configuration files"
        echo ""
        echo -en "  ${BOLD}Type 'DELETE' to confirm:${NC} "
        read -r confirm

        if [ "$confirm" != "DELETE" ]; then
            info "Cancelled — nothing removed."
            exit 0
        fi

        echo ""
        cd /tmp
        if docker ps -q --filter "name=aegis" | grep -q .; then
            docker compose -f "$AEGIS_DIR/docker-compose.yml" down 2>/dev/null || true
            ok "Container stopped"
        fi
        docker rmi aegis:latest 2>/dev/null && ok "Image removed" || true
        docker rmi aegis:rollback 2>/dev/null || true
        rm -rf "$AEGIS_DIR"
        ok "All data removed from $AEGIS_DIR"
        echo ""
        echo -e "  ${DIM}Aegis has been completely removed.${NC}"
        ;;

    *)
        info "Invalid choice — no action taken."
        exit 0
        ;;
esac

echo ""
