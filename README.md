# Documentación — PIT (Plataforma Interactiva Turística)

Fecha: 2026-06-22

## Docker en este repositorio

Toda la configuración de contenedores está en la raíz del repositorio y en la carpeta `Turismo/`.

### Ubicación y responsabilidad de cada archivo

| Archivo | Ubicación | Qué hace | Configuración principal |
|---|---|---|---|
| `docker-compose.yml` | Raíz | Orquesta los servicios `frontend`, `backend` y `db` | Red `pit_net`, volúmenes `pgdata` y `media_data`, puertos, healthchecks, variables de entorno |
| `.env.example` | Raíz | Plantilla de configuración local | Secretos, hosts, credenciales PostgreSQL y puertos |
| `Turismo/Dockerfile` | Backend | Imagen multi-stage de Django | `builder` instala dependencias en `/opt/venv`; `runtime` copia el venv, usa usuario `app`, `ENTRYPOINT` y Gunicorn como `CMD` |
| `Turismo/entrypoint.sh` | Backend | Prepara la ejecución antes de arrancar | Ejecuta `migrate` y `collectstatic`, luego `exec "$@"` |
| `Turismo/.dockerignore` | Backend | Excluye archivos del contexto de build | `.git`, `.venv`, `__pycache__`, `db.sqlite3`, `Frontend/`, `sources/`, etc. |
| `Turismo/Frontend/Dockerfile` | Frontend | Imagen multi-stage de React/Vite | `build` con `node:22-alpine`; `runtime` con `nginx:1.27-alpine` y solo la carpeta `dist/` |
| `Turismo/Frontend/nginx.conf` | Frontend | Sirve la SPA y actúa como proxy inverso | `/api`, `/admin`, `/static` → `backend:8000`; `/media` → volumen compartido; fallback SPA |
| `Turismo/Frontend/.dockerignore` | Frontend | Excluye archivos del contexto de build | `node_modules/`, `dist/`, `.git`, `.env` |
| `docker/baseline/backend.Dockerfile` | Medición | Imagen de referencia de una sola etapa | Usa `python:3.12` completo; no se usa en `docker compose up` |
| `docker/baseline/frontend.Dockerfile` | Medición | Imagen de referencia de una sola etapa | Usa `node:22` completo y `vite preview`; no se usa en `docker compose up` |
| `docs/informe_laboratorio.md` / `.pdf` | Documentación | Informe de laboratorio | Metodología, evidencias, mediciones y comparación contenedor/VM |

### Servicios definidos en `docker-compose.yml`

| Servicio | Imagen / build | Puerto en host | Volumen | Configuración relevante |
|---|---|---|---|---|
| `db` | `postgres:16-alpine` | No publicado al host | `pgdata:/var/lib/postgresql/data` | `POSTGRES_DB`, `POSTGRES_USER`, `POSTGRES_PASSWORD`; healthcheck con `pg_isready` |
| `backend` | `build: ./Turismo` | `8000:8000` | `media_data:/app/media` | `DEBUG`, `SECRET_KEY`, `ALLOWED_HOSTS`, `CSRF_TRUSTED_ORIGINS`, `CORS_ALLOW_ALL_ORIGINS`, `DB_*`; espera a `db` sano; healthcheck `/api/health/` |
| `frontend` | `build: ./Turismo/Frontend` | `8080:80` | `media_data:/var/www/media:ro` | `ARG/ENV VITE_API_URL=/api`; espera a `backend` sano; healthcheck HTTP a Nginx |

### Red y persistencia

- **Red:** `pit_net` (driver `bridge`). Los contenedores se resuelven por nombre (`db:5432`, `backend:8000`).
- **Volúmenes nombrados:**
  - `pit_pgdata`: conserva la base de datos PostgreSQL.
  - `pit_media_data`: conserva los archivos subidos por `FileField` y los comparte con Nginx en modo lectura.
- `docker compose down` conserva los volúmenes. `docker compose down -v` los elimina.

### Configuración mediante variables de entorno

El archivo `.env.example` contiene los valores de ejemplo; el `.env` real no se versiona:

```bash
cp .env.example .env
```

Variables principales:

