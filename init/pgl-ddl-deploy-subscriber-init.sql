CREATE EXTENSION pglogical;
CREATE EXTENSION pgl_ddl_deploy;

CREATE TABLE products (
    id SERIAL PRIMARY KEY,
    name VARCHAR(100) NOT NULL,
    price NUMERIC(10,2)
);

-- 建立 pglogical subscriber node
SELECT pglogical.create_node(
    node_name := 'subscriber',
    dsn := 'host=subscriber port=5432 dbname=postgres user=postgres password=postgres'
);
