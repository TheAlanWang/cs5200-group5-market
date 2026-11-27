import re

from django.shortcuts import redirect
from django.db import connection, DatabaseError
from django.contrib import messages

from shop.views.cart import get_customer_id


def store_names(cursor, store_ids):
    # Map store ids to names so failure messages are readable.
    if not store_ids:
        return {}
    placeholders = ', '.join(['%s'] * len(store_ids))
    cursor.execute(
        'SELECT store_id, store_name FROM STORE WHERE store_id IN (' + placeholders + ')',
        store_ids)
    return dict(cursor.fetchall())


def checkout(request):
    customer_id = get_customer_id(request)
    if customer_id is None or request.method != 'POST':
        return redirect('/cart/')

    address = request.POST.get('shipping_address', '').strip()
    if not address:
        messages.error(request, 'Please enter a shipping address.')
        return redirect('/cart/')
    if len(address) > 255:
        messages.error(request, 'The shipping address must be at most 255 characters.')
        return redirect('/cart/')

    try:
        with connection.cursor() as cursor:
            # sp_checkout_cart places one order per store in the cart. Each
            # store order is its own transaction inside the procedure, so this
            # call must not run inside transaction.atomic().
            cursor.callproc('sp_checkout_cart', [customer_id, address, None, 0, ''])
            cursor.execute(
                'SELECT @_sp_checkout_cart_2, @_sp_checkout_cart_3, @_sp_checkout_cart_4')
            checkout_id, orders_placed, failed_stores = cursor.fetchone()

            # failed_stores looks like "store 7: Checkout rejected: ...; store 3: ..."
            failures = re.findall(r'store (\d+): ([^;]+)', failed_stores or '')
            names = store_names(cursor, [int(sid) for sid, _ in failures])
    except DatabaseError as e:
        messages.error(request, str(e.args[-1]))
        return redirect('/cart/')

    if orders_placed == 0 and not failures:
        messages.error(request, 'Your cart is empty.')
        return redirect('/cart/')

    if orders_placed > 0:
        messages.success(
            request,
            f'Checkout #{checkout_id}: placed {orders_placed} order(s).')
    for sid, reason in failures:
        name = names.get(int(sid), 'store ' + sid)
        reason = reason.replace('Checkout rejected: ', '')
        messages.error(
            request,
            f'{name}: {reason}. These items are still in your cart.')
    return redirect('/cart/')
