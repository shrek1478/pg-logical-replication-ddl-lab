#!/bin/bash
set -e

PGDATA="/var/lib/postgresql/data"

if [ -s "$PGDATA/PG_VERSION" ]; then
    echo "Standby data directory already exists, starting..."
    exec postgres
fi

echo "Waiting for primary to be ready..."
until pg_isready -h pg-primary -U postgres; do
    sleep 1
done
sleep 2

echo "Setting up .pgpass..."
echo "pg-primary:5432:replication:replicator:replicator" > ~/.pgpass
chmod 600 ~/.pgpass

echo "Running pg_basebackup from primary..."
pg_basebackup -h pg-primary -U replicator -D "$PGDATA" -Fp -Xs -P -R

# Set application_name for synchronous replication
echo "primary_conninfo = 'host=pg-primary port=5432 user=replicator password=replicator application_name=standby1'" >> "$PGDATA/postgresql.auto.conf"

echo "Standby ready, starting PostgreSQL..."
exec postgres
