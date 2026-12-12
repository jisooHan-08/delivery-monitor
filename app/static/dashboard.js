"use strict";

const dialog = document.getElementById("shipment-dialog");
const form = document.getElementById("shipment-form");
const formTitle = document.getElementById("form-title");
const formError = document.getElementById("form-error");
const saveButton = document.getElementById("save-button");
const notification = document.getElementById("notification");

let editingTracking = null;

function toKSTInput(value) {
    const date = new Date(value);

    if (Number.isNaN(date.getTime())) {
        return "";
    }

    return new Date(
        date.getTime() + 9 * 60 * 60 * 1000
    ).toISOString().slice(0, 16);
}

function fromKSTInput(value) {
    return new Date(value + ":00+09:00").toISOString();
}

function showNotification(message) {
    notification.textContent = message;
    notification.hidden = false;

    setTimeout(() => {
        notification.hidden = true;
    }, 5000);
}

function showError(message) {
    formError.textContent = message;
    formError.hidden = false;
}

function clearError() {
    formError.textContent = "";
    formError.hidden = true;
}

async function requestJSON(url, options = {}) {
    const response = await fetch(url, {
        cache: "no-store",
        ...options
    });

    let data;

    try {
        data = await response.json();
    } catch {
        throw new Error("서버 응답을 처리할 수 없습니다.");
    }

    if (!response.ok || data.success === false) {
        throw new Error(
            data.error || `HTTP ${response.status}`
        );
    }

    return data;
}

function refreshDashboard(message, data) {
    if (data.cache_invalidated === false) {
        message += " (캐시 무효화 실패: 최신 정보 반영이 지연될 수 있습니다.)";
    }

    sessionStorage.setItem("delivery-notification", message);
    window.location.reload();
}

function openCreateDialog() {
    editingTracking = null;

    form.reset();
    clearError();

    formTitle.textContent = "신규 배송 등록";
    saveButton.textContent = "배송 등록";

    form.elements.tracking_number.readOnly = false;
    form.elements.origin_country.value = "China";
    form.elements.destination_country.value = "South Korea";

    const now = new Date();

    form.elements.shipped_at.value = toKSTInput(now);
    form.elements.updated_at.value = toKSTInput(now);

    dialog.showModal();
}

async function openEditDialog(tracking) {
    try {
        const data = await requestJSON(
            `/api/shipments/${encodeURIComponent(tracking)}`
        );

        const shipment = data.shipment;

        editingTracking = tracking;

        form.reset();
        clearError();

        formTitle.textContent = "배송 정보 수정";
        saveButton.textContent = "변경 사항 저장";

        form.elements.tracking_number.value =
            shipment.tracking_number;

        form.elements.tracking_number.readOnly = true;

        form.elements.carrier.value =
            shipment.carrier || "";

        form.elements.origin_country.value =
            shipment.origin_country || "";

        form.elements.destination_country.value =
            shipment.destination_country || "";

        form.elements.status.value = shipment.status;

        form.elements.shipped_at.value =
            toKSTInput(shipment.shipped_at);

        form.elements.updated_at.value =
            toKSTInput(new Date());

        const history = shipment.history || [];
        const latest = history[history.length - 1];

        form.elements.location.value =
            latest?.location || "";

        form.elements.description.value = "";

        dialog.showModal();

    } catch (error) {
        showNotification(error.message);
    }
}

document.getElementById("create-button")
    .addEventListener("click", openCreateDialog);

document.getElementById("close-dialog")
    .addEventListener("click", () => dialog.close());

document.getElementById("cancel-dialog")
    .addEventListener("click", () => dialog.close());

document.querySelectorAll(".edit-button")
    .forEach(button => {
        button.addEventListener("click", () => {
            openEditDialog(button.dataset.tracking);
        });
    });

form.addEventListener("submit", async event => {
    event.preventDefault();
    clearError();

    const payload = Object.fromEntries(
        new FormData(form).entries()
    );

    try {
        payload.shipped_at = fromKSTInput(payload.shipped_at);
        payload.updated_at = fromKSTInput(payload.updated_at);

        if (new Date(payload.updated_at) <
            new Date(payload.shipped_at)) {
            throw new Error(
                "최근 갱신 일시는 발송 일시보다 빠를 수 없습니다."
            );
        }

        saveButton.disabled = true;

        const url = editingTracking
            ? `/api/shipments/${encodeURIComponent(editingTracking)}`
            : "/api/shipments";

        const data = await requestJSON(url, {
            method: editingTracking ? "PUT" : "POST",
            headers: {
                "Content-Type": "application/json"
            },
            body: JSON.stringify(payload)
        });

        refreshDashboard(
            editingTracking
                ? "배송 정보가 정상적으로 수정되었습니다."
                : "신규 배송 정보가 정상적으로 등록되었습니다.",
            data
        );

    } catch (error) {
        showError(error.message);

    } finally {
        saveButton.disabled = false;
    }
});

document.querySelectorAll(".delete-button")
    .forEach(button => {

        button.addEventListener("click", async () => {

            const tracking = button.dataset.tracking;

            const confirmed = window.confirm(
                `${tracking} 배송 정보를 삭제하시겠습니까?\n` +
                "관련 배송 이력도 함께 삭제됩니다."
            );

            if (!confirmed) {
                return;
            }

            button.disabled = true;

            try {
                const data = await requestJSON(
                    `/api/shipments/${encodeURIComponent(tracking)}`,
                    { method: "DELETE" }
                );

                refreshDashboard(
                    "배송 정보가 정상적으로 삭제되었습니다.",
                    data
                );

            } catch (error) {
                showNotification(error.message);

            } finally {
                button.disabled = false;
            }
        });
    });

function setMonitor(id, value, className = "") {
    const element = document.getElementById(id);
    element.textContent = value;
    element.className = className;
}

async function refreshMonitoring() {
    try {
        const response = await fetch("/health", {
            cache: "no-store"
        });

        const data = await response.json();

        if (!data.status) {
            throw new Error("Invalid health response");
        }

        setMonitor(
            "monitor-health",
            data.status.toUpperCase(),
            data.status === "healthy"
                ? "monitor-up"
                : data.status === "degraded"
                    ? "monitor-warning"
                    : "monitor-down"
        );

        setMonitor(
            "monitor-db",
            data.database.toUpperCase(),
            data.database === "up"
                ? "monitor-up"
                : "monitor-down"
        );

        setMonitor(
            "monitor-redis",
            data.redis.toUpperCase(),
            data.redis === "up"
                ? "monitor-up"
                : "monitor-down"
        );

        setMonitor("monitor-server", data.server);

        document.getElementById("monitor-time").textContent =
            "최근 상태 확인: " +
            new Date(data.timestamp).toLocaleString("ko-KR", {
                timeZone: "Asia/Seoul"
            }) +
            " (KST)";

    } catch {
        setMonitor("monitor-health", "UNREACHABLE", "monitor-down");
        setMonitor("monitor-db", "UNKNOWN");
        setMonitor("monitor-redis", "UNKNOWN");
        setMonitor("monitor-server", "UNKNOWN");

        document.getElementById("monitor-time").textContent =
            "시스템 상태 정보를 가져올 수 없습니다.";
    }
}

document.getElementById("monitor-refresh")
    .addEventListener("click", refreshMonitoring);

const previousMessage = sessionStorage.getItem(
    "delivery-notification"
);

if (previousMessage) {
    sessionStorage.removeItem("delivery-notification");
    showNotification(previousMessage);
}

refreshMonitoring();

