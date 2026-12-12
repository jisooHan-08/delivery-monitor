
#!/usr/bin/env bash

set -euo pipefail

echo "========================================"
echo "Delivery Monitor - PostgreSQL Setup"
echo "========================================"

BASE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PASSWORD_FILE="$BASE_DIR/db_password"

# Verify required deployment files
for file in delivery-monitor.conf pg_hba.conf init.sql db_password; do
    if [[ ! -f "$BASE_DIR/$file" ]]; then
        echo "ERROR: Missing deployment file: $file"
        exit 1
    fi
done

# Remove temporary password file on exit
trap 'rm -f "$PASSWORD_FILE"; unset DB_PASSWORD' EXIT

chmod 600 "$PASSWORD_FILE"

DB_PASSWORD="$(cat "$PASSWORD_FILE")"

if [[ -z "$DB_PASSWORD" ]]; then
    echo "ERROR: Database password is empty"
    exit 1
fi

# Require a generated hexadecimal deployment password
if [[ ! "$DB_PASSWORD" =~ ^[a-fA-F0-9]{32,128}$ ]]; then
    echo "ERROR: Invalid deployment password format"
    exit 1
fi

# Reject unresolved configuration placeholders
if grep -q '{{' \
    "$BASE_DIR/delivery-monitor.conf" \
    "$BASE_DIR/pg_hba.conf"; then

    echo "ERROR: Unresolved configuration placeholders"
    exit 1
fi

# Install PostgreSQL
sudo apt-get update

sudo env DEBIAN_FRONTEND=noninteractive \
    apt-get install -y postgresql-16 postgresql-client-16

# Start PostgreSQL
sudo systemctl enable --now postgresql

PG_CONFIG="/etc/postgresql/16/main"

# Back up original configuration
if [[ ! -f "$PG_CONFIG/pg_hba.conf.original" ]]; then
    sudo cp "$PG_CONFIG/pg_hba.conf" \
        "$PG_CONFIG/pg_hba.conf.original"
fi

# Install PostgreSQL configuration
sudo install -d -m 755 "$PG_CONFIG/conf.d"

sudo install -o postgres -g postgres -m 644 \
    "$BASE_DIR/delivery-monitor.conf" \
    "$PG_CONFIG/conf.d/delivery-monitor.conf"

sudo install -o postgres -g postgres -m 640 \
    "$BASE_DIR/pg_hba.conf" \
    "$PG_CONFIG/pg_hba.conf"

# Restart PostgreSQL
sudo systemctl restart postgresql

# Create application role if missing
sudo -u postgres psql -v ON_ERROR_STOP=1 <<'SQL'
SELECT 'CREATE ROLE delivery_user LOGIN'
WHERE NOT EXISTS (
    SELECT 1 FROM pg_roles
    WHERE rolname = 'delivery_user'
)
\gexec
SQL

# Set application password through standard input
printf '%s\n%s\n' "$DB_PASSWORD" "$DB_PASSWORD" | \
    sudo -u postgres psql \
        -v ON_ERROR_STOP=1 \
        -c '\password delivery_user'

# Verify password authentication
PGPASSWORD="$DB_PASSWORD" psql \
    -h 127.0.0.1 \
    -U delivery_user \
    -d postgres \
    -v ON_ERROR_STOP=1 \
    -Atc 'SELECT 1' > /dev/null

# Remove temporary credentials
unset DB_PASSWORD
rm -f "$PASSWORD_FILE"

# Create application database if missing
sudo -u postgres psql -v ON_ERROR_STOP=1 <<'SQL'
SELECT 'CREATE DATABASE delivery_monitor OWNER delivery_user'
WHERE NOT EXISTS (
    SELECT 1 FROM pg_database
    WHERE datname = 'delivery_monitor'
)
\gexec
SQL

# Initialize database schema
sudo -u postgres psql \
    -v ON_ERROR_STOP=1 \
    -d delivery_monitor <<SQL
SET ROLE delivery_user;
$(cat "$BASE_DIR/init.sql")
SQL

# Verify database service
echo "===== PostgreSQL Status ====="

sudo systemctl is-active postgresql
sudo systemctl is-enabled postgresql

pg_isready -h 127.0.0.1 -p 5432

# Verify database schema
echo "===== Database Tables ====="

sudo -u postgres psql \
    -d delivery_monitor \
    -c '\dt'

# Verify database configuration
echo "===== PostgreSQL Configuration ====="

sudo -u postgres psql -c \
    "SHOW listen_addresses; SHOW port; SHOW max_connections; SHOW shared_buffers;"

echo "========================================"
echo "PostgreSQL setup completed"
echo "========================================"
