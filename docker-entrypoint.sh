#!/bin/sh
set -e

# Apply database migrations before starting the app (disable with DJANGO_MIGRATE=0).
if [ "${DJANGO_MIGRATE:-1}" = "1" ]; then
    python manage.py migrate --noinput
fi

exec "$@"
