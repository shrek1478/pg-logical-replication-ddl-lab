#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$PROJECT_DIR"

GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m'

# 預設使用原生 logical replication 的測試
TEST_DIR="tests"
TEST_LABEL="原生 Logical Replication"
COMPOSE_FILE="docker-compose.yml"

# 模式切換
if [ "${1:-}" = "--pglogical" ]; then
    TEST_DIR="tests-pglogical"
    TEST_LABEL="pglogical (replicate_ddl_command)"
    shift
elif [ "${1:-}" = "--pgl-ddl-deploy" ]; then
    TEST_DIR="tests-pgl-ddl-deploy"
    TEST_LABEL="pgl_ddl_deploy (自動 DDL replication, PG 17)"
    COMPOSE_FILE="docker-compose.pgl-ddl-deploy.yml"
    shift
fi

wait_for_replication() {
    echo "  等待 replication 同步 (5 秒)..."
    sleep 5
}

pub_exec() {
    docker exec pg-publisher psql -U postgres -d postgres "$@" 2>&1
}

sub_exec() {
    docker exec pg-subscriber psql -U postgres -d postgres "$@" 2>&1
}

check_subscriber_status() {
    echo ""
    if [ "$TEST_DIR" = "tests-pglogical" ] || [ "$TEST_DIR" = "tests-pgl-ddl-deploy" ]; then
        echo "  === Subscriber 端 pglogical subscription 狀態 ==="
        sub_exec -c "SELECT subscription_name, status, slot_name FROM pglogical.show_subscription_status();" || true
    else
        echo "  === Subscriber 端 subscription 狀態 ==="
        sub_exec -c "SELECT subname, subenabled, subslotname FROM pg_subscription;" || true
        echo ""
        echo "  === Subscriber 端 replication 狀態 ==="
        sub_exec -c "SELECT subname, pid, received_lsn, latest_end_lsn, last_msg_send_time FROM pg_stat_subscription;" || true
    fi
}

check_subscriber_data() {
    local table=$1
    echo ""
    echo "  === Subscriber 端 ${table} 資料 ==="
    sub_exec -c "SELECT * FROM ${table};" || echo "  [ERROR] 無法查詢 ${table}"
    echo ""
    echo "  === Publisher 端 ${table} 資料 ==="
    pub_exec -c "SELECT * FROM ${table};" || echo "  [ERROR] 無法查詢 ${table}"
}

check_subscriber_schema() {
    local table=$1
    echo ""
    echo "  === Subscriber 端 ${table} schema ==="
    sub_exec -c "\d ${table}" || echo "  [ERROR] 表 ${table} 不存在"
    echo ""
    echo "  === Publisher 端 ${table} schema ==="
    pub_exec -c "\d ${table}" || echo "  [ERROR] 表 ${table} 不存在"
}

check_subscriber_logs() {
    echo ""
    echo "  === Subscriber container 最近 log ==="
    docker logs pg-subscriber --tail 20 2>&1 | grep -i -E "error|conflict|mismatch|cannot|fail" || echo "  [OK] 無錯誤日誌"
}

reset_environment() {
    echo -e "${YELLOW}重建環境...${NC}"
    docker compose -f "$COMPOSE_FILE" down -v 2>/dev/null || true
    docker compose -f "$COMPOSE_FILE" up -d --build 2>&1
    echo "等待資料庫啟動..."

    # 等待 publisher 就緒
    until docker exec pg-publisher pg_isready -U postgres &>/dev/null; do sleep 1; done
    # 等待 subscriber 就緒
    until docker exec pg-subscriber pg_isready -U postgres &>/dev/null; do sleep 1; done

    # pglogical 模式: server 啟動後才能建立 subscription
    if [ "$TEST_DIR" = "tests-pglogical" ] || [ "$TEST_DIR" = "tests-pgl-ddl-deploy" ]; then
        echo "建立 pglogical subscription..."
        sleep 3
        sub_exec -c "SELECT pglogical.create_subscription(
            subscription_name := 'my_sub',
            provider_dsn := 'host=publisher port=5432 dbname=postgres user=postgres password=postgres'
        );" || echo -e "${RED}建立 subscription 失敗${NC}"
    fi

    # 等待初始同步完成
    echo "等待初始資料同步..."
    sleep 8

    echo -e "${GREEN}環境就緒${NC}"
    echo ""
}

run_test() {
    local test_num=$1
    local test_file=$2
    local test_name=$3
    local check_table=${4:-products}

    echo ""
    echo "============================================"
    echo -e "${YELLOW}測試 ${test_num}: ${test_name}${NC}"
    echo "============================================"

    reset_environment

    echo "  === 初始同步確認 ==="
    check_subscriber_data "$check_table"

    echo ""
    echo -e "  ${YELLOW}執行 DDL...${NC}"
    docker cp "${TEST_DIR}/${test_file}" pg-publisher:/tmp/test.sql
    pub_exec -f /tmp/test.sql || echo -e "  ${RED}[DDL 執行有錯誤]${NC}"

    wait_for_replication

    check_subscriber_schema "$check_table"
    check_subscriber_data "$check_table"
    check_subscriber_status
    check_subscriber_logs

    echo ""
    echo -e "${GREEN}測試 ${test_num} 完成${NC}"
    echo ""
}

# ===== 主流程 =====

echo "=========================================="
echo " PostgreSQL Logical Replication DDL 實驗"
echo " 模式: ${TEST_LABEL}"
echo "=========================================="
echo ""

# 如果指定了測試編號，只跑該測試
if [ "${1:-}" != "" ]; then
    case $1 in
        1) run_test "01" "01-add-column.sql" "ADD COLUMN" ;;
        2) run_test "02" "02-drop-column.sql" "DROP COLUMN" ;;
        3) run_test "03" "03-alter-column-type.sql" "ALTER COLUMN TYPE" ;;
        4) run_test "04" "04-add-index.sql" "CREATE INDEX" ;;
        5) run_test "05" "05-create-table.sql" "CREATE TABLE" ;;
        6) run_test "06" "06-drop-table.sql" "DROP TABLE" ;;
        7) run_test "07" "07-rename-column.sql" "RENAME COLUMN" ;;
        8) run_test "08" "08-rename-table.sql" "RENAME TABLE" ;;
        *) echo "未知測試編號: $1 (可用 1-8)"; exit 1 ;;
    esac
    exit 0
fi

# 跑全部測試
run_test "01" "01-add-column.sql" "ADD COLUMN"
run_test "02" "02-drop-column.sql" "DROP COLUMN"
run_test "03" "03-alter-column-type.sql" "ALTER COLUMN TYPE"
run_test "04" "04-add-index.sql" "CREATE INDEX"
run_test "05" "05-create-table.sql" "CREATE TABLE"
run_test "06" "06-drop-table.sql" "DROP TABLE"
run_test "07" "07-rename-column.sql" "RENAME COLUMN"
run_test "08" "08-rename-table.sql" "RENAME TABLE"

echo ""
echo "=========================================="
echo -e "${GREEN} 所有測試完成${NC}"
echo "=========================================="

# 清理
echo ""
echo "清理環境..."
docker compose -f "$COMPOSE_FILE" down -v
