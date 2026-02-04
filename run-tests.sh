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
MULTI_SUB=false
PHYSICAL_MODE=false
HYBRID_MODE=false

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
elif [ "${1:-}" = "--pgl-ddl-deploy-multi" ]; then
    TEST_DIR="tests-pgl-ddl-deploy"
    TEST_LABEL="pgl_ddl_deploy (1 Publisher + 2 Read-Only Subscribers, PG 17)"
    COMPOSE_FILE="docker-compose.pgl-ddl-deploy-multi.yml"
    MULTI_SUB=true
    shift
elif [ "${1:-}" = "--physical" ]; then
    TEST_DIR="tests-physical"
    TEST_LABEL="Physical Replication (Streaming, PG 18)"
    COMPOSE_FILE="docker-compose.physical-replication.yml"
    PHYSICAL_MODE=true
    shift
elif [ "${1:-}" = "--hybrid" ]; then
    TEST_DIR="tests-hybrid"
    TEST_LABEL="Hybrid PR + LR Replication (PG 17)"
    COMPOSE_FILE="docker-compose.hybrid-replication.yml"
    HYBRID_MODE=true
    shift
fi

# 設定 publisher/primary 容器名稱
if [ "$PHYSICAL_MODE" = true ]; then
    PUB_CONTAINER="pg-primary"
elif [ "$HYBRID_MODE" = true ]; then
    PUB_CONTAINER="pg-hybrid-primary"
else
    PUB_CONTAINER="pg-publisher"
fi

wait_for_replication() {
    echo "  等待 replication 同步 (5 秒)..."
    sleep 5
}

pub_exec() {
    if [ "$PHYSICAL_MODE" = true ]; then
        docker exec pg-primary psql -U postgres -d postgres "$@" 2>&1
    elif [ "$HYBRID_MODE" = true ]; then
        docker exec pg-hybrid-primary psql -U postgres -d postgres "$@" 2>&1
    else
        docker exec pg-publisher psql -U postgres -d postgres "$@" 2>&1
    fi
}

sub_exec() {
    if [ "$PHYSICAL_MODE" = true ]; then
        docker exec pg-standby psql -U postgres -d postgres "$@" 2>&1
    elif [ "$HYBRID_MODE" = true ]; then
        docker exec pg-hybrid-subscriber psql -U postgres -d postgres "$@" 2>&1
    elif [ "$MULTI_SUB" = true ]; then
        docker exec pg-subscriber-1 psql -U postgres -d postgres "$@" 2>&1
    else
        docker exec pg-subscriber psql -U postgres -d postgres "$@" 2>&1
    fi
}

standby_exec() {
    docker exec pg-hybrid-standby psql -U postgres -d postgres "$@" 2>&1
}

hybrid_sub_exec() {
    docker exec pg-hybrid-subscriber psql -U postgres -d postgres "$@" 2>&1
}

sub1_exec() {
    docker exec pg-subscriber-1 psql -U postgres -d postgres "$@" 2>&1
}

sub2_exec() {
    docker exec pg-subscriber-2 psql -U postgres -d postgres "$@" 2>&1
}

check_subscriber_status() {
    echo ""
    if [ "$PHYSICAL_MODE" = true ]; then
        echo "  === Primary 端 replication 狀態 ==="
        pub_exec -c "SELECT application_name, client_addr, state, sync_state, sent_lsn, replay_lsn FROM pg_stat_replication;" || true
        echo ""
        echo "  === Standby 端 recovery 狀態 ==="
        sub_exec -c "SELECT pg_is_in_recovery(), pg_last_wal_receive_lsn(), pg_last_wal_replay_lsn();" || true
    elif [ "$MULTI_SUB" = true ]; then
        echo "  === Subscriber-1 pglogical subscription 狀態 ==="
        sub1_exec -c "SELECT subscription_name, status, slot_name FROM pglogical.show_subscription_status();" || true
        echo ""
        echo "  === Subscriber-2 pglogical subscription 狀態 ==="
        sub2_exec -c "SELECT subscription_name, status, slot_name FROM pglogical.show_subscription_status();" || true
    elif [ "$TEST_DIR" = "tests-pglogical" ] || [ "$TEST_DIR" = "tests-pgl-ddl-deploy" ]; then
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
    if [ "$MULTI_SUB" = true ]; then
        echo ""
        echo "  === Publisher 端 ${table} 資料 ==="
        pub_exec -c "SELECT * FROM ${table};" || echo "  [ERROR] 無法查詢 ${table}"
        echo ""
        echo "  === Subscriber-1 端 ${table} 資料 ==="
        sub1_exec -c "SELECT * FROM ${table};" || echo "  [ERROR] 無法查詢 ${table}"
        echo ""
        echo "  === Subscriber-2 端 ${table} 資料 ==="
        sub2_exec -c "SELECT * FROM ${table};" || echo "  [ERROR] 無法查詢 ${table}"
    else
        echo ""
        echo "  === Subscriber 端 ${table} 資料 ==="
        sub_exec -c "SELECT * FROM ${table};" || echo "  [ERROR] 無法查詢 ${table}"
        echo ""
        echo "  === Publisher 端 ${table} 資料 ==="
        pub_exec -c "SELECT * FROM ${table};" || echo "  [ERROR] 無法查詢 ${table}"
    fi
}

