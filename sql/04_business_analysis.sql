-- SQLite; run 01, audit 02, then 03 first.
-- USD. Payment counts are attempts, not orders.
-- "Net collections" = successful payments - recorded refunds, INCLUDING
-- tax/shipping; this is NOT net merchandise revenue or profit.
-- Sales months use ORDER cohorts and their lifetime receipts/refunds.
-- Q24 separately uses refund EVENT months, with a timestamp-quality flag.
-- Export markers are read by run_sql_analysis.py; each query also runs alone.

-- A. SALES PERFORMANCE
-- export: q01_total_sales.csv
SELECT ROUND(COALESCE(SUM(total_paid), 0), 2) AS total_successful_payments,
       ROUND(COALESCE(SUM(total_refunded), 0), 2) AS total_refunds,
       ROUND(COALESCE(SUM(net_collections), 0), 2) AS total_net_collections
FROM v_order_financials;

-- export: q02_monthly_trend.csv
SELECT SUBSTR(ordered_at, 1, 7) AS order_month, COUNT(*) AS total_orders,
       ROUND(SUM(total_paid), 2) AS total_paid,
       ROUND(SUM(total_refunded), 2) AS total_refunds,
       ROUND(SUM(net_collections), 2) AS net_collections
FROM v_order_financials
GROUP BY order_month ORDER BY order_month;

-- export: q03_highest_lowest_month.csv
WITH monthly AS (
    SELECT SUBSTR(ordered_at, 1, 7) AS order_month, SUM(net_collections) AS net_collections
    FROM v_order_financials GROUP BY order_month
), ranked AS (
    SELECT *, DENSE_RANK() OVER (ORDER BY ROUND(net_collections, 2) DESC) AS highest_rank,
              DENSE_RANK() OVER (ORDER BY ROUND(net_collections, 2)) AS lowest_rank
    FROM monthly
)
SELECT 'Highest' AS type, order_month, ROUND(net_collections, 2) AS net_collections
FROM ranked WHERE highest_rank = 1
UNION ALL
SELECT 'Lowest', order_month, ROUND(net_collections, 2)
FROM ranked WHERE lowest_rank = 1
ORDER BY type, order_month;

-- export: q04_order_status.csv
SELECT order_status, COUNT(*) AS total_orders,
       ROUND(SUM(order_total), 2) AS total_order_value,
       ROUND(100.0 * COUNT(*) / NULLIF((SELECT COUNT(*) FROM orders), 0), 2) AS percentage
FROM orders GROUP BY order_status ORDER BY total_orders DESC, order_status;

-- AOV uses paid orders, including orders later refunded; cancelled orders excluded.
-- export: q05_aov.csv
SELECT COUNT(*) AS paid_orders,
       ROUND(AVG(total_paid), 2) AS average_paid_order_value,
       ROUND(AVG(net_collections), 2) AS net_collections_per_paid_order,
       ROUND(MIN(total_paid), 2) AS min_paid_order_value,
       ROUND(MAX(total_paid), 2) AS max_paid_order_value
FROM v_order_financials WHERE total_paid > 0;

-- B. PRODUCT PERFORMANCE: paid, non-cancelled orders; before refunds.
-- export: q06_top_products_qty.csv
SELECT product_id, product_name, category, SUM(quantity) AS total_quantity_sold,
       ROUND(SUM(line_total), 2) AS merchandise_value_before_refunds,
       ROUND(SUM(line_total) / SUM(quantity), 2) AS realized_unit_price
FROM v_paid_order_items GROUP BY product_id, product_name, category
ORDER BY total_quantity_sold DESC, product_id LIMIT 10;

-- export: q07_top_products_value.csv
SELECT product_id, product_name, category, SUM(quantity) AS total_quantity_sold,
       ROUND(SUM(line_total), 2) AS merchandise_value_before_refunds,
       ROUND(SUM(line_total) / SUM(quantity), 2) AS realized_unit_price
