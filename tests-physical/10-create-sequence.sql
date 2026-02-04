-- 測試 10: CREATE SEQUENCE
-- Physical Replication: CREATE SEQUENCE 天然同步，standby 自動擁有該 sequence

CREATE SEQUENCE order_number_seq START WITH 1000 INCREMENT BY 1;