check_subscriber_schema() {
    local table=$1
    if [ "$MULTI_SUB" = true ]; then
        echo ""
        echo "  === Publisher 端 ${table} schema ==="
        pub_exec -c "\d ${table}" || echo "  [ERROR] 表 ${table} 不存在"
        echo ""
        echo "  === Subscriber-1 端 ${table} schema ==="
        sub1_exec -c "\d ${table}" || echo "  [ERROR] 表 ${table} 不存在"
        echo ""
        echo "  === Subscriber-2 端 ${table} schema ==="
        sub2_exec -c "\d ${table}" || echo "  [ERROR] 表 ${table} 不存在"
    else
        echo ""
        echo "  === Subscriber 端 ${table} schema ==="
        sub_exec -c "\d ${table}" || echo "  [ERROR] 表 ${table} 不存在"
        echo ""
        echo "  === Publisher 端 ${table} schema ==="
        pub_exec -c "\d ${table}" || echo "  [ERROR] 表 ${table} 不存在"
    fi
}

check_subscriber_logs() {
    echo ""
    if [ "$PHYSICAL_MODE" = true ]; then
        echo "  === Standby container 最近 log ==="
        docker logs pg-standby --tail 20 2>&1 | grep -i -E "error|conflict|mismatch|cannot|fail" || echo "  [OK] 無錯誤日誌"
    elif [ "$MULTI_SUB" = true ]; then
        echo "  === Subscriber-1 container 最近 log ==="
        docker logs pg-subscriber-1 --tail 20 2>&1 | grep -i -E "error|conflict|mismatch|cannot|fail" || echo "  [OK] 無錯誤日誌"
        echo ""
        echo "  === Subscriber-2 container 最近 log ==="
        docker logs pg-subscriber-2 --tail 20 2>&1 | grep -i -E "error|conflict|mismatch|cannot|fail" || echo "  [OK] 無錯誤日誌"
    else
        echo "  === Subscriber container 最近 log ==="
        docker logs pg-subscriber --tail 20 2>&1 | grep -i -E "error|conflict|mismatch|cannot|fail" || echo "  [OK] 無錯誤日誌"
    fi
}

check_subscriber_sequence() {
    local seq_name=$1
    echo ""
    if [ "$MULTI_SUB" = true ]; then
        echo "  === Publisher 端 ${seq_name} sequence 狀態 ==="
        pub_exec -c "SELECT last_value, is_called FROM ${seq_name};" || echo "  [ERROR] sequence ${seq_name} 不存在"
        echo ""
        echo "  === Subscriber-1 端 ${seq_name} sequence 狀態 ==="
        sub1_exec -c "SELECT last_value, is_called FROM ${seq_name};" || echo "  [INFO] sequence ${seq_name} 不存在"
        echo ""
        echo "  === Subscriber-2 端 ${seq_name} sequence 狀態 ==="
        sub2_exec -c "SELECT last_value, is_called FROM ${seq_name};" || echo "  [INFO] sequence ${seq_name} 不存在"
    else
        echo "  === Publisher 端 ${seq_name} sequence 狀態 ==="
        pub_exec -c "SELECT last_value, is_called FROM ${seq_name};" || echo "  [ERROR] sequence ${seq_name} 不存在"
        echo ""
        echo "  === Subscriber 端 ${seq_name} sequence 狀態 ==="
        sub_exec -c "SELECT last_value, is_called FROM ${seq_name};" || echo "  [INFO] sequence ${seq_name} 不存在"
    fi
}

