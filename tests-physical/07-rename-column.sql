-- 測試 07: RENAME COLUMN
-- Physical Replication: RENAME COLUMN 天然同步，standby 自動更新欄位名

-- [PRIMARY] 重新命名欄位
ALTER TABLE products RENAME COLUMN name TO title;

-- [PRIMARY] 用新欄位名插入資料
INSERT INTO products (title, price) VALUES ('Lemon', 1.00);
