# Architecture

Aegis is structured as a set of independent modules communicating through an internal event bus. Each module has one job and does not reach into another module's state.

---

## System Diagram

```
                         ┌─────────────┐
                         │  Telegram    │
                         │  Notify      │
                         └──────▲───────┘
                                │
┌───────────────────────────────┼───────────────────────────────┐
│                          Event Bus                             │
│                    (async, 1→N broadcast)                      │
├───────────────────────────────┼───────────────────────────────┤
│                          Command Bus                           │
│                     (1→1, with ACK/NACK)                       │
└───▲────────▲──────────▲───────┼───────▲──────────▲────────▲───┘
    │        │          │       │       │          │        │
┌───┴──┐ ┌───┴──┐ ┌────┴───┐ ┌─┴──┐ ┌──┴───┐ ┌───┴──┐ ┌───┴──┐
│Guard-│ │Risk  │ │Execu-  │ │Core│ │Ghost │ │Stor- │ │Audit │
│ian   │ │Engine│ │tion    │ │    │ │Guard │ │age   │ │      │
└──────┘ └──────┘ └────────┘ └────┘ └──────┘ └──────┘ └──────┘
```

---

## Modules

### Guardian

The Guardian runs a periodic full-state scan (default: every 30 seconds). It compares local state against exchange state and raises events for any discrepancy.

**What it detects:**
- Orphan orders (exist on exchange, not tracked locally)
- Missing stop-losses (position open, no protective order)
- Stale state (local snapshot older than exchange reality)
- Position count mismatch

**Why it exists:** Exchanges are eventually-consistent systems. Your local state WILL drift from exchange state. The question is whether you detect the drift before it costs you money.

---

### Risk Engine

Evaluates risk constraints before any execution is permitted. Acts as a gate, not an advisor.

**Rules it enforces:**
- Daily loss limit (percentage of equity)
- Per-position size limit
- Total exposure limit
- Consecutive loss counter
- Kill switch threshold (hard equity drawdown limit)

**Why it exists:** Execution systems fail gracefully. Risk systems must fail loudly. If the risk engine says no, nothing moves.

---

### Ghost Guard

Detects phantom positions — positions that exist on the exchange but have no corresponding state in the local system.

**How it works:**
1. Fetches all positions from exchange
2. Compares against locally tracked positions
3. Any mismatch triggers an alert with cooldown (prevents alert storms)
4. Can escalate to Nuclear Cancel if configured

**Why it exists:** After a crash, restart, or failed state write, you can end up with positions on the exchange that your system doesn't know about. These are the most dangerous kind of position — unmonitored, unprotected, invisible.

---

### Nuclear Cancel

Emergency full-account flatten. Cancels every open order, then market-closes every position.

**Trigger conditions:**
- Manual Telegram command (with confirmation)
- Kill switch threshold breach
- Ghost Guard escalation (configurable)
- Guardian critical failure detection

**Why it exists:** When something goes badly wrong, the correct action is almost always "get flat immediately." Nuclear Cancel does this without debate, without retry logic optimization, without worrying about slippage. Get out first, analyze later.

---

### Event Bus

Async pub/sub within the process. Modules publish events; other modules subscribe. One event can trigger multiple handlers.

**Design decisions:**
- No external message broker (reliability over complexity)
- In-process only (single deployment unit)
- Ordered delivery within a single publisher
- Handlers must not raise — they log and continue

---

### Command Bus

Request-response pattern for actions that need acknowledgment. Used for execution commands (place order, cancel order) where the caller needs to know if it succeeded.

**Key difference from Event Bus:** Commands have exactly one handler, and return ACK/NACK. Events have zero or more handlers, fire-and-forget.

---

### Circuit Breaker

Time-based lockout triggered by equity drawdown. Once tripped, no new positions can be opened until the cooldown expires.

**Behavior:**
- Trips when equity drop exceeds configured threshold
- Lockout duration is configurable (default: 1 hour)
- State persisted to SQLite (survives container restart)
- Telegram notification on trip and on release

**Why it exists:** Drawdown spirals are the #1 account killer. The circuit breaker is a hard stop that cannot be overridden by the trading system. It forces a cooling period.

---

### Telegram Layer

Not a logging sink. Telegram receives human-readable alerts that require attention or provide context.

**Message types:**
- Startup snapshot (account state on boot)
- Risk alerts (threshold approaching/breached)
- Guardian findings (missing stops, orphans)
- Nuclear Cancel confirmations
- Heartbeat (periodic "still alive" with position count)

**Design principle:** Every Telegram message should answer "what happened" and "what should I do about it." If it can't answer both, it shouldn't be sent.

---

### Storage (SQLite)

ACID-compliant local persistence for:
- Position state
- Order state
- Risk state (circuit breaker, drawdown tracking)
- Audit log (every action, every decision)

**Why SQLite:** No external database dependency. Single file. WAL mode for concurrent reads. Survives container restarts. Portable. Battle-tested.

---

## Data Flow Example: Missing Stop Detected

```
Guardian scan
    → compares exchange positions vs local orders
    → position BTCUSDT has no protective stop order
    → publishes Event: MISSING_STOP_DETECTED
        → Telegram handler: sends alert with position details
        → Risk Engine handler: flags position as unprotected
        → Audit handler: logs incident
    → if auto_recovery enabled:
        → Command: REQUEST_PROTECTIVE_STOP
        → Execution gateway: attempts to place stop
        → ACK/NACK back to Guardian
```

---

## Deployment Model

Single Docker container. No microservices. No Kubernetes. No external dependencies beyond the exchange API.

```
┌────────────────────────────────┐
│         Docker Container       │
│                                │
│  ┌──────────────────────────┐  │
│  │        Aegis Process     │  │
│  │    (Python 3.11 async)   │  │
│  └──────────────────────────┘  │
│                                │
│  /app/state/aegis.db (SQLite)  │
│  /app/logs/ (structured JSON)  │
│  /app/config/config.yaml (RO)  │
└────────────────────────────────┘
```

Config is mounted read-only. State is persisted to a volume. Logs rotate automatically.
