from django.shortcuts import render, redirect
from django.db import connection, DatabaseError, IntegrityError
from django.contrib.auth.hashers import make_password, check_password


def verify_password(raw_password, stored_hash):
    # Sample users in dbDML.sql have placeholder hashes, which make
    # check_password raise ValueError instead of returning False.
    try:
        return check_password(raw_password, stored_hash)
    except ValueError:
        return False


def login_user(request, user_id, name, role):
    request.session['user_id'] = user_id
    request.session['user_name'] = name
    request.session['role'] = role


def register(request):
    error = None
    if request.method == 'POST':
        name = request.POST.get('name', '').strip()
        email = request.POST.get('email', '').strip().lower()
        password = request.POST.get('password', '')
        role = request.POST.get('role', '')

        if not name or not email or not password:
            error = 'All fields are required.'
        elif role not in ('customer', 'seller'):
            error = 'Please choose customer or seller.'
        else:
            try:
                with connection.cursor() as cursor:
                    cursor.callproc('sp_register_user',
                                    [name, email, make_password(password), role, 0])
                    cursor.execute('SELECT @_sp_register_user_4')
                    user_id = cursor.fetchone()[0]
            except IntegrityError:
                error = 'This email is already registered.'
            except DatabaseError as e:
                error = 'Registration failed: ' + str(e.args[-1])
            else:
                login_user(request, user_id, name, role)
                return redirect('/products/')

    return render(request, 'shop/register.html', {'error': error})


def login_view(request):
    error = None
    if request.method == 'POST':
        email = request.POST.get('email', '').strip().lower()
        password = request.POST.get('password', '')

        with connection.cursor() as cursor:
            cursor.execute(
                'SELECT user_id, name, password, role FROM `USER` WHERE email = %s',
                [email])
            row = cursor.fetchone()

        if row and verify_password(password, row[2]):
            login_user(request, row[0], row[1], row[3])
            return redirect('/products/')
        error = 'Invalid email or password.'

    return render(request, 'shop/login.html', {'error': error})


def logout_view(request):
    request.session.flush()
    return redirect('/products/')