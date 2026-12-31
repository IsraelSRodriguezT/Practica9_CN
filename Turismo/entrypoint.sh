#!/bin/sh
set -eu

# Solo se preparan migraciones/estaticos cuando se arranca el servidor por
# defecto (CMD = gunicorn). Otros comandos (p. ej. createsuperuser) se ejecutan
# tal cual, despues de este ENTRYPOINT.
if [ "${RUN_MIGRATIONS:-1}" = "1" ] && [ "${1:-}" = "gunicorn" ]; then
    echo "[entrypoint] Aplicando migraciones de base de datos..."
    python manage.py migrate --noinput
    echo "[entrypoint] Recolectando archivos estaticos..."
    python manage.py collectstatic --noinput --clear
fi

echo "[entrypoint] Ejecutando: $*"
exec "$@"
