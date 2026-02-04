-- 測試 01: ADD COLUMN (via pglogical replicate_ddl_command)
-- 預期: DDL 同步到 subscriber，資料正常 replicate

SELECT pglogical.replicate_ddl_command(
    'ALTER TABLE public.products ADD COLUMN weight NUMERIC;'
);

INSERT INTO products (name, price, weight) VALUES ('Durian', 5.00, 2.5);
INSERT INTO products (name, price) VALUES ('Elderberry', 4.00);
