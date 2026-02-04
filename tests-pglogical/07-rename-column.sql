-- 測試 07: RENAME COLUMN (via pglogical replicate_ddl_command)
-- 預期: 兩端欄位名一致，資料正常 replicate

SELECT pglogical.replicate_ddl_command(
    'ALTER TABLE public.products RENAME COLUMN name TO title;'
);

INSERT INTO products (title, price) VALUES ('Lemon', 1.00);
