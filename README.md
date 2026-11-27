# Group 5 Market – Online Shopping System (CS 5200)

A multi-store online shopping system. Customers browse products from many stores, keep a cart, and check out; each store in the cart becomes its own order. Sellers open stores, manage products and ship orders. Administrators run reports.

The web app is Django. All data lives in MySQL, and the business rules live in the database itself: 11 tables with keys and CHECK constraints, 1 view, 17 triggers and 4 stored procedures. The app runs SQL with parameterized queries and calls the stored procedures for registration, checkout and cancellation.

```text
Browser ──> Django app (Google App Engine, or runserver locally) ──SQL──> MySQL 8.0 on a GCP Compute Engine VM
```

## Features

| Role | What they can do | Database objects used |
|---|---|---|
| Visitor | Browse and search products, register, log in | `sp_register_user` |
| Customer | Add to cart, change quantities, remove items, check out with a shipping address, see orders, cancel a placed order | `CART`, `CART_ITEM`, `sp_checkout_cart`, `sp_place_store_order`, `v_order_summary`, `sp_cancel_order` |
| Seller | Open, rename, close and reopen stores; add, edit, deactivate and delete products; mark orders shipped and delivered | `STORE`, `PRODUCT`, `trg_order_bu` |
| Admin | Run the seven project queries (Q1, Q5, Q13, Q14, Q15, Q17, Q18) and see the SQL behind each | `database/dbSQL.sql` |

Invalid input is rejected by the database and the message is shown on the page. Examples: a negative price (CHECK constraint), checking out more than the stock (stored procedure), deleting a product that has been ordered (foreign key), skipping from Placed to Delivered (trigger).

## Demo accounts

| Role | Email | Password |
|---|---|---|
| Customer | customer@gmail.com | demo1234 |
| Seller | seller@gmail.com | demo1234 |
| Admin | admin@gmail.com | demo1234 |

The 21 sample users in `dbDML.sql` (for example alice.chen@example.com, henry.adams@example.com, olivia.hall@example.com) also use `demo1234`.

## Requirements

- Python 3.12
- MySQL 8.0
- The `mysql` command-line client (to load the database scripts)

## 1. Install

```bash
git clone <this repository>
cd <repository folder>
python3.12 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
```

## 2. Configure

Copy the example settings and fill in your values:

```bash
cp .env.example .env
```

| Variable | Meaning |
|---|---|
| `DJANGO_SECRET_KEY` | Any long random string |
| `DB_HOST`, `DB_PORT` | MySQL server address and port |
| `DB_NAME` | Database name (`shopping`) |
| `DB_USER`, `DB_PASSWORD` | MySQL account the app connects with |

`config/settings.py` reads `.env` at startup. `.env` is listed in `.gitignore`, so passwords never go into the repository.

## 3. Create the database

Create an empty database, then load the scripts in `database/`:

```bash
DB_HOST=<host> DB_USER=<user> DB_PASSWORD=<password> ./database/reset_db.sh
```

`reset_db.sh` runs, in order:

1. `dbDROP.sql` drops all project objects
2. `dbDDL.sql` creates the tables, view, triggers and stored procedures
3. `dbDML.sql` loads the sample data
4. `demo_accounts.sql` adds the three demo accounts and the store "Campus Corner"

Run it again at any time to reset the data. `dbSQL.sql` holds the seven queries with their expected output on the `dbDML.sql` data.

If `dbDDL.sql` fails with `ERROR 1419 ... SUPER privilege and binary logging is enabled`, run this once on the MySQL server as root, then run the script again:

```sql
SET PERSIST log_bin_trust_function_creators = 1;
```

Then create Django's own tables (sessions):

```bash
python manage.py migrate
```

## 4. Run locally

```bash
source .venv/bin/activate
python manage.py runserver
```

Open http://127.0.0.1:8000/products/

## 5. Deploy to Google App Engine

```bash
python manage.py collectstatic --noinput   # copies Django admin assets into static/
gcloud config set project <project-id>
gcloud app deploy
```

`app.yaml` runs the app with gunicorn on the Python 3.12 runtime. The `.env` file is uploaded with the code (it is not in `.gcloudignore`), so the deployed app reads the same settings. `DEBUG` is turned off automatically on App Engine.

## Project layout

```text
config/                 Django settings and URL routes
shop/views/             one module per area
    products.py         product list and search, cart panel
    auth.py             register, log in, log out
    cart.py             cart page and cart changes
    checkout.py         checkout (sp_checkout_cart)
    orders.py           customer orders and cancellation
    seller.py           stores, products and order status for sellers
    reports.py          the seven admin reports
shop/templates/shop/    HTML templates (base.html holds the layout and styles)
database/               SQL scripts and reset_db.sh
app.yaml                App Engine configuration
```
