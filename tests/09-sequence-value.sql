-- 測試 SERIAL 欄位的 sequence 值是否會同步到 subscriber
-- 原生 LR: sequence 值不會同步，subscriber 的 sequence 仍停留在初始值

INSERT INTO products (name, price) VALUES ('Papaya', 7.00);
INSERT INTO products (name, price) VALUES ('Quince', 4.50);
INSERT INTO products (name, price) VALUES ('Rambutan', 6.00);
INSERT INTO products (name, price) VALUES ('Starfruit', 3.50);
INSERT INTO products (name, price) VALUES ('Tamarind', 5.50);
