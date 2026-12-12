import os
from contextlib import contextmanager

import psycopg2
from psycopg2.extras import RealDictCursor
from dotenv import load_dotenv

load_dotenv()


# ==================================================
# Database connection
# ==================================================

def get_connection():
    return psycopg2.connect(
        host=os.getenv("DB_HOST", "127.0.0.1"),
        port=int(os.getenv("DB_PORT", "5432")),
        dbname=os.getenv("DB_NAME", "delivery_monitor"),
        user=os.getenv("DB_USER", "delivery_user"),
        password=os.environ["DB_PASSWORD"],
        connect_timeout=5,
        application_name="delivery-monitor"
    )


@contextmanager
def db_cursor():
    conn = get_connection()

    try:
        with conn.cursor(
            cursor_factory=RealDictCursor
        ) as cursor:
            yield cursor

        conn.commit()

    except Exception:
        conn.rollback()
        raise

    finally:
        conn.close()


# ==================================================
# Database health check
# ==================================================

def check_database():
    with db_cursor() as cursor:
        cursor.execute("SELECT 1 AS result")
        result = cursor.fetchone()

        return result["result"] == 1


# ==================================================
# Shipment read operations
# ==================================================

def get_shipments():
    with db_cursor() as cursor:
        cursor.execute("""
            SELECT
                id,
                tracking_number,
                carrier,
                origin_country,
                destination_country,
                status,
                shipped_at,
                updated_at,
                created_at
            FROM shipments
            ORDER BY updated_at DESC, id DESC
        """)

        return [
            dict(row)
            for row in cursor.fetchall()
        ]


def get_shipment(tracking_number):
    with db_cursor() as cursor:
        cursor.execute("""
            SELECT *
            FROM shipments
            WHERE tracking_number = %s
        """, (tracking_number,))

        row = cursor.fetchone()

        return dict(row) if row else None


def get_shipment_events(shipment_id):
    with db_cursor() as cursor:
        cursor.execute("""
            SELECT
                id,
                shipment_id,
                status,
                location,
                description,
                event_time,
                created_at
            FROM shipment_events
            WHERE shipment_id = %s
            ORDER BY event_time ASC, id ASC
        """, (shipment_id,))

        return [
            dict(row)
            for row in cursor.fetchall()
        ]


def get_shipment_count():
    with db_cursor() as cursor:
        cursor.execute("""
            SELECT COUNT(*) AS total
            FROM shipments
        """)

        return cursor.fetchone()["total"]


# ==================================================
# Shipment create operation
# ==================================================

def create_shipment(data):

    with db_cursor() as cursor:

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
            RETURNING *
        """, (
            data["tracking_number"],
            data["carrier"],
            data.get("origin_country"),
            data.get("destination_country"),
            data["status"],
            data["shipped_at"],
            data["updated_at"]
        ))

        shipment = dict(cursor.fetchone())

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
            shipment["id"],
            data["status"],
            data.get("location"),
            data.get("description")
                or "Initial shipment registration",
            data["updated_at"]
        ))

        return shipment


# ==================================================
# Shipment update operation
# ==================================================

def update_shipment(tracking_number, data):

    with db_cursor() as cursor:

        cursor.execute("""
            SELECT *
            FROM shipments
            WHERE tracking_number = %s
            FOR UPDATE
        """, (tracking_number,))

        current = cursor.fetchone()

        if current is None:
            return None

        if data["updated_at"] < current["updated_at"]:
            raise ValueError(
                "Updated time cannot precede "
                "the existing shipment update time"
            )

        cursor.execute("""
            UPDATE shipments
            SET
                carrier = %s,
                origin_country = %s,
                destination_country = %s,
                status = %s,
                shipped_at = %s,
                updated_at = %s
            WHERE tracking_number = %s
            RETURNING *
        """, (
            data["carrier"],
            data.get("origin_country"),
            data.get("destination_country"),
            data["status"],
            data["shipped_at"],
            data["updated_at"],
            tracking_number
        ))

        shipment = dict(cursor.fetchone())

        event_changed = (
            current["status"] != data["status"]
            or current["updated_at"] != data["updated_at"]
            or bool(data.get("location"))
            or bool(data.get("description"))
        )

        if event_changed:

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
                shipment["id"],
                data["status"],
                data.get("location"),
                data.get("description")
                    or "Shipment status updated",
                data["updated_at"]
            ))

        return shipment


# ==================================================
# Shipment delete operation
# ==================================================

def delete_shipment(tracking_number):

    with db_cursor() as cursor:

        cursor.execute("""
            DELETE FROM shipments
            WHERE tracking_number = %s
            RETURNING id, tracking_number
        """, (tracking_number,))

        row = cursor.fetchone()

        return dict(row) if row else None
