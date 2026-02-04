-- 測試 DROP SEQUENCE 是否透過 replicate_ddl_command 同步到 subscriber
-- pglogical: 先建立再刪除

SELECT pglogical.replicate_ddl_command(
    'CREATE SEQUENCE public.order_number_seq START WITH 1000 INCREMENT BY 1;'
);

SELECT pglogical.replicate_ddl_command(
    'DROP SEQUENCE public.order_number_seq;'
);