| Variable | Uso |
|---|---|
| `FRONTEND_PORT`, `BACKEND_PORT` | Puertos publicados en el host (por defecto `8080` y `8000`) |
| `DEBUG`, `SECRET_KEY` | Configuración Django |
| `ALLOWED_HOSTS`, `CSRF_TRUSTED_ORIGINS`, `CORS_ALLOW_ALL_ORIGINS` | Acceso HTTP desde el host y proxy Nginx |
| `POSTGRES_DB`, `POSTGRES_USER`, `POSTGRES_PASSWORD` | Inicialización de PostgreSQL y conexión del backend |
| `VITE_API_URL` | URL base compilada en el frontend (`/api` por defecto, usando el proxy de Nginx) |

### Inicio rápido

```bash
cp .env.example .env
docker compose up -d --build --wait
docker compose ps
```

- Frontend: `http://localhost:8080`
- Backend directo: `http://localhost:8000/api/health/`
- Backend vía Nginx: `http://localhost:8080/api/health/`
- Admin Django: `http://localhost:8080/admin/`
- Swagger: `http://localhost:8080/api/schema/swagger-ui/`

Para detener el entorno sin borrar los datos:

```bash
docker compose down
```

## 1. Contexto del proyecto

PIT es una plataforma digital orientada a facilitar la planificación, exploración y gestión de actividades turísticas en distintos destinos dentro de la ciudad de Loja.

El objetivo general es brindar información relevante y actualizada sobre lugares turísticos, restaurantes, monumentos históricos, actividades y otros puntos de interés.

El sistema permite buscar destinos, ver información detallada, consultar o dejar recomendaciones de otros usuarios y organizar itinerarios según preferencias. Además, incorpora un sistema de traducción en tiempo real para mejorar la experiencia del usuario.

## Inicio rápido con Docker Compose (reproducible)

Esta es la forma recomendada para ejecutar la práctica de contenerización: **no requiere Python ni Node.js instalados en el host**, solo Docker Engine 24+ con Docker Compose v2.

### Arquitectura

| Servicio | Construcción | Puerto en host | Persistencia |
|---|---|---|---|
| `frontend` | Multi-stage `node:22-alpine` → `nginx:1.27-alpine` | `8080:80` | — |
| `backend` | Multi-stage `python:3.12-slim` (builder → runtime) | `8000:8000` | `media_data:/app/media` |
| `db` | `postgres:16-alpine` | Solo red interna | `pgdata:/var/lib/postgresql/data` |

- Red bridge propia: `pit_pit_net`.
- Nginx del frontend publica la SPA y actúa de proxy inverso para `/api/`, `/admin/`, `/static/` (hacia `backend:8000`) y `/media/` (volumen compartido).
- El backend usa Gunicorn, un `entrypoint.sh` que aplica migraciones y recolecta estáticos, y variables de entorno para la configuración.

### Puesta en marcha desde un clon limpio

```bash
# 1. Clonar el repositorio (usar la rama que contenga estos archivos)
git clone <URL_DEL_REPOSITORIO> Turismo
cd Turismo

# 2. Crear la configuración local a partir del ejemplo (no se versiona)
cp .env.example .env

# 3. Construir imágenes y levantar los tres servicios
docker compose up -d --build

# 4. Comprobar que los tres servicios están "healthy"
docker compose ps
```

Espera a que `db`, `backend` y `frontend` aparezcan como `(healthy)`. El primer build descarga las imágenes base y puede tardar unos minutos.

### URLs de verificación

- Frontend: <http://localhost:8080>
- Health check del backend (directo): <http://localhost:8000/api/health/>
- Health check a través de Nginx: <http://localhost:8080/api/health/>
- Django Admin: <http://localhost:8080/admin/>
- Swagger UI: <http://localhost:8080/api/schema/swagger-ui/>

### Crear un superusuario

```bash
docker compose exec backend python manage.py createsuperuser
```

El comando se ejecuta con el ENTRYPOINT del contenedor y luego con `python manage.py createsuperuser` en lugar del `CMD` por defecto (Gunicorn).

### Revisar logs

```bash
docker compose logs --tail=100 backend
docker compose logs -f backend
docker compose logs -f frontend db
```

### Ejecutar comandos dentro de los contenedores

```bash
# Comprobación de Django y usuario efectivo (no root)
docker compose exec backend python manage.py check
docker compose exec backend id

# Shell dentro del backend
docker compose exec backend sh

# Consultar PostgreSQL dentro de su contenedor
docker compose exec db psql -U pit -d pit -c '\dt'
```

### Demostrar CMD frente a ENTRYPOINT

