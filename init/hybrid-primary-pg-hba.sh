#!/bin/bash
set -e
# 建立 replicator 角色（給 Physical Replication standby 用）
psql -U postgres -c "CREATE ROLE replicator WITH REPLICATION LOGIN PASSWORD 'replicator';"
echo "host replication replicator all md5" >> "$PGDATA/pg_hba.conf"
pg_ctl reload -D "$PGDATA"
