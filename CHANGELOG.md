# Changelog

All notable changes to Aegis are documented here.

Format follows [Keep a Changelog](https://keepachangelog.com/).

---

## [0.1.5] - 2025-05-12

### Added
- Read-only control layer — Telegram ops commands require explicit confirmation
- Docker security hardening: read-only filesystem, no-new-privileges, memory limits
- Structured logging with `structlog` (JSON output)
- Host-level `doctor.sh` diagnostics script
- Safe upgrade script with automatic rollback on failure

### Fixed
- Telegram rate limiting edge case under rapid-fire alerts
- Container restart not preserving circuit breaker state (now persisted in SQLite)

---

## [0.1.4] - 2025-05-11

### Added
- Ghost Guard module — detects phantom positions (exchange vs local state mismatch)
- Nuclear Cancel — emergency full-account flatten with audit trail
- Incident writer — auto-generates markdown incident reports in `logs/incidents/`

### Changed
- Guardian scan now reconciles both open orders AND positions (was orders-only)
- Event bus upgraded to support priority channels

---

## [0.1.3] - 2025-05-10

### Added
- Humanized Telegram layer — alerts read like messages, not log lines
- Startup snapshot: account summary sent to Telegram on boot
- Heartbeat: periodic "still alive" signal with position count

### Changed
- Telegram messages now include emoji severity indicators and contextual follow-up actions
- Reduced false-positive rate on orphan order detection

---

## [0.1.2] - 2025-05-09

### Added
- Circuit breaker with configurable cooldown period
- Consecutive loss tracking with automatic lockout
- Kill switch: forced flatten if equity drawdown exceeds threshold

### Fixed
- Timestamp drift detection was using local clock instead of exchange server time

---

## [0.1.1] - 2025-05-08

### Added
- Guardian module — periodic full-state scan
- Orphan order detection and cleanup
- Missing stop-loss detection with auto-alert
- SQLite WAL mode for concurrent read safety

---

## [0.1.0] - 2025-05-07

### Added
- Initial project structure
- Event bus + command bus architecture
- Binance Futures exchange adapter (async, ccxt)
- Basic risk engine with position limits
- Configuration loader with schema validation
- Docker Compose deployment
- One-command installer (`install.sh`)
