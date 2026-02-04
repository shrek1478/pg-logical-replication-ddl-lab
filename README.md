# PostgreSQL Replication DDL 實驗

驗證 PostgreSQL logical replication 不支援 DDL 同步的問題，測試多種解決方案，並與 physical replication 對照驗證。

## 背景知識

### PostgreSQL Replication 類型

PostgreSQL 預設**不開啟任何 replication**，是單機模式。要使用 replication 需要手動設定：

| | Physical Replication | Logical Replication |
|---|---|---|
| 複製單位 | 整個 cluster（WAL bytes） | 指定表的 DML（INSERT/UPDATE/DELETE） |
| DDL 同步 | 自動（byte-level 複製，DDL 造成的檔案變更包含在內） | **不支援**（本實驗要解決的問題） |
| Subscriber 可寫 | 不行（唯讀 standby） | 可以 |
| 設定方式 | `wal_level=replica` + `pg_basebackup` | `wal_level=logical` + `PUBLICATION` / `SUBSCRIPTION` |
| 典型用途 | HA / 災備 | 跨版本遷移、部分表同步、多資料中心 |

Physical replication 天生不存在 DDL 同步問題。本實驗涵蓋 **logical replication 的 DDL 同步限制及解決方案**，並以 **physical replication 作為對照組**驗證。

### 解決方案的層級關係

```
┌─────────────────────────────┐
│  pgl_ddl_deploy             │  ← 自動化層（event trigger 攔截 DDL）
├─────────────────────────────┤
│  pglogical                  │  ← 傳輸層（replicate_ddl_command 送 DDL
│                             │           + synchronize_sequence 同步 sequence 值）
├─────────────────────────────┤
│  PostgreSQL Logical Repl.   │  ← 基礎層（WAL 解碼、DML 同步）
└─────────────────────────────┘
```

- **pglogical**（2ndQuadrant/EDB）：提供 `replicate_ddl_command()` 函式，可以將 DDL 透過 replication 送到 subscriber 執行，但必須**手動**將每個 DDL 包在函式呼叫中
- **pgl_ddl_deploy**（Enova）：建構在 pglogical 之上，透過 PostgreSQL event trigger **自動攔截** DDL，再呼叫 `pglogical.replicate_ddl_command()` 同步，不需要手動包裹
- pgl_ddl_deploy **必須依賴 pglogical**，本身不具備任何 replication 能力

## 實驗環境

- Docker Compose，PostgreSQL instance（publisher + subscriber(s) / primary + standby）
- 14 種測試場景（8 種 DDL + 5 種 Sequence + 1 種 Synchronous Commit）+ 6 種 Hybrid PR+LR 測試，每個測試前自動重建環境確保乾淨狀態
- 支援單一 subscriber、多 subscriber（1 pub + 2 read-only subs）、physical replication（1 primary + 1 standby）及 hybrid PR+LR（1 primary + 1 standby + 1 subscriber）拓撲

## 五種測試模式

### 1. 原生 Logical Replication（PG 18）

```bash
./run-tests.sh          # 全部測試
./run-tests.sh 1        # 單一測試
```

直接執行 DDL，觀察原生 logical replication 的行為。

### 2. pglogical `replicate_ddl_command`（PG 18）

```bash
./run-tests.sh --pglogical      # 全部測試
./run-tests.sh --pglogical 1    # 單一測試
```

使用 pglogical extension 的 `replicate_ddl_command()` 手動包裹 DDL。

### 3. pgl_ddl_deploy 自動 DDL replication（PG 17）

```bash
./run-tests.sh --pgl-ddl-deploy      # 全部測試
./run-tests.sh --pgl-ddl-deploy 1    # 單一測試
```

使用 pgl_ddl_deploy extension，透過 event trigger 自動攔截 DDL 並同步。

> 注意：pgl_ddl_deploy 目前最高支援 PG 17，因此此模式使用 PG 17。

### 4. pgl_ddl_deploy 多 Subscriber（1 Publisher + 2 Read-Only Subscribers, PG 17）

```bash
./run-tests.sh --pgl-ddl-deploy-multi      # 全部測試
./run-tests.sh --pgl-ddl-deploy-multi 1    # 單一測試
```

