-- 測試 06: DROP TABLE (自動 DDL replication via pgl_ddl_deploy)
-- 預期: pgl_ddl_deploy 自動攔截 DROP TABLE 並同步到 subscriber

-- 先從 replication set 移除
SELECT pglogical.replication_set_remove_table('default', 'public.products');

DROP TABLE products CASCADE;
