from django.shortcuts import render
from django.db import connection

from shop.views.cart import get_customer_id, fetch_cart


def product_list(request):
    keyword = request.GET.get('q', '').strip()

    with connection.cursor() as cursor:
        cursor.execute("""
            SELECT p.product_name, p.price, p.stock_quantity, s.store_name, p.product_id
            FROM PRODUCT p
            JOIN STORE s ON p.store_id = s.store_id
            WHERE p.status = 'active' AND s.status = 'active'
              AND p.product_name LIKE %s
            ORDER BY s.store_name, p.product_name
        """, ['%' + keyword + '%'])
        rows = cursor.fetchall()

    context = {'products': rows, 'keyword': keyword}

    # Customers see their cart next to the product list.
    customer_id = get_customer_id(request)
    if customer_id is not None:
        context['cart_items'], context['cart_total'] = fetch_cart(customer_id)

    return render(request, 'shop/products.html', context)
