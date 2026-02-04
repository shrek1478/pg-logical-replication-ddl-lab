-- 測試 SERIAL 欄位的 sequence 值是否會同步到 subscriber
-- pgl_ddl_deploy 處理 DDL 攔截，搭配 pglogical.synchronize_sequence 同步值
-- 同步後 subscriber 的 sequence 值會加上 ~1000 的 buffer

INSERT INTO products (name, price) VALUES ('Papaya', 7.00);
INSERT INTO products (name, price) VALUES ('Quince', 4.50);
INSERT INTO products (name, price) VALUES ('Rambutan', 6.00);
INSERT INTO products (name, price) VALUES ('Starfruit', 3.50);
INSERT INTO products (name, price) VALUES ('Tamarind', 5.50);

-- 將 products_id_seq 加入 replication set 並同步值
SELECT pglogical.replication_set_add_sequence('default', 'public.products_id_seq');
SELECT pglogical.synchronize_sequence('public.products_id_seq'::regclass);
