
import os
import json
import time
import socket
from datetime import datetime, timezone

import redis
from dotenv import load_dotenv

from flask import (
    Flask,
    jsonify,
    render_template,
    request,
    g,
    Response
)

from prometheus_client import (
    Counter,
    Histogram,
    Gauge,
    generate_latest,
    CONTENT_TYPE_LATEST
)

from database import (
    check_database,
    get_shipments,
    get_shipment,
    get_shipment_events
)

from detector import detect_anomaly


load_dotenv()

app = Flask(__name__)


# ==================================================
# Server configuration
# ==================================================

SERVER_NAME = os.getenv(
    "APP_SERVER_NAME",
    socket.gethostname()
)

CACHE_TTL = int(
    os.getenv("CACHE_TTL", "60")
)

CACHE_ENABLED = (
    os.getenv("CACHE_ENABLED", "true").lower()
    == "true"
)


# ==================================================
# Redis configuration
# ==================================================

redis_client = redis.Redis(
    host=os.getenv("REDIS_HOST", "127.0.0.1"),
    port=int(os.getenv("REDIS_PORT", "6379")),
    password=os.getenv("REDIS_PASSWORD"),
    db=int(os.getenv("REDIS_DB", "0")),
    decode_responses=True,
    socket_connect_timeout=1,
    socket_timeout=1
)


# ==================================================
# Prometheus metrics
# ==================================================

REQUEST_COUNT = Counter(
    "delivery_http_requests_total",
    "Total HTTP requests",
    ["method", "endpoint", "status"]
)

REQUEST_LATENCY = Histogram(
    "delivery_http_request_duration_seconds",
    "HTTP request duration",
    ["method", "endpoint"]
)

CACHE_HITS = Counter(
    "delivery_cache_hits_total",
    "Total Redis cache hits"
)

CACHE_MISSES = Counter(
    "delivery_cache_misses_total",
    "Total Redis cache misses"
)

CACHE_ERRORS = Counter(
    "delivery_cache_errors_total",
    "Total Redis operation errors"
)

DB_ERRORS = Counter(
    "delivery_database_errors_total",
    "Total database operation errors"
)

DB_UP = Gauge(
    "delivery_database_up",
    "Database availability"
)

REDIS_UP = Gauge(
    "delivery_redis_up",
    "Redis availability"
)

SHIPMENT_COUNT = Gauge(
    "delivery_shipments_total",
    "Number of shipments by risk level",
    ["level"]
)


# ==================================================
# Serialization
# ==================================================

def json_default(value):

    if isinstance(value, datetime):
        return value.isoformat()

    raise TypeError(
        f"Unsupported type: {type(value)}"
    )


def serialize(data):

    return json.loads(
        json.dumps(
            data,
            default=json_default,
            ensure_ascii=False
        )
    )


# ==================================================
# Redis cache functions
# ==================================================

def cache_get(key):

    if not CACHE_ENABLED:
        return None

    try:
        value = redis_client.get(key)

        if value is None:
            CACHE_MISSES.inc()
            return None

        CACHE_HITS.inc()

        return json.loads(value)

    except (redis.RedisError, ValueError):
        CACHE_ERRORS.inc()
        return None


def cache_set(key, value):

    if not CACHE_ENABLED:
        return

    try:
        redis_client.setex(
            key,
            CACHE_TTL,
            json.dumps(
                value,
                default=json_default,
                ensure_ascii=False
            )
        )

    except redis.RedisError:
        CACHE_ERRORS.inc()


# ==================================================
# Shipment processing
# ==================================================

def build_shipment_result(shipment):

    history = get_shipment_events(
        shipment["id"]
    )

    result = detect_anomaly(
        shipment,
        history
    )

    data = dict(shipment)

    data["anomaly"] = result
    data["history"] = history

    return serialize(data)


def load_shipments():

    cache_key = "delivery:shipments:v1"

    cached = cache_get(cache_key)

    if cached is not None:
        return cached, "HIT"

    try:
        shipments = get_shipments()

        results = [
            build_shipment_result(shipment)
            for shipment in shipments
        ]

    except Exception:
        DB_ERRORS.inc()
        raise

    cache_set(cache_key, results)

    return results, (
        "MISS" if CACHE_ENABLED else "BYPASS"
    )


