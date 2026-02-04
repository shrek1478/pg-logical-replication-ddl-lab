-- 測試 subscriber 端使用 DEFAULT id 進行 INSERT 時是否會產生衝突
-- 原生 LR: sequence 不同步，subscriber 的 nextval 從 1 開始，會與已複製的資料衝突
-- 注意：此測試的 subscriber INSERT 由 run-tests.sh 執行

INSERT INTO products (name, price) VALUES ('Papaya', 7.00);
INSERT INTO products (name, price) VALUES ('Quince', 4.50);
INSERT INTO products (name, price) VALUES ('Rambutan', 6.00);
INSERT INTO products (name, price) VALUES ('Starfruit', 3.50);
INSERT INTO products (name, price) VALUES ('Tamarind', 5.50);