check_read_only() {
    echo ""
    echo "  === 驗證 Subscriber Read-Only 狀態 ==="
    echo ""
    echo "  -- Subscriber-1: 嘗試寫入 --"
    sub1_exec -c "INSERT INTO products (name, price) VALUES ('SHOULD_FAIL', 0);" 2>&1 && \
        echo -e "  ${RED}[FAIL] Subscriber-1 不是 read-only!${NC}" || \
        echo -e "  ${GREEN}[OK] Subscriber-1 拒絕寫入 (read-only)${NC}"
    echo ""
    echo "  -- Subscriber-2: 嘗試寫入 --"
    sub2_exec -c "INSERT INTO products (name, price) VALUES ('SHOULD_FAIL', 0);" 2>&1 && \
        echo -e "  ${RED}[FAIL] Subscriber-2 不是 read-only!${NC}" || \
        echo -e "  ${GREEN}[OK] Subscriber-2 拒絕寫入 (read-only)${NC}"
}

reset_environment() {
    echo -e "${YELLOW}重建環境...${NC}"
    docker compose -f "$COMPOSE_FILE" down -v 2>/dev/null || true
    docker compose -f "$COMPOSE_FILE" up -d --build 2>&1
    echo "等待資料庫啟動..."

    if [ "$PHYSICAL_MODE" = true ]; then
        # 等待 primary 就緒
        until docker exec pg-primary pg_isready -U postgres &>/dev/null; do sleep 1; done
        # 等待 standby 就緒
        until docker exec pg-standby pg_isready -U postgres &>/dev/null; do sleep 1; done
        # 等待 streaming replication 建立
        echo "等待 streaming replication 建立..."
        for i in $(seq 1 30); do
            if pub_exec -c "SELECT 1 FROM pg_stat_replication WHERE application_name = 'standby1';" | grep -q "1"; then
                break
            fi
            sleep 1
        done
        # 啟用 synchronous replication（不能在啟動參數設定，否則 initdb 階段會 deadlock）
        echo "啟用 synchronous replication..."
        pub_exec -c "ALTER SYSTEM SET synchronous_standby_names = 'standby1';"
        pub_exec -c "ALTER SYSTEM SET synchronous_commit = 'remote_apply';"
        pub_exec -c "SELECT pg_reload_conf();"
        sleep 2
        echo "  === Streaming Replication 狀態 ==="
        pub_exec -c "SELECT application_name, state, sync_state FROM pg_stat_replication;" || true
    elif [ "$HYBRID_MODE" = true ]; then
        # 等待 primary 就緒
        until docker exec pg-hybrid-primary pg_isready -U postgres &>/dev/null; do sleep 1; done
        # 等待 standby 就緒
        until docker exec pg-hybrid-standby pg_isready -U postgres &>/dev/null; do sleep 1; done
        # 等待 subscriber 就緒
        until docker exec pg-hybrid-subscriber pg_isready -U postgres &>/dev/null; do sleep 1; done

        # 等待 streaming replication 建立（PR）
        echo "等待 streaming replication 建立..."
        for i in $(seq 1 30); do
            if pub_exec -c "SELECT 1 FROM pg_stat_replication WHERE application_name = 'standby1';" | grep -q "1"; then
                break
            fi
            sleep 1
        done

        # 建立 pglogical subscription（LR）
        echo "建立 pglogical subscription..."
        sleep 3
        hybrid_sub_exec -c "SELECT pglogical.create_subscription(
            subscription_name := 'hybrid_sub',
            provider_dsn := 'host=pg-hybrid-primary port=5432 dbname=postgres user=postgres password=postgres'
        );" || echo -e "${RED}建立 subscription 失敗${NC}"

        # 等待初始同步完成
        echo "等待初始資料同步..."
        sleep 8

        echo "  === PR Streaming Replication 狀態 ==="
        pub_exec -c "SELECT application_name, state, sync_state FROM pg_stat_replication;" || true
        echo ""
        echo "  === LR Subscription 狀態 ==="
        hybrid_sub_exec -c "SELECT subscription_name, status, slot_name FROM pglogical.show_subscription_status();" || true
    else

    # 等待 publisher 就緒
    until docker exec pg-publisher pg_isready -U postgres &>/dev/null; do sleep 1; done

    if [ "$MULTI_SUB" = true ]; then
        # 等待兩個 subscriber 就緒
        until docker exec pg-subscriber-1 pg_isready -U postgres &>/dev/null; do sleep 1; done
        until docker exec pg-subscriber-2 pg_isready -U postgres &>/dev/null; do sleep 1; done

        echo "建立 pglogical subscriptions (2 subscribers)..."
        sleep 3
        sub1_exec -c "SELECT pglogical.create_subscription(
            subscription_name := 'sub1',
            provider_dsn := 'host=publisher port=5432 dbname=postgres user=postgres password=postgres'
        );" || echo -e "${RED}建立 subscriber-1 subscription 失敗${NC}"

        sub2_exec -c "SELECT pglogical.create_subscription(
            subscription_name := 'sub2',
            provider_dsn := 'host=publisher port=5432 dbname=postgres user=postgres password=postgres'
        );" || echo -e "${RED}建立 subscriber-2 subscription 失敗${NC}"

        # 等待初始同步完成
        echo "等待初始資料同步..."
        sleep 8

        # 設定 read-only (subscription 建立後才啟用)
        echo "設定 subscribers 為 read-only..."
        sub1_exec -c "ALTER SYSTEM SET default_transaction_read_only = on;"
        sub1_exec -c "SELECT pg_reload_conf();"
        sub2_exec -c "ALTER SYSTEM SET default_transaction_read_only = on;"
        sub2_exec -c "SELECT pg_reload_conf();"
    else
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
    fi

    fi # end of physical mode else branch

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

    # multi-sub 模式: 驗證 read-only
    if [ "$MULTI_SUB" = true ]; then
        check_read_only
    fi

    echo ""
    echo -e "  ${YELLOW}執行 DDL...${NC}"
    docker cp "${TEST_DIR}/${test_file}" "${PUB_CONTAINER}":/tmp/test.sql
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

