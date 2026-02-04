CREATE EXTENSION pglogical;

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
