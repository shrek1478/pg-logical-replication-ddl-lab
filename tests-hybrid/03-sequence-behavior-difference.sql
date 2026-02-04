-- 測試 03: UUID 無 Sequence 問題
-- 使用 UUID PK 後，不存在 sequence 值不同步的問題
-- Primary INSERT 多筆 → Standby 和 Subscriber 都收到，且無 sequence 衝突風險

INSERT INTO products (name, price) VALUES ('Honeydew', 6.00);
INSERT INTO products (name, price) VALUES ('Jackfruit', 8.00);
INSERT INTO products (name, price) VALUES ('Kiwi', 2.00);
INSERT INTO products (name, price) VALUES ('Lemon', 1.00);
INSERT INTO products (name, price) VALUES ('Mango', 3.00);
