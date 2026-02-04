-- 測試 11: ALTER SEQUENCE
-- Physical Replication: ALTER SEQUENCE 天然同步，standby 自動更新 sequence 設定

CREATE SEQUENCE order_number_seq START WITH 1000 INCREMENT BY 1;

ALTER SEQUENCE order_number_seq INCREMENT BY 5 RESTART WITH 2000;
