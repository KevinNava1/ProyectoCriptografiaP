# Desplegar SecureRx en producción (VM gratis + dominio gratis)

Guía para poner el proyecto online en una VM gratuita de **Oracle Cloud**
con un subdominio gratuito de **DuckDNS** y un certificado TLS válido de
**Let's Encrypt**.

## Arquitectura del despliegue

Un solo host con Docker corriendo 4 contenedores:

```
        Internet  ──HTTPS (TLS 1.3)──►  ┌─────────────────────────┐
                                        │  web  (nginx)           │
                                        │   · sirve el SPA React  │
                                        │   · /api/* ─► api:8000  │
                                        └───────────┬─────────────┘
                                                    │ red interna Docker
                                   ┌────────────────┴───────┐
                                   │  api (FastAPI :8000)    │
                                   └────────────┬───────────┘
                                                │
                                   ┌────────────┴───────────┐
                                   │  db (MySQL 8.4)         │
                                   └────────────────────────┘
            certbot ── renueva el certificado cada 12 h
```

Solo el contenedor `web` se expone a Internet (puertos 80 y 443). La API y
la base de datos viven en la red interna de Docker.

---

## Paso 1 — Crear la VM gratis en Oracle Cloud

1. Regístrate en <https://www.oracle.com/cloud/free/>. Pide una tarjeta para
   verificar identidad, pero el tier **Always Free** no cobra.
2. En la consola: **Menú ▸ Compute ▸ Instances ▸ Create instance**.
3. Configura:
   - **Image**: Canonical Ubuntu 24.04.
   - **Shape**: pulsa *Change shape* ▸ pestaña **Ampere** ▸
     `VM.Standard.A1.Flex`. Asigna **2 OCPU y 12 GB RAM** (entra en el tier
     gratuito, que da hasta 4 OCPU / 24 GB).
   - **SSH keys**: genera un par o pega tu clave pública
     (`cat ~/.ssh/id_ed25519.pub`).
   - **Networking**: deja que cree la VCN y asigna **IPv4 pública**.
4. Crea la instancia y **anota la IP pública**.

> **Si dice "Out of host capacity"**: el shape ARM gratis a veces se agota.
> Reintenta más tarde, prueba otro *Availability Domain*, o cambia de región.

---

## Paso 2 — Subdominio gratis con DuckDNS

1. Entra a <https://www.duckdns.org> e inicia sesión (Google/GitHub).
2. Crea un subdominio, p. ej. `securerx`  →  `securerx.duckdns.org`.
3. En el campo **current ip**, pon la **IP pública de la VM** y guarda.
4. Verifica desde tu PC (debe responder la IP de la VM):

   ```bash
   nslookup securerx.duckdns.org
   ```

---

## Paso 3 — Abrir los puertos 80 y 443

Oracle bloquea el tráfico en **dos capas**; hay que abrir ambas.

**3a. Security List de la VCN** (consola de Oracle):
*Networking ▸ Virtual Cloud Networks ▸ tu VCN ▸ Subnet ▸ Security List ▸
Add Ingress Rules*. Añade dos reglas:

| Source CIDR | Protocolo | Puerto destino |
|-------------|-----------|----------------|
| `0.0.0.0/0` | TCP       | `80`           |
| `0.0.0.0/0` | TCP       | `443`          |

**3b. Firewall dentro de la VM** (por SSH, ver Paso 4 para conectarte):

```bash
sudo iptables -I INPUT 6 -m state --state NEW -p tcp --dport 80  -j ACCEPT
sudo iptables -I INPUT 6 -m state --state NEW -p tcp --dport 443 -j ACCEPT
sudo netfilter-persistent save
```

> Si los puertos siguen cerrados, mira `sudo iptables -L INPUT --line-numbers`
> e inserta las reglas **antes** de la línea `REJECT`.

---

## Paso 4 — Instalar Docker en la VM

Conéctate por SSH (usuario `ubuntu`):

```bash
ssh ubuntu@LA_IP_DE_LA_VM
```

Instala Docker + el plugin compose:

```bash
curl -fsSL https://get.docker.com | sudo sh
sudo usermod -aG docker $USER
```

