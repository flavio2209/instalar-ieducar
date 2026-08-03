# Instalação Completa do i-Educar — Ubuntu 24.04 LTS

Script bash que automatiza **todos os passos** da instalação oficial do i-Educar em um servidor Ubuntu 24.04 LTS limpo.

## O que o script instala

| Componente | Versão |
|------------|--------|
| PHP-FPM | 8.5 |
| Nginx | latest |
| PostgreSQL | latest |
| Redis | latest |
| Java (OpenJDK) | 11 |
| Composer | latest |
| i-Educar | main (portabilis/i-educar) |

## Uso

```bash
# Baixar e executar (como root)
curl -fsSL https://raw.githubusercontent.com/flavio2209/instalar-ieducar/main/instalar_ieducar.sh | sudo bash

# Ou clonar e executar
git clone https://github.com/flavio2209/instalar-ieducar.git
sudo bash instalar-ieducar/instalar_ieducar.sh
```

## O que o script faz (10 passos)

| Passo | Ação |
|-------|------|
| 1 | Gera chave SSH ed25519 e orienta adição no GitHub |
| 2 | Adiciona PPAs (openjdk-r, ondrej/php) e executa `apt update` |
| 3 | Instala todas as dependências (Nginx, PostgreSQL, PHP 8.5, Redis, Java, etc.) |
| 4 | Configura PostgreSQL: cria usuário e banco `ieducar` |
| 5 | Instala Composer globalmente |
| 6 | Clona `portabilis/i-educar`, copia `.env` e configura variáveis automaticamente |
| 7 | Configura Nginx (adapta de Docker para PHP-FPM local), inicia Redis |
| 8 | Executa `composer new-install` |
| 9 | Executa `php artisan db:seed` (opcionalmente com `DemoSeeder`) |
| 10 | Otimiza para produção (config/route/view cache, storage:link) |

## Configurações interativas

O script pergunta antes de começar:
- **Domínio ou IP** do servidor
- **Senha** do banco PostgreSQL
- Se deseja instalar **dados de demonstração**
- Se deseja gerar **chave SSH** para o GitHub

## Primeiro acesso

Após a instalação:

```
URL:    http://seu-dominio-ou-ip
Usuário: admin
Senha:   123456789
```

## Recomendações pós-instalação

```bash
# SSL com Let's Encrypt
apt install certbot python3-certbot-nginx -y
certbot --nginx -d seu-dominio.gov.br

# Firewall
ufw allow 22/tcp
ufw allow 80/tcp
ufw allow 443/tcp
ufw enable

# Alterar senha do admin pelo painel
# Escola → Configurações → Usuários → admin
```

## Requisitos

- Ubuntu 24.04 LTS (servidor limpo)
- Acesso root
- Conexão com a internet
- Mínimo 2GB RAM / 20GB disco

## Baseado em

- [Documentação oficial i-Educar](https://github.com/portabilis/i-educar)
- Padrão de scripts: [instalar_diploma_completo.sh](https://github.com/flavio2209/student-card-qrcode)