```bash
# Se conserva el ENTRYPOINT, pero se sustituye el CMD (Gunicorn) por otro comando
docker compose run --rm backend python manage.py check

# Se sustituye el ENTRYPOINT (el script de arranque no se ejecuta)
docker compose run --rm --entrypoint python backend -c "print('ENTRYPOINT sobrescrito')"
```

### Comprobar la persistencia de datos y archivos

```bash
# Crear un registro de prueba en PostgreSQL y un archivo en el volumen media
docker compose exec backend python manage.py shell -c "from apps.geolocalizacion.models import Pais; Pais.objects.get_or_create(nombre='PaisPersistenciaTest')"
docker compose exec backend sh -c 'echo "archivo persistente" > /app/media/prueba_persistencia.txt'

# Recrear los contenedores SIN borrar volúmenes
docker compose down
docker compose up -d

# Verificar que los datos y el archivo siguen disponibles
docker compose exec backend python manage.py shell -c "from apps.geolocalizacion.models import Pais; print(Pais.objects.filter(nombre='PaisPersistenciaTest').count())"
curl http://localhost:8080/media/prueba_persistencia.txt
```

> `docker compose down -v` elimina los volúmenes `pgdata` y `media_data`; úsalo solo si quieres reiniciar desde cero.

### Medir el tamaño antes y después del multi-stage

Las imágenes base de una sola etapa están en `docker/baseline/`:

```bash
docker build -f docker/baseline/backend.Dockerfile -t pit-backend:baseline ./Turismo
docker build -f docker/baseline/frontend.Dockerfile -t pit-frontend:baseline ./Turismo/Frontend

for img in pit-backend:baseline pit-backend:latest pit-frontend:baseline pit-frontend:latest; do
  b=$(docker image inspect -f '{{.Size}}' "$img")
  printf '%-28s %s bytes (%.2f MB)\n' "$img" "$b" "$(awk "BEGIN{print $b/1000000}")"
done
```

Resultados medidos en el equipo de laboratorio:

| Imagen | Una etapa (baseline) | Multi-stage | Reducción |
|---|---:|---:|---:|
| Backend Django | 1742,89 MB | 334,66 MB | 80,80 % |
| Frontend React + Nginx | 1764,27 MB | 74,23 MB | 95,79 % |
| **Total** | **3507,15 MB** | **408,89 MB** | **88,34 %** |

El informe completo (metodología, explicación de etapas, variables de entorno, CMD/ENTRYPOINT, evidencias y comparación contenedor/VM) está en [docs/INFORME_LABORATORIO.pdf](docs/INFORME_LABORATORIO.pdf); su fuente editable está en `docs/informe_laboratorio.md`.

### Detener el entorno

```bash
docker compose down        # conserva los volúmenes y datos
# docker compose down -v   # elimina también los datos persistentes
```

## 2. Prerrequisitos

Antes de instalar el proyecto, asegúrate de tener instaladas las siguientes herramientas:

| Herramienta | Versión mínima | Propósito |
|-------------|---------------|-----------|
| **Git** | Cualquiera reciente | Clonar el repositorio desde GitHub |
| **Python** | 3.10+ | Ejecutar el backend Django |
| **Node.js** | 18+ | Ejecutar el frontend React + Vite |
| **npm** | 9+ (viene con Node.js) | Gestionar dependencias del frontend |

Puedes verificar las versiones instaladas con:

```powershell
git --version
python --version
node --version
npm --version
```

## 3. Instalación

### 3.1 Clonar el repositorio

El código del proyecto se encuentra en la rama `feature/frontend`:

```powershell
git clone -b feature/frontend https://github.com/IsraelSRodriguezT/Turismo.git
cd Turismo/Turismo
```

### 3.2 Backend (Django)

```powershell
# 1. Crear y activar entorno virtual
py -m venv .venv
.\.venv\Scripts\Activate.ps1

# 2. Asegurar que pip está instalado y actualizado
python -m pip install --upgrade pip

# 3. Instalar dependencias
pip install -r requirements.txt

# 4. Ejecutar migraciones a la base de datos
python manage.py migrate

# 5. Crear superusuario (administrador del sistema)
#    El comando pedirá: nickname, correo, nombre, apellido y contraseña
python manage.py createsuperuser

#    (Alternativa no interactiva usando variable de entorno)
#    $env:DJANGO_SUPERUSER_PASSWORD="miclave"
#    python manage.py createsuperuser --noinput --nickname admin --correo admin@ejemplo.com --nombre Admin --apellido Principal

# 6. Iniciar servidor de desarrollo
python manage.py runserver
```

