CREATE TABLE products (
    id SERIAL PRIMARY KEY,
    name VARCHAR(100) NOT NULL,
    price NUMERIC(10,2)
);

INSERT INTO products (name, price) VALUES
    ('Apple', 1.50),
    ('Banana', 0.75),
    ('Cherry', 3.00);

CREATE PUBLICATION my_pub FOR ALL TABLES;
