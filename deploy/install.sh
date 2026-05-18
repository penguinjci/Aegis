#!/usr/bin/env bash
set -euo pipefail

# ═══════════════════════════════════════════════════════
#  Aegis — One-Command Installer
#  Trading Defense System for Binance Futures
# ═══════════════════════════════════════════════════════
#
#  Usage:
#    ./install.sh                 # interactive mode
#    ./install.sh --non-interactive  # skip prompts (env vars must be set)
#

AEGIS_DIR="/opt/aegis"
IMAGE_NAME="aegis:latest"
COMPOSE_MIN_VERSION="2"
NON_INTERACTIVE=false

# ── Colors ──
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
BOLD='\033[1m'
DIM='\033[2m'
NC='\033[0m'

# ── Helpers ──

info()  { echo -e "  ${CYAN}[*]${NC} $1"; }
ok()    { echo -e "  ${GREEN}[OK]${NC}  $1"; }
warn()  { echo -e "  ${YELLOW}[!]${NC}  $1"; }
fail()  { echo -e "  ${RED}[FAIL]${NC} $1"; }
fatal() { echo -e "\n  ${RED}${BOLD}FATAL:${NC} $1\n"; exit 1; }

prompt_value() {
    local prompt_text="$1"
    local var_name="$2"
    local default_val="${3:-}"
    local is_secret="${4:-false}"

    if [ "$NON_INTERACTIVE" = true ]; then
        eval "echo \${$var_name:-}"
        return
    fi

    local display_default=""
    if [ -n "$default_val" ]; then
        display_default=" [${default_val}]"
    fi

    if [ "$is_secret" = true ]; then
        echo -en "  ${BOLD}${prompt_text}${display_default}:${NC} " >&2
        read -rs value
        echo "" >&2
    else
        echo -en "  ${BOLD}${prompt_text}${display_default}:${NC} " >&2
        read -r value
    fi

    if [ -z "$value" ] && [ -n "$default_val" ]; then
        value="$default_val"
    fi

    echo "$value"
}

prompt_yesno() {
    local prompt_text="$1"
    local default_val="${2:-y}"

    if [ "$NON_INTERACTIVE" = true ]; then
        echo "$default_val"
        return
    fi

    echo -en "  ${BOLD}${prompt_text} [${default_val}]:${NC} " >&2
    read -r answer
    answer="${answer:-$default_val}"
    echo "$answer"
}

# ── Parse args ──
for arg in "$@"; do
    case $arg in
        --non-interactive) NON_INTERACTIVE=true ;;
    esac
done

# ═══════════════════════════════════════════════════════
#  BANNER
# ═══════════════════════════════════════════════════════

echo ""
echo -e "${BOLD}═══════════════════════════════════════════════════════${NC}"
echo -e "${BOLD}  Aegis Installer${NC}"
echo -e "${DIM}  Trading Defense System for Binance Futures${NC}"
echo -e "${BOLD}═══════════════════════════════════════════════════════${NC}"
echo ""

# ═══════════════════════════════════════════════════════
#  STEP 1: Environment checks
# ═══════════════════════════════════════════════════════

echo -e "${BOLD}Step 1: Checking environment${NC}"
echo ""

# OS check
if [[ "$OSTYPE" == "linux-gnu"* ]]; then
    if [ -f /etc/os-release ]; then
        . /etc/os-release
        ok "OS: $PRETTY_NAME"
    else
        ok "OS: Linux"
    fi
elif [[ "$OSTYPE" == "darwin"* ]]; then
    fatal "This installer is for Linux servers only.\n         Build the image on Mac, then scp to your server.\n         See: Aegis 云端部署安装手册.md"
else
    warn "Untested OS: $OSTYPE — proceeding anyway"
fi

# Root check
if [ "$(id -u)" -ne 0 ]; then
    fatal "Please run as root:  sudo ./install.sh"
fi

# ═══════════════════════════════════════════════════════
#  STEP 2: Docker
# ═══════════════════════════════════════════════════════

echo ""
echo -e "${BOLD}Step 2: Docker${NC}"
echo ""

if command -v docker &>/dev/null; then
    ok "Docker installed: $(docker --version | head -1)"
