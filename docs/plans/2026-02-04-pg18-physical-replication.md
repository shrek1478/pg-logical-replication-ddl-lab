# PG18 Physical Replication 實驗 Implementation Plan

> **For Claude:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** 建立 PG18 Physical (Streaming) Replication 實驗環境，執行與 Logical Replication 相同的 14 個測試場景（DDL 01-08 + Sequence 09-13 + Synchronous 14），作為對照組驗證 PR 天然解決 DDL 和 Sequence 同步問題。

**Architecture:** Docker Compose 建立 1 Primary + 1 Standby（hot standby）。Primary 使用標準 PG18 image，Standby 透過 `pg_basebackup` 從 Primary 複製初始資料。使用 `synchronous_commit = remote_apply` 確保 RPO = 0。測試用 SQL 檔與 LR 實驗共用（tests/ 目錄），測試腳本新增 `--physical` 模式。

**Tech Stack:** PostgreSQL 18, Docker Compose, Bash, Streaming Replication

---

### Task 1: 建立 Docker Compose 設定

**Files:**
- Create: `docker-compose.physical-replication.yml`
- Create: `init/physical-primary-init.sql`
- Create: `init/physical-standby-setup.sh`

**Step 1: 建立 Primary 初始化 SQL**

```sql
-- init/physical-primary-init.sql
-- Physical Replication Primary 初始化
-- 建立與 LR 實驗相同的初始資料

CREATE TABLE products (
    id SERIAL PRIMARY KEY,
    name VARCHAR(100) NOT NULL,
    price NUMERIC(10,2)
);

INSERT INTO products (name, price) VALUES
    ('Apple', 1.50),
    ('Banana', 0.75),
    ('Cherry', 3.00);
```

**Step 2: 建立 Standby 設定腳本**

Physical replication 的 standby 不能用 initdb，必須用 `pg_basebackup` 從 primary 複製。需要一個 entrypoint 腳本：

```bash
#!/bin/bash
# init/physical-standby-setup.sh
# Physical Replication Standby 啟動腳本
# 如果 data directory 是空的，從 primary 做 pg_basebackup

set -e

PGDATA="/var/lib/postgresql/data"

# 如果 PGDATA 已有資料，直接啟動
if [ -s "$PGDATA/PG_VERSION" ]; then
    echo "Standby data directory already exists, starting..."
    exec postgres
fi

echo "Waiting for primary to be ready..."
until pg_isready -h pg-primary -U postgres; do
    sleep 1
done

echo "Running pg_basebackup from primary..."
pg_basebackup -h pg-primary -U replicator -D "$PGDATA" -Fp -Xs -P -R

echo "Standby ready, starting PostgreSQL..."
exec postgres
```

**Step 3: 建立 Docker Compose 檔**

```yaml
# docker-compose.physical-replication.yml
services:
  primary:
    image: postgres:18
    container_name: pg-primary
    environment:
      POSTGRES_PASSWORD: postgres
    command:
      - postgres
      - -c
      - wal_level=replica
      - -c
      - max_wal_senders=10
      - -c
      - synchronous_standby_names='standby1'
      - -c
      - synchronous_commit=remote_apply
      - -c
      - hot_standby=on
    ports:
      - "5433:5432"
    volumes:
      - primary-data:/var/lib/postgresql/data
      - ./init/physical-primary-init.sql:/docker-entrypoint-initdb.d/01-init.sql
      - ./init/physical-primary-pg-hba.sh:/docker-entrypoint-initdb.d/02-pg-hba.sh
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U postgres"]
      interval: 2s
      timeout: 5s
      retries: 10

  standby:
    image: postgres:18
    container_name: pg-standby
    environment:
      POSTGRES_PASSWORD: postgres
      PGDATA: /var/lib/postgresql/data
    user: postgres
    ports:
      - "5434:5432"
    volumes:
      - standby-data:/var/lib/postgresql/data
      - ./init/physical-standby-setup.sh:/standby-setup.sh
    entrypoint: ["/bin/bash", "/standby-setup.sh"]
    depends_on:
      primary:
        condition: service_healthy

volumes:
  primary-data:
  standby-data:
```

**Step 4: 建立 Primary pg_hba 設定腳本**

需要建立 replication user 並允許 replication 連線：

```bash
#!/bin/bash
# init/physical-primary-pg-hba.sh
# 建立 replication user 並設定 pg_hba.conf

set -e

# 建立 replication user
psql -U postgres -c "CREATE ROLE replicator WITH REPLICATION LOGIN PASSWORD 'replicator';"

# 加入 replication 連線允許
echo "host replication replicator all md5" >> "$PGDATA/pg_hba.conf"

# 加入 standby 的 .pgpass（for synchronous replication application_name）
# reload 設定
pg_ctl reload -D "$PGDATA"
```

