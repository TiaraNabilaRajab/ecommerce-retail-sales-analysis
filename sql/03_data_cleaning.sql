-- Non-destructive preparation, not fabricated repairs.
-- The source audit found no missing fields, duplicate IDs, broken references,
-- or financial arithmetic errors. Some refund timestamps precede payment.
-- There is no evidence for replacement dates: retain these records and flag
-- them. Financial totals include all recorded refunds; timing is not trusted.
-- Run only after reviewing 02_data_quality_checks.sql.
DROP VIEW IF EXISTS v_customer_metrics;
DROP VIEW IF EXISTS v_paid_order_items;
DROP VIEW IF EXISTS v_order_financials;
DROP VIEW IF EXISTS v_refund_quality;

CREATE VIEW v_refund_quality AS
SELECT r.*,
       CASE WHEN DATETIME(r.refunded_at) < DATETIME(p.paid_at)
            THEN 1 ELSE 0 END AS refund_before_payment
FROM refunds r
JOIN payments p ON p.payment_id = r.payment_id;

-- Each child is aggregated BEFORE joining, preserving one row per order even
-- with retries, split payments, multiple refunds, or multiple line items.
CREATE VIEW v_order_financials AS
WITH payment_totals AS (
    SELECT order_id,
           SUM(CASE WHEN payment_status = 'succeeded' THEN amount ELSE 0 END) AS total_paid,
           SUM(CASE WHEN payment_status = 'succeeded' THEN 1 ELSE 0 END) AS successful_payments
    FROM payments GROUP BY order_id
),
refund_totals AS (
    SELECT order_id, SUM(amount) AS total_refunded, COUNT(*) AS refund_transactions
    FROM refunds GROUP BY order_id
)
SELECT o.*,
       COALESCE(p.total_paid, 0) AS total_paid,
       COALESCE(p.successful_payments, 0) AS successful_payments,
       COALESCE(r.total_refunded, 0) AS total_refunded,
       COALESCE(r.refund_transactions, 0) AS refund_transactions,
       COALESCE(p.total_paid, 0) - COALESCE(r.total_refunded, 0) AS net_collections
FROM orders o
LEFT JOIN payment_totals p ON p.order_id = o.order_id
LEFT JOIN refund_totals r ON r.order_id = o.order_id;

-- Merchandise value after line discount, before tax/shipping and refunds.
-- Refunds cannot be attributed to individual products from these source tables.
CREATE VIEW v_paid_order_items AS
SELECT i.*, p.product_name, p.category, p.unit_cost, p.list_price
FROM order_items i
JOIN products p ON p.product_id = i.product_id
JOIN v_order_financials o ON o.order_id = i.order_id
WHERE o.total_paid > 0 AND o.order_status <> 'cancelled';

CREATE VIEW v_customer_metrics AS
SELECT c.customer_id, c.customer_segment, c.country_code, c.acquisition_channel,
       COUNT(o.order_id) AS placed_orders,
       SUM(CASE WHEN o.total_paid > 0 THEN 1 ELSE 0 END) AS paid_orders,
       SUM(CASE WHEN o.order_status = 'completed' THEN 1 ELSE 0 END) AS completed_orders,
       COALESCE(SUM(o.total_paid), 0) AS total_paid,
       COALESCE(SUM(o.total_refunded), 0) AS total_refunded,
       COALESCE(SUM(o.net_collections), 0) AS net_collections
FROM customers c
LEFT JOIN v_order_financials o ON o.customer_id = c.customer_id
GROUP BY c.customer_id, c.customer_segment, c.country_code, c.acquisition_channel;
