#!/usr/bin/env bash
set -euo pipefail

# ═══════════════════════════════════════════════════════
#  Aegis — Safe Upgrade Script
#  Backs up state → loads new image → restarts → verifies
# ═══════════════════════════════════════════════════════

AEGIS_DIR="/opt/aegis"
BACKUP_DIR="$AEGIS_DIR/state/backups"
IMAGE_NAME="aegis:latest"
MAX_BACKUPS=5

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
fail()  { echo -e "  ${RED}[FAIL]${NC} $1"; }
fatal() { echo -e "\n  ${RED}${BOLD}FATAL:${NC} $1\n"; exit 1; }

echo ""
echo -e "${BOLD}═══════════════════════════════════════════════════════${NC}"
echo -e "${BOLD}  Aegis Upgrade${NC}"
echo -e "${BOLD}═══════════════════════════════════════════════════════${NC}"
echo ""

# ── Pre-checks ──

if [ "$(id -u)" -ne 0 ]; then
    fatal "Please run as root:  sudo ./upgrade.sh"
fi

if [ ! -d "$AEGIS_DIR" ]; then
    fatal "Aegis not installed at $AEGIS_DIR\n         Run install.sh first."
fi

cd "$AEGIS_DIR"

# ── Find new image file ──

IMAGE_FILE=""
for candidate in \
    "$AEGIS_DIR/aegis-latest.tar.gz" \
    ~/aegis-latest.tar.gz \
    ./aegis-latest.tar.gz \
    /tmp/aegis-latest.tar.gz; do
    if [ -f "$candidate" ]; then
        IMAGE_FILE="$candidate"
        break
    fi
done

if [ -z "$IMAGE_FILE" ]; then
    fatal "No aegis-latest.tar.gz found.\n         Place the new image file in $AEGIS_DIR/ or ~/"
fi

info "New image: $IMAGE_FILE"

# ═══════════════════════════════════════════════════════
#  STEP 1: Backup
# ═══════════════════════════════════════════════════════

echo ""
echo -e "${BOLD}Step 1: Backup${NC}"
echo ""

mkdir -p "$BACKUP_DIR"
TIMESTAMP=$(date +%Y%m%d-%H%M%S)
BACKUP_NAME="backup-${TIMESTAMP}"

if [ -f "$AEGIS_DIR/state/aegis.db" ]; then
    cp "$AEGIS_DIR/state/aegis.db" "$BACKUP_DIR/${BACKUP_NAME}.db"
    ok "Database backed up: ${BACKUP_NAME}.db"
else
    info "No existing database to backup"
fi

if [ -f "$AEGIS_DIR/config.yaml" ]; then
    cp "$AEGIS_DIR/config.yaml" "$BACKUP_DIR/${BACKUP_NAME}.config.yaml"
    ok "Config backed up"
fi

# Save current image ID for rollback
OLD_IMAGE_ID=$(docker images --format "{{.ID}}" "$IMAGE_NAME" 2>/dev/null || echo "")
if [ -n "$OLD_IMAGE_ID" ]; then
    docker tag "$IMAGE_NAME" "aegis:rollback" 2>/dev/null || true
    ok "Current image tagged as aegis:rollback"
fi

# Prune old backups (keep latest MAX_BACKUPS)
BACKUP_COUNT=$(ls -1 "$BACKUP_DIR"/*.db 2>/dev/null | wc -l || echo "0")
if [ "$BACKUP_COUNT" -gt "$MAX_BACKUPS" ]; then
    ls -1t "$BACKUP_DIR"/*.db | tail -n +$((MAX_BACKUPS + 1)) | xargs rm -f
    ls -1t "$BACKUP_DIR"/*.config.yaml 2>/dev/null | tail -n +$((MAX_BACKUPS + 1)) | xargs rm -f 2>/dev/null
    info "Pruned old backups (keeping $MAX_BACKUPS)"
fi

# ═══════════════════════════════════════════════════════
#  STEP 2: Stop
# ═══════════════════════════════════════════════════════

echo ""
echo -e "${BOLD}Step 2: Stopping current container${NC}"
echo ""

if docker ps -q --filter "name=aegis" | grep -q .; then
    docker compose down
    ok "Container stopped"
else
    info "No running container"
fi

# ═══════════════════════════════════════════════════════
#  STEP 3: Load new image
# ═══════════════════════════════════════════════════════

echo ""
echo -e "${BOLD}Step 3: Loading new image${NC}"
echo ""

if docker load -i "$IMAGE_FILE"; then
    ok "New image loaded"
else
    # Rollback: restore old image
    if docker image inspect "aegis:rollback" &>/dev/null; then
        docker tag "aegis:rollback" "$IMAGE_NAME"
        warn "Image load failed — rolled back to previous version"
    fi
    fatal "Failed to load new image"
fi

# ═══════════════════════════════════════════════════════
#  STEP 4: Restart
# ═══════════════════════════════════════════════════════

echo ""
echo -e "${BOLD}Step 4: Starting new version${NC}"
echo ""

docker compose up -d
ok "Container started"

# ═══════════════════════════════════════════════════════
#  STEP 5: Verify
# ═══════════════════════════════════════════════════════

echo ""
echo -e "${BOLD}Step 5: Verifying${NC}"
echo ""

info "Waiting for startup (up to 45s)..."

HEALTHY=false
for i in $(seq 1 9); do
    sleep 5

    if ! docker ps --filter "name=aegis" --filter "status=running" -q | grep -q .; then
        break
    fi

    if docker logs aegis 2>&1 | grep -q "Aegis is running"; then
        HEALTHY=true
        break
    fi
done

if [ "$HEALTHY" = true ]; then
    ok "Aegis is running on new version"
    echo ""
    echo -e "${BOLD}═══════════════════════════════════════════════════════${NC}"
    echo -e "${GREEN}${BOLD}  Upgrade successful${NC}"
    echo -e "${BOLD}═══════════════════════════════════════════════════════${NC}"
else
    fail "New version failed to start"
    echo ""
    echo -e "  ${DIM}Last logs:${NC}"
    docker logs --tail 15 aegis 2>&1 | while IFS= read -r line; do echo "    $line"; done
    echo ""

    # Auto-rollback
    if docker image inspect "aegis:rollback" &>/dev/null; then
        echo -e "  ${YELLOW}${BOLD}Rolling back to previous version...${NC}"
        docker compose down 2>/dev/null || true
        docker tag "aegis:rollback" "$IMAGE_NAME"
        docker compose up -d
        sleep 10
        if docker logs aegis 2>&1 | grep -q "Aegis is running"; then
            warn "Rolled back successfully — previous version running"
        else
            fatal "Rollback also failed. Manual intervention required."
        fi
    else
        fatal "Upgrade failed. No rollback image available.\n         Restore DB from: $BACKUP_DIR/${BACKUP_NAME}.db"
    fi
fi

# Cleanup rollback tag on success
if [ "$HEALTHY" = true ]; then
    docker rmi "aegis:rollback" 2>/dev/null || true
fi

echo ""
