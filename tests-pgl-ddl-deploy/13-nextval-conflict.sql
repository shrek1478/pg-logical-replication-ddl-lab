-- 測試同步 sequence 後在 subscriber 端 INSERT 是否不會衝突
-- pgl_ddl_deploy 處理 DDL 攔截，搭配 pglogical.synchronize_sequence 同步值
-- 同步後 subscriber 的 nextval 會跳過已使用的值，不產生衝突
-- 注意：此測試的 subscriber INSERT 由 run-tests.sh 執行

INSERT INTO products (name, price) VALUES ('Papaya', 7.00);
INSERT INTO products (name, price) VALUES ('Quince', 4.50);
INSERT INTO products (name, price) VALUES ('Rambutan', 6.00);
INSERT INTO products (name, price) VALUES ('Starfruit', 3.50);
INSERT INTO products (name, price) VALUES ('Tamarind', 5.50);

-- 同步 sequence 值
SELECT pglogical.replication_set_add_sequence('default', 'public.products_id_seq');
SELECT pglogical.synchronize_sequence('public.products_id_seq'::regclass);
