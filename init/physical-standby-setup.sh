#!/bin/bash
set -e

PGDATA="/var/lib/postgresql/18/docker"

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

# Add application_name to existing primary_conninfo (written by pg_basebackup -R)
sed -i "s|primary_conninfo = '\(.*\)'|primary_conninfo = '\1 application_name=standby1'|" "$PGDATA/postgresql.auto.conf"

echo "Standby ready, starting PostgreSQL..."
exec postgres
