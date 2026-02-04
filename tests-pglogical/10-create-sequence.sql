-- 測試 CREATE SEQUENCE 是否透過 replicate_ddl_command 同步到 subscriber
-- pglogical: 使用 replicate_ddl_command 包裝 DDL

SELECT pglogical.replicate_ddl_command(
    'CREATE SEQUENCE public.order_number_seq START WITH 1000 INCREMENT BY 1;'
);
