-- 測試 01: ADD COLUMN
-- Physical Replication: ADD COLUMN 天然同步，standby 自動擁有新欄位

-- [PRIMARY] 新增欄位
ALTER TABLE products ADD COLUMN weight NUMERIC;

-- [PRIMARY] 插入帶有新欄位的資料
INSERT INTO products (name, price, weight) VALUES ('Durian', 5.00, 2.5);

-- [PRIMARY] 也插入一筆不帶新欄位的資料
INSERT INTO products (name, price) VALUES ('Elderberry', 4.00);