else
    info "Docker not found — installing..."
    if curl -fsSL https://get.docker.com | sh; then
        systemctl enable docker
        systemctl start docker
        ok "Docker installed"
    else
        fatal "Docker installation failed.\n         Install manually: https://docs.docker.com/engine/install/"
    fi
fi

# Docker Compose
if docker compose version &>/dev/null; then
    ok "Docker Compose: $(docker compose version --short)"
else
    fatal "Docker Compose plugin not found.\n         Install: apt-get install docker-compose-plugin"
fi

# Docker running
if docker info &>/dev/null; then
    ok "Docker daemon running"
else
    info "Starting Docker daemon..."
    systemctl start docker
    sleep 2
    if docker info &>/dev/null; then
        ok "Docker daemon started"
    else
        fatal "Cannot start Docker daemon"
    fi
fi

# ═══════════════════════════════════════════════════════
#  STEP 3: Docker image
# ═══════════════════════════════════════════════════════

echo ""
echo -e "${BOLD}Step 3: Loading Aegis image${NC}"
echo ""

if docker image inspect "$IMAGE_NAME" &>/dev/null; then
    ok "Image '$IMAGE_NAME' already loaded"
else
    # Search for tar.gz in common locations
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
        fatal "Image file not found.\n         Place aegis-latest.tar.gz in one of:\n           $AEGIS_DIR/\n           ~/\n           current directory\n           /tmp/"
    fi

    info "Loading image from $IMAGE_FILE..."
    if docker load -i "$IMAGE_FILE"; then
        ok "Image loaded"
    else
        fatal "Failed to load Docker image from $IMAGE_FILE"
    fi
fi

# ═══════════════════════════════════════════════════════
#  STEP 4: Create directory structure
# ═══════════════════════════════════════════════════════

echo ""
echo -e "${BOLD}Step 4: Creating directories${NC}"
echo ""

mkdir -p "$AEGIS_DIR"/{state,logs/incidents,config}

# Container runs as UID 1000 (aegis user) — host dirs must be writable
AEGIS_UID=$(docker run --rm "$IMAGE_NAME" id -u aegis 2>/dev/null || echo "1000")
chown -R "${AEGIS_UID}:${AEGIS_UID}" "$AEGIS_DIR/state" "$AEGIS_DIR/logs"

ok "Directory: $AEGIS_DIR"
ok "Directory: $AEGIS_DIR/state"
ok "Directory: $AEGIS_DIR/logs/incidents"

# ═══════════════════════════════════════════════════════
#  STEP 5: Configuration (interactive)
# ═══════════════════════════════════════════════════════

echo ""
echo -e "${BOLD}Step 5: Configuration${NC}"
echo ""

NEED_CONFIG=true
NEED_ENV=true

if [ -f "$AEGIS_DIR/.env" ] && ! grep -q "^BINANCE_API_KEY=$" "$AEGIS_DIR/.env" 2>/dev/null; then
    ok ".env exists and has API key"
    NEED_ENV=false
fi

if [ -f "$AEGIS_DIR/config.yaml" ]; then
    ok "config.yaml exists"
    NEED_CONFIG=false
fi

# ── Collect credentials ──

if [ "$NEED_ENV" = true ]; then
    echo ""
    echo -e "  ${BOLD}Binance API Credentials${NC}"
    echo -e "  ${DIM}(Trading permission only — NEVER grant withdrawal)${NC}"
    echo ""

    BINANCE_KEY=$(prompt_value "  API Key" "BINANCE_API_KEY" "" false)
    BINANCE_SECRET=$(prompt_value "  API Secret" "BINANCE_API_SECRET" "" true)

    if [ -z "$BINANCE_KEY" ] || [ -z "$BINANCE_SECRET" ]; then
        fatal "Binance API credentials are required.\n         Get testnet keys: https://testnet.binancefuture.com/"
    fi

    echo ""
    echo -e "  ${BOLD}Telegram Notifications${NC} ${DIM}(optional — press Enter to skip)${NC}"
    echo ""

    TG_TOKEN=$(prompt_value "  Bot Token" "TELEGRAM_BOT_TOKEN" "" false)
    TG_CHAT=$(prompt_value "  Chat ID" "TELEGRAM_CHAT_ID" "" false)

    TG_ENABLED="false"
    if [ -n "$TG_TOKEN" ] && [ -n "$TG_CHAT" ]; then
        TG_ENABLED="true"
    fi

    # Write .env
    cat > "$AEGIS_DIR/.env" <<ENVFILE
