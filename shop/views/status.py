from django.shortcuts import render
from django.db import connection

def db_status(request):
    with connection.cursor() as cursor:
        cursor.execute("SELECT VERSION(), DATABASE(), CURRENT_USER(), USER()")
        result = cursor.fetchone()
    
    context = {
        'db_version': result[0],
        'db_name': result[1],
        'db_user': result[2],
        'db_current_user': result[3],
    }
    return render(request, 'shop/status.html', context)