from datetime import datetime, timezone


# Anomaly detection thresholds
CUSTOMS_DELAY_HOURS = 48
NO_UPDATE_HOURS = 72
DELIVERY_DELAY_DAYS = 14


# Delivery status definitions
CUSTOMS_COMPLETED = "CUSTOMS_COMPLETED"
CUSTOMS_CANCELLED = "CUSTOMS_CANCELLED"
CUSTOMS_HOLD = "CUSTOMS_HOLD"
CUSTOMS_PROCESSING = "CUSTOMS_PROCESSING"
DOCUMENT_REQUIRED = "DOCUMENT_REQUIRED"
DELIVERY_FAILED = "DELIVERY_FAILED"
RETURNED = "RETURNED"
LOST = "LOST"
DELIVERED = "DELIVERED"


def parse_datetime(value):
    """Convert a datetime value to UTC."""

    if isinstance(value, str):
        value = datetime.fromisoformat(
            value.replace("Z", "+00:00")
        )

    if value.tzinfo is None:
        value = value.replace(tzinfo=timezone.utc)

    return value.astimezone(timezone.utc)


def make_result(level, code, message, recommendation):
    """Create a standardized detection result."""

    return {
        "level": level,
        "code": code,
        "message": message,
        "recommendation": recommendation
    }


def detect_anomaly(shipment, history=None, now=None):
    """Detect abnormal international delivery conditions."""

    if history is None:
        history = []

    if now is None:
        now = datetime.now(timezone.utc)

    now = parse_datetime(now)

    status = shipment["status"]
    shipped_at = parse_datetime(shipment["shipped_at"])
    updated_at = parse_datetime(shipment["updated_at"])

    elapsed_hours = (
        now - updated_at
    ).total_seconds() / 3600

    elapsed_days = (
        now - shipped_at
    ).total_seconds() / 86400

    previous_statuses = [
        event["status"] for event in history
    ]

    # Rule 1: Delivery completed
    if status == DELIVERED:
        return make_result(
            "NORMAL",
            "DELIVERED",
            "배송이 정상적으로 완료되었습니다.",
            "추가 조치가 필요하지 않습니다."
        )

    # Rule 2: Customs clearance cancellation
    if status == CUSTOMS_CANCELLED:
        return make_result(
            "CRITICAL",
            "CUSTOMS_CANCELLED",
            "통관 완료 상태가 취소되었습니다.",
            "관세법인 또는 배송업체에 취소 사유를 문의하세요."
        )

    # Rule 3: Customs status regression
    if (
        CUSTOMS_COMPLETED in previous_statuses
        and status in (
            CUSTOMS_HOLD,
            CUSTOMS_PROCESSING,
            DOCUMENT_REQUIRED
        )
    ):
        return make_result(
            "CRITICAL",
            "CUSTOMS_REGRESSION",
            "통관 완료 이후 이전 통관 단계로 변경되었습니다.",
            "통관 상태 변경 사유와 추가 서류 필요 여부를 확인하세요."
        )

    # Rule 4: Customs hold or document request
    if status in (CUSTOMS_HOLD, DOCUMENT_REQUIRED):
        return make_result(
            "CRITICAL",
            "CUSTOMS_HOLD",
            "통관 보류 또는 보완 요구가 발생했습니다.",
            "관세법인에 문의하고 필요한 서류를 확인하세요."
        )

    # Rule 5: Delivery exceptions
    if status in (DELIVERY_FAILED, RETURNED, LOST):
        return make_result(
            "CRITICAL",
            "DELIVERY_EXCEPTION",
            "배송 실패, 반송 또는 분실 상태가 감지되었습니다.",
            "배송업체에 즉시 문의하세요."
        )

    # Rule 6: Customs processing delay
    if (
        status == CUSTOMS_PROCESSING
        and elapsed_hours >= CUSTOMS_DELAY_HOURS
    ):
        return make_result(
            "WARNING",
            "CUSTOMS_DELAY",
            "통관 상태가 48시간 이상 갱신되지 않았습니다.",
            "통관 진행 상황을 확인하세요."
        )

    # Rule 7: No tracking update
    if elapsed_hours >= NO_UPDATE_HOURS:
        return make_result(
            "WARNING",
            "NO_UPDATE",
            "배송 상태가 72시간 이상 갱신되지 않았습니다.",
            "배송업체에 현재 배송 위치를 문의하세요."
        )

    # Rule 8: Overall delivery delay
    if elapsed_days >= DELIVERY_DELAY_DAYS:
        return make_result(
            "WARNING",
            "DELIVERY_DELAY",
            "발송 후 14일 이상 배송이 완료되지 않았습니다.",
            "예상 배송 일정과 지연 사유를 확인하세요."
        )

    # Rule 9: Normal delivery
    return make_result(
        "NORMAL",
        "NORMAL",
        "현재 배송이 정상적으로 진행 중입니다.",
        "배송 상태를 지속적으로 확인하세요."
    )