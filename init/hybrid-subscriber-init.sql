CREATE EXTENSION pglogical;

-- Subscriber 需要手動建表（LR 不會自動建表）
CREATE TABLE products (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name VARCHAR(100) NOT NULL,
    price NUMERIC(10,2)
);

-- 建立 pglogical subscriber node
SELECT pglogical.create_node(
    node_name := 'subscriber',
    dsn := 'host=pg-hybrid-subscriber port=5432 dbname=postgres user=postgres password=postgres'
);

-- 注意: subscription 不能在 initdb 階段建立，因為 server 尚未完全啟動
-- 需要在 server 啟動後再執行 create_subscription
