-- 測試 CREATE SEQUENCE 是否透過 pgl_ddl_deploy 自動攔截並同步
-- pgl_ddl_deploy: create_tags 已包含 CREATE SEQUENCE，event trigger 會自動處理

CREATE SEQUENCE order_number_seq START WITH 1000 INCREMENT BY 1;
