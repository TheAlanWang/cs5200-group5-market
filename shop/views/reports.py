from datetime import date

from django.shortcuts import render, redirect
from django.db import connection, DatabaseError
from django.contrib import messages


# The seven Phase 4 queries (dbSQL.sql). The SQL is the same; the @customer_id,
# @start_date and @end_date session variables are replaced by %s parameters.
REPORTS = {
    'q1': {
        'group': 'Products',
        'title': 'Q1. Available products in each active store',
        'question': 'Which products are currently available for purchase in each active store?',
        'sql': """
SELECT s.store_id, s.store_name, p.product_id, p.product_name, p.price, p.stock_quantity
FROM STORE s
JOIN PRODUCT p ON p.store_id = s.store_id
WHERE s.status = 'active'
  AND p.status = 'active'
  AND p.stock_quantity > 0
ORDER BY s.store_id, p.product_id""",
    },
    'q5': {
        'group': 'Customers',
        'title': "Q5. A customer's current cart",
        'question': "Which products are in a customer's cart, what quantity was selected, "
                    "and which store lists each product?",
        'sql': """
SELECT p.product_id, p.product_name, ci.quantity, s.store_id, s.store_name
FROM CUSTOMER c
JOIN CART_ITEM ci ON ci.cart_id = c.current_cart_id
JOIN PRODUCT p    ON p.product_id = ci.product_id
JOIN STORE s      ON s.store_id = p.store_id
WHERE c.user_id = %s
ORDER BY s.store_id, p.product_id""",
    },
    'q13': {
        'group': 'Sales',
        'title': 'Q13. Store sales in a date range',
        'question': 'What is the total sales amount for each store during a specified date range?',
        'sql': """
SELECT s.store_id, s.store_name, sales.total_sales
FROM STORE s
LEFT JOIN (
    SELECT o.store_id, SUM(oi.quantity * oi.unit_price) AS total_sales
    FROM `ORDER` o
    JOIN ORDER_ITEM oi ON oi.order_id = o.order_id
    WHERE o.order_date >= %s
      AND o.order_date <= %s
      AND o.status <> 'Cancelled'
    GROUP BY o.store_id
) AS sales ON sales.store_id = s.store_id
ORDER BY s.store_id""",
    },
    'q14': {
        'group': 'Customers',
        'title': 'Q14. Spending per customer (delivered orders)',
        'question': 'How much has each customer spent across all delivered orders?',
        'sql': """
SELECT u.user_id AS customer_id, u.name, spent.total_spent
FROM `USER` u
LEFT JOIN (
    SELECT ca.customer_id, SUM(oi.quantity * oi.unit_price) AS total_spent
    FROM `ORDER` o
    JOIN CHECKOUT ch   ON ch.checkout_id = o.checkout_id
    JOIN CART ca       ON ca.cart_id = ch.cart_id
    JOIN ORDER_ITEM oi ON oi.order_id = o.order_id
    WHERE o.status = 'Delivered'
    GROUP BY ca.customer_id
) AS spent ON spent.customer_id = u.user_id
WHERE u.role = 'customer'
ORDER BY u.user_id""",
    },
    'q15': {
        'group': 'Products',
        'title': 'Q15. Products never sold',
        'question': 'Which products have never appeared in a non-cancelled order?',
        'sql': """
SELECT p.product_id, p.product_name, p.store_id
FROM PRODUCT p
WHERE NOT EXISTS (
    SELECT 1
    FROM ORDER_ITEM oi
    JOIN `ORDER` o ON o.order_id = oi.order_id
    WHERE oi.product_id = p.product_id
      AND o.status <> 'Cancelled'
)
ORDER BY p.product_id""",
    },
    'q17': {
        'group': 'Customers',
        'title': 'Q17. Customers who bought from 3+ stores',
        'question': 'Which customers have purchased from at least three different stores?',
        'sql': """
SELECT u.user_id AS customer_id, u.name, COUNT(DISTINCT o.store_id) AS n_stores
FROM `ORDER` o
JOIN CHECKOUT ch ON ch.checkout_id = o.checkout_id
JOIN CART ca     ON ca.cart_id = ch.cart_id
JOIN `USER` u    ON u.user_id = ca.customer_id
WHERE o.status <> 'Cancelled'
GROUP BY u.user_id, u.name
HAVING COUNT(DISTINCT o.store_id) >= 3
ORDER BY n_stores DESC, u.user_id""",
    },
    'q18': {
        'group': 'Products',
        'title': 'Q18. Best-selling product in each store',
        'question': 'Which product has the highest total quantity sold in each store?',
        'sql': """
WITH sp AS (
    SELECT o.store_id, oi.product_id, SUM(oi.quantity) AS total_sold
    FROM `ORDER` o
    JOIN ORDER_ITEM oi ON oi.order_id = o.order_id
    WHERE o.status <> 'Cancelled'
    GROUP BY o.store_id, oi.product_id
),
maxs AS (
    SELECT store_id, MAX(total_sold) AS max_sold
    FROM sp
    GROUP BY store_id
)
SELECT o.store_id, oi.product_id, p.product_name, SUM(oi.quantity) AS total_sold
FROM `ORDER` o
JOIN ORDER_ITEM oi ON oi.order_id = o.order_id
JOIN PRODUCT p     ON p.product_id = oi.product_id
JOIN maxs m        ON m.store_id = o.store_id
WHERE o.status <> 'Cancelled'
GROUP BY o.store_id, oi.product_id, p.product_name, m.max_sold
HAVING SUM(oi.quantity) = m.max_sold
ORDER BY o.store_id, oi.product_id""",
    },
}