run_sequence_test() {
    local test_num=$1
    local test_file=$2
    local test_name=$3
    local seq_name=${4:-products_id_seq}
    local check_nextval=${5:-false}

    echo ""
    echo "============================================"
    echo -e "${YELLOW}測試 ${test_num}: ${test_name}${NC}"
    echo "============================================"

    reset_environment

    echo "  === 初始同步確認 ==="
    check_subscriber_data "products"

    # multi-sub 模式: 驗證 read-only
    if [ "$MULTI_SUB" = true ]; then
        check_read_only
    fi

    echo ""
    echo -e "  ${YELLOW}執行 SQL...${NC}"
    docker cp "${TEST_DIR}/${test_file}" "${PUB_CONTAINER}":/tmp/test.sql
    pub_exec -f /tmp/test.sql || echo -e "  ${RED}[SQL 執行有錯誤]${NC}"

    wait_for_replication

    # 檢查 sequence 狀態
    check_subscriber_sequence "$seq_name"

    # 檢查資料
    check_subscriber_data "products"

    # 如果是 nextval 衝突測試，嘗試在 subscriber 端 INSERT
    if [ "$check_nextval" = true ]; then
        echo ""
        if [ "$PHYSICAL_MODE" = true ]; then
            echo -e "  ${YELLOW}Promote Standby 為獨立 Primary...${NC}"
            docker exec pg-standby pg_ctl promote -D /var/lib/postgresql/18/docker
            sleep 3
            echo ""
            echo "  === Promote 後 Standby recovery 狀態 ==="
            sub_exec -c "SELECT pg_is_in_recovery();" || true
            echo ""
            echo -e "  ${YELLOW}在 promoted Standby 端嘗試 INSERT (使用 DEFAULT id)...${NC}"
            sub_exec -c "INSERT INTO products (name, price) VALUES ('SUB_INSERT_TEST', 99.99);" 2>&1 && \
                echo -e "  ${GREEN}[OK] Standby INSERT 成功 (無衝突)${NC}" || \
                echo -e "  ${RED}[CONFLICT] Standby INSERT 失敗${NC}"
        elif [ "$MULTI_SUB" = true ]; then
            # multi-sub 模式下需先暫時關閉 read-only
            sub1_exec -c "SET default_transaction_read_only = off; INSERT INTO products (name, price) VALUES ('SUB_INSERT_TEST', 99.99);" 2>&1 && \
                echo -e "  ${GREEN}[OK] Subscriber-1 INSERT 成功 (無衝突)${NC}" || \
                echo -e "  ${RED}[CONFLICT] Subscriber-1 INSERT 失敗 (可能是 PK 衝突)${NC}"
            sub2_exec -c "SET default_transaction_read_only = off; INSERT INTO products (name, price) VALUES ('SUB_INSERT_TEST', 99.99);" 2>&1 && \
                echo -e "  ${GREEN}[OK] Subscriber-2 INSERT 成功 (無衝突)${NC}" || \
                echo -e "  ${RED}[CONFLICT] Subscriber-2 INSERT 失敗 (可能是 PK 衝突)${NC}"
        else
            sub_exec -c "INSERT INTO products (name, price) VALUES ('SUB_INSERT_TEST', 99.99);" 2>&1 && \
                echo -e "  ${GREEN}[OK] Subscriber INSERT 成功 (無衝突)${NC}" || \
                echo -e "  ${RED}[CONFLICT] Subscriber INSERT 失敗 (可能是 PK 衝突)${NC}"
        fi
        echo ""
        echo "  === INSERT 後 sequence 狀態 ==="
        check_subscriber_sequence "$seq_name"
        check_subscriber_data "products"
    fi

    check_subscriber_status
    check_subscriber_logs

    echo ""
    echo -e "${GREEN}測試 ${test_num} 完成${NC}"
    echo ""
}

