-- 測試 05: CREATE TABLE
-- Physical Replication: CREATE TABLE 天然同步，不需要 publication 機制

-- [PRIMARY] 建立新表
CREATE TABLE orders (
    id SERIAL PRIMARY KEY,
    product_id INT REFERENCES products(id),
    quantity INT NOT NULL,
    created_at TIMESTAMP DEFAULT NOW()
);

-- [PRIMARY] 插入資料到新表
INSERT INTO orders (product_id, quantity) VALUES (1, 10);

-- [PRIMARY] 也插入一筆到 products 確認舊表 replication 是否仍正常
INSERT INTO products (name, price) VALUES ('Kiwi', 2.50);
