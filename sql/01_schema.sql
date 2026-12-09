-- SQLite. Definitions mirror the supplied database; constraints were not
-- present in the source. Run 02_data_quality_checks.sql before analysis.
-- On an empty database, import the six source CSVs after creating these tables.
CREATE TABLE IF NOT EXISTS customers (
    customer_id TEXT,
    created_at TEXT,
    country_code TEXT,
    acquisition_channel TEXT,
    customer_segment TEXT
);

CREATE TABLE IF NOT EXISTS products (
    product_id TEXT,
    sku TEXT,
    product_name TEXT,
    category TEXT,
    unit_cost NUMERIC,
    list_price NUMERIC
);

CREATE TABLE IF NOT EXISTS orders (
    order_id TEXT,
    customer_id TEXT,
    ordered_at TEXT,
    order_status TEXT,
    currency TEXT,
    subtotal NUMERIC,
    tax_amount NUMERIC,
    shipping_amount NUMERIC,
    order_total NUMERIC
);

CREATE TABLE IF NOT EXISTS order_items (
    order_item_id TEXT,
    order_id TEXT,
    product_id TEXT,
    quantity INTEGER,
    unit_price NUMERIC,
    discount_amount NUMERIC,
    line_total NUMERIC
);

CREATE TABLE IF NOT EXISTS payments (
    payment_id TEXT,
    order_id TEXT,
    paid_at TEXT,
    payment_method TEXT,
    payment_status TEXT,
    amount NUMERIC
);

CREATE TABLE IF NOT EXISTS refunds (
    refund_id TEXT,
    payment_id TEXT,
    order_id TEXT,
    refunded_at TEXT,
    refund_reason TEXT,
    amount NUMERIC
);

CREATE INDEX IF NOT EXISTS idx_customers_id ON customers(customer_id);
CREATE INDEX IF NOT EXISTS idx_products_id ON products(product_id);
CREATE INDEX IF NOT EXISTS idx_orders_id ON orders(order_id);
CREATE INDEX IF NOT EXISTS idx_orders_customer ON orders(customer_id);
CREATE INDEX IF NOT EXISTS idx_items_order ON order_items(order_id);
CREATE INDEX IF NOT EXISTS idx_items_product ON order_items(product_id);
CREATE INDEX IF NOT EXISTS idx_payments_id ON payments(payment_id);
CREATE INDEX IF NOT EXISTS idx_payments_order ON payments(order_id);
CREATE INDEX IF NOT EXISTS idx_refunds_payment ON refunds(payment_id);
CREATE INDEX IF NOT EXISTS idx_refunds_order ON refunds(order_id);
