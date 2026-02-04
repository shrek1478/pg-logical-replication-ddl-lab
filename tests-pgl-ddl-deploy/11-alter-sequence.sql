-- 測試 ALTER SEQUENCE 是否透過 pgl_ddl_deploy 自動攔截並同步
-- pgl_ddl_deploy: create_tags 已包含 ALTER SEQUENCE，event trigger 會自動處理
-- 先建立 sequence，再修改

CREATE SEQUENCE order_number_seq START WITH 1000 INCREMENT BY 1;

ALTER SEQUENCE order_number_seq INCREMENT BY 5 RESTART WITH 2000;