run_sequence_ddl_test() {
    local test_num=$1
    local test_file=$2
    local test_name=$3
    local seq_name=${4:-order_number_seq}

    echo ""
    echo "============================================"
    echo -e "${YELLOW}測試 ${test_num}: ${test_name}${NC}"
    echo "============================================"

    reset_environment

    echo "  === 初始同步確認 ==="
    check_subscriber_data "products"

    echo ""
    echo -e "  ${YELLOW}執行 DDL...${NC}"
    docker cp "${TEST_DIR}/${test_file}" "${PUB_CONTAINER}":/tmp/test.sql
    pub_exec -f /tmp/test.sql || echo -e "  ${RED}[DDL 執行有錯誤]${NC}"

    wait_for_replication

    # 檢查 sequence 是否存在及其屬性
    echo ""
    echo "  === Publisher 端 sequence 檢查 ==="
    pub_exec -c "\ds ${seq_name}" 2>&1 || echo "  [INFO] sequence ${seq_name} 不存在 (可能已被 DROP)"
    pub_exec -c "SELECT * FROM pg_sequences WHERE sequencename = '${seq_name}';" || true

    if [ "$MULTI_SUB" = true ]; then
        echo ""
        echo "  === Subscriber-1 端 sequence 檢查 ==="
        sub1_exec -c "\ds ${seq_name}" 2>&1 || echo "  [INFO] sequence ${seq_name} 不存在"
        sub1_exec -c "SELECT * FROM pg_sequences WHERE sequencename = '${seq_name}';" || true
        echo ""
        echo "  === Subscriber-2 端 sequence 檢查 ==="
        sub2_exec -c "\ds ${seq_name}" 2>&1 || echo "  [INFO] sequence ${seq_name} 不存在"
        sub2_exec -c "SELECT * FROM pg_sequences WHERE sequencename = '${seq_name}';" || true
    else
        echo ""
        echo "  === Subscriber 端 sequence 檢查 ==="
        sub_exec -c "\ds ${seq_name}" 2>&1 || echo "  [INFO] sequence ${seq_name} 不存在"
        sub_exec -c "SELECT * FROM pg_sequences WHERE sequencename = '${seq_name}';" || true
    fi

    check_subscriber_status
    check_subscriber_logs

    echo ""
    echo -e "${GREEN}測試 ${test_num} 完成${NC}"
    echo ""
}

