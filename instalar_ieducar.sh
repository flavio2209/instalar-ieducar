#!/bin/bash
# =============================================================================
# INSTALAÇÃO COMPLETA DO i-Educar — Ubuntu 24.04 LTS
# Baseado na documentação oficial: https://github.com/portabilis/i-educar
# Inclui: Nginx, PostgreSQL, PHP 8.5, Redis, Composer, i-Educar
# =============================================================================

set -e

GREEN='\033[0;32m'; BLUE='\033[0;34m'; YELLOW='\033[1;33m'; RED='\033[0;31m'
BOLD='\033[1m'; NC='\033[0m'

ok()   { echo -e "${GREEN}✅ $1${NC}"; }
info() { echo -e "${BLUE}ℹ️  $1${NC}"; }
warn() { echo -e "${YELLOW}⚠️  $1${NC}"; }
fail() { echo -e "${RED}❌ $1${NC}"; }
step() { echo -e "\n${BOLD}${BLUE}[ PASSO $1 ]${NC} ${BOLD}$2${NC}"; echo -e "${BLUE}$(printf '─%.0s' {1..60})${NC}"; }

echo ""
echo -e "${BLUE}╔══════════════════════════════════════════════════════════════╗${NC}"
echo -e "${BLUE}║         INSTALAÇÃO COMPLETA DO i-Educar                      ║${NC}"
echo -e "${BLUE}║         Ubuntu 24.04 LTS — Serventec Assessoria              ║${NC}"
echo -e "${BLUE}╚══════════════════════════════════════════════════════════════╝${NC}"
echo ""

# =============================================================================
# VERIFICAÇÕES INICIAIS
# =============================================================================
info "Verificando ambiente..."

# Deve rodar como root
if [ "$EUID" -ne 0 ]; then
    fail "Este script precisa ser executado como root (use: sudo bash $0)"
    exit 1
fi

# Ubuntu 24.04
if ! grep -q "24.04" /etc/os-release 2>/dev/null; then
    warn "Este script foi testado no Ubuntu 24.04 LTS. Outras versões podem ter problemas."
    read -rp "Deseja continuar mesmo assim? [s/N] " resp
    [[ "${resp,,}" == "s" ]] || { info "Instalação cancelada."; exit 0; }
fi

# Conexão com internet
if ! curl -sf --max-time 5 https://github.com > /dev/null 2>&1; then
    fail "Sem conexão com a internet. Verifique a rede e tente novamente."
    exit 1
fi

ok "Ambiente OK"

# =============================================================================
# CONFIGURAÇÕES INTERATIVAS
# =============================================================================
echo ""
echo -e "${BOLD}Configurações da instalação:${NC}"
echo ""

# Domínio / IP
read -rp "  Domínio ou IP do servidor (ex: ieducar.municipio.gov.br ou deixe vazio para localhost): " DOMINIO
DOMINIO="${DOMINIO:-localhost}"

# Senha do banco
read -rsp "  Senha para o usuário PostgreSQL 'ieducar' (padrão: ieducar): " DB_PASS
echo ""
DB_PASS="${DB_PASS:-ieducar}"

# Demo data
read -rp "  Deseja instalar dados de demonstração? [s/N]: " DEMO
DEMO="${DEMO:-n}"

# SSH Key para GitHub
read -rp "  Deseja gerar chave SSH para o GitHub agora? [S/n]: " GEN_SSH
GEN_SSH="${GEN_SSH:-s}"

echo ""
info "Domínio: $DOMINIO"
info "Banco:   ieducar / ****"
info "Demo:    $([[ "${DEMO,,}" == 's' ]] && echo 'Sim' || echo 'Não')"
echo ""
read -rp "Confirmar e iniciar instalação? [S/n]: " CONFIRMAR
CONFIRMAR="${CONFIRMAR:-s}"
[[ "${CONFIRMAR,,}" == "s" ]] || { info "Instalação cancelada."; exit 0; }

INICIO=$(date +%s)

# =============================================================================
# PASSO 1 — CHAVE SSH PARA O GITHUB
# =============================================================================
step "1/10" "Chave SSH para o GitHub"

if [[ "${GEN_SSH,,}" == "s" ]]; then
    if [ ! -f ~/.ssh/id_ed25519 ]; then
        ssh-keygen -t ed25519 -f ~/.ssh/id_ed25519 -N "" -q
        ok "Chave SSH gerada"
    else
        ok "Chave SSH já existe"
    fi

    echo ""
    echo -e "${YELLOW}╔══════════════════════════════════════════════════════════════╗${NC}"
    echo -e "${YELLOW}║  Adicione a chave abaixo ao GitHub antes de continuar:       ║${NC}"
    echo -e "${YELLOW}║  https://github.com/settings/keys → New SSH key             ║${NC}"
    echo -e "${YELLOW}╚══════════════════════════════════════════════════════════════╝${NC}"
    echo ""
    cat ~/.ssh/id_ed25519.pub
    echo ""
    read -rp "Pressione ENTER após adicionar a chave ao GitHub..."

    # Testa conexão com GitHub
    ssh -o StrictHostKeyChecking=no -T git@github.com 2>&1 | grep -q "successfully" \
        && ok "Conexão SSH com GitHub OK" \
        || warn "Não foi possível validar a chave SSH — continuando mesmo assim"
