-- 測試 04: PR Standby 唯讀
-- 此 SQL 在 Primary 端執行，驗證邏輯在 run-tests.sh 中
-- Standby 應拒絕 INSERT（因為是 hot standby，唯讀）

INSERT INTO products (name, price) VALUES ('Nectarine', 4.50);
