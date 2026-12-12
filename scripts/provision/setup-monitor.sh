
#!/usr/bin/env bash

set -euo pipefail

echo "========================================"
echo "Delivery Monitor - Prometheus Setup"
echo "========================================"

BASE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_FILE="$BASE_DIR/prometheus.yml"

# Verify deployment configuration
if [[ ! -f "$CONFIG_FILE" ]]; then
    echo "ERROR: Missing Prometheus configuration"
    exit 1
fi

# Reject unresolved configuration placeholders
if grep -q '{{' "$CONFIG_FILE"; then
    echo "ERROR: Unresolved configuration placeholders"
    exit 1
fi

# Install Prometheus
sudo apt-get update

sudo env DEBIAN_FRONTEND=noninteractive \
    apt-get install -y prometheus

# Validate configuration before installation
echo "===== Prometheus Configuration Check ====="

promtool check config "$CONFIG_FILE"

# Back up original configuration
if [[ ! -f /etc/prometheus/prometheus.yml.original ]]; then
    sudo cp /etc/prometheus/prometheus.yml \
        /etc/prometheus/prometheus.yml.original
fi

# Install monitoring configuration
sudo install -o root -g prometheus -m 640 \
    "$CONFIG_FILE" \
    /etc/prometheus/prometheus.yml

# Validate installed configuration
sudo -u prometheus promtool check config \
    /etc/prometheus/prometheus.yml

# Enable and restart Prometheus
sudo systemctl enable prometheus
sudo systemctl restart prometheus

# Wait for Prometheus startup
echo "===== Prometheus Readiness Check ====="

READY=0

for attempt in $(seq 1 30); do
    if curl --fail --silent --max-time 3 \
        http://127.0.0.1:9090/-/ready \
        -o /dev/null; then

        READY=1
        break
    fi

    sleep 2
done

if [[ "$READY" -ne 1 ]]; then
    echo "ERROR: Prometheus readiness check failed"
    exit 1
fi

# Verify service status
echo "===== Prometheus Service Status ====="

sudo systemctl is-active prometheus
sudo systemctl is-enabled prometheus

# Verify listening port
echo "===== Prometheus Listening Port ====="

sudo ss -lntp 'sport = :9090'

# Verify monitoring targets
echo "===== Monitoring Targets Check ====="

python3 <<'PYTHON'
import json
import time
import urllib.request

url = "http://127.0.0.1:9090/api/v1/targets"

expected = {
    "delivery-monitor-app": 2,
    "delivery-monitor-node": 6,
}

for attempt in range(30):
    try:
        with urllib.request.urlopen(url, timeout=5) as response:
            data = json.load(response)

        targets = data["data"]["activeTargets"]
        counts = {job: 0 for job in expected}
        healthy = {job: 0 for job in expected}

        for target in targets:
            job = target["labels"].get("job")

            if job in expected:
                counts[job] += 1

                if target["health"] == "up":
                    healthy[job] += 1

        if counts == expected and healthy == expected:
            for job in expected:
                print(f"{job}: {healthy[job]}/{expected[job]} UP")

            print("All required monitoring targets: OK")
            break

    except Exception as error:
        print(f"Waiting for monitoring targets: {error}")

    time.sleep(5)

else:
    raise SystemExit("ERROR: Monitoring targets are not healthy")
PYTHON

echo "========================================"
echo "Prometheus setup completed"
echo "========================================"
