-- 測試 08: RENAME TABLE
-- 在 publisher 重新命名表，subscriber 維持舊名
-- 觀察 replication 是否中斷

-- [PUBLISHER] 重新命名表
ALTER TABLE products RENAME TO goods;

-- [PUBLISHER] 用新表名插入資料
INSERT INTO goods (name, price) VALUES ('Mango', 3.50);