與模式 3 相同的 pgl_ddl_deploy 自動攔截，但使用 1 publisher + 2 subscriber 拓撲。
兩個 subscriber 設定為 `default_transaction_read_only = on`，驗證：
- DDL/DML 同時同步到兩個 subscriber
- Subscriber 拒絕直接寫入操作

### 5. Physical Replication（PG 18）

```bash
./run-tests.sh --physical      # 全部測試
./run-tests.sh --physical 1    # 單一測試
```

使用 PG 18 原生 streaming replication（Primary + Hot Standby），驗證 physical replication 天然同步 DDL 和 sequence。包含 `synchronous_commit = remote_apply` 驗證（RPO = 0）及 `pg_ctl promote` failover 測試。

### 6. Hybrid PR + LR Replication（PG 17）

```bash
./run-tests.sh --hybrid      # 全部測試
./run-tests.sh --hybrid 1    # 單一測試
```

驗證單一 Primary 可同時輸出 Physical Replication（給 Standby）和 Logical Replication（給 Subscriber）。架構：

```
Primary (PG 17, wal_level=logical)
├── PR (WAL Stream) ─→ Standby (PG 17, 唯讀)
└── LR (pglogical)  ─→ Subscriber (PG 17, 只收 products 表)
```

關鍵設定：`wal_level=logical` 是 `replica` 的超集，可同時支援 PR 和 LR。

## 測試場景

### DDL 同步測試（01-08）

| # | DDL 操作 | 說明 |
|---|---------|------|
| 01 | `ALTER TABLE ADD COLUMN` | 新增欄位 |
| 02 | `ALTER TABLE DROP COLUMN` | 刪除欄位 |
| 03 | `ALTER TABLE ALTER COLUMN TYPE` | 改變欄位型別 (VARCHAR -> TEXT) |
| 04 | `CREATE INDEX` | 建立索引 |
| 05 | `CREATE TABLE` | 建立新表並加入 replication |
| 06 | `DROP TABLE` | 刪除表 |
| 07 | `ALTER TABLE RENAME COLUMN` | 重新命名欄位 |
| 08 | `ALTER TABLE RENAME TO` | 重新命名表 |

### Sequence 同步測試（09-13）

| # | 測試 | 說明 |
|---|------|------|
| 09 | SERIAL sequence 值同步 | INSERT 多筆資料後，檢查 subscriber 的 sequence 值是否跟上 |
| 10 | CREATE SEQUENCE | 建立獨立 sequence，驗證 DDL 是否同步 |
| 11 | ALTER SEQUENCE | 修改 sequence 屬性（INCREMENT、RESTART），驗證 DDL 是否同步 |
| 12 | DROP SEQUENCE | 刪除 sequence，驗證 DDL 是否同步 |
| 13 | nextval 衝突測試 | 在 subscriber 嘗試 INSERT（使用 DEFAULT id），驗證是否產生衝突 |

### Synchronous Commit 測試（14，僅 Physical Replication）

| # | 測試 | 說明 |
|---|------|------|
| 14 | Synchronous Commit | `synchronous_commit = remote_apply`，驗證 primary 寫入後 standby 立即可讀（RPO = 0） |

### Hybrid PR + LR 測試（01-06，僅 Hybrid 模式）

| # | 測試 | 說明 |
|---|------|------|
| 01 | PR + LR 同時運作 | Primary INSERT → Standby 和 Subscriber 都收到 |
| 02 | DDL 同步差異 | Primary ADD COLUMN → Standby 有（PR）、Subscriber 無（原生 LR） |
| 03 | UUID 無 Sequence 問題 | UUID PK 無 sequence 同步問題，三端資料筆數一致 |
| 04 | PR Standby 唯讀 | Standby 無法 INSERT |
| 05 | LR Subscriber 可寫 | Subscriber 可以 INSERT 自己的資料 |
| 06 | 選擇性同步 | 新建 orders 表，PR 同步到 Standby，LR 不同步（未加入 replication set） |

## 實驗結果

### DDL 同步（01-08）