> El backend se ejecutará en `http://localhost:8000`.

### 3.3 Frontend (React + Vite)

Abre una **nueva terminal** (sin cerrar la del backend que sigue ejecutándose con `python manage.py runserver`):

```powershell
# 1. Ir al directorio del frontend
cd Turismo/Turismo/Frontend

# 2. Instalar dependencias
npm install

# 3. Crear archivo de configuración .env (si no existe)
#    Copiar y pegar en Frontend/.env:
#    VITE_API_URL=http://localhost:8000/api

# 4. Iniciar servidor de desarrollo
npm run dev
```

> El frontend se ejecutará en `http://localhost:5173`.

> ✅ **Instalación finalizada.** La aplicación ya está corriendo:
> - **Frontend:** `http://localhost:5173`
> - **Backend API:** `http://localhost:8000`
> - **Admin Django:** `http://localhost:8000/admin/`

### 3.4 Build para producción (opcional)

```powershell
cd Frontend
npm run build
npm run preview
```

## 4. Estructura del proyecto

```
Turismo/
├── apps/                    # Aplicaciones Django (backend)
│   ├── usuarios/
│   ├── atractivos/
│   ├── geolocalizacion/
│   ├── inventario/
│   └── investigacion/
├── config/                  # Configuración Django
├── core/                    # Utilidades compartidas
├── Frontend/                # Aplicación React (frontend)
│   ├── src/
│   │   ├── components/      # Componentes reutilizables
│   │   ├── context/         # Contextos de React (AuthContext)
│   │   ├── layouts/         # Layouts (Layout, AdminLayout)
│   │   ├── pages/           # Páginas de la aplicación
│   │   │   ├── auth/        # Autenticación (Login, Register)
│   │   │   ├── web/         # Páginas públicas/protegidas
│   │   │   └── admin/       # Panel de administración
│   │   ├── services/        # Cliente HTTP (Axios)
│   │   └── styles/          # Estilos globales (Tailwind)
│   ├── .env.example
│   ├── tailwind.config.cjs
│   ├── postcss.config.cjs
│   └── vite.config.js
├── sources/                 # Documentación
├── manage.py
└── requirements.txt
```

## 5. Conexión Frontend ↔ Backend

El frontend se comunica con el backend Django a través de una API REST usando Axios.

- **URL base de la API**: configurable mediante `VITE_API_URL` en `Frontend/.env` (por defecto `http://localhost:8000/api`).
- **CORS**: el backend tiene `CORS_ALLOW_ALL_ORIGINS = True` para desarrollo.
- **Autenticación**: JWT (access + refresh tokens). El interceptor de Axios en `httpClient.js` renueva el token automáticamente si expira.
- **Formato de respuesta**: `{success, message, data, errors, meta}`.

## 6. Esquema OpenAPI / Swagger

- La aplicación usa `drf-spectacular` para generar OpenAPI.
- Esquema raw: `GET /api/schema/`.
- UI interactiva (Swagger): `GET /api/schema/swagger-ui/`.
- Autenticación: JWT con `djangorestframework-simplejwt`.
- Endpoints de token: `POST /api/usuarios/login/` y `POST /api/usuarios/refresh-token/`.
- Respuesta estándar: `{success, message, data, errors, meta}`.

## 7. Rutas principales

### Backend (API Django)

- `admin/` → Django admin.
- `api/schema/` → OpenAPI raw.
- `api/schema/swagger-ui/` → Swagger UI.
- `api/usuarios/` → módulo `usuarios`.
- `api/inventario/` → módulo `inventario`.
- `api/investigacion/` → módulo `investigacion`.
- `api/geolocalizacion/` → módulo `geolocalizacion`.
- `api/atractivos/` → módulo `atractivos`.

### Frontend (React)

**Rutas públicas:**
- `/` → Home (página principal)
- `/acerca` → Acerca de
- `/login` → Inicio de sesión
- `/register` → Registro de usuario

