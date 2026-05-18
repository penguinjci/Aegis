# Chaos Tests

Aegis is tested against simulated failure scenarios. These are not unit tests — they simulate real exchange behavior that causes production incidents.

---

## Test Philosophy

Every scenario here has happened in production. The test doesn't ask "does the code compile?" — it asks "when the exchange does this terrible thing, does Aegis keep the account alive?"

Pass criteria: no unprotected positions, no unacknowledged state drift, appropriate alerts sent.

---

## Scenarios

### 1. Exchange Disconnect

**Setup:** WebSocket connection drops mid-operation. REST API becomes unreachable.

**Sequence:**
1. Aegis is running normally, monitoring 2 open positions
2. WebSocket disconnects (simulated)
3. REST API returns connection timeout for 60 seconds
4. After 60s, connectivity returns

**Expected behavior:**
- Detect disconnect within 1 ping interval (20s)
- Begin reconnection attempts with exponential backoff
- Alert via Telegram: "Exchange connection lost"
- On reconnection: full state reconciliation
- Alert: "Reconnected — N positions verified, M stops confirmed"
- No orders placed during disconnect window

**Recovery:** Automatic. Full state re-sync on reconnection.

---

### 2. Missing Stop-Loss

**Setup:** Position exists. Its stop order silently disappears from the exchange.

**Sequence:**
1. Position BTCUSDT LONG 0.1 is open
2. Stop order at $95,000 exists
3. Exchange removes the stop (simulating exchange-side cancel)
4. Next Guardian scan runs

**Expected behavior:**
- Guardian detects position has no protective order
- Event: `MISSING_STOP_DETECTED`
- Telegram alert with position details and suggested action
- If auto_recovery enabled: attempt to re-place stop
- If re-place fails: escalate alert severity

**Recovery:** Auto-recovery attempts stop replacement. If that fails, human intervention required.

---

### 3. Phantom Position

**Setup:** Exchange reports a position that doesn't exist in local state.

**Sequence:**
1. Local state: no open positions
2. Exchange query returns: ETHUSDT SHORT 0.5
3. Ghost Guard detects mismatch

**Expected behavior:**
- Alert: phantom position detected with full details
- 120-second cooldown before re-alerting (prevents spam)
- If phantom persists after cooldown: escalate
- If configured: Nuclear Cancel to flatten unknown position

**Recovery:** Configurable. Alert-only by default. Nuclear Cancel if escalation is enabled.

---

### 4. Stale Snapshot

**Setup:** Position snapshot returns data with an older timestamp than the previous snapshot.

**Sequence:**
1. Snapshot at T=100 shows BTCUSDT position
2. Next query at T=105 returns data with timestamp T=98
3. Stale data would show wrong position size

**Expected behavior:**
- Anti-regression check rejects the stale snapshot
- Retries with fresh request
- If staleness persists (3 consecutive stale responses): alert
- Never act on data older than last known good state

**Recovery:** Automatic retry. Escalates if exchange consistently returns stale data.

---

### 5. Stubborn Orders

**Setup:** Cancel request returns success, but order remains active.

**Sequence:**
1. Order #12345 needs to be cancelled
2. Cancel API returns 200 OK
3. Order query shows order still OPEN
4. Second cancel attempt — same result
5. Third cancel attempt — same result

**Expected behavior:**
- Order enters kill list after first failed cancel
- Stubborn counter increments each scan
- After max attempts (configurable, default 3): Nuclear Cancel
- Audit log records every attempt and the eventual resolution

**Recovery:** Escalation to Nuclear Cancel (cancel ALL orders). This is the only reliable way to handle an order the exchange refuses to cancel individually.

---

### 6. API Flicker

**Setup:** API returns errors intermittently — not a full disconnect, but unreliable responses.

**Sequence:**
1. Place order → success
2. Query position → timeout
3. Place order → success
4. Cancel order → 500 error
5. Query position → success
6. Cancel order → success

**Expected behavior:**
- Idempotency tracker prevents duplicate orders despite retries
- Failed queries don't corrupt local state (stale state preferred over wrong state)
- Error classification: retryable (timeout, 500) vs fatal (-2011, insufficient balance)
- After N consecutive retryable errors: pause execution, alert, wait for stability

**Recovery:** Automatic. System rides out the flicker. No action taken on uncertain state.

---

### 7. Timestamp Drift

**Setup:** Server clock drifts 2 seconds ahead of exchange clock.

**Sequence:**
1. Local time: 12:00:02.000
2. Exchange time: 12:00:00.000
3. API calls start failing: `-1021 Timestamp ahead`
4. All execution blocked

**Expected behavior:**
- Detect drift via server time endpoint
- Auto-adjust timestamp offset
- If adjustment fails: alert + block execution (safe state)
- Resume execution only after time sync confirmed

**Recovery:** Automatic time sync. If NTP is broken on the host, requires manual intervention (Aegis alerts but cannot fix host-level clock).

---

### 8. Restart Recovery

**Setup:** Aegis process crashes mid-operation and restarts.

**Sequence:**
1. Aegis is monitoring 3 positions
2. Process killed (SIGKILL — no graceful shutdown)
3. Process restarts via Docker restart policy

**Expected behavior:**
- State loaded from SQLite (WAL mode ensures consistency)
- Full exchange state reconciliation on startup
- Compare local state vs exchange reality
- Resolve any discrepancies found
- Startup snapshot sent to Telegram with reconciliation results
- Resume normal Guardian scan cycle

**Recovery:** Fully automatic. SQLite + startup reconciliation handles crash recovery without data loss.

---

## Running Chaos Tests

```bash
# Run all chaos scenarios (uses simulated exchange, no real API calls)
python -m pytest tests/test_chaos.py -v

# Run specific scenario
python -m pytest tests/test_chaos.py -k "phantom" -v

# Run demo scenarios with terminal output
python scripts/run_chaos_demo.py
```

---

## Adding New Scenarios

If you encounter a new failure mode in production:

1. Document it in [incidents.md](incidents.md)
2. Create a scenario in `demo/scenarios/`
3. Add a test case in `tests/test_chaos.py`
4. Verify Aegis handles it correctly
5. If it doesn't — fix it, then add the test
