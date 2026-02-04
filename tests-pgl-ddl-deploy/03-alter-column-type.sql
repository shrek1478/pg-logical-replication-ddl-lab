-- 測試 03: ALTER COLUMN TYPE
-- 在 publisher 改變欄位型別，subscriber 維持舊型別
-- 觀察 replication 是否中斷或資料是否能隱式轉換

-- [PUBLISHER] 改變型別 VARCHAR(100) -> TEXT
ALTER TABLE products ALTER COLUMN name TYPE TEXT;

-- [PUBLISHER] 插入一筆超過 100 字元的資料
INSERT INTO products (name, price) VALUES (REPEAT('Grapes-', 20), 2.00);

-- [PUBLISHER] 插入一筆正常資料
INSERT INTO products (name, price) VALUES ('Honeydew', 6.00);
