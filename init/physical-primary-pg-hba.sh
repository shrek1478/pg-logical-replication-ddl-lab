#!/bin/bash
set -e
psql -U postgres -c "CREATE ROLE replicator WITH REPLICATION LOGIN PASSWORD 'replicator';"
echo "host replication replicator all md5" >> "$PGDATA/pg_hba.conf"
pg_ctl reload -D "$PGDATA"
