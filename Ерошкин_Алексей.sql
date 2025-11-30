-- 1. Распределение клиентов по сферам деятельности
SELECT job_industry_category, COUNT(*) as customer_count
FROM customer_3
GROUP BY job_industry_category
ORDER BY customer_count DESC;

-- 2. Общий доход по месяцам и сферам деятельности
SELECT 
    EXTRACT(YEAR FROM o.order_date) as year,
    EXTRACT(MONTH FROM o.order_date) as month,
    c.job_industry_category,
    SUM(oi.quantity * p.list_price) as total_income
FROM orders_3 o
JOIN order_items_3 oi ON o.order_id = oi.order_id
JOIN product_3 p ON oi.product_id = p.product_id
JOIN customer_3 c ON o.customer_id = c.customer_id
WHERE o.order_status = 'Approved'
GROUP BY year, month, c.job_industry_category
ORDER BY year, month, c.job_industry_category;

-- 3. Уникальные онлайн-заказы брендов для IT-клиентов
SELECT 
    p.brand,
    COUNT(DISTINCT CASE WHEN o.online_order is True THEN o.order_id END) as online_order_count
FROM product_3 p
LEFT JOIN order_items_3 oi ON p.product_id = oi.product_id
LEFT JOIN orders_3 o ON oi.order_id = o.order_id AND o.order_status = 'Approved'
LEFT JOIN customer_3 c ON o.customer_id = c.customer_id AND c.job_industry_category = 'IT'
GROUP BY p.brand
ORDER BY p.brand;

-- 4. Статистика по клиентам (два способа)

-- Способ 1: GROUP BY
SELECT 
    c.customer_id,
    c.first_name,
    c.last_name,
    SUM(oi.quantity * p.list_price) as total_income,
    MAX(oi.quantity * p.list_price) as max_order_amount,
    MIN(oi.quantity * p.list_price) as min_order_amount,
    COUNT(o.order_id) as order_count,
    AVG(oi.quantity * p.list_price) as avg_order_amount
FROM customer_3 c
LEFT JOIN orders_3 o ON c.customer_id = o.customer_id
LEFT JOIN order_items_3 oi ON o.order_id = oi.order_id
LEFT JOIN product_3 p ON oi.product_id = p.product_id
GROUP BY c.customer_id, c.first_name, c.last_name
ORDER BY total_income DESC NULLS LAST, order_count DESC NULLS LAST;

-- Способ 2: Оконные функции
SELECT DISTINCT
    c.customer_id,
    c.first_name,
    c.last_name,
    SUM(oi.quantity * p.list_price) OVER (PARTITION BY c.customer_id) as total_income,
    MAX(oi.quantity * p.list_price) OVER (PARTITION BY c.customer_id) as max_order_amount,
    MIN(oi.quantity * p.list_price) OVER (PARTITION BY c.customer_id) as min_order_amount,
    COUNT(o.order_id) OVER (PARTITION BY c.customer_id) as order_count,
    AVG(oi.quantity * p.list_price) OVER (PARTITION BY c.customer_id) as avg_order_amount
FROM customer_3 c
LEFT JOIN orders_3 o ON c.customer_id = o.customer_id
LEFT JOIN order_items_3 oi ON o.order_id = oi.order_id
LEFT JOIN product_3 p ON oi.product_id = p.product_id
ORDER BY total_income DESC NULLS LAST, order_count DESC NULLS LAST;

-- 5. Клиенты с топ-3 минимальной и максимальной суммой транзакций
WITH customer_totals AS (
    SELECT 
        c.customer_id,
        c.first_name,
        c.last_name,
        COALESCE(SUM(oi.quantity * p.list_price), 0) as total_spent
    FROM customer_3 c
    LEFT JOIN orders_3 o ON c.customer_id = o.customer_id
    LEFT JOIN order_items_3 oi ON o.order_id = oi.order_id
    LEFT JOIN product_3 p ON oi.product_id = p.product_id
    GROUP BY c.customer_id, c.first_name, c.last_name),
ranked_customers AS (
    SELECT *,
        ROW_NUMBER() OVER (ORDER BY total_spent DESC) as max_rank,
        ROW_NUMBER() OVER (ORDER BY total_spent ASC) as min_rank
    FROM customer_totals)
SELECT first_name, last_name, total_spent, 'Max' as rank_type
FROM ranked_customers
WHERE max_rank <= 3
UNION ALL
SELECT first_name, last_name, total_spent, 'Min' as rank_type
FROM ranked_customers
WHERE min_rank <= 3
ORDER BY rank_type, total_spent DESC;

-- 6. Вторые транзакции клиентов
WITH ordered_transactions AS (
    SELECT 
        customer_id,
        order_id,
        order_date,
        ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY order_date) as transaction_num
    FROM orders_3
)
SELECT 
    c.first_name,
    c.last_name,
    ot.order_id,
    ot.order_date
FROM ordered_transactions ot
JOIN customer_3 c ON ot.customer_id = c.customer_id
WHERE ot.transaction_num = 2;

-- 7. Клиенты с максимальным интервалом между заказами
WITH order_intervals AS (
    SELECT 
        customer_id,
        order_date,
        LAG(order_date) OVER (PARTITION BY customer_id ORDER BY order_date) as prev_order_date,
        order_date - LAG(order_date) OVER (PARTITION BY customer_id ORDER BY order_date) as days_between
    FROM orders_3),
max_intervals AS (
    SELECT 
        customer_id,
        MAX(days_between) as max_interval_days
    FROM order_intervals
    GROUP BY customer_id
    HAVING COUNT(*) > 1)
SELECT 
    c.first_name,
    c.last_name,
    c.job_title,
    mi.max_interval_days
FROM max_intervals mi
JOIN customer_3 c ON mi.customer_id = c.customer_id
ORDER BY mi.max_interval_days DESC;

-- 8. Топ-5 клиентов по сегментам благосостояния
WITH ranked_customers AS (
    SELECT 
        c.first_name,
        c.last_name,
        c.wealth_segment,
        SUM(oi.quantity * p.list_price) as total_income,
        ROW_NUMBER() OVER (PARTITION BY c.wealth_segment ORDER BY SUM(oi.quantity * p.list_price) DESC) as rank_in_segment
    FROM customer_3 c
    LEFT JOIN orders_3 o ON c.customer_id = o.customer_id
    LEFT JOIN order_items_3 oi ON o.order_id = oi.order_id
    LEFT JOIN product_3 p ON oi.product_id = p.product_id
    GROUP BY c.customer_id, c.first_name, c.last_name, c.wealth_segment
)
SELECT 
    first_name,
    last_name,
    wealth_segment,
    total_income
FROM ranked_customers
WHERE rank_in_segment <= 5
ORDER BY wealth_segment, rank_in_segment;