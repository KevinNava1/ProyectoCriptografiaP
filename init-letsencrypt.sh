#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────
# SecureRx — emite el certificado TLS de Let's Encrypt por PRIMERA vez.
#
# Ejecútalo UNA sola vez, ANTES del primer `docker compose up`.
# La renovación posterior es automática (servicio `certbot` del compose).
#
# Requisitos:
#   - El dominio (DOMAIN en .env) ya apunta a la IP pública de este host.
#   - El puerto 80 está abierto y libre (nginx aún no levantado).
# ─────────────────────────────────────────────────────────────────────
set -euo pipefail
cd "$(dirname "$0")"

[ -f .env ] || { echo "✗ Falta .env — copia .env.prod.example a .env y rellénalo."; exit 1; }
set -a; . ./.env; set +a
: "${DOMAIN:?define DOMAIN en .env}"
: "${CERTBOT_EMAIL:?define CERTBOT_EMAIL en .env}"

mkdir -p certbot/conf certbot/www

if [ -d "certbot/conf/live/$DOMAIN" ]; then
  echo "▸ Ya existe un certificado para $DOMAIN — nada que hacer."
  echo "  (para forzar uno nuevo, borra ./certbot/conf/live/$DOMAIN)"
  exit 0
fi

echo "▸ Solicitando certificado para  $DOMAIN  a Let's Encrypt..."
echo "  El puerto 80 debe estar accesible desde Internet en este momento."

docker run --rm \
  -p 80:80 \
  -v "$(pwd)/certbot/conf:/etc/letsencrypt" \
  -v "$(pwd)/certbot/www:/var/www/certbot" \
  certbot/certbot certonly --standalone \
    --key-type ecdsa \
    -d "$DOMAIN" \
    --email "$CERTBOT_EMAIL" \
    --agree-tos --no-eff-email --non-interactive

echo ""
echo "✓ Certificado emitido en  ./certbot/conf/live/$DOMAIN/"
echo "  Siguiente paso:"
echo "    docker compose -f docker-compose.prod.yml up -d --build"
