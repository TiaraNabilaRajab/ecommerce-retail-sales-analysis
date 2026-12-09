-- Each result is an observed count, not a manually assigned quality score.
-- Errors block export; warnings require review but do not justify inventing data.
-- Financial comparisons allow one cent of source rounding.
WITH checks AS (
    SELECT 'duplicate_id' AS check_name, 'customers' AS dataset,
           'error' AS severity, COUNT(*) - COUNT(DISTINCT customer_id) AS affected_rows,
           'Identifier must be unique and non-null' AS details FROM customers
    UNION ALL SELECT 'duplicate_id', 'products', 'error',
        COUNT(*) - COUNT(DISTINCT product_id), 'Identifier must be unique and non-null' FROM products
    UNION ALL SELECT 'duplicate_id', 'orders', 'error',
        COUNT(*) - COUNT(DISTINCT order_id), 'Identifier must be unique and non-null' FROM orders
    UNION ALL SELECT 'duplicate_id', 'order_items', 'error',
        COUNT(*) - COUNT(DISTINCT order_item_id), 'Identifier must be unique and non-null' FROM order_items
    UNION ALL SELECT 'duplicate_id', 'payments', 'error',
        COUNT(*) - COUNT(DISTINCT payment_id), 'Identifier must be unique and non-null' FROM payments
    UNION ALL SELECT 'duplicate_id', 'refunds', 'error',
        COUNT(*) - COUNT(DISTINCT refund_id), 'Identifier must be unique and non-null' FROM refunds
    UNION ALL SELECT 'duplicate_sku', 'products', 'error',
        COUNT(*) - COUNT(DISTINCT sku), 'SKU must be unique and non-null' FROM products

    UNION ALL SELECT 'missing_required_field', 'customers', 'error', COUNT(*),
        'At least one required field is null or blank' FROM customers
        WHERE NULLIF(TRIM(customer_id), '') IS NULL
           OR NULLIF(TRIM(created_at), '') IS NULL
           OR NULLIF(TRIM(country_code), '') IS NULL
           OR NULLIF(TRIM(acquisition_channel), '') IS NULL
           OR NULLIF(TRIM(customer_segment), '') IS NULL
    UNION ALL SELECT 'missing_required_field', 'products', 'error', COUNT(*),
        'At least one required field is null or blank' FROM products
        WHERE NULLIF(TRIM(product_id), '') IS NULL OR NULLIF(TRIM(sku), '') IS NULL
           OR NULLIF(TRIM(product_name), '') IS NULL OR NULLIF(TRIM(category), '') IS NULL
           OR NULLIF(TRIM(unit_cost), '') IS NULL OR NULLIF(TRIM(list_price), '') IS NULL
    UNION ALL SELECT 'missing_required_field', 'orders', 'error', COUNT(*),
        'At least one required field is null or blank' FROM orders
        WHERE NULLIF(TRIM(order_id), '') IS NULL OR NULLIF(TRIM(customer_id), '') IS NULL
           OR NULLIF(TRIM(ordered_at), '') IS NULL OR NULLIF(TRIM(order_status), '') IS NULL
           OR NULLIF(TRIM(currency), '') IS NULL OR NULLIF(TRIM(subtotal), '') IS NULL
           OR NULLIF(TRIM(tax_amount), '') IS NULL OR NULLIF(TRIM(shipping_amount), '') IS NULL
           OR NULLIF(TRIM(order_total), '') IS NULL
    UNION ALL SELECT 'missing_required_field', 'order_items', 'error', COUNT(*),
        'At least one required field is null or blank' FROM order_items
        WHERE NULLIF(TRIM(order_item_id), '') IS NULL OR NULLIF(TRIM(order_id), '') IS NULL
           OR NULLIF(TRIM(product_id), '') IS NULL OR NULLIF(TRIM(quantity), '') IS NULL
           OR NULLIF(TRIM(unit_price), '') IS NULL OR NULLIF(TRIM(discount_amount), '') IS NULL
           OR NULLIF(TRIM(line_total), '') IS NULL
    UNION ALL SELECT 'missing_required_field', 'payments', 'error', COUNT(*),
        'At least one required field is null or blank' FROM payments
        WHERE NULLIF(TRIM(payment_id), '') IS NULL OR NULLIF(TRIM(order_id), '') IS NULL
           OR NULLIF(TRIM(paid_at), '') IS NULL OR NULLIF(TRIM(payment_method), '') IS NULL
           OR NULLIF(TRIM(payment_status), '') IS NULL OR NULLIF(TRIM(amount), '') IS NULL
    UNION ALL SELECT 'missing_required_field', 'refunds', 'error', COUNT(*),
        'At least one required field is null or blank' FROM refunds
        WHERE NULLIF(TRIM(refund_id), '') IS NULL OR NULLIF(TRIM(payment_id), '') IS NULL
           OR NULLIF(TRIM(order_id), '') IS NULL OR NULLIF(TRIM(refunded_at), '') IS NULL
           OR NULLIF(TRIM(refund_reason), '') IS NULL OR NULLIF(TRIM(amount), '') IS NULL

    UNION ALL SELECT 'orphan_customer', 'orders', 'error', COUNT(*),
        'Customer does not exist' FROM orders o
        WHERE NOT EXISTS (SELECT 1 FROM customers c WHERE c.customer_id = o.customer_id)
    UNION ALL SELECT 'orphan_order', 'order_items', 'error', COUNT(*),
        'Order does not exist' FROM order_items i
        WHERE NOT EXISTS (SELECT 1 FROM orders o WHERE o.order_id = i.order_id)
    UNION ALL SELECT 'orphan_product', 'order_items', 'error', COUNT(*),
        'Product does not exist' FROM order_items i
        WHERE NOT EXISTS (SELECT 1 FROM products p WHERE p.product_id = i.product_id)
    UNION ALL SELECT 'orphan_order', 'payments', 'error', COUNT(*),
        'Order does not exist' FROM payments p
        WHERE NOT EXISTS (SELECT 1 FROM orders o WHERE o.order_id = p.order_id)
    UNION ALL SELECT 'orphan_order', 'refunds', 'error', COUNT(*),
        'Order does not exist' FROM refunds r
        WHERE NOT EXISTS (SELECT 1 FROM orders o WHERE o.order_id = r.order_id)
    UNION ALL SELECT 'invalid_refund_payment', 'refunds', 'error', COUNT(*),
        'Refund must reference a successful payment on the same order' FROM refunds r
        WHERE NOT EXISTS (
            SELECT 1 FROM payments p WHERE p.payment_id = r.payment_id
              AND p.order_id = r.order_id AND p.payment_status = 'succeeded'
        )
    UNION ALL SELECT 'missing_items', 'orders', 'error', COUNT(*),
        'Order has no line items' FROM orders o
        WHERE NOT EXISTS (SELECT 1 FROM order_items i WHERE i.order_id = o.order_id)
    UNION ALL SELECT 'missing_payment_attempt', 'orders', 'error', COUNT(*),
        'Order has no payment attempt' FROM orders o
        WHERE NOT EXISTS (SELECT 1 FROM payments p WHERE p.order_id = o.order_id)

    UNION ALL SELECT 'invalid_status', 'orders', 'error', COUNT(*),
        'Unexpected order status' FROM orders
        WHERE order_status NOT IN ('completed', 'cancelled', 'refunded', 'partially_refunded')
    UNION ALL SELECT 'invalid_status', 'payments', 'error', COUNT(*),
        'Unexpected payment status' FROM payments
        WHERE payment_status NOT IN ('succeeded', 'failed')
    UNION ALL SELECT 'invalid_method', 'payments', 'error', COUNT(*),
        'Unexpected payment method' FROM payments
        WHERE payment_method NOT IN ('card', 'paypal', 'bank_transfer')
    UNION ALL SELECT 'unsupported_currency', 'orders', 'error', COUNT(*),
        'USD-only analysis; do not aggregate currencies without conversion' FROM orders
        WHERE currency <> 'USD'
    UNION ALL SELECT 'invalid_numeric_value', 'products', 'error', COUNT(*),
        'Costs must be nonnegative and list prices positive numeric values' FROM products
        WHERE TYPEOF(unit_cost) NOT IN ('integer', 'real') OR unit_cost < 0
           OR TYPEOF(list_price) NOT IN ('integer', 'real') OR list_price <= 0
    UNION ALL SELECT 'invalid_numeric_value', 'order_items', 'error', COUNT(*),
        'Positive integer units and nonnegative numeric amounts required' FROM order_items
        WHERE TYPEOF(quantity) <> 'integer' OR quantity <= 0
           OR TYPEOF(unit_price) NOT IN ('integer', 'real') OR unit_price < 0
           OR TYPEOF(discount_amount) NOT IN ('integer', 'real') OR discount_amount < 0
           OR TYPEOF(line_total) NOT IN ('integer', 'real') OR line_total < 0
           OR discount_amount > quantity * unit_price + 0.011
    UNION ALL SELECT 'invalid_numeric_value', 'orders', 'error', COUNT(*),
        'Nonnegative numeric order components required' FROM orders
        WHERE TYPEOF(subtotal) NOT IN ('integer', 'real') OR subtotal < 0
           OR TYPEOF(tax_amount) NOT IN ('integer', 'real') OR tax_amount < 0
           OR TYPEOF(shipping_amount) NOT IN ('integer', 'real') OR shipping_amount < 0
           OR TYPEOF(order_total) NOT IN ('integer', 'real') OR order_total < 0
    UNION ALL SELECT 'invalid_numeric_value', 'payments', 'error', COUNT(*),
        'Payment attempts must have positive numeric amounts' FROM payments
        WHERE TYPEOF(amount) NOT IN ('integer', 'real') OR amount <= 0
    UNION ALL SELECT 'invalid_numeric_value', 'refunds', 'error', COUNT(*),
        'Refunds must have positive numeric amounts' FROM refunds
        WHERE TYPEOF(amount) NOT IN ('integer', 'real') OR amount <= 0

    UNION ALL SELECT 'line_total_mismatch', 'order_items', 'error', COUNT(*),
        'Expected quantity * unit_price - discount_amount' FROM order_items
        WHERE ABS(line_total - (quantity * unit_price - discount_amount)) > 0.011
    UNION ALL SELECT 'order_total_mismatch', 'orders', 'error', COUNT(*),
        'Expected subtotal + tax + shipping' FROM orders
        WHERE ABS(order_total - subtotal - tax_amount - shipping_amount) > 0.011
    UNION ALL SELECT 'subtotal_mismatch', 'orders', 'error', COUNT(*),
        'Order subtotal must equal sum of line totals' FROM orders o
        JOIN (SELECT order_id, SUM(line_total) AS total FROM order_items GROUP BY order_id) i
          ON i.order_id = o.order_id WHERE ABS(o.subtotal - i.total) > 0.011
    UNION ALL SELECT 'refund_exceeds_payment', 'refunds', 'error', COUNT(*),
        'Count of payments whose cumulative refunds exceed payment amount' FROM payments p
        JOIN (SELECT payment_id, SUM(amount) AS total FROM refunds GROUP BY payment_id) r
          ON r.payment_id = p.payment_id WHERE r.total - p.amount > 0.011
    UNION ALL SELECT 'paid_order_total_mismatch', 'orders', 'error', COUNT(*),
        'Non-cancelled order must be paid in full; cancelled order must have no successful receipts'
        FROM orders o LEFT JOIN (
            SELECT order_id, SUM(CASE WHEN payment_status = 'succeeded' THEN amount ELSE 0 END) AS paid
            FROM payments GROUP BY order_id
        ) p ON p.order_id = o.order_id
        WHERE (o.order_status <> 'cancelled' AND ABS(o.order_total - COALESCE(p.paid, 0)) > 0.011)
           OR (o.order_status = 'cancelled' AND COALESCE(p.paid, 0) > 0.011)
    UNION ALL SELECT 'refund_status_mismatch', 'orders', 'error', COUNT(*),
        'Refund records must agree with final order status' FROM orders o
        LEFT JOIN (SELECT order_id, SUM(amount) AS total FROM refunds GROUP BY order_id) r
          ON r.order_id = o.order_id
        WHERE (o.order_status IN ('refunded', 'partially_refunded') AND COALESCE(r.total, 0) <= 0)
           OR (o.order_status IN ('completed', 'cancelled') AND COALESCE(r.total, 0) > 0)
           OR (o.order_status = 'refunded' AND ABS(o.order_total - COALESCE(r.total, 0)) > 0.011)
           OR (o.order_status = 'partially_refunded' AND r.total >= o.order_total)

    UNION ALL SELECT 'invalid_date', 'customers', 'error', COUNT(*),
        'Unparseable registration date' FROM customers WHERE DATE(created_at) IS NULL
    UNION ALL SELECT 'invalid_date', 'orders', 'error', COUNT(*),
        'Unparseable order timestamp' FROM orders WHERE DATETIME(ordered_at) IS NULL
    UNION ALL SELECT 'invalid_date', 'payments', 'error', COUNT(*),
        'Unparseable payment timestamp' FROM payments WHERE DATETIME(paid_at) IS NULL
    UNION ALL SELECT 'invalid_date', 'refunds', 'error', COUNT(*),
        'Unparseable refund timestamp' FROM refunds WHERE DATETIME(refunded_at) IS NULL
    UNION ALL SELECT 'order_before_registration', 'orders', 'warning', COUNT(*),
        'Retain source timestamps; investigate with data owner' FROM orders o
        JOIN customers c ON c.customer_id = o.customer_id
        WHERE DATE(o.ordered_at) < DATE(c.created_at)
    UNION ALL SELECT 'payment_before_order', 'payments', 'warning', COUNT(*),
        'Retain source timestamps; investigate with data owner' FROM payments p
        JOIN orders o ON o.order_id = p.order_id
        WHERE DATETIME(p.paid_at) < DATETIME(o.ordered_at)
    UNION ALL SELECT 'refund_before_payment', 'refunds', 'warning', COUNT(*),
        'Flag in v_refund_quality; keep amount and timestamp unchanged' FROM refunds r
        JOIN payments p ON p.payment_id = r.payment_id
        WHERE DATETIME(r.refunded_at) < DATETIME(p.paid_at)
)
SELECT check_name, dataset, severity, affected_rows, details
FROM checks ORDER BY severity, dataset, check_name;
