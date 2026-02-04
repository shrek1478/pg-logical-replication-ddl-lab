# PostgreSQL Logical Replication DDL 實驗

驗證 PostgreSQL logical replication 不支援 DDL 同步的問題，並測試兩種解決方案。

## 實驗環境

- Docker Compose，兩個 PostgreSQL instance（publisher + subscriber）
- 8 種 DDL 場景，每個測試前自動重建環境確保乾淨狀態

## 三種測試模式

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

| # | DDL | 原生 LR | pglogical 手動 | pgl_ddl_deploy 自動 |
|---|-----|---------|---------------|-------------------|
| 01 | ADD COLUMN | **中斷** | 成功 | 成功 |
| 02 | DROP COLUMN | 正常 | 成功 | 成功 |
| 03 | ALTER COLUMN TYPE | **中斷** | 成功 | 成功 |
| 04 | CREATE INDEX | 正常 | 成功 | 成功* |
| 05 | CREATE TABLE | **中斷** | 成功 | 成功 |
| 06 | DROP TABLE | 不中斷但失效 | 成功 | 成功 |
| 07 | RENAME COLUMN | **中斷** | 成功 | 成功 |
| 08 | RENAME TABLE | **中斷** | 成功 | 成功 |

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
- 需要注意 `create_tags` / `drop_tags` 的設定，預設不含所有 DDL 類型
- 目前最高支援 PG 17，尚無 PG 18 套件

## 專案結構

```
.
├── Dockerfile                              # PG 18 + pglogical
├── Dockerfile.pgl-ddl-deploy               # PG 17 + pglogical + pgl_ddl_deploy
├── docker-compose.yml                      # 原生 LR / pglogical 環境
├── docker-compose.pgl-ddl-deploy.yml       # pgl_ddl_deploy 環境
├── init/
│   ├── publisher-init.sql                  # pglogical publisher 初始化
│   ├── subscriber-init.sql                 # pglogical subscriber 初始化
│   ├── pgl-ddl-deploy-publisher-init.sql   # pgl_ddl_deploy publisher 初始化
│   └── pgl-ddl-deploy-subscriber-init.sql  # pgl_ddl_deploy subscriber 初始化
├── run-tests.sh                            # 測試執行腳本
├── tests/                                  # 原生 LR 測試（裸 DDL）
├── tests-pglogical/                        # pglogical 測試（replicate_ddl_command）
└── tests-pgl-ddl-deploy/                   # pgl_ddl_deploy 測試（裸 DDL，自動攔截）
```