**Rutas protegidas (requieren autenticación):**
- `/dashboard` → Dashboard principal
- `/perfil` → Perfil de usuario
- `/settings` → Configuración
- `/lista-atractivos` → Lista de atractivos turísticos
- `/detalle-atractivo/:id` → Detalle de un atractivo
- `/registro-atractivo` → Registro de nuevo atractivo
- `/editar-atractivo/:id` → Editar atractivo
- `/explorador` → Explorador de atractivos
- `/rutas` → Mapa de rutas turísticas
- `/publicaciones` → Publicaciones
- `/enlaces-externos` → Enlaces externos
- `/importar-recursos` → Importar recursos
- `/reportes` → Reportes
- `/investigacion` → Módulo de investigación
- `/geolocalizacion` → Geolocalización
- `/estados-especiales` → Estados especiales
- `/usuarios` → Gestión de usuarios

**Rutas de administración (protegidas):**
- `/admin/usuarios` → Administración de usuarios
- `/admin/paises` → Gestión de países
- `/admin/provincias` → Gestión de provincias
- `/admin/cantones` → Gestión de cantones
- `/admin/parroquias` → Gestión de parroquias
- `/admin/sectores` → Gestión de sectores
- `/admin/atractivos` → Gestión de atractivos
- `/admin/clasificaciones` → Gestión de clasificaciones
- `/admin/reportes` → Reportes administrativos
- `/admin/investigacion` → Investigación

## 8. Módulo `usuarios`

Archivos: [models.py](Turismo/apps/usuarios/models.py) • [services.py](Turismo/apps/usuarios/services.py) • [serializers.py](Turismo/apps/usuarios/serializers.py) • [views.py](Turismo/apps/usuarios/views.py) • [urls.py](Turismo/apps/usuarios/urls.py)

Modelos principales:

- `Persona` (abstracta)
  - Atributos: `nombre`, `apellido`, `correo`, `telefono`.
  - Relaciones: no aplica.
  - Métodos: no expone métodos propios relevantes.

- `Usuario` (hereda `AbstractBaseUser`, `Persona`)
  - Atributos: `nickname`, `pais_procedencia`, `roles`, `is_active`, `is_staff`, `date_joined`.
  - Relaciones: `pais_procedencia`.
  - Métodos: `get_full_name()`, `get_short_name()`, `tiene_rol()`, `agregar_rol()`, `quitar_rol()`, `set_clave()`, `clean()`, `__str__()`.

- `Perfil`
  - Atributos: `usuario`, `fecha_registro`, `canton`.
  - Relaciones: `usuario`, `canton`.
  - Métodos: `cantidad_visitas`, `puntuacion`, `__str__()`.

- `Valoracion`
  - Atributos: `perfil`, `atractivo_turistico`, `puntuacion`, `comentario`, `fecha_registro`.
  - Relaciones: `perfil`, `atractivo_turistico`.
  - Métodos: `__str__()`.

- `Favorito`
  - Atributos: `perfil`, `atractivo_turistico`, `fecha_guardado`.
  - Relaciones: `perfil`, `atractivo_turistico`.
  - Métodos: `__str__()`.

- `PeriodoVisita`
  - Atributos: `perfil`, `fecha_inicio`, `fecha_fin`.
  - Relaciones: `perfil`.
  - Métodos: `duracion`, `__str__()`.

- `RegistroModificacion`
  - Atributos: `usuario`, `atractivo_turistico`, `accion`, `fecha`, `hora`, `descripcion`, `datos`.
  - Relaciones: `usuario`, `atractivo_turistico`.
  - Métodos: `save()`, `__str__()`.

Services:

- `UsuarioService.crear_usuario(...)` — crea `Usuario` y `Perfil` asociado.
- `autenticar(nickname, clave)` — wrapper sobre `authenticate`.
- `cambiar_clave(usuario, clave_actual, clave_nueva)` — validación y cambio.
- `asegurar_perfil(usuario)` — obtiene o crea `Perfil`.
- `registrar_modificacion(...)` — crea `RegistroModificacion`.
- `PermisoService` — utilidades: `tiene_rol`, `es_admin`, `es_propietario`.

Serializers:

- `UsuarioSerializer`.
- `UsuarioAdminSerializer`.
- `RegistroSerializer`.
- `LoginSerializer`.
- `CambioClaveSerializer`.
- `PerfilSerializer`.
- `ValoracionSerializer`.
- `FavoritoSerializer`.

Views / Endpoints:

