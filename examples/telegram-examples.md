# Telegram Alert Examples

What Aegis sends to Telegram. These are actual alert formats, not marketing screenshots.

---

## Startup Snapshot

Sent when Aegis boots up or reconnects. Gives you a quick account overview.

```
🟢 Aegis Online

Instance: aegis-prod-01
Mode: LIVE
Exchange: Connected

Positions: 2
  BTCUSDT LONG  0.05  (entry: 104,230)
  ETHUSDT SHORT 1.2   (entry: 3,815)

Stops: 2/2 ✓
Equity: $12,450.30
Daily PnL: +$85.20 (+0.68%)

Guardian: Active (30s scan)
Risk: Healthy
```

---

## Missing Stop Alert

```
⚠️ Missing Stop Detected

BTCUSDT LONG 0.05
Entry: $104,230
Current: $103,890 (-0.33%)

No protective stop order found.

Action: Guardian will attempt to re-place stop.
If this persists, manual intervention required.
```

---

## Phantom Position Alert

```
🔴 Phantom Position Detected

ETHUSDT SHORT 0.8
This position exists on the exchange but is NOT tracked locally.

Possible causes:
  - Manual trade outside Aegis
  - State write failure after fill
  - Stale order filled after restart

Action: Review position. If unintended, close manually or
send /nuclear to flatten all.
```

---

## Circuit Breaker Trip

```
🔴 Circuit Breaker Tripped

Daily loss: -$625.40 (-5.02%)
Threshold: 5.0%

All new entries BLOCKED for 60 minutes.
Existing positions and stops remain active.

Cooldown expires: 14:32 UTC
```

---

## Nuclear Cancel Confirmation

```
🔴 Nuclear Cancel Executed

Cancelled orders: 4
Closed positions: 2
  BTCUSDT LONG  0.05 → FLAT (market close)
  ETHUSDT SHORT 1.2  → FLAT (market close)

Trigger: Manual command
Executed at: 2025-05-11 13:45:02 UTC

All positions flat. All orders cancelled.
```

---

## Heartbeat

Periodic "still alive" signal. Sent every N minutes (configurable).

```
💓 Heartbeat

Uptime: 4h 23m
Positions: 2
Stops: 2/2 ✓
Risk: Healthy
Last scan: 12s ago
```

---

## Guardian Scan Summary

Sent when Guardian finds something during a scan.

```
🔍 Guardian Scan Complete

Positions: 3 (exchange) / 3 (local) ✓
Orders: 7 (exchange) / 7 (local) ✓
Orphan orders: 0
Missing stops: 0
Phantom positions: 0

Status: Clean
```

---

## Exchange Disconnect

```
⚠️ Exchange Connection Lost

WebSocket disconnected at 13:22:05 UTC
REST API: unreachable

Reconnection attempts: 1/10
Next retry in: 2s

⚠️ Positions are unmonitored until reconnected.
```

---

## Notes

- Rate limited to 30 messages/minute (configurable)
- Severity indicated by emoji: 🟢 info, ⚠️ warning, 🔴 critical
- Every alert includes context and suggested action
- Heartbeat frequency is configurable; default is every 15 minutes
