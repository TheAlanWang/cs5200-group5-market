from django.shortcuts import render, redirect
from django.db import connection, DatabaseError
from django.contrib import messages

from shop.views.cart import get_customer_id


def order_list(request):
    customer_id = get_customer_id(request)
    if customer_id is None:
        messages.error(request, 'Please log in as a customer to see your orders.')
        return redirect('/login/')

    with connection.cursor() as cursor:
        # v_order_summary (Phase 4 view) already joins ORDER, CHECKOUT, CART,
        # USER, STORE and ORDER_ITEM and computes the totals per order.
        cursor.execute("""
            SELECT order_id, checkout_id, store_name, order_date, status,
                   total_quantity, order_total
            FROM v_order_summary
            WHERE customer_id = %s
            ORDER BY order_date DESC, order_id DESC
        """, [customer_id])
        orders = cursor.fetchall()

        # The items of all these orders in one query, grouped below.
        cursor.execute("""
            SELECT oi.order_id, p.product_name, oi.quantity, oi.unit_price,
                   oi.quantity * oi.unit_price AS line_total
            FROM ORDER_ITEM oi
            JOIN PRODUCT p    ON p.product_id = oi.product_id
            JOIN `ORDER` o    ON o.order_id = oi.order_id
            JOIN CHECKOUT ch  ON ch.checkout_id = o.checkout_id
            JOIN CART ca      ON ca.cart_id = ch.cart_id
            WHERE ca.customer_id = %s
            ORDER BY oi.order_id, p.product_name
        """, [customer_id])
        items_by_order = {}
        for order_id, name, quantity, unit_price, line_total in cursor.fetchall():
            items_by_order.setdefault(order_id, []).append(
                (name, quantity, unit_price, line_total))

    # Each entry: (order row, its items) so the template can loop over both.
    order_rows = [(o, items_by_order.get(o[0], [])) for o in orders]
    return render(request, 'shop/orders.html', {'order_rows': order_rows})


def order_cancel(request):
    customer_id = get_customer_id(request)
    if customer_id is None or request.method != 'POST':
        return redirect('/orders/')

    order_id = request.POST.get('order_id')
    try:
        with connection.cursor() as cursor:
            # The procedure checks ownership and status; the status change
            # fires trg_order_au, which gives the stock back.
            cursor.callproc('sp_cancel_order', [order_id, customer_id])
    except DatabaseError as e:
        reason = str(e.args[-1]).replace('Cancellation rejected: ', '')
        messages.error(request, f'Order #{order_id} was not cancelled: {reason}.')
    else:
        messages.success(request, f'Order #{order_id} was cancelled and its items were returned to stock.')
    return redirect('/orders/')