| # | DDL | 原生 LR | pglogical 手動 | pgl_ddl_deploy 自動 | pgl_ddl_deploy 多 Sub | Physical Repl. |
|---|-----|---------|---------------|-------------------|-----------------------|----------------|
| 01 | ADD COLUMN | **中斷** | 成功 | 成功 | 成功 | 成功 |
| 02 | DROP COLUMN | 正常 | 成功 | 成功 | 成功 | 成功 |
| 03 | ALTER COLUMN TYPE | **中斷** | 成功 | 成功 | 成功 | 成功 |
| 04 | CREATE INDEX | 正常 | 成功 | 成功* | 成功* | 成功 |
| 05 | CREATE TABLE | **中斷** | 成功 | 成功 | 成功 | 成功 |
| 06 | DROP TABLE | 不中斷但失效 | 成功 | 成功 | 成功 | 成功 |
| 07 | RENAME COLUMN | **中斷** | 成功 | 成功 | 成功 | 成功 |
| 08 | RENAME TABLE | **中斷** | 成功 | 成功 | 成功 | 成功 |

\* pgl_ddl_deploy 預設的 `create_tags` 不含 `CREATE INDEX`，需在 `set_configs` 中手動加入。

### Sequence 同步（09-13）

| # | 測試 | pgl_ddl_deploy（無值同步） | pgl_ddl_deploy + synchronize_sequence | Physical Repl. |
|---|------|--------------------------|---------------------------------------|----------------|
| 09 | Sequence 值同步 | **不同步**（Pub=8, Sub=1） | 同步（Pub=8, Sub=1008） | 同步（Pub=8, Sub=36） |
| 10 | CREATE SEQUENCE | 成功 | 成功 | 成功 |
| 11 | ALTER SEQUENCE | 成功 | 成功 | 成功 |
| 12 | DROP SEQUENCE | 成功 | 成功 | 成功 |
| 13 | nextval 衝突 | **衝突**（`duplicate key id=1`） | 不衝突（Sub INSERT 取得 id=1009） | 不衝突（promote 後取得 id=37） |

### 原生 Logical Replication 的問題

- **5/8 的 DDL 會導致 replication 完全中斷**（01, 03, 05, 07, 08）
- 中斷後 apply worker 持續重試失敗，**整個 subscription 的所有表都停擺**
- DROP COLUMN 和 CREATE INDEX 不會中斷，因為 subscriber 多的欄位填 NULL、index 是 local 的
- DROP TABLE 不報錯但 replication 實質失效

### pglogical `replicate_ddl_command` 的特性

- 8/8 場景全部通過
- 必須**手動**用 `SELECT pglogical.replicate_ddl_command('...')` 包裹每一個 DDL
- 物件名稱必須 schema-qualified（如 `public.products`）
- `CREATE INDEX CONCURRENTLY` 不支援（無法在 transaction 內執行）
- 風險：如果有人忘了包裹，直接執行裸 DDL，就會回到原生的問題

### pgl_ddl_deploy 的特性

- 8/8 場景全部通過（加入 CREATE INDEX tag 後）
- 透過 event trigger **自動攔截** DDL，不需要手動包裹
- 需要注意 `pgl_ddl_deploy.set_configs` 中 `create_tags` / `drop_tags` 的設定，預設不含所有 DDL 類型
- `pgl_ddl_deploy.set_configs` 是 pgl_ddl_deploy 自己的設定表（非 pglogical），控制哪些 DDL 類型要攔截並同步到哪個 replication set
- CREATE INDEX 能同步的關鍵：預設 `create_tags` 不含 `CREATE INDEX`，需手動加入 `CREATE INDEX`/`ALTER INDEX` 到 `create_tags`、`DROP INDEX` 到 `drop_tags`
- 目前最高支援 PG 17，尚無 PG 18 套件

### 多 Subscriber 拓撲的特性

- 8/8 場景全部通過，DDL 和 DML 同時同步到兩個 subscriber
- Subscriber 透過 `default_transaction_read_only = on` 設為唯讀
- pglogical replication worker 以 superuser 身分執行，不受 read-only 限制，可正常接收同步
- 一般連線嘗試 INSERT/UPDATE/DELETE 會收到 `cannot execute ... in a read-only transaction` 錯誤
- 每個 subscriber 各自持有獨立的 replication slot（`pgl_postgres_provider_sub1`、`pgl_postgres_provider_sub2`）

### Physical Replication 的特性

