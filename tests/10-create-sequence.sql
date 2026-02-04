-- 測試 CREATE SEQUENCE 是否會同步到 subscriber
-- 原生 LR: DDL 不會自動同步，subscriber 不會有這個 sequence

CREATE SEQUENCE order_number_seq START WITH 1000 INCREMENT BY 1;
