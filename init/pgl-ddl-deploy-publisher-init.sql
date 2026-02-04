CREATE EXTENSION pglogical;
CREATE EXTENSION pgl_ddl_deploy;

CREATE TABLE products (
    id SERIAL PRIMARY KEY,
    name VARCHAR(100) NOT NULL,
    price NUMERIC(10,2)
);

INSERT INTO products (name, price) VALUES
    ('Apple', 1.50),
    ('Banana', 0.75),
    ('Cherry', 3.00);

-- 建立 pglogical provider node
SELECT pglogical.create_node(
    node_name := 'provider',
    dsn := 'host=publisher port=5432 dbname=postgres user=postgres password=postgres'
);

-- 將 products 加入 default replication set
SELECT pglogical.replication_set_add_all_tables('default', ARRAY['public']);

-- 設定 pgl_ddl_deploy: 自動攔截 public schema 下所有 DDL
-- 預設 create_tags 不含 CREATE INDEX / DROP INDEX，需手動加入
INSERT INTO pgl_ddl_deploy.set_configs (
    set_name,
    include_schema_regex,
    lock_safe_deployment,
    allow_multi_statements,
    create_tags,
    drop_tags
) VALUES (
    'default',
    '.*',
    true,
    true,
    '{ALTER TABLE,CREATE SEQUENCE,ALTER SEQUENCE,CREATE SCHEMA,CREATE TABLE,CREATE FUNCTION,ALTER FUNCTION,CREATE TYPE,ALTER TYPE,CREATE VIEW,ALTER VIEW,COMMENT,CREATE RULE,CREATE TRIGGER,ALTER TRIGGER,CREATE INDEX,ALTER INDEX}',
    '{DROP SCHEMA,DROP TABLE,DROP FUNCTION,DROP TYPE,DROP VIEW,DROP SEQUENCE,DROP INDEX}'
);

-- 部署 event trigger
SELECT pgl_ddl_deploy.deploy(set_name) FROM pgl_ddl_deploy.set_configs;