- **14/14 場景全部通過**（8 DDL + 5 Sequence + 1 Synchronous Commit）
- DDL、DML、Sequence 全部透過 WAL byte-level 複製**天然同步**，不需要任何 extension
- Sequence 值在 standby 端略高於 primary（如 Primary=8, Standby=36），因為 WAL 中 sequence 的 prefetch 機制，但**不會低於 primary**，failover 後不會產生衝突
- `pg_ctl promote` 後 standby 立即可寫入，`pg_is_in_recovery()` 從 `t` 變為 `f`
- `synchronous_commit = remote_apply` 驗證成功：primary INSERT 後**立即**在 standby 可讀，`sent_lsn = replay_lsn`（RPO = 0）
- 注意：`synchronous_standby_names` 不能在啟動參數中設定，否則 initdb 階段會因為等待 standby 確認而 deadlock；需在 standby 連線後動態啟用（`ALTER SYSTEM SET`）

### Hybrid PR + LR 測試結果

| # | 測試 | Standby（PR）| Subscriber（LR）| 結果 |
|---|------|-------------|-----------------|------|
| 01 | PR + LR 同時運作 | 收到 INSERT | 收到 INSERT | 成功 |
| 02 | DDL 同步差異 | 有 weight 欄位 | 無 weight 欄位（LR 中斷） | 符合預期 |
| 03 | UUID 無 Sequence 問題 | 8 筆資料同步 | 8 筆資料同步 | 成功 |
| 04 | Standby 唯讀 | 拒絕 INSERT | - | 成功 |
| 05 | Subscriber 可寫 | - | INSERT 成功（UUID 無衝突） | 成功 |
| 06 | 選擇性同步 | orders 表存在 | orders 表不存在 | 成功 |

- `wal_level=logical` 向下相容 `replica`，PR 和 LR 可在同一個 Primary 上同時運作
- PR Standby 收到所有變更（DDL + DML + Sequence），因為是 byte-level WAL 複製
- LR Subscriber 只收到已加入 replication set 的表的 DML，DDL 和 sequence 值不會同步
- 測試 02 中 ADD COLUMN 後 INSERT 含新欄位資料會導致 LR 中斷（subscriber schema 不匹配），這正是 LR 的已知限制

### Sequence 同步問題與解法

#### 問題本質

PostgreSQL logical replication 傳輸的是 **row-level changes**（透過 WAL logical decoding），不是 SQL 語句。當 publisher 執行 INSERT 時：

1. `nextval('products_id_seq')` 在 publisher 端被呼叫，回傳 `4`
2. Replication stream 傳送的是展開後的資料列：`INSERT → id=4, name='Papaya', price=7.00`
3. Subscriber 的 replication worker **直接寫入** `id=4`，完全不經過 `nextval()`

結果：subscriber 的 `products_id_seq` 永遠停留在初始值 `1`，即使資料已經複製到 `id=8`。

#### Failover 時的衝突

當 publisher 掛掉，應用程式切換到 subscriber 寫入：

```sql
-- subscriber 上執行
INSERT INTO products (name, price) VALUES ('NewProduct', 5.00);
-- nextval('products_id_seq') 回傳 1（sequence 從未被使用）
-- 但 id=1 已存在 → ERROR: duplicate key value violates unique constraint "products_pkey"
```

#### pgl_ddl_deploy 的覆蓋範圍

pgl_ddl_deploy 的 `create_tags` 包含 `CREATE SEQUENCE` / `ALTER SEQUENCE`，`drop_tags` 包含 `DROP SEQUENCE`，因此 **sequence 的 DDL（結構）可以自動同步**。但 pgl_ddl_deploy 不處理 sequence 的**值同步**。

#### 完整解法：pgl_ddl_deploy + pglogical synchronize_sequence

由於 pgl_ddl_deploy 建構在 pglogical 之上，兩者共存於同一環境，可以組合使用：

| 功能 | 負責元件 | 方式 |
|------|---------|------|
| Sequence DDL 同步 | pgl_ddl_deploy | event trigger 自動攔截 |
| Sequence **值**同步 | pglogical | `replication_set_add_sequence()` + `synchronize_sequence()` |

```sql
-- 在 publisher 端執行：將 sequence 加入 replication set
SELECT pglogical.replication_set_add_sequence('default', 'public.products_id_seq');

-- 觸發同步（subscriber 的 sequence 會推進到 publisher 當前值 + 1000）
SELECT pglogical.synchronize_sequence('public.products_id_seq'::regclass);
```

