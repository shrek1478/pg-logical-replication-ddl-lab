#!/bin/bash
set -e

PGDATA="/var/lib/postgresql/data"

PG_OPTS="-c max_worker_processes=10 -c max_wal_senders=10 -c max_replication_slots=10"

if [ -s "$PGDATA/PG_VERSION" ]; then
    echo "Standby data directory already exists, starting..."
    exec postgres $PG_OPTS
fi

echo "Waiting for primary to be ready..."
until pg_isready -h pg-hybrid-primary -U postgres; do
    sleep 1
done
sleep 2

echo "Setting up .pgpass..."
echo "pg-hybrid-primary:5432:replication:replicator:replicator" > ~/.pgpass
chmod 600 ~/.pgpass

echo "Running pg_basebackup from primary..."
pg_basebackup -h pg-hybrid-primary -U replicator -D "$PGDATA" -Fp -Xs -P -R

# 修正 PGDATA 權限（Docker volume mount 可能導致權限不正確）
chmod 700 "$PGDATA"

# Add application_name to existing primary_conninfo (written by pg_basebackup -R)
sed -i "s|primary_conninfo = '\(.*\)'|primary_conninfo = '\1 application_name=standby1'|" "$PGDATA/postgresql.auto.conf"

echo "Standby ready, starting PostgreSQL..."
exec postgres $PG_OPTS
