from django.shortcuts import render, redirect
from django.db import connection, DatabaseError, IntegrityError
from django.contrib import messages


def get_seller_id(request):
    if request.session.get('role') == 'seller':
        return request.session.get('user_id')
    return None


def db_message(e):
    # Text of a MySQL error, e.g. "Check constraint 'ck_product_price' is violated."
    return str(e.args[-1])


def seller_home(request):
    seller_id = get_seller_id(request)
    if seller_id is None:
        messages.error(request, 'Please log in as a seller to manage stores.')
        return redirect('/login/')

    with connection.cursor() as cursor:
        cursor.execute("""
            SELECT store_id, store_name, status, description
            FROM STORE WHERE seller_id = %s ORDER BY store_id
        """, [seller_id])
        stores = cursor.fetchall()

        cursor.execute("""
            SELECT p.store_id, p.product_id, p.product_name, p.price,
                   p.stock_quantity, p.status
            FROM PRODUCT p JOIN STORE s ON s.store_id = p.store_id
            WHERE s.seller_id = %s
            ORDER BY p.store_id, p.product_name
        """, [seller_id])
        products_by_store = {}
        for row in cursor.fetchall():
            products_by_store.setdefault(row[0], []).append(row[1:])

        # Orders of this seller's stores, newest first. v_order_summary gives
        # the customer, the status and the totals of each order.
        cursor.execute("""
            SELECT v.store_id, v.order_id, v.order_date, v.customer_name,
                   o.shipping_address, v.total_quantity, v.order_total, v.status
            FROM v_order_summary v
            JOIN STORE s   ON s.store_id = v.store_id
            JOIN `ORDER` o ON o.order_id = v.order_id
            WHERE s.seller_id = %s
            ORDER BY v.order_date DESC, v.order_id DESC
        """, [seller_id])
        orders_by_store = {}
        for row in cursor.fetchall():
            orders_by_store.setdefault(row[0], []).append(row[1:])

    store_rows = [(s, products_by_store.get(s[0], []), orders_by_store.get(s[0], []))
                  for s in stores]
    return render(request, 'shop/seller.html', {'store_rows': store_rows})


def store_add(request):
    seller_id = get_seller_id(request)
    if seller_id is None or request.method != 'POST':
        return redirect('/seller/')

    name = request.POST.get('store_name', '').strip()
    # An empty description is stored as NULL (the column allows it).
    description = request.POST.get('description', '').strip() or None
    try:
        with connection.cursor() as cursor:
            cursor.execute("""
                INSERT INTO STORE (seller_id, store_name, description, status)
                VALUES (%s, %s, %s, 'active')
            """, [seller_id, name, description])
    except DatabaseError as e:
        # e.g. ck_store_name rejects a blank name, or the name is too long.
        messages.error(request, 'Store not opened: ' + db_message(e))
    else:
        messages.success(request, f'{name} is open. Add your first products below.')
    return redirect('/seller/')


def store_update(request):
    seller_id = get_seller_id(request)
    if seller_id is None or request.method != 'POST':
        return redirect('/seller/')

    description = request.POST.get('description', '').strip() or None
    try:
        with connection.cursor() as cursor:
            # seller_id in the WHERE clause: a seller can only edit own stores.
            cursor.execute("""
                UPDATE STORE SET store_name = %s, description = %s
                WHERE store_id = %s AND seller_id = %s
            """, [request.POST.get('store_name', '').strip(), description,
                  request.POST.get('store_id'), seller_id])
            found = cursor.rowcount
    except DatabaseError as e:
        messages.error(request, 'Store not updated: ' + db_message(e))
        return redirect('/seller/')

    if found:
        messages.success(request, 'Store details saved.')
    else:
        messages.error(request, 'Store not found.')
    return redirect('/seller/')


def store_toggle(request):
    seller_id = get_seller_id(request)
    if seller_id is None or request.method != 'POST':
        return redirect('/seller/')

    with connection.cursor() as cursor:
        # Closing a store hides all its products from customers. Checkout
        # rejects carts that still hold them (sp_place_store_order checks
        # the store status), so no product rows need to change.
        cursor.execute("""
            UPDATE STORE SET status = IF(status = 'active', 'inactive', 'active')
            WHERE store_id = %s AND seller_id = %s
        """, [request.POST.get('store_id'), seller_id])
        found = cursor.rowcount
        cursor.execute('SELECT store_name, status FROM STORE WHERE store_id = %s AND seller_id = %s',
                       [request.POST.get('store_id'), seller_id])
        row = cursor.fetchone()

    if found and row:
        if row[1] == 'active':
            messages.success(request, f'{row[0]} is open again.')
        else:
            messages.success(request, f'{row[0]} is closed. Customers can no longer see its products.')
    else:
        messages.error(request, 'Store not found.')
    return redirect('/seller/')