else
    warn "Geração de chave SSH ignorada"
fi

# =============================================================================
# PASSO 2 — REPOSITÓRIOS DE DEPENDÊNCIAS
# =============================================================================
step "2/10" "Adicionando repositórios de dependências"

info "Adicionando repositório OpenJDK..."
add-apt-repository ppa:openjdk-r/ppa -y > /dev/null 2>&1
ok "PPA OpenJDK adicionado"

info "Adicionando repositório PHP Ondřej Surý..."
add-apt-repository ppa:ondrej/php -y > /dev/null 2>&1
ok "PPA PHP adicionado"

info "Sincronizando lista de pacotes..."
apt update -qq
ok "apt update OK"

# =============================================================================
# PASSO 3 — INSTALAÇÃO DAS DEPENDÊNCIAS
# =============================================================================
step "3/10" "Instalando dependências do sistema"

info "Instalando pacotes (pode demorar alguns minutos)..."
DEBIAN_FRONTEND=noninteractive apt install -y \
    nginx \
    redis \
    postgresql \
    postgresql-contrib \
    openssl \
    unzip \
    git \
    curl \
    openjdk-11-jdk \
    imagemagick \
    php8.5-common \
    php8.5-cli \
    php8.5-fpm \
    php8.5-bcmath \
    php8.5-curl \
    php8.5-mbstring \
    php8.5-pgsql \
    php8.5-xml \
    php8.5-zip \
    php8.5-gd \
    php8.5-redis \
    php8.5-intl \
    > /dev/null 2>&1

ok "Todas as dependências instaladas"

# Verifica versões
PHP_VER=$(php -r "echo PHP_VERSION;" 2>/dev/null)
JAVA_VER=$(java -version 2>&1 | head -1)
ok "PHP: $PHP_VER"
ok "Java: $JAVA_VER"

# =============================================================================
# PASSO 4 — POSTGRESQL
# =============================================================================
step "4/10" "Configurando PostgreSQL"

info "Iniciando serviço PostgreSQL..."
systemctl start postgresql.service
systemctl enable postgresql.service --quiet
ok "PostgreSQL iniciado e habilitado"

info "Criando usuário 'ieducar'..."
# Cria usuário apenas se não existir
sudo -i -u postgres psql -tAc \
    "SELECT 1 FROM pg_roles WHERE rolname='ieducar'" | grep -q 1 \
    && ok "Usuário 'ieducar' já existe" \
    || sudo -i -u postgres psql -c \
        "CREATE USER ieducar WITH SUPERUSER CREATEDB PASSWORD '${DB_PASS}';" > /dev/null \
        && ok "Usuário 'ieducar' criado"

info "Criando banco de dados 'ieducar'..."
sudo -i -u postgres psql -tAc \
    "SELECT 1 FROM pg_database WHERE datname='ieducar'" | grep -q 1 \
    && ok "Banco 'ieducar' já existe" \
    || sudo -i -u postgres createdb ieducar \
        && ok "Banco 'ieducar' criado"

# Testa conexão
PGPASSWORD="$DB_PASS" psql -U ieducar -h localhost -c "SELECT version();" > /dev/null 2>&1 \
    && ok "Conexão com banco de dados OK" \
    || warn "Não foi possível testar a conexão — verifique pg_hba.conf se necessário"

# =============================================================================
# PASSO 5 — COMPOSER
# =============================================================================
step "5/10" "Instalando Composer"

if command -v composer > /dev/null 2>&1; then
    COMP_VER=$(composer --version --no-ansi 2>/dev/null | head -1)
    ok "Composer já instalado: $COMP_VER"
else
    info "Baixando e instalando Composer..."
    php -r "copy('https://getcomposer.org/installer', 'composer-setup.php');"
    php composer-setup.php --install-dir=/usr/bin --filename=composer --quiet
    php -r "unlink('composer-setup.php');"
    ok "Composer instalado: $(composer --version --no-ansi 2>/dev/null | head -1)"
fi

export COMPOSER_ALLOW_SUPERUSER=1

# =============================================================================
# PASSO 6 — CLONE DO REPOSITÓRIO
# =============================================================================
step "6/10" "Clonando repositório do i-Educar"

