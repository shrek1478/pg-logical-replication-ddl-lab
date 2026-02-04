-- 測試 06: DROP TABLE (via pglogical replicate_ddl_command)
-- 預期: 兩端同時刪除表

-- 先從 replication set 移除
SELECT pglogical.replication_set_remove_table('default', 'public.products');

SELECT pglogical.replicate_ddl_command(
    'DROP TABLE public.products CASCADE;'
);