- `GET/POST /api/usuarios/perfiles/` — `PerfilViewSet`.
- `GET/POST /api/usuarios/usuarios-admin/` — `UsuarioAdminViewSet`.
- `POST /api/usuarios/registro/` — registro de usuarios.
- `POST /api/usuarios/login/` — login JWT.
- `POST /api/usuarios/refresh-token/` — renovación de token.
- `POST /api/usuarios/cambiar-contrasena/` — cambio de contraseña.
- `GET/POST /api/usuarios/perfiles/{perfil_pk}/valoraciones/` — valoraciones.
- `DELETE /api/usuarios/perfiles/{perfil_pk}/valoraciones/{valoracion_pk}/` — eliminar valoración.
- `GET/POST /api/usuarios/perfiles/{perfil_pk}/favoritos/` — favoritos.
- `DELETE /api/usuarios/perfiles/{perfil_pk}/favoritos/{favorito_pk}/` — eliminar favorito.

## 9. Módulo `atractivos`

Archivos: [models.py](Turismo/apps/atractivos/models.py) • [services.py](Turismo/apps/atractivos/services.py) • [serializers.py](Turismo/apps/atractivos/serializers.py) • [views.py](Turismo/apps/atractivos/views.py) • [urls.py](Turismo/apps/atractivos/urls.py)

Modelos principales:

- `AtractivoTuristico`
  - Atributos: `nombre`, `descripcion`, `nivel_accesibilidad`, `estado_conservacion`.
  - Relaciones: `clasificaciones`, `servicios`, `recomendaciones`, `horarios`, `detalles_ruta`, `gerente`, `ubicacion`.
  - Métodos: `__str__()`.

- `Clasificacion`
  - Atributos: `nombre`, `descripcion`, `nivel`.
  - Relaciones: `atractivo`.
  - Métodos: `__str__()`.

- `Servicio`
  - Atributos: `nombre`, `descripcion`, `esta_disponible`, `costo`.
  - Relaciones: `atractivo_turistico`.
  - Métodos: `__str__()`.

- `Gerente`
  - Atributos: `institucion`, `cargo`.
  - Relaciones: `atractivo_turistico`.
  - Métodos: `__str__()`.

- `Ubicacion`, `Direccion`, `InformacionClimatica`
  - Atributos: coordenadas, dirección y datos climáticos.
  - Relaciones: OneToOne con `AtractivoTuristico` o relación asociada según el modelo.
  - Métodos: `__str__()`.

- `Horario`
  - Atributos: `hora_inicio`, `hora_fin`, `tipo_horario`.
  - Relaciones: `atractivo_turistico`.
  - Métodos: `__str__()`.

- `Ruta` y `DetalleRuta`
  - Atributos: `nombre`, `descripcion`, `nivel_dificultad`, `orden`, `estado`.
  - Relaciones: `ruta`, `atractivo`.
  - Métodos: helpers de consistencia y orden.

Services:

- `AtractivoService.create_atractivo(...)` — crea y sincroniza relaciones.
- `update_atractivo(...)`.
- `list_atractivos(filters)`.

Serializers:

- `AtractivoTuristicoSerializer`.
- `ClasificacionSerializer`.
- `ServicioSerializer`.
- `GerenteSerializer`.
- `HorarioSerializer`.
- `RutaSerializer`.
- `DetalleRutaSerializer`.
- `UbicacionSerializer`.
- `DireccionSerializer`.
- `InformacionClimaticaSerializer`.

Views / Endpoints:

- `GET/POST /api/atractivos/atractivos/` — Lista y crea atractivos turísticos (soporta filtros `clasificacion`, `estado_conservacion`, `nivel_accesibilidad`).
- `GET/PUT/PATCH/DELETE /api/atractivos/atractivos/{id}/` — Operaciones sobre un atractivo específico (retrieve, update, partial_update, destroy).
- `GET/POST /api/atractivos/clasificaciones/` — Lista y crea clasificaciones para atractivos.
- `GET/PUT/PATCH/DELETE /api/atractivos/clasificaciones/{id}/` — Gestión de una clasificación.
- `GET/POST /api/atractivos/servicios/` — Lista y crea servicios asociados a atractivos.
- `GET/PUT/PATCH/DELETE /api/atractivos/servicios/{id}/` — Gestión de un servicio.
- `GET/POST /api/atractivos/gerentes/` — Lista y crea gerentes de atractivos.
- `GET/PUT/PATCH/DELETE /api/atractivos/gerentes/{id}/` — Gestión de un gerente.
- `GET/POST /api/atractivos/horarios/` — Lista y crea horarios de atención.
- `GET/PUT/PATCH/DELETE /api/atractivos/horarios/{id}/` — Gestión de un horario.
- `GET/POST /api/atractivos/rutas/` — Lista y crea rutas relacionadas.
- `GET/PUT/PATCH/DELETE /api/atractivos/rutas/{id}/` — Gestión de una ruta.

