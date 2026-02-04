-- 測試 08: RENAME TABLE (via pglogical replicate_ddl_command)
-- 預期: 兩端表名一致，資料正常 replicate

SELECT pglogical.replicate_ddl_command(
    'ALTER TABLE public.products RENAME TO goods;'
);

INSERT INTO goods (name, price) VALUES ('Mango', 3.50);