BINANCE_API_KEY=${BINANCE_KEY}
BINANCE_API_SECRET=${BINANCE_SECRET}
TELEGRAM_BOT_TOKEN=${TG_TOKEN}
TELEGRAM_CHAT_ID=${TG_CHAT}
TZ=Asia/Shanghai
ENVFILE
    chmod 600 "$AEGIS_DIR/.env"
    ok ".env created (permissions: 600)"
fi

# ── Mode selection ──

if [ "$NEED_CONFIG" = true ]; then
    echo ""
    echo -e "  ${BOLD}Deployment Mode${NC}"
    echo -e "  ${DIM}  1) paper  — Testnet, no real money (recommended for first run)${NC}"
    echo -e "  ${DIM}  2) live   — Real trading, real money${NC}"
    echo ""

    MODE_CHOICE=$(prompt_value "  Choose mode (1 or 2)" "MODE_CHOICE" "1" false)

    case "$MODE_CHOICE" in
        2|live)
            DEPLOY_MODE="live"
            TESTNET="false"
            ;;
        *)
            DEPLOY_MODE="paper"
            TESTNET="true"
            ;;
    esac

    # Instance name
    HOSTNAME_SHORT=$(hostname -s 2>/dev/null || echo "server")
    INSTANCE_NAME=$(prompt_value "  Instance name" "INSTANCE_NAME" "aegis-${HOSTNAME_SHORT}" false)

    # Generate config.yaml
    cat > "$AEGIS_DIR/config.yaml" <<YAMLFILE
system:
  name: "${INSTANCE_NAME}"
  mode: "${DEPLOY_MODE}"
  log_level: "INFO"

exchange:
  platform: "binance_futures"
  testnet: ${TESTNET}
  timeout_ms: 30000

risk:
  daily_loss_limit_pct: 5.0
  max_position_pct: 20.0
  max_total_exposure_pct: 60.0
  consecutive_loss_limit: 5
  kill_switch_loss_pct: 10.0

guardian:
  scan_interval_seconds: 30

notify:
  telegram:
    enabled: ${TG_ENABLED:-false}
    rate_limit_per_minute: 30

storage:
  db_path: "/app/state/aegis.db"
  wal_mode: true
YAMLFILE
    ok "config.yaml created (mode=${DEPLOY_MODE}, testnet=${TESTNET})"
fi

# ═══════════════════════════════════════════════════════
#  STEP 6: Generate docker-compose.yml
# ═══════════════════════════════════════════════════════

echo ""
echo -e "${BOLD}Step 6: Generating docker-compose.yml${NC}"
echo ""

cat > "$AEGIS_DIR/docker-compose.yml" <<'COMPOSE'
services:
  aegis:
    image: aegis:latest
    container_name: aegis
    restart: unless-stopped
    env_file: .env
    volumes:
      - ./config.yaml:/app/config/config.yaml:ro
      - ./state:/app/state
      - ./logs:/app/logs
    environment:
      - TZ=${TZ:-UTC}
    deploy:
      resources:
        limits:
          memory: 512M
          cpus: "1.0"
    stop_grace_period: 30s
    security_opt:
      - no-new-privileges:true
    read_only: true
    tmpfs:
      - /tmp:size=64M
    ulimits:
      nofile:
        soft: 65536
        hard: 65536
    logging:
      driver: json-file
      options:
        max-size: "50m"
        max-file: "5"
    healthcheck:
      test: ["CMD", "python", "/app/healthcheck.py"]
      interval: 30s
      timeout: 10s
      retries: 3
      start_period: 30s
COMPOSE
ok "docker-compose.yml generated"

# ═══════════════════════════════════════════════════════
#  STEP 7: Start
# ═══════════════════════════════════════════════════════

echo ""
echo -e "${BOLD}Step 7: Starting Aegis${NC}"
echo ""

cd "$AEGIS_DIR"

# Stop existing if running
if docker ps -q --filter "name=aegis" | grep -q .; then
    info "Stopping existing Aegis container..."
    docker compose down 2>/dev/null || true
fi

docker compose up -d
ok "Container started"