同步後的狀態：

```
Publisher:   products_id_seq → last_value = 8
Subscriber:  products_id_seq → last_value = 1008  （8 + 1000 buffer）
```

**注意**：~1000 的 buffer 是安全間距，確保同步到 failover 之間即使有新 INSERT 也不會衝突。資料列的 id 值不受影響（已複製的 id=1~8 不會改變），只有 subscriber 上**未來** `nextval()` 產生的新 id 會從 1008 之後開始。

#### 注意事項

- 函式名稱是 `synchronize_sequence`（**單數**，接受 `regclass` 參數），不是 `synchronize_sequences`
- `replication_set_add_sequence()` 只需呼叫一次，之後 sequence 會持續留在 replication set 中
- `synchronize_sequence()` 需要**定期呼叫**才能保持值同步（例如透過 cron job 或 pg_cron）
- 每次同步都會在 subscriber 端增加 ~1000 的 buffer，因此 id 不會是連續的

## 研究結論（2026-02-04）

### PG18 原生 Logical Replication 不支援 Sequence 同步

經查證 PostgreSQL 18 官方文件，**PG18 的 logical replication 明確不支援 sequence 同步**：

> "Sequence data is not replicated."

- `CREATE SUBSCRIPTION` 沒有任何 sequence 相關參數
- **Sequence 原生同步是 PostgreSQL 19 的功能**（2025 年 10-11 月 commit），語法為 `CREATE PUBLICATION ... FOR ALL TABLES, ALL SEQUENCES` + `ALTER SUBSCRIPTION ... REFRESH SEQUENCES`
- PG19 引入專用 sequencesync worker，可自動批次同步 sequence 值（10,000 sequences ≈ 1 秒）

### PG18 + pglogical 的 Sequence 同步測試結果

在 PG18 + pglogical 環境下執行 tests 09-13，**全部通過**：

| # | 測試 | 結果 | 說明 |
|---|------|------|------|
| 09 | Sequence 值同步 | ✅ | Publisher `last_value=8`, Subscriber `last_value=1008`（+1000 buffer） |
| 10 | CREATE SEQUENCE | ✅ | 透過 `replicate_ddl_command` 成功同步 DDL |
| 11 | ALTER SEQUENCE | ✅ | `INCREMENT BY 5, RESTART WITH 2000` 正確同步 |
| 12 | DROP SEQUENCE | ✅ | 兩端都成功刪除 |
| 13 | Failover INSERT | ✅ | Subscriber INSERT 取得 `id=1009`，無 PK 衝突 |

### Logical Replication 下的最完整自動化方案

在 PG19 出來之前，若必須使用 logical replication 並需要 sequence 同步，最完整的 stack 為：

| 層級 | 元件 | 負責 |
|------|------|------|
| 基底 | PG17 + 原生 LR | DML（row data）同步 |
| 傳輸 | pglogical | `replicate_ddl_command` + `synchronize_sequence` |
| DDL 自動化 | pgl_ddl_deploy | event trigger 攔截 DDL，免手動包裝 |
| 值同步排程 | pg_cron | 定期呼叫 `synchronize_sequence()` |

> 注意：pgl_ddl_deploy 目前最高支援 PG17，因此整個 stack 鎖定在 PG17。

**缺點**：四個 extension 疊加，維護複雜度高。升級到 PG19 後可用原生 `FOR ALL SEQUENCES` 取代 pglogical + pg_cron 兩層。

### 但是：你真的需要 Logical Replication 嗎？

對於**主系統 + 備援**（Active-Passive）的場景，如果符合以下條件：

- 雲地 PG 版本一致
- 備援端只需唯讀
- 需要全資料同步
- RPO ≈ 0（不能丟資料）

**Physical（Streaming）Replication 是更好的選擇**：

| | Physical Replication | Logical Replication |
|---|---|---|
| Sequence 同步 | ✅ 天然支援 | ❌ 需 pglogical + pg_cron |
| DDL 同步 | ✅ 天然支援 | ❌ 需 pgl_ddl_deploy |
| 設定複雜度 | 低 | 高（四層 extension） |
| Failover 速度 | 快（promote standby） | 慢（需處理 sequence、subscription） |
| RPO = 0 | ✅ synchronous mode | 難以保證 |
| 跨版本支援 | ❌ 必須相同版本 | ✅ |
| 選擇性同步 | ❌ 整庫複製 | ✅ 可選表 |
| Replica 可寫入 | ❌ | ✅ |

