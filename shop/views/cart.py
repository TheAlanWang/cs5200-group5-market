from django.shortcuts import render, redirect
from django.db import connection, transaction
from django.contrib import messages


def get_customer_id(request):
    # Only logged-in customers have a cart.
    if request.session.get('role') == 'customer':
        return request.session.get('user_id')
    return None


def get_or_create_cart(cursor, customer_id):
    # Must run inside transaction.atomic(): FOR UPDATE locks the customer
    # row so two requests cannot both create a cart at the same time.
    cursor.execute(
        'SELECT current_cart_id FROM CUSTOMER WHERE user_id = %s FOR UPDATE',
        [customer_id])
    cart_id = cursor.fetchone()[0]
    if cart_id is None:
        cursor.execute('INSERT INTO CART (customer_id) VALUES (%s)', [customer_id])
        cart_id = cursor.lastrowid
        cursor.execute(
            'UPDATE CUSTOMER SET current_cart_id = %s WHERE user_id = %s',
            [cart_id, customer_id])
    return cart_id


def fetch_cart(customer_id):
    """Items of the customer's current cart and the total of the buyable ones.
    Used by the cart page and by the cart panel on the products page."""
    with connection.cursor() as cursor:
        cursor.execute("""
            SELECT p.product_id, p.product_name, s.store_name, p.price,
                   ci.quantity, p.price * ci.quantity AS subtotal,
                   p.stock_quantity,
                   (p.status = 'active' AND s.status = 'active') AS available
            FROM CUSTOMER c
            JOIN CART_ITEM ci ON ci.cart_id = c.current_cart_id
            JOIN PRODUCT p    ON p.product_id = ci.product_id
            JOIN STORE s      ON s.store_id = p.store_id
            WHERE c.user_id = %s
            ORDER BY s.store_name, p.product_name
        """, [customer_id])
        items = cursor.fetchall()
    # Only items that can still be bought count toward the total.
    total = sum(item[5] for item in items if item[7])
    return items, total


def next_url(request, default):
    # Go back to the page the form came from (e.g. the products page with its
    # search), but only to a path on this site.
    url = request.POST.get('next', '')
    if url.startswith('/') and not url.startswith('//'):
        return url
    return default


def cart_view(request):
    customer_id = get_customer_id(request)
    if customer_id is None:
        messages.error(request, 'Please log in as a customer to use the cart.')
        return redirect('/login/')

    items, total = fetch_cart(customer_id)
    return render(request, 'shop/cart.html', {'items': items, 'total': total})


def cart_add(request):
    customer_id = get_customer_id(request)
    if customer_id is None:
        messages.error(request, 'Please log in as a customer to add items.')
        return redirect('/login/')
    if request.method != 'POST':
        return redirect('/products/')

    product_id = request.POST.get('product_id')
    with transaction.atomic():
        with connection.cursor() as cursor:
            cursor.execute("""
                SELECT p.product_name, p.stock_quantity
                FROM PRODUCT p JOIN STORE s ON s.store_id = p.store_id
                WHERE p.product_id = %s AND p.status = 'active' AND s.status = 'active'
            """, [product_id])
            row = cursor.fetchone()
            if row is None:
                messages.error(request, 'This product is not available.')
                return redirect(next_url(request, '/products/'))
            if row[1] <= 0:
                messages.error(request, row[0] + ' is out of stock.')
                return redirect(next_url(request, '/products/'))

            cart_id = get_or_create_cart(cursor, customer_id)
            cursor.execute("""
                INSERT INTO CART_ITEM (cart_id, product_id, quantity)
                VALUES (%s, %s, 1)
                ON DUPLICATE KEY UPDATE quantity = quantity + 1
            """, [cart_id, product_id])

    messages.success(request, row[0] + ' was added to your cart.')
    return redirect(next_url(request, '/products/'))


def cart_update(request):
    customer_id = get_customer_id(request)
    if customer_id is None or request.method != 'POST':
        return redirect('/cart/')

    product_id = request.POST.get('product_id')
    try:
        quantity = int(request.POST.get('quantity', ''))
    except ValueError:
        messages.error(request, 'Quantity must be a whole number.')
        return redirect('/cart/')

    with connection.cursor() as cursor:
        if quantity <= 0:
            cursor.execute("""
                DELETE FROM CART_ITEM
                WHERE cart_id = (SELECT current_cart_id FROM CUSTOMER WHERE user_id = %s)
                  AND product_id = %s
            """, [customer_id, product_id])
            messages.success(request, 'Item removed from your cart.')
        else:
            cursor.execute("""
                UPDATE CART_ITEM SET quantity = %s
                WHERE cart_id = (SELECT current_cart_id FROM CUSTOMER WHERE user_id = %s)
                  AND product_id = %s
            """, [quantity, customer_id, product_id])
            messages.success(request, 'Quantity updated.')
    return redirect(next_url(request, '/cart/'))


def cart_remove(request):
    customer_id = get_customer_id(request)
    if customer_id is None or request.method != 'POST':
        return redirect('/cart/')

    with connection.cursor() as cursor:
        cursor.execute("""
            DELETE FROM CART_ITEM
            WHERE cart_id = (SELECT current_cart_id FROM CUSTOMER WHERE user_id = %s)
              AND product_id = %s
        """, [customer_id, request.POST.get('product_id')])
    messages.success(request, 'Item removed from your cart.')
    return redirect(next_url(request, '/cart/'))
