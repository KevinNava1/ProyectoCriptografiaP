# ─────────────────────────────────────────────────────────────────
#  SecureRx — frontend (SPA React + Vite) servido por nginx.
#  Etapa 1 compila el bundle estático; la imagen final es nginx
#  sirviéndolo. La config de nginx se monta desde el host
#  (ver docker-compose.prod.yml).
# ─────────────────────────────────────────────────────────────────

# ── Etapa 1: build del SPA ───────────────────────────────────────
FROM node:22-slim AS build
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci
COPY . .
RUN npm run build

# ── Etapa 2: nginx sirviendo el build + terminando TLS ───────────
FROM nginx:1.27-alpine
COPY --from=build /app/dist /usr/share/nginx/html
EXPOSE 80 443
