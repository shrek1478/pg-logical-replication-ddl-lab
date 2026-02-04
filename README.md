# PostgreSQL Logical Replication DDL 實驗

驗證 PostgreSQL logical replication 不支援 DDL 同步的問題，並測試兩種解決方案。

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

Physical replication 天生不存在 DDL 同步問題。本實驗聚焦於 **logical replication 的 DDL 同步限制及解決方案**。

### 解決方案的層級關係

```
┌─────────────────────────────┐
│  pgl_ddl_deploy             │  ← 自動化層（event trigger 攔截 DDL）
├─────────────────────────────┤
│  pglogical                  │  ← 傳輸層（replicate_ddl_command 送 DDL）
├─────────────────────────────┤
│  PostgreSQL Logical Repl.   │  ← 基礎層（WAL 解碼、DML 同步）
└─────────────────────────────┘
```

- **pglogical**（2ndQuadrant/EDB）：提供 `replicate_ddl_command()` 函式，可以將 DDL 透過 replication 送到 subscriber 執行，但必須**手動**將每個 DDL 包在函式呼叫中
- **pgl_ddl_deploy**（Enova）：建構在 pglogical 之上，透過 PostgreSQL event trigger **自動攔截** DDL，再呼叫 `pglogical.replicate_ddl_command()` 同步，不需要手動包裹
- pgl_ddl_deploy **必須依賴 pglogical**，本身不具備任何 replication 能力

## 實驗環境

- Docker Compose，PostgreSQL instance（publisher + subscriber(s)）
- 8 種 DDL 場景，每個測試前自動重建環境確保乾淨狀態
- 支援單一 subscriber 及多 subscriber（1 pub + 2 read-only subs）拓撲

## 四種測試模式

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

## 測試場景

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

## 實驗結果

| # | DDL | 原生 LR | pglogical 手動 | pgl_ddl_deploy 自動 | pgl_ddl_deploy 多 Sub |
|---|-----|---------|---------------|-------------------|-----------------------|
| 01 | ADD COLUMN | **中斷** | 成功 | 成功 | 成功 |
| 02 | DROP COLUMN | 正常 | 成功 | 成功 | 成功 |
| 03 | ALTER COLUMN TYPE | **中斷** | 成功 | 成功 | 成功 |
| 04 | CREATE INDEX | 正常 | 成功 | 成功* | 成功* |
| 05 | CREATE TABLE | **中斷** | 成功 | 成功 | 成功 |
| 06 | DROP TABLE | 不中斷但失效 | 成功 | 成功 | 成功 |
| 07 | RENAME COLUMN | **中斷** | 成功 | 成功 | 成功 |
| 08 | RENAME TABLE | **中斷** | 成功 | 成功 | 成功 |

\* pgl_ddl_deploy 預設的 `create_tags` 不含 `CREATE INDEX`，需在 `set_configs` 中手動加入。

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

## 專案結構

```
.
├── Dockerfile                              # PG 18 + pglogical
├── Dockerfile.pgl-ddl-deploy               # PG 17 + pglogical + pgl_ddl_deploy
├── docker-compose.yml                      # 原生 LR / pglogical 環境
├── docker-compose.pgl-ddl-deploy.yml       # pgl_ddl_deploy 環境 (1 pub + 1 sub)
├── docker-compose.pgl-ddl-deploy-multi.yml # pgl_ddl_deploy 環境 (1 pub + 2 read-only subs)
├── init/
│   ├── publisher-init.sql                  # pglogical publisher 初始化
│   ├── subscriber-init.sql                 # pglogical subscriber 初始化
│   ├── pgl-ddl-deploy-publisher-init.sql   # pgl_ddl_deploy publisher 初始化
│   ├── pgl-ddl-deploy-subscriber-init.sql  # pgl_ddl_deploy subscriber 初始化 (單一)
│   ├── pgl-ddl-deploy-subscriber1-init.sql # pgl_ddl_deploy subscriber-1 初始化 (多 sub)
│   └── pgl-ddl-deploy-subscriber2-init.sql # pgl_ddl_deploy subscriber-2 初始化 (多 sub)
├── run-tests.sh                            # 測試執行腳本
├── tests/                                  # 原生 LR 測試（裸 DDL）
├── tests-pglogical/                        # pglogical 測試（replicate_ddl_command）
└── tests-pgl-ddl-deploy/                   # pgl_ddl_deploy 測試（裸 DDL，自動攔截）
```
