
#!/usr/bin/env bash

set -euo pipefail

echo "========================================"
echo "Delivery Monitor - Application Setup"
echo "========================================"

BASE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SOURCE_DIR="$BASE_DIR/app"
APP_DIR="/home/ubuntu/delivery-monitor"
SERVICE_FILE="$BASE_DIR/delivery-monitor.service"

# Verify required application files
for file in app.py database.py detector.py requirements.txt init.sql seed.py .env; do
    if [[ ! -f "$SOURCE_DIR/$file" ]]; then
        echo "ERROR: Missing application file: $file"
        exit 1
    fi
done

# Verify web interface files
for file in static/style.css static/dashboard.js templates/index.html; do
    if [[ ! -f "$SOURCE_DIR/$file" ]]; then
        echo "ERROR: Missing web interface file: $file"
        exit 1
    fi
done

# Verify systemd service configuration
if [[ ! -f "$SERVICE_FILE" ]]; then
    echo "ERROR: Missing Gunicorn service file"
    exit 1
fi

# Reject unresolved environment placeholders
if grep -q '{{' "$SOURCE_DIR/.env"; then
    echo "ERROR: Unresolved environment placeholders"
    exit 1
fi

# Install Python packages
sudo apt-get update

sudo env DEBIAN_FRONTEND=noninteractive \
    apt-get install -y python3 python3-pip python3-venv

# Create application directories
sudo install -d -o ubuntu -g ubuntu -m 755 \
    "$APP_DIR" \
    "$APP_DIR/static" \
    "$APP_DIR/templates"

# Deploy application source files
for file in app.py database.py detector.py requirements.txt init.sql seed.py; do
    sudo install -o ubuntu -g ubuntu -m 644 \
        "$SOURCE_DIR/$file" "$APP_DIR/$file"
done

# Deploy web interface
sudo cp -a "$SOURCE_DIR/static/." "$APP_DIR/static/"
sudo cp -a "$SOURCE_DIR/templates/." "$APP_DIR/templates/"

sudo chown -R ubuntu:ubuntu \
    "$APP_DIR/static" \
    "$APP_DIR/templates"

# Install environment configuration securely
sudo install -o ubuntu -g ubuntu -m 600 \
    "$SOURCE_DIR/.env" "$APP_DIR/.env"

# Create Python virtual environment
sudo -u ubuntu python3 -m venv "$APP_DIR/.venv"

# Install Python dependencies
sudo -u ubuntu "$APP_DIR/.venv/bin/python" \
    -m pip install -r "$APP_DIR/requirements.txt"

# Verify Python source syntax
sudo -u ubuntu "$APP_DIR/.venv/bin/python" \
    -m py_compile \
    "$APP_DIR/app.py" \
    "$APP_DIR/database.py" \
    "$APP_DIR/detector.py"

# Install Gunicorn systemd service
sudo install -o root -g root -m 644 \
    "$SERVICE_FILE" \
    /etc/systemd/system/delivery-monitor.service

# Validate systemd service configuration
sudo systemd-analyze verify \
    /etc/systemd/system/delivery-monitor.service

# Enable and restart application service
sudo systemctl daemon-reload
sudo systemctl enable delivery-monitor
sudo systemctl restart delivery-monitor

# Wait for application startup
echo "===== Application Health Check ====="

HEALTH_OK=0

for attempt in $(seq 1 30); do
    if curl --fail --silent --max-time 3 \
        http://127.0.0.1:8000/health \
        -o /dev/null; then

        HEALTH_OK=1
        break
    fi

    sleep 2
done

if [[ "$HEALTH_OK" -ne 1 ]]; then
    echo "ERROR: Application health check failed"
    exit 1
fi

# Verify application service
echo "===== Gunicorn Service Status ====="

sudo systemctl is-active delivery-monitor
sudo systemctl is-enabled delivery-monitor

# Verify Prometheus metrics endpoint
echo "===== Application Metrics Check ====="

curl --fail --silent --show-error \
    --max-time 10 \
    http://127.0.0.1:8000/metrics \
    -o /dev/null

# Verify summary API
echo "===== Summary API Check ====="

curl --fail --silent --show-error \
    --max-time 10 \
    http://127.0.0.1:8000/api/summary

echo

echo "========================================"
echo "Application setup completed"
echo "========================================"
