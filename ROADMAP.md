# Roadmap

Current: **v0.1.5** (Early MVP — single account, Binance Futures only)

---

## v0.2.x — Hardening

- [ ] Adaptive retry with exponential backoff and jitter
- [ ] API glitch guard (detect and quarantine flapping connections)
- [ ] Improved observability: structured metrics export
- [ ] WebSocket reconnection state machine (replace naive retry loop)
- [ ] Configurable alert escalation (warning → critical → nuclear)
- [ ] Incident report improvements: timeline reconstruction from event log

---

## v0.3.x — Multi-Account

- [ ] Multi-account support (single Aegis instance, multiple API keys)
- [ ] Per-account risk isolation
- [ ] Account-level circuit breakers (one account frozen doesn't freeze all)
- [ ] Aggregated Telegram dashboard across accounts

---

## v0.4.x — Observability

- [ ] Optional telemetry dashboard (self-hosted, no external calls)
- [ ] Historical risk state visualization
- [ ] Uptime and incident frequency tracking
- [ ] Guardian scan result trends

---

## Non-Goals

These will not be added to Aegis:

- Strategy / signal generation
- Backtesting
- Portfolio optimization
- Price prediction
- Social trading features
- Any form of "AI-powered" anything

Aegis is defensive infrastructure. It stays in its lane.
