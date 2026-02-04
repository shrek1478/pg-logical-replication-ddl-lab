-- 測試 01: ADD COLUMN
-- 在 publisher 新增欄位，subscriber 沒有該欄位
-- 觀察 replication 是否中斷

-- [PUBLISHER] 新增欄位
ALTER TABLE products ADD COLUMN weight NUMERIC;

-- [PUBLISHER] 插入帶有新欄位的資料
INSERT INTO products (name, price, weight) VALUES ('Durian', 5.00, 2.5);

-- [PUBLISHER] 也插入一筆不帶新欄位的資料
INSERT INTO products (name, price) VALUES ('Elderberry', 4.00);
