"""Aegis Chaos Demo — prove the system survives 7 failure scenarios."""

from __future__ import annotations

import asyncio
import logging
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent.parent / "src"))
sys.path.insert(0, str(Path(__file__).parent.parent))

from aegis.bootstrap import AegisContext
from aegis.config.schema import AegisConfig
from aegis.core.command_bus import CommandBus, CommandResult
from aegis.core.event_bus import EventBus
from aegis.core.health import HealthCheck
from aegis.core.lifecycle import LifecycleManager
from aegis.guardian.guardian import Guardian
from aegis.notify.telegram import TelegramNotifier
from aegis.risk.engine import RiskEngine
from aegis.storage.engine import StorageEngine
from aegis.storage.repositories.audit import AuditRepository
from aegis.storage.repositories.orders import OrderRepository
from aegis.storage.repositories.positions import PositionRepository
from aegis.storage.repositories.risk_state import RiskStateRepository

from demo.fake_exchange import FakeExchangeGateway
from demo.scenario_runner import ScenarioRunner


def build_demo_config() -> AegisConfig:
    return AegisConfig(
        system={"name": "aegis-demo", "mode": "demo", "log_level": "WARNING"},
        exchange={"testnet": True, "timeout_ms": 5000},
        guardian={"scan_interval_seconds": 2, "phantom_readopt_cooldown_seconds": 5},
        notify={"telegram": {"enabled": False}},
        storage={"db_path": "/tmp/aegis_demo.db", "wal_mode": True},
        risk={"circuit_breaker_cooldown_seconds": 60},
    )


def demo_bootstrap(config: AegisConfig) -> tuple[AegisContext, FakeExchangeGateway]:
    event_bus = EventBus()
    command_bus = CommandBus()
    lifecycle = LifecycleManager()
    health = HealthCheck()

    storage = StorageEngine(db_path=config.storage.db_path, wal_mode=config.storage.wal_mode)
    lifecycle.register(storage)

    orders = OrderRepository(storage)
    positions = PositionRepository(storage)
    risk_state = RiskStateRepository(storage)
    audit = AuditRepository(storage)

    fake_gateway = FakeExchangeGateway(config, event_bus)
    lifecycle.register(fake_gateway)

    risk = RiskEngine(config, event_bus, command_bus, fake_gateway, risk_state, audit)
    lifecycle.register(risk)

    guardian = Guardian(config, event_bus, fake_gateway, positions, audit)
    lifecycle.register(guardian)

    notifier = TelegramNotifier(config, event_bus, command_bus)
    lifecycle.register(notifier)

    async def _handle_kill_switch(cmd):
        return CommandResult(success=True, data={"closed": 0})

    async def _handle_freeze(cmd):
        return CommandResult(success=True)

    command_bus.register("cmd.kill_switch", _handle_kill_switch)
    command_bus.register("cmd.freeze_trading", _handle_freeze)

    ctx = AegisContext(
        config=config,
        event_bus=event_bus,
        command_bus=command_bus,
        lifecycle=lifecycle,
        health=health,
        storage=storage,
        gateway=fake_gateway,
        risk=risk,
        guardian=guardian,
        notifier=notifier,
        orders=orders,
        positions=positions,
        risk_state=risk_state,
        audit=audit,
    )
    return ctx, fake_gateway


async def main() -> int:
    logging.basicConfig(level=logging.CRITICAL + 1, format="%(message)s")
    logging.getLogger("aegis").setLevel(logging.CRITICAL + 1)

    config = build_demo_config()
    ctx, fake = demo_bootstrap(config)

    try:
        await ctx.lifecycle.start_all()
        runner = ScenarioRunner(ctx, fake)
        success = await runner.run_all()
        return 0 if success else 1
    finally:
        await ctx.lifecycle.stop_all()


if __name__ == "__main__":
    sys.exit(asyncio.run(main()))