def load_shipment_detail(tracking_number):

    cache_key = (
        f"delivery:shipment:v1:{tracking_number}"
    )

    cached = cache_get(cache_key)

    if cached is not None:
        return cached, "HIT"

    try:
        shipment = get_shipment(
            tracking_number
        )

        if shipment is None:
            return None, "MISS"

        result = build_shipment_result(
            shipment
        )

    except Exception:
        DB_ERRORS.inc()
        raise

    cache_set(cache_key, result)

    return result, (
        "MISS" if CACHE_ENABLED else "BYPASS"
    )


def build_summary(shipments):

    summary = {
        "total": len(shipments),
        "NORMAL": 0,
        "WARNING": 0,
        "CRITICAL": 0
    }

    for shipment in shipments:

        level = shipment["anomaly"]["level"]

        if level in summary:
            summary[level] += 1

    for level in (
        "NORMAL",
        "WARNING",
        "CRITICAL"
    ):
        SHIPMENT_COUNT.labels(
            level=level
        ).set(summary[level])

    return summary


def load_summary():

    cache_key = "delivery:summary:v1"

    cached = cache_get(cache_key)

    if cached is not None:

        for level in (
            "NORMAL",
            "WARNING",
            "CRITICAL"
        ):
            SHIPMENT_COUNT.labels(
                level=level
            ).set(cached[level])

        return cached, "HIT"

    shipments, _ = load_shipments()

    summary = build_summary(shipments)

    cache_set(cache_key, summary)

    return summary, (
        "MISS" if CACHE_ENABLED else "BYPASS"
    )

# ==================================================
# HTTP request monitoring
# ==================================================

@app.before_request
def before_request():

    g.start_time = time.perf_counter()
    g.cache_status = "N/A"


@app.after_request
def after_request(response):

    duration = (
        time.perf_counter() - g.start_time
    )

    endpoint = request.endpoint or "unknown"

    if endpoint != "metrics":

        REQUEST_COUNT.labels(
            method=request.method,
            endpoint=endpoint,
            status=str(response.status_code)
        ).inc()

        REQUEST_LATENCY.labels(
            method=request.method,
            endpoint=endpoint
        ).observe(duration)

    response.headers["X-Backend-Server"] = (
        SERVER_NAME
    )

    response.headers["X-Cache"] = (
        g.cache_status
    )

    response.headers["X-Response-Time"] = (
        f"{duration * 1000:.3f}ms"
    )

    return response


# ==================================================
# Web dashboard
# ==================================================

@app.route("/")
def index():

    shipments, cache_status = load_shipments()

    g.cache_status = cache_status

    summary = build_summary(shipments)

    return render_template(
        "index.html",
        shipments=shipments,
        summary=summary,
        server_name=SERVER_NAME,
        cache_status=cache_status,
        generated_at=datetime.now(
            timezone.utc
        ).isoformat()
    )


# ==================================================
# Shipment API
# ==================================================

@app.route("/api/shipments")
def api_shipments():

    shipments, cache_status = load_shipments()

    g.cache_status = cache_status

    level = request.args.get(
        "level", ""
    ).upper()

    if level in (
        "NORMAL",
        "WARNING",
        "CRITICAL"
    ):
        shipments = [
            shipment
            for shipment in shipments
            if shipment["anomaly"]["level"] == level
        ]

    return jsonify({
        "server": SERVER_NAME,
        "cache": cache_status,
        "total": len(shipments),
        "shipments": shipments
    })


@app.route("/api/shipments/<tracking_number>")
def api_shipment_detail(tracking_number):

    shipment, cache_status = (
        load_shipment_detail(tracking_number)
    )

    g.cache_status = cache_status

    if shipment is None:

        return jsonify({
            "error": "Shipment not found"
        }), 404

    return jsonify({
        "server": SERVER_NAME,
        "cache": cache_status,
        "shipment": shipment
    })


@app.route("/api/summary")
def api_summary():

    summary, cache_status = load_summary()

    g.cache_status = cache_status

    return jsonify({
        "server": SERVER_NAME,
        "cache": cache_status,
        "summary": summary
    })
# ==================================================
# Health check
# ==================================================