if [ -d "/var/www/ieducar/.git" ]; then
    warn "Repositório já existe em /var/www/ieducar"
    read -rp "  Deseja atualizar (git pull) em vez de clonar? [S/n]: " DO_PULL
    DO_PULL="${DO_PULL:-s}"
    if [[ "${DO_PULL,,}" == "s" ]]; then
        cd /var/www/ieducar
        git pull origin main --quiet && ok "Repositório atualizado"
    else
        info "Mantendo repositório existente"
    fi
else
    info "Clonando portabilis/i-educar (pode demorar)..."
    git clone https://github.com/portabilis/i-educar.git /var/www/ieducar --quiet
    ok "Repositório clonado em /var/www/ieducar"
fi

cd /var/www/ieducar

# Copia .env
if [ ! -f .env ]; then
    cp .env.example .env
    ok ".env criado a partir de .env.example"
else
    ok ".env já existe"
fi

# Configura .env com os dados informados
info "Configurando variáveis no .env..."
sed -i "s|APP_URL=.*|APP_URL=http://${DOMINIO}|g"              .env
sed -i "s|DB_HOST=.*|DB_HOST=127.0.0.1|g"                     .env
sed -i "s|DB_DATABASE=.*|DB_DATABASE=ieducar|g"                .env
sed -i "s|DB_USERNAME=.*|DB_USERNAME=ieducar|g"                .env
sed -i "s|DB_PASSWORD=.*|DB_PASSWORD=${DB_PASS}|g"             .env
sed -i "s|REDIS_HOST=.*|REDIS_HOST=127.0.0.1|g"               .env

# Adiciona URL base para QR Code (usado pelos pacotes Serventec)
grep -q "IEDUCAR_BASE_URL" .env \
    || echo -e "\n# URL base para QR Code\nIEDUCAR_BASE_URL=http://${DOMINIO}" >> .env

ok ".env configurado"

# =============================================================================
# PASSO 7 — NGINX
# =============================================================================
step "7/10" "Configurando Nginx"

