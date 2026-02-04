-- 測試 05: CREATE TABLE (自動 DDL replication via pgl_ddl_deploy)
-- 預期: pgl_ddl_deploy 自動攔截 CREATE TABLE 並同步到 subscriber

CREATE TABLE orders (
    id SERIAL PRIMARY KEY,
    product_id INT REFERENCES products(id),
    quantity INT NOT NULL,
    created_at TIMESTAMP DEFAULT NOW()
);

-- 手動加入 replication set 以確保 DML 也能 replicate
SELECT pglogical.replication_set_add_table('default', 'public.orders');

INSERT INTO orders (product_id, quantity) VALUES (1, 10);
INSERT INTO products (name, price) VALUES ('Kiwi', 2.50);
