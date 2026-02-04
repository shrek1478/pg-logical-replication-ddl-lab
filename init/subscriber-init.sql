CREATE TABLE products (
    id SERIAL PRIMARY KEY,
    name VARCHAR(100) NOT NULL,
    price NUMERIC(10,2)
);

CREATE SUBSCRIPTION my_sub
    CONNECTION 'host=publisher port=5432 dbname=postgres user=postgres password=postgres'
    PUBLICATION my_pub;