@app.route("/health")
def health():

    database_ok = False
    redis_ok = False

    try:
        database_ok = check_database()

    except Exception:
        DB_ERRORS.inc()

    try:
        redis_ok = bool(
            redis_client.ping()
        )

    except redis.RedisError:
        CACHE_ERRORS.inc()

    DB_UP.set(
        1 if database_ok else 0
    )

    REDIS_UP.set(
        1 if redis_ok else 0
    )

    if not database_ok:
        status = "unhealthy"
        status_code = 503

    elif not redis_ok:
        status = "degraded"
        status_code = 200

    else:
        status = "healthy"
        status_code = 200

    return jsonify({
        "status": status,
        "server": SERVER_NAME,
        "database": (
            "up" if database_ok else "down"
        ),
        "redis": (
            "up" if redis_ok else "down"
        ),
        "cache_enabled": CACHE_ENABLED,
        "timestamp": datetime.now(
            timezone.utc
        ).isoformat()
    }), status_code


# ==================================================
# Backend identification
# ==================================================

@app.route("/whoami")
def whoami():

    return jsonify({
        "server": SERVER_NAME,
        "hostname": socket.gethostname()
    })


# ==================================================
# Prometheus endpoint
# ==================================================

@app.route("/metrics")
def metrics():

    return Response(
        generate_latest(),
        content_type=CONTENT_TYPE_LATEST
    )


# ==================================================
# Error handling
# ==================================================

@app.errorhandler(500)
def internal_error(error):

    return jsonify({
        "error": "Internal server error",
        "server": SERVER_NAME
    }), 500


# ==================================================
# Local development entry point
# ==================================================



# ==================================================
# Shipment CRUD configuration
# ==================================================

import re
from psycopg2.errors import UniqueViolation

from database import (
    create_shipment,
    update_shipment,
    delete_shipment
)


VALID_SHIPMENT_STATUSES = {
    "SHIPPED",
    "IN_TRANSIT",
    "CUSTOMS_PROCESSING",
    "CUSTOMS_COMPLETED",
    "CUSTOMS_CANCELLED",
    "CUSTOMS_HOLD",
    "DOCUMENT_REQUIRED",
    "OUT_FOR_DELIVERY",
    "DELIVERED",
    "DELIVERY_FAILED",
    "RETURNED",
    "LOST"
}


# ==================================================
# Input validation
# ==================================================

def validate_text(data, key, max_length, required=False):

    value = data.get(key)

    if value is None:
        if required:
            raise ValueError(f"{key} is required")
        return None

    if not isinstance(value, str):
        raise ValueError(f"{key} must be a string")

    value = value.strip()

    if not value:
        if required:
            raise ValueError(f"{key} is required")
        return None

    if len(value) > max_length:
        raise ValueError(
            f"{key} must not exceed {max_length} characters"
        )

    return value


def validate_datetime(data, key):

    value = data.get(key)

    if not isinstance(value, str) or not value.strip():
        raise ValueError(f"{key} is required")

    try:
        parsed = datetime.fromisoformat(
            value.replace("Z", "+00:00")
        )

    except ValueError:
        raise ValueError(
            f"{key} must use ISO 8601 datetime format"
        )

    if parsed.tzinfo is None:
        raise ValueError(
            f"{key} must include a timezone"
        )

    return parsed.astimezone(timezone.utc)


def validate_shipment_data(payload, tracking_number=None):

    if not isinstance(payload, dict):
        raise ValueError("JSON object is required")

    if tracking_number is None:

        tracking_number = validate_text(
            payload,
            "tracking_number",
            100,
            required=True
        )

        if not re.fullmatch(
            r"[A-Za-z0-9_-]+",
            tracking_number
        ):
            raise ValueError(
                "Invalid tracking number format"
            )

    elif (
        "tracking_number" in payload
        and payload["tracking_number"] != tracking_number
    ):
        raise ValueError(
            "Tracking number cannot be changed"
        )

    status = validate_text(
        payload,
        "status",
        50,
        required=True
    ).upper()

    if status not in VALID_SHIPMENT_STATUSES:
        raise ValueError("Invalid shipment status")

    shipped_at = validate_datetime(
        payload,
        "shipped_at"
    )

    updated_at = validate_datetime(
        payload,
        "updated_at"
    )

    now = datetime.now(timezone.utc)

    if shipped_at > updated_at:
        raise ValueError(
            "Updated time cannot precede shipped time"
        )

    if shipped_at > now or updated_at > now:
        raise ValueError(
            "Shipment timestamps cannot be in the future"
        )

    return {
        "tracking_number": tracking_number,

        "carrier": validate_text(
            payload, "carrier", 100, required=True
        ),

        "origin_country": validate_text(
            payload, "origin_country", 50
        ),

        "destination_country": validate_text(
            payload, "destination_country", 50
        ),

        "status": status,
        "shipped_at": shipped_at,
        "updated_at": updated_at,

        "location": validate_text(
            payload, "location", 200
        ),

        "description": validate_text(
            payload, "description", 2000
        )
    }


