-- 測試 06: 選擇性同步
-- 新建 orders 表，不加入 PUBLICATION（pglogical replication set）
-- PR 會同步到 Standby（byte-level 全複製）
-- LR 不會同步到 Subscriber（未加入 replication set）

CREATE TABLE orders (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    product_name VARCHAR(100) NOT NULL,
    quantity INTEGER NOT NULL,
    order_date TIMESTAMP DEFAULT NOW()
);

INSERT INTO orders (product_name, quantity) VALUES ('Apple', 10);
INSERT INTO orders (product_name, quantity) VALUES ('Banana', 20);