**Step 5: 更新 standby-setup.sh 加入 application_name 和 .pgpass**

standby-setup.sh 需要：
- 建立 .pgpass 讓 pg_basebackup 可以不需互動輸入密碼
- pg_basebackup 完成後的 postgresql.auto.conf 需要設定 `primary_conninfo` 包含 `application_name=standby1`

```bash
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

# 設定 application_name 讓 primary 可以辨識此 standby（用於 synchronous replication）
echo "primary_conninfo = 'host=pg-primary port=5432 user=replicator password=replicator application_name=standby1'" >> "$PGDATA/postgresql.auto.conf"

echo "Standby ready, starting PostgreSQL..."
exec postgres
```

**Step 6: Commit**

```bash
git add docker-compose.physical-replication.yml init/physical-primary-init.sql init/physical-primary-pg-hba.sh init/physical-standby-setup.sh
git commit -m "feat: add PG18 physical replication Docker environment"
```

---

### Task 2: 建立測試 SQL 檔（tests-physical/）

Physical replication 是 byte-level 複製，DDL 會直接同步，SQL 檔內容與 `tests/` 完全相同（因為不需要包裝 `replicate_ddl_command`），但註解需更新以反映 PR 的預期行為。

**Files:**
- Create: `tests-physical/01-add-column.sql` ~ `tests-physical/14-synchronous-commit.sql`

**Step 1: 建立 tests-physical/ 目錄並複製 01-13**

```bash
mkdir -p tests-physical
for f in tests/0{1,2,3,4,5,6,7,8,9}-*.sql tests/1{0,1,2,3}-*.sql; do
    cp "$f" "tests-physical/$(basename "$f")"
done
```

更新每個檔案的註解，將「原生 LR」改為「Physical Replication」，將預期改為「天然同步」。

**Step 2: 建立 test 14 - synchronous commit 驗證**

```sql
-- tests-physical/14-synchronous-commit.sql
-- 測試 synchronous_commit = remote_apply
-- Primary 寫入後 standby 應立即可讀（RPO = 0）
-- 驗證方式：由 run-tests.sh 在 PRIMARY 執行 INSERT 後立即（不等待）到 STANDBY 讀取

INSERT INTO products (name, price) VALUES ('SyncTest1', 11.11);
INSERT INTO products (name, price) VALUES ('SyncTest2', 22.22);
INSERT INTO products (name, price) VALUES ('SyncTest3', 33.33);
```

**Step 3: Commit**

```bash
git add tests-physical/
git commit -m "feat: add physical replication test SQL files (01-14)"
```

---

### Task 3: 更新 run-tests.sh 新增 --physical 模式

**Files:**
- Modify: `run-tests.sh`

**Step 1: 新增模式切換**

在現有模式切換區塊加入 `--physical`：

```bash
elif [ "${1:-}" = "--physical" ]; then
    TEST_DIR="tests-physical"
    TEST_LABEL="Physical Replication (Streaming, PG 18)"
    COMPOSE_FILE="docker-compose.physical-replication.yml"
    PHYSICAL_MODE=true
    shift
```

在檔案開頭加入 `PHYSICAL_MODE=false`。

**Step 2: 新增 primary/standby exec helper**

Physical replication 的 container 名稱不同（pg-primary, pg-standby）。修改 `pub_exec` / `sub_exec` 在 physical mode 下使用正確的 container name：

```bash
pub_exec() {
    if [ "$PHYSICAL_MODE" = true ]; then
        docker exec pg-primary psql -U postgres -d postgres "$@" 2>&1
    else
        docker exec pg-publisher psql -U postgres -d postgres "$@" 2>&1
    fi
}

sub_exec() {
    if [ "$PHYSICAL_MODE" = true ]; then
        docker exec pg-standby psql -U postgres -d postgres "$@" 2>&1
    elif [ "$MULTI_SUB" = true ]; then
        docker exec pg-subscriber-1 psql -U postgres -d postgres "$@" 2>&1
    else
        docker exec pg-subscriber psql -U postgres -d postgres "$@" 2>&1
    fi
}
```

**Step 3: 修改 reset_environment 支援 physical mode**

Physical mode 不需要建立 subscription，但需要等待 standby streaming 連線建立：

```bash
if [ "$PHYSICAL_MODE" = true ]; then
    # 等待 primary 就緒
    until docker exec pg-primary pg_isready -U postgres &>/dev/null; do sleep 1; done
    # 等待 standby 就緒
    until docker exec pg-standby pg_isready -U postgres &>/dev/null; do sleep 1; done
    # 等待 streaming replication 建立
    echo "等待 streaming replication 建立..."
    sleep 5
    pub_exec -c "SELECT client_addr, state, sync_state FROM pg_stat_replication;" || true
fi
```