### 建議架構（醫療系統雲地備援）

使用 **PG 18 + Physical Replication**。之前鎖定 PG17 的唯一原因是 pgl_ddl_deploy 沒有 PG18 套件，走 Physical Replication 後不需要任何額外 extension，版本限制不再存在。

```mermaid
graph LR
    subgraph 雲端
        P[Primary<br/>PG 18<br/>db_order / db_patient / db_inventory]
    end

    subgraph 地端
        S[Standby<br/>PG 18<br/>hot_standby = on<br/>唯讀]
    end

    P -->|PR - WAL Stream<br/>synchronous_commit = remote_apply<br/>RPO = 0| S
```

搭配 Patroni 或 repmgr 做自動 failover 管理。

**選擇 PG 18 的理由**：
- Physical Replication 不依賴任何 extension，無版本限制
- PG 18 的 `pg_createsubscriber --all` 可將 physical standby 一鍵轉成 logical subscriber，未來大版本升級時有用
- PG 18 replication 衝突記錄改進，有助於問題排查

**Physical Replication 補充**：
- Primary 和 Standby 可使用不同的 storage（如雲端 SSD + 地端 NAS），兩邊各自獨立
- 主版本（major version）相同即可，小版本（minor version）可不同（如 Primary 18.2 + Standby 18.5）
- 小版本升級只需替換 binary 重啟，有 standby 可滾動升級實現零停機
- 大版本升級需拆掉 standby → `pg_upgrade` primary → 重建 standby，期間無備援；若不能接受停機，可改用 logical replication 做零停機跨版本遷移

### Logical Replication 適合的場景

跨版本升級（如 PG17 → PG18 零停機遷移）、選擇性資料同步、備援端需要寫入、多源匯聚。

#### 多院區 PR 備援 + LR 匯聚到總部

各院區用 PR 做各自的備援，同時用 LR 將資料匯聚到總部資料湖做跨院分析。一個 PG instance 可以同時輸出 PR 和 LR（`wal_level=logical` 向下相容 `replica`）。

```mermaid
graph TB
    subgraph 台北院區
        TPE_P[台北 Primary<br/>PG 18]
        TPE_S[台北 Standby<br/>PG 18]
        TPE_P -->|PR - WAL Stream| TPE_S
    end

    subgraph 台中院區
        TXG_P[台中 Primary<br/>PG 18]
        TXG_S[台中 Standby<br/>PG 18]
        TXG_P -->|PR - WAL Stream| TXG_S
    end

    subgraph 高雄院區
        KHH_P[高雄 Primary<br/>PG 18]
        KHH_S[高雄 Standby<br/>PG 18]
        KHH_P -->|PR - WAL Stream| KHH_S
    end

    subgraph 總部
        DW[資料湖<br/>PG 18<br/>3 個 SUBSCRIPTION]
    end

    TPE_P -.->|LR - PUBLICATION| DW
    TXG_P -.->|LR - PUBLICATION| DW
    KHH_P -.->|LR - PUBLICATION| DW
```

> 注意：多源匯聚需要處理 PK 衝突問題（各院區的 SERIAL id 會重複）。建議使用 UUID 主鍵或院區前綴（如 `TPE-000001`）。

#### 為什麼 Standby 不能同時當 Subscriber

PR 的 standby 是唯讀的，LR 的 subscription 需要寫入權限（replication worker 要 INSERT 資料），因此 standby 無法接收 subscription。

```mermaid
graph LR
    A[台中 Primary] -.->|LR - 需要寫入| B[台北 Standby<br/>唯讀 ❌]
    C[台北 Primary] -->|PR - WAL Stream| B

    style B fill:#f66,stroke:#333,color:#fff
```

#### 擴展路徑

```mermaid
graph TB
    direction TB

    Phase1[Phase 1 - 現在<br/>單院區 PR 備援]
    Phase2[Phase 2 - 未來<br/>多院區各自 PR 備援]
    Phase3[Phase 3 - 未來<br/>加 LR 匯聚到總部資料湖]

    Phase1 -->|增加院區| Phase2
    Phase2 -->|總部需要跨院分析| Phase3

    style Phase1 fill:#4a9,stroke:#333,color:#fff
    style Phase2 fill:#69c,stroke:#333,color:#fff
    style Phase3 fill:#96c,stroke:#333,color:#fff
```

