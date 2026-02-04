-- 測試 ALTER SEQUENCE 是否會同步到 subscriber
-- 原生 LR: DDL 不會自動同步
-- 先建立 sequence（因每次測試都重建環境）

CREATE SEQUENCE order_number_seq START WITH 1000 INCREMENT BY 1;

ALTER SEQUENCE order_number_seq INCREMENT BY 5 RESTART WITH 2000;