Cierra la sesión SSH y vuelve a entrar para que el grupo `docker` aplique.
Comprueba: `docker compose version`.

Crea 2 GB de swap (ayuda durante el build y si la VM tiene poca RAM):

```bash
sudo fallocate -l 2G /swapfile && sudo chmod 600 /swapfile
sudo mkswap /swapfile && sudo swapon /swapfile
echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab
```

---

## Paso 5 — Subir el código a la VM

**En tu PC**, sube los archivos nuevos a GitHub:

```bash
cd ProyectoCriptografiaP
git add docker-compose.prod.yml nginx.prod.conf .env.prod.example \
        init-letsencrypt.sh DEPLOY.md .gitignore \
        eprescriptions-frontend/Dockerfile \
        eprescriptions-frontend/.dockerignore \
        eprescriptions-frontend/.env.production
git commit -m "Configuración de despliegue de producción"
git push
```

**En la VM**, clona el repo:

```bash
git clone https://github.com/KevinNava1/ProyectoCriptografiaP.git
cd ProyectoCriptografiaP
```

> Si el repo es privado, GitHub pedirá un *Personal Access Token* en vez de
> contraseña, o hazlo público temporalmente.

---

## Paso 6 — Configurar las variables y el dominio

**6a.** Crea el `.env` de producción:

```bash
cp .env.prod.example .env
nano .env
```

Rellena con valores **nuevos** (no reutilices los de desarrollo). Genera
los secretos así:

```bash
openssl rand -hex 32      # JWT_SECRET
openssl rand -base64 24   # DB_PASSWORD  y  DB_ROOT_PASSWORD
```

Pon `DOMAIN=securerx.duckdns.org` y tu correo en `CERTBOT_EMAIL`.

**6b.** Sustituye el dominio en la config de nginx (3 ocurrencias):

```bash
sed -i 's/TU_DOMINIO.duckdns.org/securerx.duckdns.org/g' nginx.prod.conf
```

---

## Paso 7 — Emitir el certificado TLS

```bash
chmod +x init-letsencrypt.sh
./init-letsencrypt.sh
```

Esto pide el certificado a Let's Encrypt usando el puerto 80. Si falla,
casi siempre es porque el dominio no apunta a la VM (Paso 2) o el puerto 80
está cerrado (Paso 3).

---

## Paso 8 — Levantar todo

```bash
docker compose -f docker-compose.prod.yml up -d --build
```

El primer build tarda unos minutos (compila dependencias del backend y el
bundle del frontend). Comprueba que los 4 servicios estén arriba:

```bash
docker compose -f docker-compose.prod.yml ps
```

Recupera el **bundle PEM del admin** (se imprime una sola vez en el log):

```bash
docker compose -f docker-compose.prod.yml logs api | grep -A 30 -i admin
```

---

## Verificación

- Abre `https://securerx.duckdns.org` — el SPA debe cargar **sin advertencia
  de certificado**.
- API viva:  `curl https://securerx.duckdns.org/api/health`
- Confirma TLS 1.3:
  `curl -v --tlsv1.3 --tls-max 1.3 https://securerx.duckdns.org/api/health`

---

## Comandos útiles

```bash
# Ver logs en vivo
docker compose -f docker-compose.prod.yml logs -f

# Reiniciar un servicio
docker compose -f docker-compose.prod.yml restart api

# Actualizar tras un git push
git pull && docker compose -f docker-compose.prod.yml up -d --build

# Parar todo (los datos persisten en los volúmenes)
docker compose -f docker-compose.prod.yml down
```

---

## Notas de seguridad

- El `.env` real **nunca** se sube a git (está en `.gitignore`). Lo mismo
  para la carpeta `certbot/` (contiene la clave privada del certificado).
- Usa secretos **nuevos** en la VM. No reutilices el `JWT_SECRET`,
  `DB_PASSWORD` ni el `ADMIN_PASSWORD` del entorno de desarrollo.
- Si tu `.env` de desarrollo tiene una contraseña de aplicación de Gmail
  (`SMTP_PASS`), genera **otra** para producción desde la cuenta de Google.
- El certificado de Let's Encrypt dura 90 días; el servicio `certbot` lo
  renueva solo. No necesitas hacer nada.