# ═══════════════════════════════════════════════════════
#  STEP 8: Wait for healthy
# ═══════════════════════════════════════════════════════

echo ""
echo -e "${BOLD}Step 8: Verifying${NC}"
echo ""

info "Waiting for startup (up to 60s)..."

HEALTHY=false
for i in $(seq 1 12); do
    sleep 5

    # Check if container is still running
    if ! docker ps --filter "name=aegis" --filter "status=running" -q | grep -q .; then
        echo ""
        fail "Container exited unexpectedly"
        echo ""
        echo -e "  ${DIM}Last logs:${NC}"
        docker logs --tail 20 aegis 2>&1 | while IFS= read -r line; do echo "    $line"; done
        echo ""
        fatal "Aegis failed to start. Check logs above."
    fi

    # Check for key startup message in logs
    if docker logs aegis 2>&1 | grep -q "Aegis is running"; then
        HEALTHY=true
        break
    fi

    echo -ne "\r  ${CYAN}[*]${NC} Waiting... ${i}0s"
done

echo ""

if [ "$HEALTHY" = true ]; then
    ok "Aegis is running"
else
    warn "Startup taking longer than expected — check logs"
    echo -e "  ${DIM}docker logs -f aegis${NC}"
fi

# ── Extract status from logs ──

EXCHANGE_STATUS="unknown"
if docker logs aegis 2>&1 | grep -q "Exchange connected"; then
    EXCHANGE_STATUS="Connected"
elif docker logs aegis 2>&1 | grep -q "Exchange connectivity FAILED"; then
    EXCHANGE_STATUS="FAILED"
fi

POSITION_COUNT="?"
POS_LINE=$(docker logs aegis 2>&1 | grep -o "positions=[0-9]*" | tail -1)
if [ -n "$POS_LINE" ]; then
    POSITION_COUNT=$(echo "$POS_LINE" | cut -d= -f2)
fi

RISK_STATUS="healthy"
if docker logs aegis 2>&1 | grep -q "risk=frozen"; then
    RISK_STATUS="FROZEN"
fi

MODE_DISPLAY="${DEPLOY_MODE:-paper}"
if [ -f "$AEGIS_DIR/config.yaml" ]; then
    MODE_DISPLAY=$(grep -o 'mode: *"[^"]*"' "$AEGIS_DIR/config.yaml" | head -1 | cut -d'"' -f2)
fi

# ═══════════════════════════════════════════════════════
#  FINAL SUMMARY
# ═══════════════════════════════════════════════════════

echo ""
echo -e "${BOLD}═══════════════════════════════════════════════════════${NC}"
echo -e "${BOLD}  Aegis Installed Successfully${NC}"
echo -e "${BOLD}═══════════════════════════════════════════════════════${NC}"
echo ""
echo -e "  Exchange:      ${EXCHANGE_STATUS}"
echo -e "  Guardian:      Active"
echo -e "  Risk Engine:   ${RISK_STATUS}"
echo -e "  Mode:          ${MODE_DISPLAY^^}"
echo -e "  Positions:     ${POSITION_COUNT}"
echo ""
echo -e "  ${DIM}Install dir:     ${AEGIS_DIR}${NC}"
echo -e "  ${DIM}Config:          ${AEGIS_DIR}/config.yaml${NC}"
echo -e "  ${DIM}Logs:            ${AEGIS_DIR}/logs/${NC}"
echo -e "  ${DIM}State DB:        ${AEGIS_DIR}/state/aegis.db${NC}"
echo ""
echo -e "${BOLD}═══════════════════════════════════════════════════════${NC}"
echo ""
echo -e "  ${BOLD}Quick commands:${NC}"
echo ""
echo -e "    ${CYAN}docker logs -f aegis${NC}              Live logs"
echo -e "    ${CYAN}docker exec aegis aegis-doctor${NC}    Health check"
echo -e "    ${CYAN}docker exec aegis aegis-status${NC}    System status"
echo -e "    ${CYAN}cd $AEGIS_DIR && docker compose down${NC}   Stop"
echo ""

if [ "$EXCHANGE_STATUS" = "FAILED" ]; then
    echo -e "  ${RED}${BOLD}WARNING: Exchange connection failed.${NC}"
    echo -e "  ${RED}Check your API credentials in $AEGIS_DIR/.env${NC}"
    echo ""
fi