FROM v_paid_order_items GROUP BY product_id, product_name, category
ORDER BY merchandise_value_before_refunds DESC, product_id LIMIT 10;

-- export: q08_category_performance.csv
SELECT category, COUNT(*) AS order_lines, COUNT(DISTINCT order_id) AS paid_orders,
       SUM(quantity) AS total_quantity,
       ROUND(SUM(line_total), 2) AS merchandise_value_before_refunds,
       COUNT(DISTINCT product_id) AS unique_products
FROM v_paid_order_items GROUP BY category
ORDER BY merchandise_value_before_refunds DESC, category;

-- export: q09_category_comparison.csv
WITH category_sales AS (
    SELECT category, SUM(line_total) AS merchandise_value
    FROM v_paid_order_items GROUP BY category
)
SELECT category, ROUND(merchandise_value, 2) AS merchandise_value_before_refunds,
       ROUND(100.0 * merchandise_value / NULLIF(SUM(merchandise_value) OVER (), 0), 2) AS sales_percentage
FROM category_sales ORDER BY merchandise_value DESC, category;

-- Weighted realized prices/costs, not an unweighted average of order lines.
-- These are merchandise margins before refunds, not company profit.
-- export: q10_pricing_analysis.csv
SELECT category, COUNT(DISTINCT product_id) AS products_sold, SUM(quantity) AS units_sold,
       ROUND(SUM(quantity * list_price) / SUM(quantity), 2) AS weighted_list_price,
       ROUND(SUM(line_total) / SUM(quantity), 2) AS realized_unit_price,
       ROUND(SUM(quantity * unit_cost) / SUM(quantity), 2) AS weighted_unit_cost,
       ROUND(SUM(line_total - quantity * unit_cost), 2) AS merchandise_margin_before_refunds,
       ROUND(100.0 * SUM(line_total - quantity * unit_cost) / NULLIF(SUM(line_total), 0), 2) AS margin_percentage
FROM v_paid_order_items GROUP BY category ORDER BY margin_percentage DESC, category;

-- C. CUSTOMER PERFORMANCE: purchase = an order with a successful payment.
-- export: q11_customer_count.csv
SELECT COUNT(*) AS registered_customers,
       SUM(CASE WHEN placed_orders > 0 THEN 1 ELSE 0 END) AS customers_with_orders,
       SUM(CASE WHEN paid_orders > 0 THEN 1 ELSE 0 END) AS purchasing_customers,
       SUM(CASE WHEN paid_orders = 0 THEN 1 ELSE 0 END) AS customers_without_paid_orders
FROM v_customer_metrics;

-- export: q12_top_customers_value.csv
SELECT customer_id, customer_segment, country_code, acquisition_channel, paid_orders,
       ROUND(net_collections, 2) AS total_net_spent,
       ROUND(total_refunded, 2) AS total_refunded
FROM v_customer_metrics WHERE paid_orders > 0
ORDER BY total_net_spent DESC, customer_id LIMIT 20;

-- export: q13_top_customers_frequency.csv
SELECT customer_id, customer_segment, country_code, paid_orders, completed_orders,
       ROUND(net_collections, 2) AS total_net_spent,
       ROUND(total_paid / paid_orders, 2) AS average_paid_order_value
FROM v_customer_metrics WHERE paid_orders > 0
ORDER BY paid_orders DESC, customer_id LIMIT 20;

-- Legacy filename retained. This is observed per-customer spending and AOV,
-- NOT predicted lifetime value. One row per purchasing customer answers C4.
-- export: q14_customer_lifetime_value.csv
SELECT customer_id, paid_orders, ROUND(total_paid, 2) AS total_paid,
       ROUND(total_refunded, 2) AS total_refunded,
       ROUND(net_collections, 2) AS observed_net_spent,
       ROUND(total_paid / paid_orders, 2) AS average_paid_order_value,
       ROUND(net_collections / paid_orders, 2) AS net_collections_per_paid_order
