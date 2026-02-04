-- 測試 DROP SEQUENCE 是否透過 pgl_ddl_deploy 自動攔截並同步
-- pgl_ddl_deploy: drop_tags 已包含 DROP SEQUENCE，event trigger 會自動處理
-- 先建立 sequence，再刪除

CREATE SEQUENCE order_number_seq START WITH 1000 INCREMENT BY 1;

DROP SEQUENCE order_number_seq;
