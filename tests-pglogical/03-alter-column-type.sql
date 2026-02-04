-- 測試 03: ALTER COLUMN TYPE (via pglogical replicate_ddl_command)
-- 預期: 兩端型別一致，超長字串也能正常 replicate

SELECT pglogical.replicate_ddl_command(
    'ALTER TABLE public.products ALTER COLUMN name TYPE TEXT;'
);

INSERT INTO products (name, price) VALUES (REPEAT('Grapes-', 20), 2.00);
INSERT INTO products (name, price) VALUES ('Honeydew', 6.00);
