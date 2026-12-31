# syntax=docker/dockerfile:1

# ---------- Etapa 1: compilacion / preparacion de dependencias ----------
FROM python:3.12-slim AS builder

ENV PIP_DISABLE_PIP_VERSION_CHECK=1 \
    PIP_NO_CACHE_DIR=1 \
    PYTHONDONTWRITEBYTECODE=1

WORKDIR /build

RUN python -m venv /opt/venv
ENV PATH="/opt/venv/bin:$PATH"

COPY requirements.txt .
RUN pip install --upgrade pip && pip install -r requirements.txt

# ---------- Etapa 2: ejecucion (solo runtime) ----------
FROM python:3.12-slim AS runtime

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PATH="/opt/venv/bin:$PATH" \
    DJANGO_SETTINGS_MODULE=config.settings \
    PORT=8000 \
    DEBUG=False \
    SECRET_KEY=django-insecure-cambiar-en-produccion \
    ALLOWED_HOSTS=localhost,127.0.0.1,backend \
    CSRF_TRUSTED_ORIGINS=http://localhost:8080,http://127.0.0.1:8080 \
    CORS_ALLOW_ALL_ORIGINS=True \
    DB_ENGINE=postgresql \
    DB_NAME=pit \
    DB_USER=pit \
    DB_PASSWORD=pit \
    DB_HOST=db \
    DB_PORT=5432

WORKDIR /app

RUN groupadd --system app && \
    useradd --system --gid app --home-dir /app --shell /usr/sbin/nologin app

COPY --from=builder /opt/venv /opt/venv
COPY --chown=app:app . .

RUN chmod +x /app/entrypoint.sh && \
    mkdir -p /app/media /app/staticfiles && \
    chown -R app:app /app/media /app/staticfiles

USER app

EXPOSE 8000

HEALTHCHECK --interval=10s --timeout=5s --start-period=15s --retries=5 \
    CMD python -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/api/health/', timeout=4)" || exit 1

# ENTRYPOINT fija la preparacion previa (migraciones/estaticos); CMD define el
# proceso por defecto y puede sustituirse facilmente al ejecutar el contenedor.
ENTRYPOINT ["/app/entrypoint.sh"]
CMD ["gunicorn", "config.wsgi:application", "--bind", "0.0.0.0:8000", "--workers", "2", "--access-logfile", "-", "--error-logfile", "-"]
