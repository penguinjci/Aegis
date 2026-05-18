# Aegis — Trading Defense System

Institutional-grade execution and risk middleware for Binance Futures.

Aegis is not a trading bot. It does not generate signals, manage alpha, or make trading decisions.
Aegis protects positions, enforces risk limits, and ensures system survival during exchange failures.

## Core Philosophy

**Survival over performance.** Every module answers one question: *"When the exchange has a problem, does the system stay alive?"*

- Risk engine has veto power over all orders — nothing overrides it
- Guardian monitors every position for missing stop-loss protection
- Circuit breakers freeze trading automatically on drawdown thresholds
- Kill switch closes all positions when loss exceeds critical limit
- All state persists to SQLite WAL — survives process crashes and restarts

## Features

| Feature | Description |
|---------|-------------|
| Circuit Breaker | Auto-freeze on daily loss or consecutive losing trades |
| Kill Switch | Emergency close all positions on critical drawdown |
| Guardian | Detects orphan orders, phantom positions, missing stops |
| Stop Degradation | Three-level fallback chain for protective stop placement |
| Idempotency | Prevents duplicate orders during retry storms |
| Crash Recovery | SQLite WAL restores full state after restart |
| Incident Reports | Auto-generated JSON for every critical event |
| Runtime Metrics | Memory, CPU, position count, breaker status |
| Telegram Alerts | Real-time notifications for all critical events |
| Health Check | `aegis doctor` validates entire deployment |

## Deployment

### Prerequisites

- Docker and Docker Compose
- Binance Futures API key (with trading permission, **no withdrawal permission**)
- Telegram bot token (optional, for alerts)

### Quick Start

```bash
# 1. Set up deployment directory
mkdir -p ~/aegis && cd ~/aegis

# 2. Load the image
docker load -i aegis-latest.tar.gz

# 3. Create .env
cat > .env <<EOF
BINANCE_API_KEY=your_key
BINANCE_API_SECRET=your_secret
TELEGRAM_BOT_TOKEN=your_token
TELEGRAM_CHAT_ID=your_chat_id
TZ=Asia/Shanghai
EOF

# 4. Create directories
mkdir -p state logs/incidents

# 5. Start
docker compose up -d

# 6. Verify
docker logs -f aegis
docker exec aegis python -m aegis.cli.doctor
```

### One-Command Install

```bash
bash install.sh
```

### Commands

```bash
docker compose up -d         # Start
docker compose down          # Stop
docker compose restart       # Restart
docker logs -f aegis         # Live logs
docker exec aegis python -m aegis.cli.doctor   # Health check
```

## Security Model

| Property | Value |
|----------|-------|
| Filesystem | Read-only container |
| User | Non-root (`aegis`) |
| Privileges | `no-new-privileges` |
| Source code | Not mounted, not visible |
| API permissions | Trading only — **no withdrawal** |
| Funds custody | None — Aegis never holds funds |
| Network | Outbound only (Binance API, Telegram) |
| Data | SQLite on mounted volume, client-controlled |

**Aegis does not have withdrawal permissions. It cannot move funds off your exchange account.**

## Incident Recovery

When a critical event occurs, Aegis:

1. Detects the incident (Guardian scan or Risk monitor)
2. Takes automated action (freeze, escalate, close)
3. Writes incident report to `logs/incidents/`
4. Sends Telegram alert
5. Logs to structured audit trail

Incident reports are JSON files:

```json
{
  "incident": "missing_stop",
  "severity": "CRITICAL",
  "symbol": "BTC/USDT",
  "detected_at": "2026-05-11T14:01:00Z",
  "action_taken": "escalate_to_ops",
  "recovered": true
}
```

## Configuration

Edit `config.yaml` to adjust:

- `system.mode` — `live` (real trading) or `paper` (testnet)
- `risk.daily_loss_limit_pct` — Daily loss threshold for circuit breaker (default: 5%)
- `risk.kill_switch_loss_pct` — Emergency close threshold (default: 10%)
- `risk.max_position_pct` — Max single position as % of equity (default: 20%)
- `guardian.scan_interval_seconds` — How often Guardian checks positions (default: 30s)

## FAQ

**Q: Is Aegis a trading bot?**
No. Aegis does not generate trades. It monitors and protects positions managed by external systems or manual trading.

**Q: Can Aegis withdraw my funds?**
No. Aegis requires trading permission only. Never grant withdrawal permission.

**Q: What happens if Aegis crashes?**
All risk state is persisted to SQLite with WAL mode. On restart, circuit breakers, high water marks, and position data are fully restored.

**Q: What happens if the exchange goes down?**
Aegis retries with exponential backoff. If the exchange remains unreachable, Guardian detects the failure and alerts via Telegram.

**Q: Does Aegis work with other exchanges?**
Currently Binance Futures only. The architecture supports extension but this is not the current priority.

## Version

v0.1.0-mvp

## Support

For deployment assistance and licensing inquiries, contact the Aegis team.
