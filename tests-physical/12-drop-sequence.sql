-- 測試 12: DROP SEQUENCE
-- Physical Replication: DROP SEQUENCE 天然同步，standby 自動移除 sequence

CREATE SEQUENCE order_number_seq START WITH 1000 INCREMENT BY 1;

DROP SEQUENCE order_number_seq;