run_sync_test() {
    echo ""
    echo "============================================"
    echo -e "${YELLOW}測試 14: Synchronous Commit 驗證 (RPO = 0)${NC}"
    echo "============================================"

    reset_environment

    echo "  === 初始同步確認 ==="
    check_subscriber_data "products"

    echo ""
    echo -e "  ${YELLOW}在 Primary 執行 INSERT...${NC}"
    docker cp "${TEST_DIR}/14-synchronous-commit.sql" "${PUB_CONTAINER}":/tmp/test.sql
    pub_exec -f /tmp/test.sql || echo -e "  ${RED}[SQL 執行有錯誤]${NC}"

    # synchronous_commit = remote_apply 模式下不需要等待
    echo ""
    echo -e "  ${YELLOW}立即讀取 Standby（不等待 - 驗證 synchronous commit）...${NC}"
    sub_exec -c "SELECT * FROM products WHERE name LIKE 'SyncTest%';"

    echo ""
    echo "  === Synchronous Replication 狀態 ==="
    pub_exec -c "SELECT application_name, sync_state, sent_lsn, replay_lsn FROM pg_stat_replication;" || true

    check_subscriber_data "products"
    check_subscriber_status
    check_subscriber_logs

    echo ""
    echo -e "${GREEN}測試 14 完成${NC}"
    echo ""
}

