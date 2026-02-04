-- 測試 13: Sequence 衝突測試
-- Physical Replication: sequence 天然同步，promote 後 standby 繼承正確的 nextval，不會產生衝突

INSERT INTO products (name, price) VALUES ('Papaya', 7.00);
INSERT INTO products (name, price) VALUES ('Quince', 4.50);
INSERT INTO products (name, price) VALUES ('Rambutan', 6.00);
INSERT INTO products (name, price) VALUES ('Starfruit', 3.50);
INSERT INTO products (name, price) VALUES ('Tamarind', 5.50);
