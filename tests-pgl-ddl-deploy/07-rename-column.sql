-- 測試 07: RENAME COLUMN
-- 在 publisher 重新命名欄位，subscriber 維持舊名
-- 觀察 replication 行為

-- [PUBLISHER] 重新命名欄位
ALTER TABLE products RENAME COLUMN name TO title;

-- [PUBLISHER] 用新欄位名插入資料
INSERT INTO products (title, price) VALUES ('Lemon', 1.00);
