-- 測試 02: DROP COLUMN
-- Physical Replication: DROP COLUMN 天然同步，standby 自動移除欄位

-- [PRIMARY] 刪除欄位
ALTER TABLE products DROP COLUMN price;

-- [PRIMARY] 插入資料（不再有 price）
INSERT INTO products (name) VALUES ('Fig');
