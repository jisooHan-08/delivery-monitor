
#!/usr/bin/env bash

set -euo pipefail

echo "========================================"
echo "Delivery Monitor - Common Server Setup"
echo "========================================"

export DEBIAN_FRONTEND=noninteractive

# Update package index
sudo apt-get update

# Install common packages
sudo apt-get install -y \
    curl \
    ca-certificates \
    prometheus-node-exporter

# Enable and start Node Exporter
sudo systemctl enable --now prometheus-node-exporter

# Verify service status
echo "===== Node Exporter Status ====="

sudo systemctl is-active prometheus-node-exporter
sudo systemctl is-enabled prometheus-node-exporter

# Verify metrics endpoint
echo "===== Node Exporter Metrics Check ====="

curl --fail --silent --show-error \
    --max-time 10 \
    http://127.0.0.1:9100/metrics \
    -o /dev/null

echo "Node Exporter metrics endpoint: OK"

echo "========================================"
echo "Common server setup completed"
echo "========================================"
