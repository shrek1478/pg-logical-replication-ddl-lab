-- 測試 06: DROP TABLE
-- Physical Replication: DROP TABLE 天然同步，standby 自動移除該表

-- [PRIMARY] 刪除表
DROP TABLE products CASCADE;
