"""
URL configuration for config project.

The `urlpatterns` list routes URLs to views. For more information please see:
    https://docs.djangoproject.com/en/5.2/topics/http/urls/
Examples:
Function views
    1. Add an import:  from my_app import views
    2. Add a URL to urlpatterns:  path('', views.home, name='home')
Class-based views
    1. Add an import:  from other_app.views import Home
    2. Add a URL to urlpatterns:  path('', Home.as_view(), name='home')
Including another URLconf
    1. Import the include() function: from django.urls import include, path
    2. Add a URL to urlpatterns:  path('blog/', include('blog.urls'))
"""
from django.contrib import admin
from django.urls import path
from shop.views import status, products, auth, cart, checkout, orders, seller, reports


urlpatterns = [
    path('admin/', admin.site.urls),
    path('', status.db_status),
    path('products/', products.product_list),
    path('register/', auth.register),
    path('login/', auth.login_view),
    path('logout/', auth.logout_view),
    
    path('cart/', cart.cart_view),
    path('cart/add/', cart.cart_add),
    path('cart/update/', cart.cart_update),
    path('cart/remove/', cart.cart_remove),
    path('checkout/', checkout.checkout),
    path('orders/', orders.order_list),
    path('orders/cancel/', orders.order_cancel),

    path('seller/', seller.seller_home),
    path('seller/store/add/', seller.store_add),
    path('seller/store/update/', seller.store_update),
    path('seller/store/toggle/', seller.store_toggle),
    path('seller/product/add/', seller.product_add),
    path('seller/product/update/', seller.product_update),
    path('seller/product/toggle/', seller.product_toggle),
    path('seller/product/delete/', seller.product_delete),
    path('seller/order/status/', seller.order_status),

    path('reports/', reports.report_view),
]