# Incidents & Failure Modes

Real failure modes observed in production. These are the reasons Aegis exists.

---

## Phantom Position

**What happens:** A position exists on the exchange, but your local system has no record of it. It has no stop-loss, no monitoring, no exit plan.

**Why it's dangerous:** An invisible position can accumulate unlimited loss. If it's leveraged, it can liquidate your account while your system reports "no open positions."

**How it occurs:**
- System crash between order fill and state write
- Failed database commit after execution
- Manual trade placed outside the system
- Exchange fills a stale order after system restart

**How Aegis handles it:** Ghost Guard runs periodic reconciliation. Any position on the exchange without a local counterpart triggers an immediate alert. Configurable escalation to Nuclear Cancel if the phantom persists beyond the cooldown window.

---

## Missing Stop-Loss

**What happens:** A position is open, but its protective stop order no longer exists on the exchange.

**Why it's dangerous:** You think you're protected. You're not. The exchange silently cancelled your stop (this happens during high volatility, system overload, or if the stop was a GTC order that expired).

**How it occurs:**
- Exchange cancels stops during extreme volatility
- Stop was placed as a conditional order that the exchange dropped
- Reduce-only reject (position size changed, stop no longer valid)
- API timeout during stop placement — system assumed success

**How Aegis handles it:** Guardian scans every open position against the order book. If a position has no corresponding protective order, it raises `MISSING_STOP_DETECTED`. Depending on configuration, Aegis will alert, attempt to re-place the stop, or escalate.

---

## API Flicker

**What happens:** The exchange API returns errors intermittently — not a full disconnect, but sporadic failures. Orders fail to place. Cancellations timeout. Position queries return stale data.

**Why it's dangerous:** Your system retries, and retries, and retries. Each retry may or may not succeed. You end up with duplicate orders, partial fills, or a state that no longer matches reality.

**How it occurs:**
- Exchange under load (common during high-volume events)
- Network path instability
- Rate limiting (429 responses)
- Binance internal maintenance (they don't always announce)

**How Aegis handles it:** Idempotency tracker prevents duplicate orders. Execution gateway classifies errors (retryable vs fatal). After N consecutive failures, escalates to Guardian for a full state reconciliation rather than continuing blind retries.

---

## Stubborn Order

**What happens:** You send a cancel request. The exchange acknowledges it. The order is still there. You cancel again. Still there. The order refuses to die.

**Why it's dangerous:** If you're trying to flatten (exit all positions), a stubborn order blocks your exit. If it's a limit order that's about to fill, you'll take an unintended position.

**How it occurs:**
- Exchange processing delay during high load
- Order is in a "pending cancel" state internally
- Cancel request silently failed (200 response, no actual cancel)
- Order filled between your cancel request and processing

**How Aegis handles it:** Orders enter a "kill list" with a stubborn counter. Each Guardian scan re-attempts cancel. After configurable max attempts, escalates to Nuclear Cancel (cancel ALL orders on the account) rather than playing whack-a-mole with individual orders.

---

## Timestamp Drift

**What happens:** Your server's clock drifts from the exchange's clock. API requests start failing with `-1021 Timestamp for this request was 1000ms ahead of the server's time`.

**Why it's dangerous:** Silently breaks all API calls. Your system appears to be running normally (no crash, no exception) but cannot actually execute anything. Orders don't place. Cancels don't work. You're flying blind.

**How it occurs:**
- NTP sync failure on the server
- VM clock drift (common on cheap VPS)
- Containerized environment with no time sync
- Network latency spike making round-trip exceed recv_window

**How Aegis handles it:** Periodic server time sync. Timestamp drift detection with automatic correction. If drift exceeds threshold and cannot be corrected, Aegis alerts and prevents execution (better to do nothing than to execute with broken time).

---

## Exchange Disconnect

**What happens:** WebSocket connection drops. REST API becomes unreachable. Your system loses all real-time data and cannot execute.

**Why it's dangerous:** Positions are still open on the exchange. Market is still moving. Your stops might get hit (or not — you can't tell). If you had pending orders, you don't know their state.

**How it occurs:**
- Exchange maintenance (scheduled or unscheduled)
- Network partition
- DDoS on exchange infrastructure
- Your server's network connectivity loss
- WebSocket idle timeout

**How Aegis handles it:** Reconnection state machine with exponential backoff. On reconnection, immediate full state reconciliation (don't trust cached data). If reconnection fails beyond max retries, escalation path: alert → attempt REST fallback → alert critical → Nuclear Cancel (configurable).

---

## Stop Avalanche

**What happens:** Multiple stop orders trigger simultaneously. Each stop triggers a market order. The cascade of market orders moves the price, triggering more stops. Your account takes concentrated directional hits.

**Why it's dangerous:** Even with proper risk sizing per position, correlated stops can exceed your total risk tolerance in seconds.

**How it occurs:**
- Flash crash triggers all stops on one side
- Correlated positions (e.g., multiple long altcoins) all stop out at once
- Stop orders placed too tight, all within the same volatility band

**How Aegis handles it:** Stop Avalanche Guard monitors protective order density. If more than N protective stops exist at the same time (configurable: default 2 protective, 6 conditional), Aegis blocks new position entries and alerts. It won't remove existing stops — but it prevents adding more correlated exposure.

---

## Reduce-Only Reject

**What happens:** You try to place a closing order (reduce-only). The exchange rejects it because the position size has already changed (partially filled, or already closed by another order).

**Why it's dangerous:** Your exit logic thinks it sent a close. It didn't. The position remains open. If this was a stop-loss attempt, you now have an unprotected position.

**How it occurs:**
- Race condition: stop fills while you're placing a manual close
- Partial fill changes position size, making your close quantity invalid
- Position was liquidated, but your system hasn't processed the event yet

**How Aegis handles it:** Execution gateway handles reduce-only rejects by re-fetching position state before retry. If position is already flat, the reject is a no-op (not an error). If position exists but size changed, adjusts quantity and retries.
