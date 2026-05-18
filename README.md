# Aegis

A defensive monitoring layer for automated trading systems.

Aegis does not trade. It watches risk.

---

## Why

If you run automated systems on crypto futures long enough, you'll encounter:

- Positions with no stop-loss (the exchange ate it silently)
- Phantom positions that exist on the exchange but not in your local state
- API disconnects that leave orders in limbo
- Orders that refuse to cancel ("stubborn orders")
- Protective stops that trigger cascade liquidations

These don't happen in backtests. They happen at 3am on a Sunday when leverage is high and you're asleep.

Aegis is the thing that watches while you sleep.

---

## What Aegis Does

| Module | Function |
|--------|----------|
| **Guardian** | Periodic full-state scan. Detects orphan orders, missing stops, state drift. |
| **Ghost Guard** | Detects phantom positions — exchange says you have a position, your system disagrees. |
| **Nuclear Cancel** | Emergency kill switch. Cancels all orders, flattens all positions. No questions asked. |
| **Risk Engine** | Drawdown tracking, position sizing limits, consecutive loss circuit breaker. |
| **Circuit Breaker** | Time-based lockout after equity drawdown exceeds threshold. |
| **Telegram Layer** | Human-readable alerts. Not logs — actual context about what happened and why. |

---

## What Aegis Does NOT Do

- Predict price
- Generate signals
- Place entries
- Optimize PnL
- Promise returns
- Run strategies
- Backtest anything

Aegis is infrastructure. Not alpha.

---

## Architecture

```
┌─────────────────────────────────────────────────────┐
│                    Aegis Core                         │
├──────────┬──────────┬───────────┬───────────────────┤
│ Guardian │ Risk     │ Execution │ Ghost Guard       │
│ (scan)   │ (limits) │ (retry)   │ (phantom detect)  │
├──────────┴──────────┴───────────┴───────────────────┤
│              Event Bus / Command Bus                  │
├─────────────────────────────────────────────────────┤
│         Exchange Adapter (Binance Futures)           │
├──────────┬──────────────────────────────────────────┤
│ Storage  │        Telegram Notify                    │
│ (SQLite) │        (alerts, not logs)                 │
└──────────┴──────────────────────────────────────────┘
```

See [docs/architecture.md](docs/architecture.md) for details.

---

## Screenshots

Telegram alerts — not marketing material, just what the system actually sends:

<p align="center">
  <img src="screenshots/telegram-alert-01.png" width="360" alt="Aegis startup snapshot"/>
  <img src="screenshots/telegram-alert-02.png" width="360" alt="Aegis guardian alert"/>
</p>

---

## Deployment

```bash
git clone https://github.com/penguinjci/Aegis.git
cd Aegis
./deploy/install.sh
```

Requirements:
- Linux server (Ubuntu 20.04+ / Debian 11+)
- Docker + Docker Compose v2
- Binance Futures API key (no withdrawal permission needed)
- Optional: Telegram bot token for alerts

The installer handles everything: Docker detection, config generation, image loading, healthcheck verification.

See [docs/deployment.md](docs/deployment.md) for manual setup and configuration options.

---

## Configuration

```yaml
system:
  name: "aegis-prod-01"
  mode: "live"

risk:
  daily_loss_limit_pct: 5.0
  max_position_pct: 20.0
  kill_switch_loss_pct: 10.0

guardian:
  scan_interval_seconds: 30
```

Full example: [examples/config.example.yaml](examples/config.example.yaml)

---

## Current Status

**v0.1.5** — Early MVP. Running in production on a single account.

This is not stable software. It works for my use case. I'm sharing it because:

1. The problem space (automated trading defense) has very little open tooling
2. The failure modes are real and under-documented
3. I want feedback from people who actually run systems

---

## Looking For

Experienced system traders who:

- Run automated systems 24/7
- Have been burned by silent failures
- Care more about not losing money than making it
- Want to compare notes on defensive infrastructure

Not looking for:
- Star-chasers
- "When moon" people
- Strategy seekers

If you run real systems and this resonates, open an issue or reach out.

---

## Docs

- [Architecture](docs/architecture.md)
- [Incidents & Failure Modes](docs/incidents.md)
- [Chaos Tests](docs/chaos-tests.md)
- [Deployment Guide](docs/deployment.md)

---

## License

MIT