## 10. Módulo `geolocalizacion`

Archivos: [models.py](Turismo/apps/geolocalizacion/models.py) • [services.py](Turismo/apps/geolocalizacion/services.py) • [serializers.py](Turismo/apps/geolocalizacion/serializers.py) • [views.py](Turismo/apps/geolocalizacion/views.py) • [urls.py](Turismo/apps/geolocalizacion/urls.py)

Modelos principales:

- `Mapa`
  - Atributos: `nombre`, `canton`.
  - Relaciones: `canton`.
  - Métodos: `__str__()`.

- `Pais`
  - Atributos: `nombre`.
  - Relaciones: `provincias`.
  - Métodos: `__str__()`.

- `Provincia`
  - Atributos: `nombre`, `pais`.
  - Relaciones: `pais`, `cantones`.
  - Métodos: `__str__()`.

- `Canton`
  - Atributos: `nombre`, `provincia`.
  - Relaciones: `provincia`, `parroquias`.
  - Métodos: `__str__()`.

- `Parroquia`
  - Atributos: `nombre`, `canton`.
  - Relaciones: `canton`, `sectores`.
  - Métodos: `__str__()`.

- `Sector`
  - Atributos: `nombre`, `parroquia`.
  - Relaciones: `parroquia`.
  - Métodos: `__str__()`.

Services:

- CRUD de jerarquía geográfica.
- `obtener_jerarquia_geografica()`.

Serializers:

- `MapaSerializer`.
- `PaisSerializer`.
- `ProvinciaSerializer`.
- `CantonSerializer`.
- `ParroquiaSerializer`.
- `SectorSerializer`.
- `JerarquiaGeograficaSerializer`.

Views / Endpoints:

- `GET/POST /api/geolocalizacion/mapas/` — Lista y crea mapas (recursos geográficos asociados a cantones).
- `GET/PUT/PATCH/DELETE /api/geolocalizacion/mapas/{id}/` — Gestión de un mapa.
- `GET/POST /api/geolocalizacion/paises/` — Lista y crea países.
- `GET/PUT/PATCH/DELETE /api/geolocalizacion/paises/{id}/` — Gestión de un país.
- `GET/POST /api/geolocalizacion/provincias/` — Lista y crea provincias (soporta filtro `?pais=`).
- `GET/PUT/PATCH/DELETE /api/geolocalizacion/provincias/{id}/` — Gestión de una provincia.
- `GET/POST /api/geolocalizacion/cantones/` — Lista y crea cantones (soporta filtro `?provincia=`).
- `GET/PUT/PATCH/DELETE /api/geolocalizacion/cantones/{id}/` — Gestión de un cantón.
- `GET/POST /api/geolocalizacion/parroquias/` — Lista y crea parroquias (soporta filtro `?canton=`).
- `GET/PUT/PATCH/DELETE /api/geolocalizacion/parroquias/{id}/` — Gestión de una parroquia.
- `GET/POST /api/geolocalizacion/sectores/` — Lista y crea sectores (soporta filtro `?parroquia=`).
- `GET/PUT/PATCH/DELETE /api/geolocalizacion/sectores/{id}/` — Gestión de un sector.
- `GET /api/geolocalizacion/jerarquia/` — Devuelve la jerarquía geográfica completa (países → provincias → cantones → parroquias).
- `GET /api/geolocalizacion/jerarquia/{id}/` — Devuelve la jerarquía para una entidad identificada por `id`.

## 11. Módulo `inventario`

Archivos: [models.py](Turismo/apps/inventario/models.py) • [services.py](Turismo/apps/inventario/services.py) • [serializers.py](Turismo/apps/inventario/serializers.py) • [views.py](Turismo/apps/inventario/views.py) • [urls.py](Turismo/apps/inventario/urls.py)

Modelos principales:

- `TipoRecurso` (TextChoices)
  - Valores: `IMAGEN`, `VIDEO`, `DOCUMENTO`, `INFOGRAFIA`.
  - Uso: clasifica el tipo de recurso.

