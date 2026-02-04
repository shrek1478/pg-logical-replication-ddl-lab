-- 測試 02: DDL 同步差異
-- Primary ADD COLUMN → Standby 有（PR 天然同步）、Subscriber 無（原生 LR 不同步 DDL）

ALTER TABLE products ADD COLUMN weight NUMERIC;

INSERT INTO products (name, price, weight) VALUES ('Grape', 2.50, 0.5);
