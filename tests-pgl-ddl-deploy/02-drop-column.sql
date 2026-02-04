-- 測試 02: DROP COLUMN
-- 在 publisher 刪除欄位，subscriber 仍有該欄位
-- 觀察 replication 是否中斷

-- [PUBLISHER] 刪除欄位
ALTER TABLE products DROP COLUMN price;

-- [PUBLISHER] 插入資料（不再有 price）
INSERT INTO products (name) VALUES ('Fig');
