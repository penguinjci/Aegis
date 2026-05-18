# Deployment Guide

Aegis runs as a single Docker container. No orchestration needed.

---

## Requirements

| Component | Minimum |
|-----------|---------|
| OS | Ubuntu 20.04+ / Debian 11+ |
| Docker | 24.0+ |
| Docker Compose | v2+ |
| RAM | 512MB available |
| Disk | 1GB free |
| Network | Outbound HTTPS to Binance API |

---

## Quick Start

```bash
git clone https://github.com/penguinjci/Aegis.git
cd Aegis
sudo ./deploy/install.sh
```

The installer will:
1. Check system requirements
2. Install Docker if missing
3. Prompt for API credentials
4. Generate configuration
5. Start the container
6. Verify health

---

## Manual Setup

If you prefer to configure manually:

### 1. Create working directory

```bash
sudo mkdir -p /opt/aegis/{state,logs/incidents,config}
```

### 2. Create `.env`

```bash
cat > /opt/aegis/.env << 'EOF'
BINANCE_API_KEY=your_key
BINANCE_API_SECRET=your_secret
TELEGRAM_BOT_TOKEN=your_bot_token
TELEGRAM_CHAT_ID=your_chat_id
TZ=UTC
EOF

chmod 600 /opt/aegis/.env
```

### 3. Create `config.yaml`

Copy from [examples/config.example.yaml](../examples/config.example.yaml) and adjust.

### 4. Place Docker image

```bash
# Copy the pre-built image to the server
scp aegis-latest.tar.gz your-server:/opt/aegis/

# Load it
docker load -i /opt/aegis/aegis-latest.tar.gz
```

### 5. Start

```bash
cd /opt/aegis
docker compose up -d
```

---

## Configuration Reference

### System

```yaml
system:
  name: "aegis-prod-01"    # Instance identifier (shows in Telegram)
  mode: "live"              # "paper" (testnet) or "live"
  log_level: "INFO"         # DEBUG, INFO, WARNING, ERROR
```

### Exchange

```yaml
exchange:
  platform: "binance_futures"
  testnet: false            # true = testnet, false = mainnet
  timeout_ms: 30000         # API request timeout
  recv_window: 5000         # Binance recv_window parameter
```

### Risk

```yaml
risk:
  daily_loss_limit_pct: 5.0       # Max daily loss before circuit breaker
  max_position_pct: 20.0          # Max single position as % of equity
  max_total_exposure_pct: 60.0    # Max total exposure as % of equity
  consecutive_loss_limit: 5       # Consecutive losses before lockout
  kill_switch_loss_pct: 10.0      # Emergency flatten threshold
```

### Guardian

```yaml
guardian:
  scan_interval_seconds: 30       # How often to scan exchange state
  orphan_order_timeout_seconds: 120
  phantom_readopt_cooldown_seconds: 120
  auto_recovery:
    enabled: true
    max_attempts: 3
    allowed_actions:
      - orphan_cleanup
      - state_refresh
      - ws_reconnect_escalation
      - position_reconciliation
```

### Telegram

```yaml
notify:
  telegram:
    enabled: true
    rate_limit_per_minute: 30     # Prevents alert storms
```

---

## Operations

### Health Check

```bash
# From host (comprehensive)
./deploy/doctor.sh

# From container
docker exec aegis aegis-doctor
```

### View Logs

```bash
# Live logs
docker logs -f aegis

# Recent errors only
docker logs aegis 2>&1 | grep '"level":"ERROR"' | tail -20
```

### Status

```bash
docker exec aegis aegis-status
```

### Restart

```bash
cd /opt/aegis
docker compose restart
```

### Upgrade

```bash
# Place new image file, then:
sudo ./deploy/upgrade.sh
```

The upgrade script handles:
- State backup
- Image swap
- Restart
- Health verification
- Automatic rollback on failure

### Uninstall

```bash
sudo ./deploy/uninstall.sh
```

---

## Security Notes

The Docker container runs with:
- **Read-only filesystem** — no writes except to mounted volumes
- **No new privileges** — cannot escalate permissions
- **Memory limit** — 512MB hard cap
- **Non-root user** — runs as `aegis` (UID 1000)
- **No withdrawal permission needed** — API key only needs trading permission

Your `.env` file contains secrets. Permissions should be `600`:

```bash
chmod 600 /opt/aegis/.env
```

---

## Troubleshooting

| Symptom | Likely Cause | Fix |
|---------|-------------|-----|
| Container exits immediately | Bad config or missing env vars | `docker logs aegis` |
| `-1021` timestamp errors | Clock drift on host | `timedatectl set-ntp true` |
| No Telegram alerts | Bot token or chat ID wrong | Check `.env`, test bot manually |
| "Exchange connection failed" | Network/firewall | Verify `curl https://fapi.binance.com/fapi/v1/ping` works |
| High memory usage | Large SQLite WAL file | Restart container (triggers WAL checkpoint) |
