-- 測試 05: LR Subscriber 可寫
-- 此 SQL 在 Primary 端執行，驗證邏輯在 run-tests.sh 中
-- Subscriber 應該可以 INSERT 自己的資料（LR subscriber 可寫）
-- UUID PK 天然不會有衝突問題

INSERT INTO products (name, price) VALUES ('Olive', 5.50);
