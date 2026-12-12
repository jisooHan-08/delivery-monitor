
#!/usr/bin/env bash

set -euo pipefail

echo "========================================"
echo "Delivery Monitor - Load Balancer Setup"
echo "========================================"

BASE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Verify deployment configuration files
for file in nginx.conf delivery-monitor.conf; do
    if [[ ! -f "$BASE_DIR/$file" ]]; then
        echo "ERROR: Missing configuration file: $file"
        exit 1
    fi
done

# Reject unresolved configuration placeholders
if grep -q '{{' "$BASE_DIR/nginx.conf" "$BASE_DIR/delivery-monitor.conf"; then
    echo "ERROR: Unresolved configuration placeholders"
    exit 1
fi

# Install Nginx
sudo apt-get update

sudo env DEBIAN_FRONTEND=noninteractive \
    apt-get install -y nginx

# Back up original configuration
if [[ ! -f /etc/nginx/nginx.conf.original ]]; then
    sudo cp /etc/nginx/nginx.conf \
        /etc/nginx/nginx.conf.original
fi

# Install optimized Nginx configuration
sudo install -o root -g root -m 644 \
    "$BASE_DIR/nginx.conf" \
    /etc/nginx/nginx.conf

# Install load balancer configuration
sudo install -o root -g root -m 644 \
    "$BASE_DIR/delivery-monitor.conf" \
    /etc/nginx/sites-available/delivery-monitor

# Disable default website
sudo rm -f /etc/nginx/sites-enabled/default

# Enable delivery monitor website
sudo ln -sfn \
    /etc/nginx/sites-available/delivery-monitor \
    /etc/nginx/sites-enabled/delivery-monitor

# Validate Nginx configuration
echo "===== Nginx Configuration Check ====="

sudo nginx -t

# Enable and restart Nginx
sudo systemctl enable nginx
sudo systemctl restart nginx

# Verify service status
echo "===== Nginx Service Status ====="

sudo systemctl is-active nginx
sudo systemctl is-enabled nginx

# Verify performance configuration
echo "===== Nginx Performance Configuration ====="

sudo grep -E \
    '^[[:space:]]*(worker_processes|worker_rlimit_nofile|worker_connections)' \
    /etc/nginx/nginx.conf

# Verify load balancing configuration
echo "===== Backend Configuration ====="

sudo grep -E \
    '^[[:space:]]*(server .*:8000|keepalive|proxy_next_upstream)' \
    /etc/nginx/sites-available/delivery-monitor

# Verify listening port
echo "===== Nginx Listening Port ====="

sudo ss -lntp 'sport = :80'

# Verify application through load balancer
echo "===== Load Balancer Health Check ====="

curl --fail --silent --show-error \
    --max-time 10 \
    http://127.0.0.1/health

echo

# Verify backend distribution
echo "===== Backend Distribution Check ====="

for attempt in $(seq 1 6); do
    curl --fail --silent --show-error \
        --max-time 10 \
        http://127.0.0.1/api/summary

    echo
done

echo "========================================"
echo "Load balancer setup completed"
echo "========================================"