# ==================================================
# Redis cache invalidation
# ==================================================

def invalidate_shipment_cache(tracking_number):

    keys = [
        "delivery:shipments:v1",
        "delivery:summary:v1",
        f"delivery:shipment:v1:{tracking_number}"
    ]

    try:
        redis_client.delete(*keys)
        return True

    except redis.RedisError:
        CACHE_ERRORS.inc()

        app.logger.warning(
            "Shipment cache invalidation failed"
        )

        return False


def mutation_response(message, shipment, status_code):

    tracking_number = shipment["tracking_number"]

    cache_invalidated = invalidate_shipment_cache(
        tracking_number
    )

    g.cache_status = "INVALIDATED" if (
        cache_invalidated
    ) else "INVALIDATION_FAILED"

    return jsonify({
        "success": True,
        "message": message,
        "server": SERVER_NAME,
        "cache_invalidated": cache_invalidated,
        "shipment": serialize(shipment)
    }), status_code


# ==================================================
# Create shipment API
# ==================================================

@app.route("/api/shipments", methods=["POST"])
def api_create_shipment():

    try:
        payload = request.get_json(silent=True)

        data = validate_shipment_data(payload)

        shipment = create_shipment(data)

    except ValueError as error:

        return jsonify({
            "success": False,
            "error": str(error)
        }), 400

    except UniqueViolation:

        return jsonify({
            "success": False,
            "error": "Tracking number already exists"
        }), 409

    except Exception:

        DB_ERRORS.inc()

        app.logger.exception(
            "Shipment creation failed"
        )

        return jsonify({
            "success": False,
            "error": "Shipment creation failed"
        }), 500

    return mutation_response(
        "Shipment created successfully",
        shipment,
        201
    )


# ==================================================
# Update shipment API
# ==================================================

@app.route(
    "/api/shipments/<tracking_number>",
    methods=["PUT"]
)
def api_update_shipment(tracking_number):

    try:
        payload = request.get_json(silent=True)

        data = validate_shipment_data(
            payload,
            tracking_number
        )

        shipment = update_shipment(
            tracking_number,
            data
        )

        if shipment is None:

            return jsonify({
                "success": False,
                "error": "Shipment not found"
            }), 404

    except ValueError as error:

        return jsonify({
            "success": False,
            "error": str(error)
        }), 400

    except Exception:

        DB_ERRORS.inc()

        app.logger.exception(
            "Shipment update failed"
        )

        return jsonify({
            "success": False,
            "error": "Shipment update failed"
        }), 500

    return mutation_response(
        "Shipment updated successfully",
        shipment,
        200
    )


# ==================================================
# Delete shipment API
# ==================================================

@app.route(
    "/api/shipments/<tracking_number>",
    methods=["DELETE"]
)
def api_delete_shipment(tracking_number):

    try:
        shipment = delete_shipment(
            tracking_number
        )

        if shipment is None:

            return jsonify({
                "success": False,
                "error": "Shipment not found"
            }), 404

    except Exception:

        DB_ERRORS.inc()

        app.logger.exception(
            "Shipment deletion failed"
        )

        return jsonify({
            "success": False,
            "error": "Shipment deletion failed"
        }), 500

    return mutation_response(
        "Shipment deleted successfully",
        shipment,
        200
    )


# ==================================================
# Local development entry point
# ==================================================

if __name__ == "__main__":

    app.run(
        host="0.0.0.0",
        port=int(os.getenv("APP_PORT", "8000")),
        debug=False
    )