每個階段都是增量的，不需要打掉重建。Phase 1 的 PR 設定在 Phase 3 仍然保留，只是在 Primary 上額外加 `CREATE PUBLICATION`。

## 專案結構

```
.
├── Dockerfile                              # PG 18 + pglogical
├── Dockerfile.pgl-ddl-deploy               # PG 17 + pglogical + pgl_ddl_deploy
├── docker-compose.yml                      # 原生 LR / pglogical 環境
├── docker-compose.pgl-ddl-deploy.yml       # pgl_ddl_deploy 環境 (1 pub + 1 sub)
├── docker-compose.pgl-ddl-deploy-multi.yml # pgl_ddl_deploy 環境 (1 pub + 2 read-only subs)
├── docker-compose.physical-replication.yml # Physical Replication 環境 (1 primary + 1 standby)
├── docker-compose.hybrid-replication.yml   # Hybrid PR+LR 環境 (1 primary + 1 standby + 1 subscriber)
├── init/
│   ├── publisher-init.sql                  # pglogical publisher 初始化
│   ├── subscriber-init.sql                 # pglogical subscriber 初始化
│   ├── pgl-ddl-deploy-publisher-init.sql   # pgl_ddl_deploy publisher 初始化
│   ├── pgl-ddl-deploy-subscriber-init.sql  # pgl_ddl_deploy subscriber 初始化 (單一)
│   ├── pgl-ddl-deploy-subscriber1-init.sql # pgl_ddl_deploy subscriber-1 初始化 (多 sub)
│   ├── pgl-ddl-deploy-subscriber2-init.sql # pgl_ddl_deploy subscriber-2 初始化 (多 sub)
│   ├── physical-primary-init.sql           # Physical Replication primary 初始化
│   ├── physical-primary-pg-hba.sh          # Physical Replication pg_hba + replicator user
│   ├── physical-standby-setup.sh           # Physical Replication standby pg_basebackup 啟動
│   ├── hybrid-primary-init.sql             # Hybrid primary 初始化 (pglogical + products)
│   ├── hybrid-primary-pg-hba.sh            # Hybrid primary pg_hba + replicator user
│   ├── hybrid-standby-setup.sh             # Hybrid standby pg_basebackup 啟動
│   └── hybrid-subscriber-init.sql          # Hybrid subscriber 初始化 (pglogical node)
├── run-tests.sh                            # 測試執行腳本（支援 6 種模式）
├── tests/                                  # 原生 LR 測試（裸 DDL）
│   ├── 01~08-*.sql                         #   DDL 測試
│   └── 09~13-*.sql                         #   Sequence 測試
├── tests-pglogical/                        # pglogical 測試（replicate_ddl_command）
│   ├── 01~08-*.sql                         #   DDL 測試
│   └── 09~13-*.sql                         #   Sequence 測試（含 synchronize_sequence）
├── tests-pgl-ddl-deploy/                   # pgl_ddl_deploy 測試（裸 DDL，自動攔截）
│   ├── 01~08-*.sql                         #   DDL 測試
│   └── 09~13-*.sql                         #   Sequence 測試（含 synchronize_sequence）
├── tests-physical/                         # Physical Replication 測試
│   ├── 01~08-*.sql                         #   DDL 測試（天然同步）
│   ├── 09~13-*.sql                         #   Sequence 測試（天然同步）
│   └── 14-synchronous-commit.sql           #   Synchronous Commit RPO=0 驗證
└── tests-hybrid/                           # Hybrid PR+LR 測試
    ├── 01-pr-lr-simultaneous.sql           #   PR + LR 同時運作
    ├── 02-ddl-sync-difference.sql          #   DDL 同步差異
    ├── 03-sequence-behavior-difference.sql #   Sequence 行為差異
    ├── 04-pr-standby-readonly.sql          #   PR Standby 唯讀
    ├── 05-lr-subscriber-writable.sql       #   LR Subscriber 可寫
    └── 06-selective-sync.sql               #   選擇性同步
```
