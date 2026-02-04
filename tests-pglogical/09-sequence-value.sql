-- 測試 SERIAL 欄位的 sequence 值是否會同步到 subscriber
-- pglogical: 透過 replication_set_add_sequence + synchronize_sequence 同步
-- 同步後 subscriber 的 sequence 值會加上 ~1000 的 buffer

INSERT INTO products (name, price) VALUES ('Papaya', 7.00);
INSERT INTO products (name, price) VALUES ('Quince', 4.50);
INSERT INTO products (name, price) VALUES ('Rambutan', 6.00);
INSERT INTO products (name, price) VALUES ('Starfruit', 3.50);
INSERT INTO products (name, price) VALUES ('Tamarind', 5.50);

-- 將 products_id_seq 加入 replication set
SELECT pglogical.replication_set_add_sequence('default', 'public.products_id_seq');

-- 觸發 sequence 同步
SELECT pglogical.synchronize_sequence('public.products_id_seq'::regclass);