run_hybrid_test() {
    local test_num=$1
    local test_file=$2
    local test_name=$3

    echo ""
    echo "============================================"
    echo -e "${YELLOW}測試 ${test_num}: ${test_name}${NC}"
    echo "============================================"

    reset_environment

    echo "  === 初始同步確認 ==="
    echo ""
    echo "  === Primary 端 products 資料 ==="
    pub_exec -c "SELECT * FROM products;" || true
    echo ""
    echo "  === Standby 端 products 資料（PR）==="
    standby_exec -c "SELECT * FROM products;" || true
    echo ""
    echo "  === Subscriber 端 products 資料（LR）==="
    hybrid_sub_exec -c "SELECT * FROM products;" || true

    echo ""
    echo -e "  ${YELLOW}執行 SQL...${NC}"
    docker cp "${TEST_DIR}/${test_file}" "${PUB_CONTAINER}":/tmp/test.sql
    pub_exec -f /tmp/test.sql || echo -e "  ${RED}[SQL 執行有錯誤]${NC}"

    wait_for_replication

    case $test_num in
        01)
            # PR + LR 同時運作：兩邊都應該收到新資料
            echo ""
            echo "  === Primary 端 products 資料 ==="
            pub_exec -c "SELECT * FROM products;" || true
            echo ""
            echo "  === Standby 端 products 資料（PR）==="
            standby_exec -c "SELECT * FROM products;" || true
            echo ""
            echo "  === Subscriber 端 products 資料（LR）==="
            hybrid_sub_exec -c "SELECT * FROM products;" || true
            ;;
        02)
            # DDL 同步差異：Standby 有 weight 欄位、Subscriber 沒有
            echo ""
            echo "  === Primary 端 products schema ==="
            pub_exec -c "\d products" || true
            echo ""
            echo "  === Standby 端 products schema（PR - 應有 weight）==="
            standby_exec -c "\d products" || true
            echo ""
            echo "  === Subscriber 端 products schema（LR - 應無 weight）==="
            hybrid_sub_exec -c "\d products" || true
            echo ""
            echo "  === Primary 端 products 資料 ==="
            pub_exec -c "SELECT * FROM products;" || true
            echo ""
            echo "  === Standby 端 products 資料（PR）==="
            standby_exec -c "SELECT * FROM products;" || true
            echo ""
            echo "  === Subscriber 端 products 資料（LR）==="
            hybrid_sub_exec -c "SELECT * FROM products;" || true

            # 檢查 subscriber 的 replication 是否中斷
            echo ""
            echo "  === Subscriber container 最近 log ==="
            docker logs pg-hybrid-subscriber --tail 20 2>&1 | grep -i -E "error|conflict|mismatch|cannot|fail" || echo "  [OK] 無錯誤日誌"
            ;;
        03)
            # UUID 無 Sequence 問題
            echo ""
            echo "  === Primary 端 products 資料（UUID PK）==="
            pub_exec -c "SELECT id, name, price FROM products;" || true
            echo ""
            echo "  === Standby 端 products 資料（PR - UUID 相同）==="
            standby_exec -c "SELECT id, name, price FROM products;" || true
            echo ""
            echo "  === Subscriber 端 products 資料（LR - UUID 相同，無 sequence 問題）==="
            hybrid_sub_exec -c "SELECT id, name, price FROM products;" || true

            # 驗證三端資料筆數一致
            echo ""
            echo "  === 資料筆數比較 ==="
            echo -n "  Primary:    "; pub_exec -t -c "SELECT count(*) FROM products;" || true
            echo -n "  Standby:    "; standby_exec -t -c "SELECT count(*) FROM products;" || true
            echo -n "  Subscriber: "; hybrid_sub_exec -t -c "SELECT count(*) FROM products;" || true
            ;;
        04)
            # PR Standby 唯讀
            echo ""
            echo -e "  ${YELLOW}在 Standby 端嘗試 INSERT（應失敗 - 唯讀）...${NC}"
            standby_exec -c "INSERT INTO products (name, price) VALUES ('SHOULD_FAIL', 0);" 2>&1 && \
                echo -e "  ${RED}[FAIL] Standby 不是唯讀！${NC}" || \
                echo -e "  ${GREEN}[OK] Standby 拒絕寫入（唯讀 hot standby）${NC}"
            ;;
        05)
            # LR Subscriber 可寫
            echo ""
            echo -e "  ${YELLOW}在 Subscriber 端嘗試 INSERT（應成功 - LR subscriber 可寫，UUID 無衝突）...${NC}"
            hybrid_sub_exec -c "INSERT INTO products (name, price) VALUES ('SubOnly', 77.77);" 2>&1 && \
                echo -e "  ${GREEN}[OK] Subscriber INSERT 成功${NC}" || \
                echo -e "  ${RED}[FAIL] Subscriber INSERT 失敗${NC}"
            echo ""
            echo "  === Subscriber 端 products 資料（應包含 SubOnly）==="
            hybrid_sub_exec -c "SELECT * FROM products;" || true
            echo ""
            echo "  === Primary 端 products 資料（不應包含 SubOnly - LR 是單向的）==="
            pub_exec -c "SELECT * FROM products;" || true
            ;;
        06)
            # 選擇性同步
            echo ""
            echo "  === Primary 端 orders 資料 ==="
            pub_exec -c "SELECT * FROM orders;" || true
            echo ""
            echo "  === Standby 端 orders 資料（PR - 應有）==="
            standby_exec -c "SELECT * FROM orders;" || true
            echo ""
            echo "  === Subscriber 端 orders 表（LR - 應不存在）==="
            hybrid_sub_exec -c "SELECT * FROM orders;" 2>&1 || echo -e "  ${GREEN}[OK] orders 表不存在（未加入 replication set）${NC}"
            ;;
    esac

    # 共通狀態檢查
    echo ""
    echo "  === PR Replication 狀態 ==="
    pub_exec -c "SELECT application_name, client_addr, state, sync_state FROM pg_stat_replication;" || true
    echo ""
    echo "  === LR Subscription 狀態 ==="
    hybrid_sub_exec -c "SELECT subscription_name, status, slot_name FROM pglogical.show_subscription_status();" || true

    echo ""
    echo -e "${GREEN}測試 ${test_num} 完成${NC}"
    echo ""
}

# ===== 主流程 =====

echo "=========================================="
echo " PostgreSQL Replication DDL 實驗"
echo " 模式: ${TEST_LABEL}"
echo "=========================================="
echo ""

