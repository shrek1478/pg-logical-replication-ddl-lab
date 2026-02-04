-- 測試 05: CREATE TABLE + 加入 publication
-- 在 publisher 建新表並加入 publication，subscriber 沒有該表
-- 觀察 subscription 是否報錯

-- [PUBLISHER] 建立新表
CREATE TABLE orders (
    id SERIAL PRIMARY KEY,
    product_id INT REFERENCES products(id),
    quantity INT NOT NULL,
    created_at TIMESTAMP DEFAULT NOW()
);

-- [PUBLISHER] 將新表加入 publication
ALTER PUBLICATION my_pub ADD TABLE orders;

-- [PUBLISHER] 插入資料到新表
INSERT INTO orders (product_id, quantity) VALUES (1, 10);

-- [PUBLISHER] 也插入一筆到 products 確認舊表 replication 是否仍正常
INSERT INTO products (name, price) VALUES ('Kiwi', 2.50);
