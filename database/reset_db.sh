#!/bin/bash
# Reset the shopping database to the Phase 4 sample data:
# drop all project objects, recreate them, reload the sample rows, and
# add the three demo accounts (demo_accounts.sql).
# Django's own tables (auth_*, django_*) are not touched.
#
# Usage:
#   DB_PASSWORD=<password> ./reset_db.sh
# Optional overrides: DB_HOST, DB_USER, DB_NAME, MYSQL (path to the mysql client)

set -e                                    # stop at the first failing script
cd "$(dirname "$0")"                      # find the .sql files from any directory

MYSQL="${MYSQL:-/usr/local/mysql/bin/mysql}"
DB_HOST="${DB_HOST:-35.233.240.218}"
DB_USER="${DB_USER:-group5}"
DB_NAME="${DB_NAME:-shopping}"

if [ -z "$DB_PASSWORD" ]; then
    echo "Set DB_PASSWORD first, e.g.  DB_PASSWORD=... ./reset_db.sh" >&2
    exit 1
fi
export MYSQL_PWD="$DB_PASSWORD"           # keeps the password off the command line

for f in dbDROP.sql dbDDL.sql dbDML.sql demo_accounts.sql; do
    echo "Running $f ..."
    "$MYSQL" -h "$DB_HOST" -u "$DB_USER" "$DB_NAME" < "$f"
done
echo "Done. $DB_NAME on $DB_HOST is reset to the sample data."
