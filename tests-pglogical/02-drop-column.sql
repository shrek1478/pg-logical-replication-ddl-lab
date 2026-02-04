-- 測試 02: DROP COLUMN (via pglogical replicate_ddl_command)
-- 原生 replication 本來就不會中斷，驗證 pglogical 行為是否一致

SELECT pglogical.replicate_ddl_command(
    'ALTER TABLE public.products DROP COLUMN price;'
);

INSERT INTO products (name) VALUES ('Fig');