FROM v_customer_metrics WHERE paid_orders > 0 ORDER BY customer_id;

-- Non-buyers have their own bucket, not "11+ Purchases".
-- export: q15_repeat_customers.csv
WITH buckets AS (
    SELECT CASE WHEN paid_orders = 0 THEN 0 WHEN paid_orders = 1 THEN 1
                WHEN paid_orders <= 5 THEN 2 WHEN paid_orders <= 10 THEN 3 ELSE 4 END AS bucket
    FROM v_customer_metrics
)
SELECT CASE bucket WHEN 0 THEN 'No paid purchases' WHEN 1 THEN 'One-Time Buyer'
                   WHEN 2 THEN '2-5 Purchases' WHEN 3 THEN '6-10 Purchases'
                   ELSE '11+ Purchases' END AS customer_category,
       COUNT(*) AS number_of_customers,
       ROUND(100.0 * COUNT(*) / NULLIF((SELECT COUNT(*) FROM customers), 0), 2) AS percentage_of_registered_customers
FROM buckets GROUP BY bucket ORDER BY bucket;

-- D. PAYMENT PERFORMANCE
-- export: q16_payment_methods.csv
SELECT payment_method, COUNT(*) AS total_attempts,
       COUNT(DISTINCT order_id) AS distinct_orders,
       SUM(CASE WHEN payment_status = 'succeeded' THEN 1 ELSE 0 END) AS successful_attempts,
       SUM(CASE WHEN payment_status = 'failed' THEN 1 ELSE 0 END) AS failed_attempts
FROM payments GROUP BY payment_method ORDER BY total_attempts DESC, payment_method;

-- Failed amounts are attempted amounts, never recognized sales.
-- export: q17_payment_methods_value.csv
SELECT payment_method,
       ROUND(SUM(CASE WHEN payment_status = 'succeeded' THEN amount ELSE 0 END), 2) AS successful_payment_amount,
       ROUND(SUM(CASE WHEN payment_status = 'failed' THEN amount ELSE 0 END), 2) AS failed_attempt_amount,
       ROUND(100.0 * SUM(CASE WHEN payment_status = 'succeeded' THEN 1 ELSE 0 END) / COUNT(*), 2) AS attempt_success_rate_percentage
FROM payments GROUP BY payment_method ORDER BY successful_payment_amount DESC, payment_method;

-- export: q18_payment_distribution.csv
WITH methods AS (
    SELECT payment_method, COUNT(*) AS attempts,
           SUM(CASE WHEN payment_status = 'succeeded' THEN amount ELSE 0 END) AS paid_amount
    FROM payments GROUP BY payment_method
)
SELECT payment_method, attempts,
       ROUND(100.0 * attempts / NULLIF(SUM(attempts) OVER (), 0), 2) AS attempt_percentage,
       ROUND(paid_amount, 2) AS successful_payment_amount,
       ROUND(100.0 * paid_amount / NULLIF(SUM(paid_amount) OVER (), 0), 2) AS successful_amount_percentage
FROM methods ORDER BY paid_amount DESC, payment_method;

-- export: q19_payment_status.csv
SELECT payment_status, COUNT(*) AS total_attempts,
       ROUND(100.0 * COUNT(*) / NULLIF((SELECT COUNT(*) FROM payments), 0), 2) AS percentage_of_attempts,
       ROUND(SUM(amount), 2) AS attempted_amount,
       ROUND(AVG(amount), 2) AS average_attempt_amount
FROM payments GROUP BY payment_status ORDER BY total_attempts DESC, payment_status;

-- E. REFUNDS AND CANCELLATIONS
-- export: q20_cancelled_orders.csv
SELECT COUNT(*) AS cancelled_orders,
       ROUND(100.0 * COUNT(*) / NULLIF((SELECT COUNT(*) FROM orders), 0), 2) AS percentage_of_all_orders,
       ROUND(COALESCE(SUM(order_total), 0), 2) AS cancelled_order_value
