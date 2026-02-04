-- 測試 DROP SEQUENCE 是否會同步到 subscriber
-- 原生 LR: DDL 不會自動同步
-- 先建立 sequence，再刪除

CREATE SEQUENCE order_number_seq START WITH 1000 INCREMENT BY 1;

DROP SEQUENCE order_number_seq;
