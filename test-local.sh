#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────
# SecureRx — smoke test local del stack de producción.
#
# Genera un certificado auto-firmado y levanta docker-compose.test.yml,
# que reproduce el stack de producción (db + api + web/nginx) en
# localhost. Sirve para confirmar que todo encaja antes de crear la VM.
#
# Requisitos: docker, docker compose v2, openssl.
# El stack se publica en https://localhost:8443 para no chocar con Apache
# (puerto 80) ni con el stack de desarrollo (puerto 443).
# ─────────────────────────────────────────────────────────────────────
set -euo pipefail
cd "$(dirname "$0")"

CERT_DIR="certbot/conf/live/localhost"

# 1. Certificado auto-firmado (ECDSA P-256) si aún no existe.
if [ ! -f "$CERT_DIR/fullchain.pem" ]; then
  echo "▸ Generando certificado auto-firmado para localhost..."
  mkdir -p "$CERT_DIR"
  openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 \
    -keyout "$CERT_DIR/privkey.pem" \
    -out    "$CERT_DIR/fullchain.pem" \
    -days 365 -nodes \
    -subj "/CN=localhost" \
    -addext "subjectAltName=DNS:localhost,IP:127.0.0.1"
else
  echo "▸ El certificado de prueba ya existe en $CERT_DIR/"
fi

# 2. Construir y levantar el stack.
echo "▸ Construyendo y levantando el stack de producción en local..."
docker compose -f docker-compose.test.yml up -d --build

echo ""
echo "✓ Stack levantado. Pruébalo en el navegador:"
echo "    https://localhost:8443             (SPA — acepta la advertencia del cert)"
echo "    https://localhost:8443/api/health  (debe responder {\"status\":\"ok\"})"
echo ""
echo "  Admin de prueba:  usuario 'admin'  ·  contraseña 'Admin1234!'"
echo ""
echo "  Ver logs:   docker compose -f docker-compose.test.yml logs -f"
echo "  Parar:      docker compose -f docker-compose.test.yml down"
echo "  Borrar todo (incluida la BD de prueba):"
echo "              docker compose -f docker-compose.test.yml down -v"