FROM orders WHERE order_status = 'cancelled';

-- Count from actual refund records, after aggregating to order grain.
-- export: q21_refunded_orders.csv
SELECT order_status, COUNT(*) AS refunded_orders,
       ROUND(100.0 * COUNT(*) / NULLIF((SELECT COUNT(*) FROM orders), 0), 2) AS percentage_of_all_orders
FROM v_order_financials WHERE refund_transactions > 0
GROUP BY order_status ORDER BY order_status;

-- export: q22_refund_summary.csv
SELECT COUNT(*) AS total_refund_transactions, COUNT(DISTINCT order_id) AS total_orders_refunded,
       ROUND(COALESCE(SUM(amount), 0), 2) AS total_refund_amount,
       ROUND(AVG(amount), 2) AS average_refund_amount,
       ROUND(MIN(amount), 2) AS min_refund_amount,
       ROUND(MAX(amount), 2) AS max_refund_amount,
       COALESCE(SUM(refund_before_payment), 0) AS refund_before_payment_count
FROM v_refund_quality;

-- Refunds have NO product_id, line_id or returned quantity.
-- Only category association can be observed, NOT which item was refunded.
-- A multi-category order appears in multiple categories; do not sum these
-- counts or treat them as returned units. No invented category refund amount.
-- export: q23_refund_by_category.csv
SELECT p.category, COUNT(DISTINCT r.order_id) AS orders_with_refund_containing_category,
       COUNT(DISTINCT r.refund_id) AS refund_events_on_orders_containing_category,
       COUNT(DISTINCT i.product_id) AS products_on_refunded_orders,
       'Order association only; refunded product is unknown' AS attribution_limit
FROM refunds r
JOIN order_items i ON i.order_id = r.order_id
JOIN products p ON p.product_id = i.product_id
GROUP BY p.category
ORDER BY orders_with_refund_containing_category DESC, p.category;

-- Cancellation timestamp is unavailable: cancellation is grouped by ORDER
-- month, not actual cancellation month. Refunds use recorded refund month.
-- export: q24_refund_trend.csv
WITH RECURSIVE bounds AS (
    SELECT MIN(month) AS first_month, MAX(month) AS last_month FROM (
        SELECT DATE(ordered_at, 'start of month') AS month FROM orders
        UNION ALL SELECT DATE(refunded_at, 'start of month') FROM refunds
    )
), months(month) AS (
    SELECT first_month FROM bounds WHERE first_month IS NOT NULL
    UNION ALL
    SELECT DATE(month, '+1 month') FROM months, bounds WHERE month < last_month
), cancellations AS (
    SELECT DATE(ordered_at, 'start of month') AS month, COUNT(*) AS cancelled_orders,
           SUM(order_total) AS cancelled_order_value
    FROM orders WHERE order_status = 'cancelled' GROUP BY month
), refund_months AS (
    SELECT DATE(refunded_at, 'start of month') AS month,
           COUNT(*) AS refund_events, COUNT(DISTINCT order_id) AS refunded_orders,
           SUM(amount) AS refund_amount, SUM(refund_before_payment) AS flagged_refunds
    FROM v_refund_quality GROUP BY month
)
SELECT SUBSTR(m.month, 1, 7) AS calendar_month,
       COALESCE(c.cancelled_orders, 0) AS cancelled_orders_by_order_month,
       ROUND(COALESCE(c.cancelled_order_value, 0), 2) AS cancelled_order_value,
       COALESCE(r.refund_events, 0) AS refund_events,
       COALESCE(r.refunded_orders, 0) AS refunded_orders_in_month,
       ROUND(COALESCE(r.refund_amount, 0), 2) AS total_refund_amount,
       COALESCE(r.flagged_refunds, 0) AS refund_before_payment_count
FROM months m LEFT JOIN cancellations c ON c.month = m.month
LEFT JOIN refund_months r ON r.month = m.month ORDER BY m.month;
