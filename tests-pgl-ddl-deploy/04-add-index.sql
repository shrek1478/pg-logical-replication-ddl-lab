-- 測試 04: CREATE INDEX
-- 在 publisher 建立 index，subscriber 沒有
-- 預期 replication 不受影響（index 是 local 的）

-- [PUBLISHER] 建立 index
CREATE INDEX idx_products_price ON products(price);

-- [PUBLISHER] 插入資料
INSERT INTO products (name, price) VALUES ('Jackfruit', 8.00);