**Step 4: 修改 check_subscriber_status 支援 physical mode**

```bash
if [ "$PHYSICAL_MODE" = true ]; then
    echo "  === Primary 端 replication 狀態 ==="
    pub_exec -c "SELECT application_name, client_addr, state, sync_state, sent_lsn, replay_lsn FROM pg_stat_replication;" || true
    echo ""
    echo "  === Standby 端 recovery 狀態 ==="
    sub_exec -c "SELECT pg_is_in_recovery(), pg_last_wal_receive_lsn(), pg_last_wal_replay_lsn();" || true
fi
```

**Step 5: 修改 check_subscriber_logs 支援 physical mode**

```bash
if [ "$PHYSICAL_MODE" = true ]; then
    echo "  === Standby container 最近 log ==="
    docker logs pg-standby --tail 20 2>&1 | grep -i -E "error|conflict|mismatch|cannot|fail" || echo "  [OK] 無錯誤日誌"
fi
```

**Step 6: 新增 test 13 的 promote 邏輯**

Physical mode 的 test 13 需要真正做 `pg_ctl promote`：

```bash
if [ "$check_nextval" = true ]; then
    if [ "$PHYSICAL_MODE" = true ]; then
        echo ""
        echo -e "  ${YELLOW}Promote Standby 為 Primary...${NC}"
        docker exec pg-standby pg_ctl promote -D /var/lib/postgresql/data
        sleep 3
        echo -e "  ${YELLOW}在 promoted Standby 端嘗試 INSERT (使用 DEFAULT id)...${NC}"
        sub_exec -c "INSERT INTO products (name, price) VALUES ('SUB_INSERT_TEST', 99.99);" 2>&1 && \
            echo -e "  ${GREEN}[OK] Standby INSERT 成功 (無衝突)${NC}" || \
            echo -e "  ${RED}[CONFLICT] Standby INSERT 失敗${NC}"
    else
        # 原有的 LR 模式邏輯...
    fi
fi
```

**Step 7: 新增 test 14 - synchronous commit 測試**

新增 `run_sync_test` 函式：

```bash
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
    docker cp "${TEST_DIR}/14-synchronous-commit.sql" pg-primary:/tmp/test.sql
    pub_exec -f /tmp/test.sql || echo -e "  ${RED}[SQL 執行有錯誤]${NC}"

    # 不等待！立即讀取 standby
    echo ""
    echo -e "  ${YELLOW}立即讀取 Standby（不等待）...${NC}"
    sub_exec -c "SELECT * FROM products WHERE name LIKE 'SyncTest%';"

    echo ""
    echo "  === Synchronous Replication 狀態 ==="
    pub_exec -c "SELECT application_name, sync_state, reply_time FROM pg_stat_replication;"

    check_subscriber_data "products"
    check_subscriber_status
    check_subscriber_logs

    echo ""
    echo -e "${GREEN}測試 14 完成${NC}"
    echo ""
}
```

**Step 8: 更新 test case dispatch**

在 case 語句新增 14，並在全部測試流程新增 14：

```bash
14) run_sync_test ;;
```

**Step 9: Commit**

```bash
git add run-tests.sh
git commit -m "feat: add --physical mode to run-tests.sh for streaming replication tests"
```

---

### Task 4: 執行測試並驗證

**Step 1: 執行 test 01 驗證環境正常**

```bash
./run-tests.sh --physical 1
```

Expected: Primary 新增 `weight` 欄位 + INSERT → Standby 天然同步（schema + data 一致）

**Step 2: 如果 test 01 通過，執行全部測試**

```bash
./run-tests.sh --physical
```

Expected: 14/14 全部通過

**Step 3: 如有失敗，修復後 commit**

```bash
git add -A
git commit -m "fix: resolve physical replication test issues"
```

---

### Task 5: 更新 README 並 commit

**Files:**
- Modify: `README.md`

**Step 1: 在四種測試模式區塊新增第五種**

```markdown
### 5. Physical Replication（PG 18）

\```bash
./run-tests.sh --physical      # 全部測試
./run-tests.sh --physical 1    # 單一測試
\```

使用 PG 18 原生 streaming replication（Primary + Hot Standby），驗證 physical replication 天然同步 DDL 和 sequence。包含 synchronous_commit = remote_apply 驗證（RPO = 0）。
```

**Step 2: 在實驗結果新增 Physical Replication 欄位**

在 DDL 同步和 Sequence 同步的結果表格中加入 Physical Replication 欄位。

**Step 3: Commit**

```bash
git add README.md
git commit -m "docs: add physical replication test results to README"
```
