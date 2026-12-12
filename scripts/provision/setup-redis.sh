
#!/usr/bin/env bash

set -euo pipefail

echo "========================================"
echo "Delivery Monitor - Redis Setup"
echo "========================================"

# Deployment files directory
BASE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_FILE="$BASE_DIR/delivery-monitor.conf"

# Verify deployment configuration
if [[ ! -f "$CONFIG_FILE" ]]; then
    echo "ERROR: Missing Redis configuration"
    exit 1
fi

# Reject unresolved configuration placeholders
if grep -q '{{' "$CONFIG_FILE"; then
    echo "ERROR: Unresolved configuration placeholders"
    exit 1
fi

# Install Redis
sudo apt-get update

sudo env DEBIAN_FRONTEND=noninteractive \
    apt-get install -y redis-server redis-tools

REDIS_CONFIG="/etc/redis/redis.conf"

# Back up original configuration
if [[ ! -f "${REDIS_CONFIG}.original" ]]; then
    sudo cp "$REDIS_CONFIG" "${REDIS_CONFIG}.original"
    sudo chmod 640 "${REDIS_CONFIG}.original"
fi

# Install project-specific configuration
sudo install -o root -g redis -m 640 \
    "$CONFIG_FILE" \
    /etc/redis/delivery-monitor.conf

# Include project configuration at the end
if ! sudo grep -Fxq \
    'include /etc/redis/delivery-monitor.conf' \
    "$REDIS_CONFIG"; then

    printf '\ninclude /etc/redis/delivery-monitor.conf\n' | \
        sudo tee -a "$REDIS_CONFIG" >/dev/null
fi

# Enable and restart Redis
sudo systemctl enable redis-server
sudo systemctl restart redis-server

# Verify service status
echo "===== Redis Service Status ====="

sudo systemctl is-active redis-server
sudo systemctl is-enabled redis-server

# Verify listening port
echo "===== Redis Listening Port ====="

sudo ss -lntp 'sport = :6379'

# Verify password authentication is required
echo "===== Redis Authentication Check ====="

AUTH_RESULT="$(env -u REDISCLI_AUTH \
    redis-cli -h 127.0.0.1 -p 6379 PING 2>&1 || true)"

if [[ "$AUTH_RESULT" == *"NOAUTH"* ]]; then
    echo "Redis password authentication: OK"
else
    echo "ERROR: Redis authentication check failed"
    exit 1
fi

echo "========================================"
echo "Redis setup completed"
echo "========================================"
