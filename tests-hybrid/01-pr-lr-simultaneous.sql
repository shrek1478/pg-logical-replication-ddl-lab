-- 測試 01: PR + LR 同時運作
-- Primary INSERT → Standby（PR）和 Subscriber（LR）都應該收到

INSERT INTO products (name, price) VALUES ('Durian', 5.00);
INSERT INTO products (name, price) VALUES ('Elderberry', 4.00);
INSERT INTO products (name, price) VALUES ('Fig', 3.50);
