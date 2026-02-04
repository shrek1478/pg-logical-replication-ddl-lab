-- 測試 14: Synchronous Commit 驗證 (RPO = 0)
-- Physical Replication: synchronous_commit = remote_apply
-- Primary 寫入完成代表 standby 已 apply，立即可讀

INSERT INTO products (name, price) VALUES ('SyncTest1', 11.11);
INSERT INTO products (name, price) VALUES ('SyncTest2', 22.22);
INSERT INTO products (name, price) VALUES ('SyncTest3', 33.33);
