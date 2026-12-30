from __future__ import annotations

import csv
import hashlib
import random
from datetime import datetime, timedelta
from pathlib import Path


class TelecomDataGenerator:
    """Генерирует синтетические данные CDR, пополнений и антифрод-аномалий."""

    def __init__(self, seed: int = 42, output_dir: str = "data") -> None:
        self.rng = random.Random(seed)
        self.out = Path(output_dir)
        self.out.mkdir(parents=True, exist_ok=True)

    @staticmethod
    def _hash_token(value: str) -> str:
        return hashlib.sha256(value.encode("utf-8")).hexdigest()[:24]

    def generate_subscribers(self, count: int = 2000) -> list[int]:
        base_dt = datetime(2026, 6, 1, 0, 0, 0)
        rows = []
        ids = list(range(1, count + 1))

        for sub_id in ids:
            reg_dt = base_dt + timedelta(days=self.rng.randint(0, 180))
            tariff_id = self.rng.randint(1, 4)
            kyc = self.rng.choices(
                ["verified", "pending", "suspended"],
                weights=[0.85, 0.12, 0.03],
                k=1,
            )[0]
            rows.append([sub_id, self._hash_token(f"sub-{sub_id}"), tariff_id, reg_dt.isoformat(), kyc])

        with (self.out / "subscribers.csv").open("w", newline="", encoding="utf-8") as f:
            writer = csv.writer(f)
            writer.writerow(["subscriber_id", "phone_hash", "tariff_id", "registered_at", "kyc_status"])
            writer.writerows(rows)

        return ids

    def generate_cdr_and_alerts(self, subscriber_ids: list[int], events_count: int = 300_000) -> None:
        start_dt = datetime(2026, 11, 1, 0, 0, 0)
        fraud_subs = self.rng.sample(subscriber_ids, k=min(25, len(subscriber_ids)))
        cells = [f"CELL-{i:03d}" for i in range(1, 61)]

        events = []
        alerts = []

        # Обычный трафик: события равномерно распределены по абонентам и дням
        for _ in range(events_count):
            ev_type = self.rng.choices(["call", "sms", "data"], weights=[0.5, 0.2, 0.3], k=1)[0]
            ts = start_dt + timedelta(
                days=self.rng.randint(0, 58),
                hours=self.rng.choices(range(24), weights=[1]*7 + [4]*14 + [2]*3, k=1)[0],
                minutes=self.rng.randint(0, 59),
            )
            target = self._hash_token(f"dst-{self.rng.randint(1, 5000)}")
            duration = self.rng.randint(15, 600) if ev_type == "call" else 0
            cost = round(self.rng.uniform(0.1, 4.5), 4)
            events.append([self.rng.choice(subscriber_ids), ev_type, target, self.rng.choice(cells), duration, cost, ts])

        # Аномалия: ночной веерный обзвон, 20-60 разных получателей в пределах одного часа
        for sub_id in fraud_subs:
            for day in self.rng.sample(range(59), k=self.rng.randint(2, 4)):
                burst_start = start_dt + timedelta(days=day, hours=self.rng.randint(1, 4))
                cell = self.rng.choice(cells)
                targets = self.rng.sample(range(1, 2001), k=self.rng.randint(20, 60))
                burst_ts = sorted(burst_start + timedelta(seconds=self.rng.randint(0, 3599)) for _ in targets)

                for target_no, ts in zip(targets, burst_ts):
                    ev_type = self.rng.choices(["call", "sms"], weights=[0.8, 0.2], k=1)[0]
                    duration = self.rng.randint(5, 25) if ev_type == "call" else 0
                    cost = round(self.rng.uniform(3.0, 12.0), 4)
                    events.append([sub_id, ev_type, self._hash_token(f"burst-{target_no}"), cell, duration, cost, ts])

                # Один алерт на серию: чем больше получателей, тем выше риск
                risk_score = round(min(99.0, 60 + len(targets) * 0.6), 2)
                alerts.append([sub_id, "NIGHT_FANOUT", risk_score, burst_ts[-1], "open"])

        # Журнал CDR пишется в порядке поступления событий
        events.sort(key=lambda row: row[-1])
        alerts.sort(key=lambda row: row[3])
        cdr_rows = [[i, *row[:-1], row[-1].isoformat()] for i, row in enumerate(events, start=1)]
        alert_rows = [[i, *row[:3], row[3].isoformat(), row[4]] for i, row in enumerate(alerts, start=1)]

        with (self.out / "cdr_events.csv").open("w", newline="", encoding="utf-8") as f:
            writer = csv.writer(f)
            writer.writerow(["event_id", "subscriber_id", "event_type", "counterparty_hash", "cell_id", "duration_sec", "cost_amount", "event_ts"])
            writer.writerows(cdr_rows)

        with (self.out / "fraud_alerts.csv").open("w", newline="", encoding="utf-8") as f:
            writer = csv.writer(f)
            writer.writerow(["alert_id", "subscriber_id", "rule_code", "risk_score", "detected_at", "status"])
            writer.writerows(alert_rows)

    def generate_topups(self, subscriber_ids: list[int], count: int = 6000) -> None:
        start_dt = datetime(2026, 11, 1, 0, 0, 0)
        channels = ["app", "terminal", "card", "partner"]
        rows = []

        for topup_id in range(1, count + 1):
            sub_id = self.rng.choice(subscriber_ids)
            ts = start_dt + timedelta(days=self.rng.randint(0, 58), hours=self.rng.randint(0, 23))
            amount = round(self.rng.uniform(50, 1500), 2)
            status = self.rng.choices(["success", "failed", "chargeback"], weights=[0.92, 0.06, 0.02], k=1)[0]
            rows.append([topup_id, sub_id, amount, self.rng.choice(channels), status, ts.isoformat()])

        with (self.out / "topups.csv").open("w", newline="", encoding="utf-8") as f:
            writer = csv.writer(f)
            writer.writerow(["topup_id", "subscriber_id", "amount", "channel", "status", "created_at"])
            writer.writerows(rows)

    def run(self) -> None:
        sub_ids = self.generate_subscribers()
        self.generate_cdr_and_alerts(sub_ids)
        self.generate_topups(sub_ids)
        print(f"Generated CSV files in {self.out.resolve()}")


if __name__ == "__main__":
    TelecomDataGenerator().run()