# 如果指定了測試編號，只跑該測試
if [ "${1:-}" != "" ]; then
    if [ "$HYBRID_MODE" = true ]; then
        case $1 in
            1) run_hybrid_test "01" "01-pr-lr-simultaneous.sql" "PR + LR 同時運作" ;;
            2) run_hybrid_test "02" "02-ddl-sync-difference.sql" "DDL 同步差異" ;;
            3) run_hybrid_test "03" "03-sequence-behavior-difference.sql" "UUID 無 Sequence 問題" ;;
            4) run_hybrid_test "04" "04-pr-standby-readonly.sql" "PR Standby 唯讀" ;;
            5) run_hybrid_test "05" "05-lr-subscriber-writable.sql" "LR Subscriber 可寫" ;;
            6) run_hybrid_test "06" "06-selective-sync.sql" "選擇性同步" ;;
            *) echo "未知測試編號: $1 (可用 1-6)"; exit 1 ;;
        esac
    else
        case $1 in
            1) run_test "01" "01-add-column.sql" "ADD COLUMN" ;;
            2) run_test "02" "02-drop-column.sql" "DROP COLUMN" ;;
            3) run_test "03" "03-alter-column-type.sql" "ALTER COLUMN TYPE" ;;
            4) run_test "04" "04-add-index.sql" "CREATE INDEX" ;;
            5) run_test "05" "05-create-table.sql" "CREATE TABLE" ;;
            6) run_test "06" "06-drop-table.sql" "DROP TABLE" ;;
            7) run_test "07" "07-rename-column.sql" "RENAME COLUMN" ;;
            8) run_test "08" "08-rename-table.sql" "RENAME TABLE" ;;
            9) run_sequence_test "09" "09-sequence-value.sql" "SERIAL SEQUENCE 值同步" "products_id_seq" ;;
            10) run_sequence_ddl_test "10" "10-create-sequence.sql" "CREATE SEQUENCE" "order_number_seq" ;;
            11) run_sequence_ddl_test "11" "11-alter-sequence.sql" "ALTER SEQUENCE" "order_number_seq" ;;
            12) run_sequence_ddl_test "12" "12-drop-sequence.sql" "DROP SEQUENCE" "order_number_seq" ;;
            13) run_sequence_test "13" "13-nextval-conflict.sql" "nextval 衝突測試" "products_id_seq" true ;;
            14) run_sync_test ;;
            *) echo "未知測試編號: $1 (可用 1-14)"; exit 1 ;;
        esac
    fi
    exit 0
fi

# 跑全部測試
if [ "$HYBRID_MODE" = true ]; then
    run_hybrid_test "01" "01-pr-lr-simultaneous.sql" "PR + LR 同時運作"
    run_hybrid_test "02" "02-ddl-sync-difference.sql" "DDL 同步差異"
    run_hybrid_test "03" "03-sequence-behavior-difference.sql" "UUID 無 Sequence 問題"
    run_hybrid_test "04" "04-pr-standby-readonly.sql" "PR Standby 唯讀"
    run_hybrid_test "05" "05-lr-subscriber-writable.sql" "LR Subscriber 可寫"
    run_hybrid_test "06" "06-selective-sync.sql" "選擇性同步"
else
    run_test "01" "01-add-column.sql" "ADD COLUMN"
    run_test "02" "02-drop-column.sql" "DROP COLUMN"
    run_test "03" "03-alter-column-type.sql" "ALTER COLUMN TYPE"
    run_test "04" "04-add-index.sql" "CREATE INDEX"
    run_test "05" "05-create-table.sql" "CREATE TABLE"
    run_test "06" "06-drop-table.sql" "DROP TABLE"
    run_test "07" "07-rename-column.sql" "RENAME COLUMN"
    run_test "08" "08-rename-table.sql" "RENAME TABLE"
    run_sequence_test "09" "09-sequence-value.sql" "SERIAL SEQUENCE 值同步" "products_id_seq"
    run_sequence_ddl_test "10" "10-create-sequence.sql" "CREATE SEQUENCE" "order_number_seq"
    run_sequence_ddl_test "11" "11-alter-sequence.sql" "ALTER SEQUENCE" "order_number_seq"
    run_sequence_ddl_test "12" "12-drop-sequence.sql" "DROP SEQUENCE" "order_number_seq"
    run_sequence_test "13" "13-nextval-conflict.sql" "nextval 衝突測試" "products_id_seq" true

    if [ "$PHYSICAL_MODE" = true ]; then
        run_sync_test
    fi
fi

echo ""
echo "=========================================="
echo -e "${GREEN} 所有測試完成${NC}"
echo "=========================================="

# 清理
echo ""
echo "清理環境..."
docker compose -f "$COMPOSE_FILE" down -v
