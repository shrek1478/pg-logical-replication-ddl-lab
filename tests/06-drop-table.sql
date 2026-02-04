-- 測試 06: DROP TABLE
-- 在 publisher 刪除表，subscriber 仍有該表
-- 觀察 replication 是否中斷

-- [PUBLISHER] 刪除表（需要先從 publication 移除或直接 drop）
DROP TABLE products CASCADE;

-- 預期：subscription 會因為找不到 publisher 端的表而報錯