- `Recurso`
  - Atributos: `titulo`, `descripcion`, `url`, `fecha_subida`, `tipo_recurso`.
  - Relaciones: `atractivo_turistico`.
  - Métodos: `__str__()`.

Services:

- `crear_recurso`.
- `listar_recursos`.
- `importar_desde_excel(file_obj)`.
- `validar_estructura_archivo`.

Serializers:

- `RecursoSerializer`.

Views / Endpoints:

- `GET/POST /api/inventario/recursos/` — Lista y sube recursos multimedia (imágenes, vídeos, documentos).
- `GET/PUT/PATCH/DELETE /api/inventario/recursos/{id}/` — Operaciones sobre un recurso específico.
- `POST /api/inventario/recursos/importar/` — Importa recursos desde un archivo CSV/XLSX (multipart/form-data).

## 12. Módulo `investigacion`

Archivos: [models.py](Turismo/apps/investigacion/models.py) • [services.py](Turismo/apps/investigacion/services.py) • [serializers.py](Turismo/apps/investigacion/serializers.py) • [views.py](Turismo/apps/investigacion/views.py) • [urls.py](Turismo/apps/investigacion/urls.py)

Modelos principales:

- `TipoEvidencia` (TextChoices)
  - Valores: `PRODUCTO`, `RESULTADO`, `APRENDIZAJE`.

- `ProyectoInvestigacion`
  - Atributos: `titulo`, `descripcion`, `fecha_inicio`, `fecha_fin`, `objetivo`, `sector`.
  - Relaciones: `actores`, `evidencias`, `planes_accion`, `impactos`.
  - Métodos: `clean()`, `__str__()`.

- `Actor`
  - Atributos: `proyecto`, `organizacion`.
  - Relaciones: `proyecto`.
  - Métodos: `__str__()`.

- `Evidencia`
  - Atributos: `proyecto`, `titulo`, `descripcion`, `fecha_registro`, `tipo_evidencia`, `recomendacion`.
  - Relaciones: `proyecto`.
  - Métodos: `__str__()`.

- `PlanAccion`
  - Atributos: `proyecto`, `nombre`, `descripcion`, `fecha_inicio`, `fecha_fin`.
  - Relaciones: `proyecto`.
  - Métodos: `clean()`, `__str__()`.

- `Impacto`
  - Atributos: `proyecto`, `descripcion`, `nivel_impacto`, `fecha_evaluacion`.
  - Relaciones: `proyecto`.
  - Métodos: `clean()`, `__str__()`.

Services:

- helpers de creación, actualización y listado.
- acciones relacionadas: `agregar_actor`, `agregar_evidencia`, `agregar_plan_accion`, `agregar_impacto`.

Serializers:

- `ProyectoInvestigacionSerializer`
- `ActorSerializer`.
- `EvidenciaSerializer`.
- `PlanAccionSerializer`.
- `ImpactoSerializer`.

Views / Endpoints:

- `GET/POST /api/investigacion/proyectos/` — Lista y crea proyectos de investigación.
- `GET/PUT/PATCH/DELETE /api/investigacion/proyectos/{id}/` — Gestión de un proyecto.
- `POST /api/investigacion/proyectos/{id}/actores/` — Agrega un actor al proyecto.
- `POST /api/investigacion/proyectos/{id}/evidencias/` — Agrega evidencia al proyecto.
- `POST /api/investigacion/proyectos/{id}/planes-accion/` — Agrega un plan de acción al proyecto.
- `POST /api/investigacion/proyectos/{id}/impactos/` — Agrega un impacto al proyecto.
- `GET/POST /api/investigacion/actores/` — Lista y crea actores.
- `GET/PUT/PATCH/DELETE /api/investigacion/actores/{id}/` — Gestión de un actor.
- `GET/POST /api/investigacion/evidencias/` — Lista y crea evidencias.
- `GET/PUT/PATCH/DELETE /api/investigacion/evidencias/{id}/` — Gestión de una evidencia.
- `GET/POST /api/investigacion/planes-accion/` — Lista y crea planes de acción.
- `GET/PUT/PATCH/DELETE /api/investigacion/planes-accion/{id}/` — Gestión de un plan de acción.
- `GET/POST /api/investigacion/impactos/` — Lista y crea impactos.
- `GET/PUT/PATCH/DELETE /api/investigacion/impactos/{id}/` — Gestión de un impacto.