info "Copiando configurações do Nginx..."
cp /var/www/ieducar/docker/nginx/conf.d/* /etc/nginx/conf.d/
cp /var/www/ieducar/docker/nginx/snippets/* /etc/nginx/snippets/

# Adapta para PHP-FPM do sistema (sem Docker)
info "Adaptando configuração para PHP-FPM local (sem Docker)..."
sed -i 's/fpm:9000/unix:\/run\/php\/php-fpm.sock/g' /etc/nginx/conf.d/upstream.conf

# Remove site padrão
rm -f /etc/nginx/sites-enabled/default

# Injeta o domínio no server_name se não for localhost
if [ "$DOMINIO" != "localhost" ]; then
    for CONF in /etc/nginx/conf.d/*.conf; do
        sed -i "s/server_name _;/server_name ${DOMINIO};/g" "$CONF" 2>/dev/null || true
        sed -i "s/server_name localhost;/server_name ${DOMINIO};/g" "$CONF" 2>/dev/null || true
    done
    ok "server_name configurado para: $DOMINIO"
fi

# Testa configuração Nginx
nginx -t > /dev/null 2>&1 && ok "Configuração Nginx válida" \
    || { fail "Configuração Nginx inválida — verifique /etc/nginx/conf.d/"; exit 1; }

# Reinicia Nginx
nginx -s reload 2>/dev/null || systemctl restart nginx
systemctl enable nginx --quiet
ok "Nginx reiniciado e habilitado"

# Inicia Redis
info "Iniciando Redis..."
systemctl start redis-server 2>/dev/null || systemctl start redis
systemctl enable redis-server --quiet 2>/dev/null || systemctl enable redis --quiet 2>/dev/null
ok "Redis iniciado"

# Permissões
info "Ajustando permissões..."
chown -R www-data:www-data /var/www/ieducar
chmod -R 755 /var/www/ieducar
chmod -R 775 /var/www/ieducar/storage
chmod -R 775 /var/www/ieducar/bootstrap/cache
ok "Permissões OK"

# =============================================================================
# PASSO 8 — INSTALAÇÃO DO i-Educar (composer new-install)
# =============================================================================
step "8/10" "Instalando o i-Educar (composer new-install)"

info "Executando 'composer new-install' (este passo pode demorar vários minutos)..."
cd /var/www/ieducar

# Garante que COMPOSER_ALLOW_SUPERUSER está exportado
export COMPOSER_ALLOW_SUPERUSER=1

composer new-install --no-interaction 2>&1 | tee /tmp/ieducar_install.log | tail -5

# Verifica se a APP_KEY foi gerada
grep -q "^APP_KEY=base64:" .env \
    && ok "APP_KEY gerada" \
    || { php artisan key:generate --force > /dev/null && ok "APP_KEY gerada manualmente"; }

ok "composer new-install concluído"

# =============================================================================
# PASSO 9 — BANCO DE DADOS (seeds)
# =============================================================================
step "9/10" "Populando banco de dados"

info "Executando db:seed (dados iniciais obrigatórios)..."
php artisan db:seed --force 2>&1 | tail -3
ok "Seeds iniciais executados"

if [[ "${DEMO,,}" == "s" ]]; then
    info "Instalando dados de demonstração (DemoSeeder)..."
    php artisan db:seed --class=DemoSeeder --force 2>&1 | tail -3
    ok "Dados de demonstração instalados"
else
    info "Dados de demonstração ignorados"
fi

# =============================================================================
# PASSO 10 — FINALIZAÇÃO E OTIMIZAÇÕES
# =============================================================================
step "10/10" "Finalizando instalação"

info "Otimizando para produção..."
cd /var/www/ieducar

php artisan config:cache  > /dev/null 2>&1 && ok "Config cache gerado"
php artisan route:cache   > /dev/null 2>&1 && ok "Route cache gerado"
php artisan view:cache    > /dev/null 2>&1 && ok "View cache gerado"
php artisan storage:link  > /dev/null 2>&1 && ok "Storage link criado"

info "Ajustando permissões finais..."
chown -R www-data:www-data /var/www/ieducar/storage
chown -R www-data:www-data /var/www/ieducar/bootstrap/cache
ok "Permissões finais OK"

info "Verificando serviços..."
systemctl is-active --quiet nginx      && ok "Nginx:      ativo" || warn "Nginx:      inativo"
systemctl is-active --quiet postgresql && ok "PostgreSQL: ativo" || warn "PostgreSQL: inativo"
systemctl is-active --quiet php8.5-fpm && ok "PHP-FPM:    ativo" || \
    { systemctl start php8.5-fpm && ok "PHP-FPM:    iniciado"; }
systemctl is-active --quiet redis-server 2>/dev/null \
    || systemctl is-active --quiet redis 2>/dev/null \
    && ok "Redis:      ativo" || warn "Redis:      inativo"

# Habilita PHP-FPM no boot
systemctl enable php8.5-fpm --quiet 2>/dev/null

# =============================================================================
# DURAÇÃO TOTAL
# =============================================================================
FIM=$(date +%s)
DURACAO=$(( FIM - INICIO ))
MINUTOS=$(( DURACAO / 60 ))
SEGUNDOS=$(( DURACAO % 60 ))

# =============================================================================
# RESULTADO FINAL
# =============================================================================
echo ""
echo -e "${BLUE}╔══════════════════════════════════════════════════════════════╗${NC}"
echo -e "${GREEN}║   ✅  i-Educar instalado com sucesso!                         ║${NC}"
echo -e "${BLUE}╚══════════════════════════════════════════════════════════════╝${NC}"
echo ""
echo -e "  ${BOLD}Acesso:${NC}"
echo -e "  🌐 URL:    ${GREEN}http://${DOMINIO}${NC}"
echo -e "  👤 Usuário: ${GREEN}admin${NC}"
echo -e "  🔑 Senha:   ${GREEN}123456789${NC}"
echo ""
echo -e "  ${BOLD}Serviços:${NC}"
echo -e "  🔵 Nginx:      /etc/nginx/conf.d/"
echo -e "  🐘 PHP-FPM:    /run/php/php8.5-fpm.sock"
echo -e "  🗄️  PostgreSQL: localhost:5432  banco: ieducar"
echo -e "  ⚡ Redis:      localhost:6379"
echo ""
echo -e "  ${BOLD}Arquivos:${NC}"
echo -e "  📁 Aplicação: /var/www/ieducar"
echo -e "  📋 .env:      /var/www/ieducar/.env"
echo -e "  📋 Log:       /var/www/ieducar/storage/logs/laravel.log"
echo -e "  📋 Install:   /tmp/ieducar_install.log"
echo ""
echo -e "  ${BOLD}Tempo de instalação: ${GREEN}${MINUTOS}min ${SEGUNDOS}s${NC}"
echo ""
echo -e "  ${YELLOW}⚠️  Atenção:${NC}"
echo -e "  Esta instalação não tem configurações de segurança."
echo -e "  Recomendado para produção:"
echo -e "  • Configurar SSL/HTTPS (certbot --nginx -d ${DOMINIO})"
echo -e "  • Alterar a senha padrão do admin"
echo -e "  • Restringir acesso ao PostgreSQL (pg_hba.conf)"
echo -e "  • Configurar firewall (ufw allow 80,443/tcp)"
echo ""
echo -e "  ${BOLD}Documentação:${NC} https://github.com/portabilis/i-educar"
echo ""
