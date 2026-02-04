-- 測試 08: RENAME TABLE
-- Physical Replication: RENAME TABLE 天然同步，standby 自動更新表名

-- [PRIMARY] 重新命名表
ALTER TABLE products RENAME TO goods;

-- [PRIMARY] 用新表名插入資料
INSERT INTO goods (name, price) VALUES ('Mango', 3.50);
