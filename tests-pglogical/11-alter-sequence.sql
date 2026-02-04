-- 測試 ALTER SEQUENCE 是否透過 replicate_ddl_command 同步到 subscriber
-- pglogical: 先建立再修改

SELECT pglogical.replicate_ddl_command(
    'CREATE SEQUENCE public.order_number_seq START WITH 1000 INCREMENT BY 1;'
);

SELECT pglogical.replicate_ddl_command(
    'ALTER SEQUENCE public.order_number_seq INCREMENT BY 5 RESTART WITH 2000;'
);