def product_add(request):
    seller_id = get_seller_id(request)
    if seller_id is None or request.method != 'POST':
        return redirect('/seller/')

    name = request.POST.get('product_name', '').strip()
    try:
        with connection.cursor() as cursor:
            # INSERT ... SELECT only inserts if the store belongs to this seller.
            cursor.execute("""
                INSERT INTO PRODUCT (store_id, product_name, price, stock_quantity, status)
                SELECT store_id, %s, %s, %s, 'active'
                FROM STORE WHERE store_id = %s AND seller_id = %s
            """, [name, request.POST.get('price'), request.POST.get('stock_quantity'),
                  request.POST.get('store_id'), seller_id])
            added = cursor.rowcount
    except DatabaseError as e:
        messages.error(request, 'Product not added: ' + db_message(e))
        return redirect('/seller/')

    if added:
        messages.success(request, f'{name} was added.')
    else:
        messages.error(request, 'Product not added: store not found.')
    return redirect('/seller/')


def product_update(request):
    seller_id = get_seller_id(request)
    if seller_id is None or request.method != 'POST':
        return redirect('/seller/')

    try:
        with connection.cursor() as cursor:
            # The JOIN on STORE limits the update to this seller's products.
            cursor.execute("""
                UPDATE PRODUCT p JOIN STORE s ON s.store_id = p.store_id
                SET p.price = %s, p.stock_quantity = %s
                WHERE p.product_id = %s AND s.seller_id = %s
            """, [request.POST.get('price'), request.POST.get('stock_quantity'),
                  request.POST.get('product_id'), seller_id])
            found = cursor.rowcount
    except DatabaseError as e:
        messages.error(request, 'Product not updated: ' + db_message(e))
        return redirect('/seller/')

    # Django's MySQL backend reports matched rows (CLIENT.FOUND_ROWS), so
    # rowcount is 1 even when the values did not change, and 0 only when the
    # product is not in this seller's stores.
    if found:
        messages.success(request, 'Product updated.')
    else:
        messages.error(request, 'Product not found in your stores.')
    return redirect('/seller/')


def product_toggle(request):
    seller_id = get_seller_id(request)
    if seller_id is None or request.method != 'POST':
        return redirect('/seller/')

    with connection.cursor() as cursor:
        cursor.execute("""
            UPDATE PRODUCT p JOIN STORE s ON s.store_id = p.store_id
            SET p.status = IF(p.status = 'active', 'inactive', 'active')
            WHERE p.product_id = %s AND s.seller_id = %s
        """, [request.POST.get('product_id'), seller_id])
        changed = cursor.rowcount
    if changed:
        messages.success(request, 'Product status changed.')
    else:
        messages.error(request, 'Product not found in your stores.')
    return redirect('/seller/')


def product_delete(request):
    seller_id = get_seller_id(request)
    if seller_id is None or request.method != 'POST':
        return redirect('/seller/')

    try:
        with connection.cursor() as cursor:
            cursor.execute("""
                DELETE p FROM PRODUCT p JOIN STORE s ON s.store_id = p.store_id
                WHERE p.product_id = %s AND s.seller_id = %s
            """, [request.POST.get('product_id'), seller_id])
            deleted = cursor.rowcount
    except IntegrityError:
        # fk_order_item_product / fk_cart_item_product are ON DELETE RESTRICT.
        messages.error(request, 'This product has been ordered or is in a cart, so it '
                                'cannot be deleted. Deactivate it instead.')
    else:
        if deleted:
            messages.success(request, 'Product deleted.')
        else:
            messages.error(request, 'Product not found in your stores.')
    return redirect('/seller/')


def order_status(request):
    seller_id = get_seller_id(request)
    if seller_id is None or request.method != 'POST':
        return redirect('/seller/')

    order_id = request.POST.get('order_id')
    new_status = request.POST.get('status')
    if new_status not in ('Shipped', 'Delivered'):
        messages.error(request, 'Invalid status.')
        return redirect('/seller/')

    try:
        with connection.cursor() as cursor:
            cursor.execute("""
                SELECT o.status FROM `ORDER` o JOIN STORE s ON s.store_id = o.store_id
                WHERE o.order_id = %s AND s.seller_id = %s
            """, [order_id, seller_id])
            row = cursor.fetchone()
            if row is None:
                messages.error(request, f'Order #{order_id} not found in your stores.')
                return redirect('/seller/')
            if row[0] == new_status:
                messages.error(request, f'Order #{order_id} is already {new_status}.')
                return redirect('/seller/')

            # trg_order_bu rejects illegal transitions such as Placed -> Delivered
            # or anything after Cancelled, so the rule lives in the database.
            cursor.execute("""
                UPDATE `ORDER` o JOIN STORE s ON s.store_id = o.store_id
                SET o.status = %s
                WHERE o.order_id = %s AND s.seller_id = %s
            """, [new_status, order_id, seller_id])
    except DatabaseError as e:
        messages.error(request, f'Order #{order_id} not updated: ' + db_message(e))
        return redirect('/seller/')

    messages.success(request, f'Order #{order_id} is now {new_status}.')
    return redirect('/seller/')
