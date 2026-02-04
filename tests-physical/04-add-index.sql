-- 測試 04: CREATE INDEX
-- Physical Replication: index 天然同步（byte-level 複製包含所有物件）

-- [PRIMARY] 建立 index
CREATE INDEX idx_products_price ON products(price);

-- [PRIMARY] 插入資料
INSERT INTO products (name, price) VALUES ('Jackfruit', 8.00);
