# Imagen base de comparacion: una sola etapa con Node completo, dependencias
# de desarrollo y servidor de vista previa de Vite.
FROM node:22

WORKDIR /app

COPY package.json package-lock.json ./
RUN npm ci

COPY . .

ARG VITE_API_URL=/api
ENV VITE_API_URL=${VITE_API_URL}

RUN npm run build

EXPOSE 80

CMD ["sh", "-c", "npm run preview -- --host 0.0.0.0 --port 80"]
