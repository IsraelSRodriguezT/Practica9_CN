# Imagen base de comparacion: una sola etapa, imagen completa de Python,
# sin usuario no root ni separacion de dependencias de compilacion.
FROM python:3.12

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    DJANGO_SETTINGS_MODULE=config.settings \
    DEBUG=False \
    SECRET_KEY=django-insecure-cambiar-en-produccion \
    ALLOWED_HOSTS=localhost,127.0.0.1,backend,db \
    DB_ENGINE=postgresql \
    DB_NAME=pit \
    DB_USER=pit \
    DB_PASSWORD=pit_password \
    DB_HOST=db \
    DB_PORT=5432

WORKDIR /app

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY . .

EXPOSE 8000

CMD ["sh", "-c", "python manage.py migrate --noinput && gunicorn config.wsgi:application --bind 0.0.0.0:8000"]