# Order of the groups in the side list; inside a group, reports keep
# their Phase 1 question order.
GROUP_ORDER = ['Products', 'Customers', 'Sales']


def report_groups():
    # [('Products', [('q1', 'Q1. ...'), ...]), ('Customers', [...]), ...]
    groups = {name: [] for name in GROUP_ORDER}
    for key, report in REPORTS.items():
        groups[report['group']].append((key, report['title']))
    for items in groups.values():
        items.sort(key=lambda item: int(item[0][1:]))
    return list(groups.items())


def get_admin_id(request):
    if request.session.get('role') == 'admin':
        return request.session.get('user_id')
    return None


def report_view(request):
    if get_admin_id(request) is None:
        messages.error(request, 'Please log in as an administrator to see reports.')
        return redirect('/login/')

    key = request.GET.get('q', 'q1')
    if key not in REPORTS:
        key = 'q1'
    report = REPORTS[key]

    # Inputs for the parameterized reports, with the dbSQL.sql test values
    # as defaults.
    customer_id = request.GET.get('customer_id', '1')
    start = request.GET.get('start', '2026-10-01')
    end = request.GET.get('end', '2026-10-31')

    error = None
    params = []
    if key == 'q5':
        params = [customer_id]
    elif key == 'q13':
        try:
            if date.fromisoformat(start) > date.fromisoformat(end):
                error = 'The start date must not be after the end date.'
        except ValueError:
            error = 'Dates must be in YYYY-MM-DD format.'
        params = [start + ' 00:00:00', end + ' 23:59:59']

    columns, rows, customers = [], [], []
    with connection.cursor() as cursor:
        cursor.execute(
            "SELECT user_id, name FROM `USER` WHERE role = 'customer' ORDER BY user_id")
        customers = cursor.fetchall()
        if error is None:
            try:
                cursor.execute(report['sql'], params)
                columns = [col[0] for col in cursor.description]
                rows = cursor.fetchall()
            except DatabaseError as e:
                error = str(e.args[-1])

    return render(request, 'shop/reports.html', {
        'report_groups': report_groups(),
        'key': key,
        'report': report,
        'columns': columns,
        'rows': rows,
        'error': error,
        'customers': customers,
        'customer_id': customer_id,
        'start': start,
        'end': end,
    })
