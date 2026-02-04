-- 測試 03: ALTER COLUMN TYPE
-- Physical Replication: ALTER COLUMN TYPE 天然同步，standby 自動變更型別

-- [PRIMARY] 改變型別 VARCHAR(100) -> TEXT
ALTER TABLE products ALTER COLUMN name TYPE TEXT;

-- [PRIMARY] 插入一筆超過 100 字元的資料
INSERT INTO products (name, price) VALUES (REPEAT('Grapes-', 20), 2.00);

-- [PRIMARY] 插入一筆正常資料
INSERT INTO products (name, price) VALUES ('Honeydew', 6.00);
