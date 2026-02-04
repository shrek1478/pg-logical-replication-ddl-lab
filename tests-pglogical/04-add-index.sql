-- 測試 04: CREATE INDEX (via pglogical replicate_ddl_command)
-- 原生 replication 本來就不受影響，驗證 pglogical 行為

SELECT pglogical.replicate_ddl_command(
    'CREATE INDEX idx_products_price ON public.products(price);'
);

INSERT INTO products (name, price) VALUES ('Jackfruit', 8.00);
