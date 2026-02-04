-- 測試 05: CREATE TABLE (via pglogical replicate_ddl_command)
-- 預期: 新表在兩端同時建立，資料正常 replicate

SELECT pglogical.replicate_ddl_command(
    'CREATE TABLE public.orders (
        id SERIAL PRIMARY KEY,
        product_id INT REFERENCES public.products(id),
        quantity INT NOT NULL,
        created_at TIMESTAMP DEFAULT NOW()
    );'
);

-- 將新表加入 default replication set
SELECT pglogical.replication_set_add_table('default', 'public.orders');

INSERT INTO orders (product_id, quantity) VALUES (1, 10);
INSERT INTO products (name, price) VALUES ('Kiwi', 2.50);
