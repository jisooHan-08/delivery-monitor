from datetime import datetime, timedelta, timezone

from database import db_cursor
from detector import detect_anomaly


NOW = datetime.now(timezone.utc)


# tracking number, carrier, status,
# shipped days ago, updated hours ago,
# expected detection code

TEST_CASES = [
    (
        "DEMO-001", "YTO", "DELIVERED",
        7, 1, "DELIVERED"
    ),
    (
        "DEMO-002", "YTO", "CUSTOMS_CANCELLED",
        5, 2, "CUSTOMS_CANCELLED"
    ),
    (
        "DEMO-003", "CJ Logistics", "CUSTOMS_PROCESSING",
        6, 3, "CUSTOMS_REGRESSION"
    ),
    (
        "DEMO-004", "YTO", "CUSTOMS_HOLD",
        4, 5, "CUSTOMS_HOLD"
    ),
    (
        "DEMO-005", "EMS", "DOCUMENT_REQUIRED",
        5, 4, "CUSTOMS_HOLD"
    ),
    (
        "DEMO-006", "CJ Logistics", "DELIVERY_FAILED",
        8, 2, "DELIVERY_EXCEPTION"
    ),
    (
        "DEMO-007", "EMS", "RETURNED",
        10, 3, "DELIVERY_EXCEPTION"
    ),
    (
        "DEMO-008", "YTO", "LOST",
        12, 6, "DELIVERY_EXCEPTION"
    ),
    (
        "DEMO-009", "YTO", "CUSTOMS_PROCESSING",
        5, 50, "CUSTOMS_DELAY"
    ),
    (
        "DEMO-010", "EMS", "IN_TRANSIT",
        8, 80, "NO_UPDATE"
    ),
    (
        "DEMO-011", "CJ Logistics", "IN_TRANSIT",
        16, 10, "DELIVERY_DELAY"
    ),
    (
        "DEMO-012", "YTO", "IN_TRANSIT",
        3, 5, "NORMAL"
    ),
    (
        "DEMO-013", "EMS", "CUSTOMS_PROCESSING",
        4, 12, "NORMAL"
    ),
    (
        "DEMO-014", "CJ Logistics", "CUSTOMS_COMPLETED",
        5, 6, "NORMAL"
    ),
    (
        "DEMO-015", "YTO", "OUT_FOR_DELIVERY",
        6, 2, "NORMAL"
    ),
]


def seed_database():
    passed = 0
    summary = {
        "NORMAL": 0,
        "WARNING": 0,
        "CRITICAL": 0
    }

    with db_cursor() as cursor:

        for case in TEST_CASES:
            (
                tracking_number,
                carrier,
                status,
                shipped_days,
                updated_hours,
                expected_code
            ) = case

            shipped_at = NOW - timedelta(
                days=shipped_days
            )

            updated_at = NOW - timedelta(
                hours=updated_hours
            )

            cursor.execute("""
                INSERT INTO shipments (
                    tracking_number,
                    carrier,
                    origin_country,
                    destination_country,
                    status,
                    shipped_at,
                    updated_at
                )
                VALUES (
                    %s, %s, %s, %s, %s, %s, %s
                )
                ON CONFLICT (tracking_number)
                DO UPDATE SET
                    carrier = EXCLUDED.carrier,
                    origin_country = EXCLUDED.origin_country,
                    destination_country = EXCLUDED.destination_country,
                    status = EXCLUDED.status,
                    shipped_at = EXCLUDED.shipped_at,
                    updated_at = EXCLUDED.updated_at
                RETURNING id
            """, (
                tracking_number,
                carrier,
                "China",
                "South Korea",
                status,
                shipped_at,
                updated_at
            ))

            shipment_id = cursor.fetchone()["id"]

            cursor.execute("""
                DELETE FROM shipment_events
                WHERE shipment_id = %s
            """, (shipment_id,))

            history = [
                {
                    "status": "SHIPPED",
                    "location": "China",
                    "description": "Shipment dispatched",
                    "event_time": shipped_at
                }
            ]

            # Customs cancellation and regression
            if tracking_number in (
                "DEMO-002",
                "DEMO-003"
            ):
                history.append({
                    "status": "CUSTOMS_COMPLETED",
                    "location": "South Korea",
                    "description": "Customs clearance completed",
                    "event_time": updated_at - timedelta(
                        hours=12
                    )
                })

            history.append({
                "status": status,
                "location": "South Korea",
                "description": "Latest delivery status",
                "event_time": updated_at
            })

            for event in history:
                cursor.execute("""
                    INSERT INTO shipment_events (
                        shipment_id,
                        status,
                        location,
                        description,
                        event_time
                    )
                    VALUES (%s, %s, %s, %s, %s)
                """, (
                    shipment_id,
                    event["status"],
                    event["location"],
                    event["description"],
                    event["event_time"]
                ))

            shipment = {
                "status": status,
                "shipped_at": shipped_at,
                "updated_at": updated_at
            }

            result = detect_anomaly(
                shipment,
                history,
                now=NOW
            )

            actual_code = result["code"]
            level = result["level"]

            summary[level] += 1

            success = actual_code == expected_code

            if success:
                passed += 1

            print(
                f"{tracking_number} | "
                f"{level:8} | "
                f"{actual_code:20} | "
                f"{'PASS' if success else 'FAIL'}"
            )

        if passed != len(TEST_CASES):
            raise RuntimeError(
                "Anomaly detection validation failed"
            )

    print("\n===== Seed Summary =====")
    print(f"Total shipments : {len(TEST_CASES)}")
    print(f"NORMAL          : {summary['NORMAL']}")
    print(f"WARNING         : {summary['WARNING']}")
    print(f"CRITICAL        : {summary['CRITICAL']}")
    print(f"Tests passed    : {passed}/{len(TEST_CASES)}")
    print("Database seed completed successfully.")


if __name__ == "__main__":
    seed_database()