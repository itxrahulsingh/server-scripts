#!/bin/bash
set -e

# ==============================================================================
# ADVANCED LARAVEL PRODUCTION SERVER SETUP - CUSTOM CONFIGURATION
# ==============================================================================
# Features:
# - Custom site names (not just site1, site2, etc.)
# - Choose which sites need databases
# - Choose which sites need queue workers
# - Choose which sites need Redis caching/sessions
# - Scalable to any number of sites
# ==============================================================================

# COLORS
GREEN="\e[32m"; BLUE="\e[34m"; YELLOW="\e[33m"; RED="\e[31m"; NC="\e[0m"

function header() {
    echo -e "${BLUE}"
    echo "=============================================="
    echo " 🚀 ADVANCED LARAVEL PRODUCTION SERVER SETUP"
    echo "=============================================="
    echo -e "${NC}"
}

function section() {
    echo -e "\n${BLUE}→ $1${NC}"
}

function success() {
    echo -e "${GREEN}✓ $1${NC}"
}

function info() {
    echo -e "${YELLOW}ℹ $1${NC}"
}

function error() {
    echo -e "${RED}✗ $1${NC}"
    exit 1
}

function ask_yes_no() {
    local prompt=$1
    local response
    read -p "$(echo -e ${YELLOW}$prompt (y/n): ${NC})" response
    [[ "$response" =~ ^[Yy]$ ]]
}

header

# ==============================================================================
# 1. GATHER CONFIGURATION
# ==============================================================================

section "Initial Configuration"

read -p "$(echo -e ${YELLOW}MySQL Root Password: ${NC})" MYSQL_ROOT_PASS
[ -z "$MYSQL_ROOT_PASS" ] && error "MySQL password required"

read -p "$(echo -e ${YELLOW}Server Hostname (e.g., api.company.com): ${NC})" SERVER_HOST
[ -z "$SERVER_HOST" ] && error "Server hostname required"

read -p "$(echo -e ${YELLOW}Admin Email (for SSL): ${NC})" ADMIN_EMAIL
[ -z "$ADMIN_EMAIL" ] && error "Admin email required"

read -p "$(echo -e ${YELLOW}Whitelisted Admin IPs (comma-separated, or leave empty): ${NC})" ADMIN_IPS

# ==============================================================================
# 2. DEFINE SITES CONFIGURATION
# ==============================================================================

section "Configure Your Sites"

echo ""
echo "Define your custom sites. For each site, specify:"
echo "  - Site name (e.g., api, web, admin, mobile-api)"
echo "  - Domain name (e.g., api.company.com)"
echo "  - Needs database? (y/n)"
echo "  - Needs queue workers? (y/n)"
echo "  - Needs Redis cache? (y/n)"
echo ""

SITES=()
SITE_DOMAINS=()
SITE_NEEDS_DB=()
SITE_NEEDS_QUEUE=()
SITE_NEEDS_REDIS=()

read -p "$(echo -e ${YELLOW}How many sites to setup? (default: 4): ${NC})" NUM_SITES
NUM_SITES=${NUM_SITES:-4}

for ((i=1; i<=NUM_SITES; i++)); do
    echo ""
    echo -e "${YELLOW}Site $i Configuration:${NC}"
    
    read -p "  Site name (e.g., api, web, admin): " SITE_NAME
    [ -z "$SITE_NAME" ] && SITE_NAME="site$i"
    
    read -p "  Domain (e.g., api.company.com): " SITE_DOMAIN
    [ -z "$SITE_DOMAIN" ] && SITE_DOMAIN="${SITE_NAME}.example.com"
    
    ask_yes_no "  Create database for $SITE_NAME?" && NEEDS_DB="yes" || NEEDS_DB="no"
    
    ask_yes_no "  Enable queue workers for $SITE_NAME?" && NEEDS_QUEUE="yes" || NEEDS_QUEUE="no"
    
    ask_yes_no "  Use Redis cache for $SITE_NAME?" && NEEDS_REDIS="yes" || NEEDS_REDIS="no"
    
    SITES+=("$SITE_NAME")
    SITE_DOMAINS+=("$SITE_DOMAIN")
    SITE_NEEDS_DB+=("$NEEDS_DB")
    SITE_NEEDS_QUEUE+=("$NEEDS_QUEUE")
    SITE_NEEDS_REDIS+=("$NEEDS_REDIS")
    
    success "Configured: $SITE_NAME → $SITE_DOMAIN"
done

# Display summary
echo ""
echo -e "${BLUE}Configuration Summary:${NC}"
echo "═════════════════════════════════════════════════════"
for ((i=0; i<NUM_SITES; i++)); do
    echo ""
    echo "${SITES[$i]}:"
    echo "  Domain: ${SITE_DOMAINS[$i]}"
    echo "  Database: ${SITE_NEEDS_DB[$i]}"
    echo "  Queue: ${SITE_NEEDS_QUEUE[$i]}"
    echo "  Redis: ${SITE_NEEDS_REDIS[$i]}"
done
echo "═════════════════════════════════════════════════════"

ask_yes_no "Proceed with this configuration?" || error "Setup cancelled"

success "Configuration complete"

# ==============================================================================
# 3. SYSTEM UPDATES & BASE PACKAGES
# ==============================================================================

section "System Updates & Base Packages"

apt-get update && apt-get upgrade -y
apt-get install -y \
    software-properties-common curl unzip git wget \
    build-essential libssl-dev libcurl4-openssl-dev \
    nginx mysql-server ufw fail2ban htop iotop nethogs \
    nano vim tmux screen \
    certbot python3-certbot-nginx \
    imagemagick ghostscript \
    cron logrotate

# Install Redis and Supervisor only if needed
NEEDS_ANY_REDIS=false
NEEDS_ANY_QUEUE=false

for ((i=0; i<NUM_SITES; i++)); do
    [[ "${SITE_NEEDS_REDIS[$i]}" == "yes" ]] && NEEDS_ANY_REDIS=true
    [[ "${SITE_NEEDS_QUEUE[$i]}" == "yes" ]] && NEEDS_ANY_QUEUE=true
done

[[ "$NEEDS_ANY_REDIS" == true ]] && apt-get install -y redis-server
[[ "$NEEDS_ANY_QUEUE" == true ]] && apt-get install -y supervisor

success "Base packages installed"

# ==============================================================================
# 4. PHP 8.2 INSTALLATION & CONFIGURATION
# ==============================================================================

section "PHP 8.2 Setup"

add-apt-repository ppa:ondrej/php -y
apt-get update

apt-get install -y \
    php8.2 php8.2-fpm php8.2-cli php8.2-mysql \
    php8.2-curl php8.2-mbstring php8.2-xml php8.2-zip \
    php8.2-bcmath php8.2-intl php8.2-gd \
    php8.2-imagick php8.2-soap php8.2-json

[[ "$NEEDS_ANY_REDIS" == true ]] && apt-get install -y php8.2-redis

success "PHP 8.2 installed with extensions"

# ==============================================================================
# 5. PHP-FPM GLOBAL CONFIGURATION
# ==============================================================================

section "PHP-FPM Optimization"

INI="/etc/php/8.2/fpm/php.ini"
sed -i 's/memory_limit = .*/memory_limit = 512M/' $INI
sed -i 's/upload_max_filesize = .*/upload_max_filesize = 100M/' $INI
sed -i 's/post_max_size = .*/post_max_size = 100M/' $INI
sed -i 's/expose_php = On/expose_php = Off/' $INI
sed -i 's/display_errors = On/display_errors = Off/' $INI
sed -i 's/;cgi.fix_pathinfo=1/cgi.fix_pathinfo=0/' $INI

POOL_CONF="/etc/php/8.2/fpm/conf.d/z-pool-tuning.conf"
cat > $POOL_CONF <<'PHPEOF'
; Global FPM tuning
[www]
user = www-data
group = www-data

pm = dynamic
pm.max_children = 100
pm.start_servers = 20
pm.min_spare_servers = 10
pm.max_spare_servers = 30
pm.max_requests = 1000

listen.backlog = 4096
listen.allowed_clients = 127.0.0.1

php_flag[display_errors] = off
php_flag[log_errors] = on
php_value[error_log] = /var/log/php8.2-fpm.log
PHPEOF

systemctl restart php8.2-fpm
success "PHP-FPM configured"

# ==============================================================================
# 6. MYSQL HARDENING & SETUP
# ==============================================================================

section "MySQL Security & Setup"

mysql <<SQLEOF
ALTER USER 'root'@'localhost' IDENTIFIED WITH mysql_native_password BY '${MYSQL_ROOT_PASS}';
DELETE FROM mysql.user WHERE User='';
DROP DATABASE IF EXISTS test;
DELETE FROM mysql.db WHERE Db='test%';
FLUSH PRIVILEGES;
SQLEOF

cat > /etc/mysql/mysql.conf.d/mysqld-production.cnf <<'MYSQLEOF'
[mysqld]
bind-address = 127.0.0.1
port = 3306

default-storage-engine = InnoDB
innodb_buffer_pool_size = 2G
innodb_log_file_size = 512M
innodb_flush_log_at_trx_commit = 2
innodb_flush_method = O_DIRECT
innodb_file_per_table = 1

max_connections = 500
max_allowed_packet = 64M
thread_cache_size = 100
table_open_cache = 2000
table_definition_cache = 1000

slow_query_log = 1
slow_query_log_file = /var/log/mysql/slow.log
long_query_time = 2
log_queries_not_using_indexes = 1

tmp_table_size = 256M
max_heap_table_size = 256M
query_cache_type = 0
query_cache_size = 0

server-id = 1
binlog_format = ROW
log_bin = /var/log/mysql/mysql-bin.log
expire_logs_days = 10
MYSQLEOF

systemctl restart mysql
success "MySQL configured"

# ==============================================================================
# 7. REDIS CONFIGURATION (if needed)
# ==============================================================================

if [[ "$NEEDS_ANY_REDIS" == true ]]; then
    section "Redis Setup"
    
    cat > /etc/redis/redis.conf <<'REDISEOF'
bind 127.0.0.1
port 6379
daemonize yes
pidfile /var/run/redis/redis-server.pid
logfile /var/log/redis/redis-server.log

maxmemory 2gb
maxmemory-policy allkeys-lru

save 900 1
save 300 10
save 60 10000
appendonly yes
appendfsync everysec

tcp-backlog 4096
timeout 0
tcp-keepalive 300

notify-keyspace-events "Ex"

slowlog-log-slower-than 10000
slowlog-max-len 128

client-output-buffer-limit normal 0 0 0
client-output-buffer-limit replica 256mb 64mb 60
client-output-buffer-limit pubsub 32mb 8mb 60

io-threads 4
io-threads-do-reads yes
REDISEOF

    systemctl enable redis-server
    systemctl restart redis-server
    success "Redis configured"
fi

# ==============================================================================
# 8. NGINX CONFIGURATION
# ==============================================================================

section "Nginx Setup"

rm -f /etc/nginx/sites-enabled/default
rm -f /etc/nginx/sites-available/default

cat > /etc/nginx/conf.d/performance.conf <<'NGINXEOF'
worker_processes auto;
worker_connections 65535;
worker_rlimit_nofile 100000;

http {
    sendfile on;
    tcp_nopush on;
    tcp_nodelay on;

    keepalive_timeout 15;
    keepalive_requests 10000;
    client_body_timeout 10;
    client_header_timeout 10;
    send_timeout 10;

    gzip on;
    gzip_vary on;
    gzip_comp_level 5;
    gzip_min_length 1000;
    gzip_types
        text/plain
        text/css
        text/xml
        text/javascript
        application/x-javascript
        application/xml+rss
        application/javascript
        application/json;

    client_max_body_size 100M;
    client_body_buffer_size 1M;

    proxy_connect_timeout 60s;
    proxy_send_timeout 60s;
    proxy_read_timeout 60s;

    limit_req_zone $binary_remote_addr zone=general:10m rate=50r/s;
    limit_req_zone $binary_remote_addr zone=api:10m rate=100r/s;
}
NGINXEOF

cat > /etc/nginx/conf.d/security.conf <<'NGINXEOF'
add_header X-Frame-Options "SAMEORIGIN" always;
add_header X-Content-Type-Options "nosniff" always;
add_header X-XSS-Protection "1; mode=block" always;
add_header Referrer-Policy "no-referrer-when-downgrade" always;
add_header Permissions-Policy "camera=(), microphone=(), geolocation=()" always;

server_tokens off;

ssl_protocols TLSv1.2 TLSv1.3;
ssl_ciphers HIGH:!aNULL:!MD5;
ssl_prefer_server_ciphers on;
ssl_session_cache shared:SSL:10m;
ssl_session_timeout 10m;
NGINXEOF

systemctl enable nginx
systemctl reload nginx
success "Nginx configured globally"

# ==============================================================================
# 9. CREATE APPLICATION USERS & DIRECTORIES
# ==============================================================================

section "Application Directories & Users"

APP_BASE="/var/www/applications"
mkdir -p $APP_BASE
chmod 755 $APP_BASE

for ((i=0; i<NUM_SITES; i++)); do
    SITE_NAME="${SITES[$i]}"
    SITE_USER="app-${SITE_NAME}"
    
    if ! id "$SITE_USER" &>/dev/null; then
        useradd -r -s /bin/bash -d /var/www/applications/$SITE_NAME -m $SITE_USER
        success "Created user: $SITE_USER"
    fi
    
    APP_DIR="$APP_BASE/$SITE_NAME"
    mkdir -p $APP_DIR
    chown -R $SITE_USER:www-data $APP_DIR
    chmod 2775 $APP_DIR
    
    mkdir -p $APP_DIR/{storage,bootstrap,public,logs}
    chown -R $SITE_USER:www-data $APP_DIR/storage $APP_DIR/bootstrap
    chmod 2775 $APP_DIR/storage $APP_DIR/bootstrap
    chmod 755 $APP_DIR/public
    
    success "Created app directory: $APP_DIR"
done

# ==============================================================================
# 10. CREATE PER-APP PHP-FPM POOLS
# ==============================================================================

section "PHP-FPM Per-App Pools"

for ((i=0; i<NUM_SITES; i++)); do
    SITE_NAME="${SITES[$i]}"
    SITE_USER="app-${SITE_NAME}"
    POOL_FILE="/etc/php/8.2/fpm/pool.d/${SITE_NAME}.conf"
    
    cat > $POOL_FILE <<POOLEOF
[${SITE_NAME}]
user = ${SITE_USER}
group = www-data

listen = /run/php/php8.2-fpm-${SITE_NAME}.sock
listen.owner = www-data
listen.group = www-data
listen.mode = 0660

pm = dynamic
pm.max_children = 50
pm.start_servers = 10
pm.min_spare_servers = 5
pm.max_spare_servers = 20
pm.max_requests = 500

php_flag[log_errors] = on
php_value[error_log] = /var/log/php8.2-fpm-${SITE_NAME}.log
php_value[max_execution_time] = 60
php_value[upload_max_filesize] = 100M
php_value[post_max_size] = 100M
php_value[memory_limit] = 512M

catch_workers_output = yes
POOLEOF

    success "Created pool: ${SITE_NAME}"
done

systemctl restart php8.2-fpm

# ==============================================================================
# 11. CREATE PER-APP NGINX VHOSTS
# ==============================================================================

section "Nginx Virtual Host Configs"

for ((i=0; i<NUM_SITES; i++)); do
    SITE_NAME="${SITES[$i]}"
    SITE_DOMAIN="${SITE_DOMAINS[$i]}"
    NEEDS_REDIS="${SITE_NEEDS_REDIS[$i]}"
    DOC_ROOT="/var/www/applications/${SITE_NAME}/public"
    FPM_SOCK="/run/php/php8.2-fpm-${SITE_NAME}.sock"
    
    cat > /etc/nginx/sites-available/${SITE_NAME}.conf <<VHOSTEOF
server {
    listen 80;
    listen [::]:80;
    server_name ${SITE_DOMAIN};
    root ${DOC_ROOT};
    index index.php;

    return 301 https://\$server_name\$request_uri;
}

server {
    listen 443 ssl http2;
    listen [::]:443 ssl http2;
    server_name ${SITE_DOMAIN};
    root ${DOC_ROOT};
    index index.php;

    ssl_certificate /etc/letsencrypt/live/${SITE_DOMAIN}/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/${SITE_DOMAIN}/privkey.pem;
    add_header Strict-Transport-Security "max-age=31536000; includeSubDomains" always;

    access_log /var/log/nginx/${SITE_NAME}-access.log combined;
    error_log /var/log/nginx/${SITE_NAME}-error.log warn;

    location /api/ {
        limit_req zone=api burst=100 nodelay;
        try_files \$uri \$uri/ /index.php?\$query_string;
    }

    location / {
        limit_req zone=general burst=50 nodelay;
        try_files \$uri \$uri/ /index.php?\$query_string;
    }

    location ~* \.(jpg|jpeg|png|gif|ico|css|js|svg|woff|woff2|ttf|eot)$ {
        expires 1y;
        add_header Cache-Control "public, immutable";
        access_log off;
    }

    location ~ /\. {
        deny all;
        access_log off;
        log_not_found off;
    }

    location ~ /\.env {
        deny all;
    }

    location ~ \.php$ {
        try_files \$uri =404;
        fastcgi_pass unix:${FPM_SOCK};
        fastcgi_index index.php;
        fastcgi_param SCRIPT_FILENAME \$document_root\$fastcgi_script_name;
        include fastcgi_params;
        
        fastcgi_buffering on;
        fastcgi_buffers 8 16k;
        fastcgi_buffer_size 32k;
        fastcgi_busy_buffers_size 64k;
        fastcgi_temp_file_write_size 64k;

        fastcgi_connect_timeout 60s;
        fastcgi_send_timeout 300s;
        fastcgi_read_timeout 300s;
    }

    location ~ /storage/|/bootstrap/ {
        deny all;
    }
}
VHOSTEOF

    ln -sf /etc/nginx/sites-available/${SITE_NAME}.conf /etc/nginx/sites-enabled/${SITE_NAME}.conf
    success "Created vhost: ${SITE_NAME}.conf"
done

nginx -t && systemctl reload nginx
success "All vhosts configured"

# ==============================================================================
# 12. SSL CERTIFICATES WITH CERTBOT
# ==============================================================================

section "SSL Certificate Setup"

DOMAIN_LIST=""
for ((i=0; i<NUM_SITES; i++)); do
    DOMAIN_LIST="$DOMAIN_LIST -d ${SITE_DOMAINS[$i]}"
done

if [ ! -z "$DOMAIN_LIST" ]; then
    echo "Requesting SSL certificates for all domains..."
    certbot certonly \
        --nginx \
        --non-interactive \
        --agree-tos \
        --email "$ADMIN_EMAIL" \
        $DOMAIN_LIST 2>&1 | grep -E "Successfully|ERROR|FAILED" || true
    
    success "SSL certificates requested"
fi

systemctl enable certbot.timer
systemctl start certbot.timer
success "SSL auto-renewal enabled"

# ==============================================================================
# 13. CREATE DATABASE USERS (only for sites that need them)
# ==============================================================================

section "Database User Setup"

for ((i=0; i<NUM_SITES; i++)); do
    if [[ "${SITE_NEEDS_DB[$i]}" == "yes" ]]; then
        SITE_NAME="${SITES[$i]}"
        DB_NAME="${SITE_NAME//-/_}"  # Replace hyphens with underscores
        DB_USER="user_${DB_NAME}"
        DB_PASS=$(openssl rand -base64 32)
        
        mysql <<DBEOF
CREATE DATABASE IF NOT EXISTS ${DB_NAME} CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER IF NOT EXISTS '${DB_USER}'@'localhost' IDENTIFIED BY '${DB_PASS}';
GRANT ALL PRIVILEGES ON ${DB_NAME}.* TO '${DB_USER}'@'localhost';
FLUSH PRIVILEGES;
DBEOF

        CRED_FILE="/var/www/applications/${SITE_NAME}/.db-credentials"
        cat > $CRED_FILE <<CREDEOF
DB_HOST=127.0.0.1
DB_PORT=3306
DB_DATABASE=${DB_NAME}
DB_USERNAME=${DB_USER}
DB_PASSWORD=${DB_PASS}
CREDEOF

        chmod 600 $CRED_FILE
        chown app-${SITE_NAME}:www-data $CRED_FILE
        
        success "Database created: ${DB_NAME}"
    else
        info "Skipping database for: ${SITES[$i]} (not needed)"
    fi
done

# ==============================================================================
# 14. SUPERVISOR - QUEUE WORKERS & CRONS (only for sites that need them)
# ==============================================================================

if [[ "$NEEDS_ANY_QUEUE" == true ]]; then
    section "Supervisor Queue Workers Setup"
    
    for ((i=0; i<NUM_SITES; i++)); do
        if [[ "${SITE_NEEDS_QUEUE[$i]}" == "yes" ]]; then
            SITE_NAME="${SITES[$i]}"
            SITE_USER="app-${SITE_NAME}"
            APP_DIR="/var/www/applications/${SITE_NAME}"
            LOG_DIR="/var/log/supervisor"
            
            mkdir -p $LOG_DIR
            
            cat > /etc/supervisor/conf.d/${SITE_NAME}-worker.conf <<SUPERVISOREOF
[program:laravel-${SITE_NAME}-queue]
process_name=%(program_name)s_%(process_num)02d
command=/usr/bin/php ${APP_DIR}/artisan queue:work redis --sleep=3 --tries=3 --timeout=90
autostart=true
autorestart=true
user=${SITE_USER}
redirect_stderr=true
stdout_logfile=${LOG_DIR}/${SITE_NAME}-queue.log
stopasgroup=true
stopwaitsecs=60
numprocs=4

[program:laravel-${SITE_NAME}-scheduler]
process_name=%(program_name)s
command=/bin/bash -c 'while [ true ]; do /usr/bin/php ${APP_DIR}/artisan schedule:run >> ${LOG_DIR}/${SITE_NAME}-scheduler.log 2>&1; sleep 60; done'
autostart=true
autorestart=true
user=${SITE_USER}
redirect_stderr=true
stdout_logfile=${LOG_DIR}/${SITE_NAME}-scheduler.log
stopwaitsecs=10
SUPERVISOREOF

            success "Supervisor config: ${SITE_NAME}"
        else
            info "Skipping queue workers for: ${SITES[$i]} (not needed)"
        fi
    done
    
    systemctl enable supervisor
    systemctl restart supervisor
    success "Supervisor configured"
fi

# ==============================================================================
# 15. LOG ROTATION
# ==============================================================================

section "Log Rotation"

cat > /etc/logrotate.d/laravel <<'LOGROTEOF'
/var/www/applications/*/storage/logs/*.log {
    daily
    rotate 14
    compress
    delaycompress
    notifempty
    create 0640 www-data www-data
    sharedscripts
    postrotate
        systemctl reload php8.2-fpm > /dev/null 2>&1 || true
    endscript
}

/var/log/nginx/*-*.log {
    daily
    rotate 14
    compress
    delaycompress
    notifempty
    sharedscripts
    postrotate
        systemctl reload nginx > /dev/null 2>&1 || true
    endscript
}

/var/log/mysql/slow.log {
    daily
    rotate 14
    compress
    delaycompress
    notifempty
    create 640 mysql mysql
    sharedscripts
    postrotate
        systemctl reload mysql > /dev/null 2>&1 || true
    endscript
}
LOGROTEOF

success "Log rotation configured"

# ==============================================================================
# 16. FIREWALL CONFIGURATION
# ==============================================================================

section "Firewall Setup"

ufw default deny incoming
ufw default allow outgoing
ufw allow OpenSSH
ufw allow 80/tcp
ufw allow 443/tcp
ufw --force enable

if [ ! -z "$ADMIN_IPS" ]; then
    IFS=',' read -ra IPS <<< "$ADMIN_IPS"
    for ip in "${IPS[@]}"; do
        ip=$(echo $ip | xargs)
        ufw allow from $ip to any port 22
        success "SSH access allowed from: $ip"
    done
fi

success "Firewall configured"

# ==============================================================================
# 17. FAIL2BAN CONFIGURATION
# ==============================================================================

section "Fail2Ban Protection"

cat > /etc/fail2ban/jail.local <<'FAIL2BANEOF'
[DEFAULT]
bantime = 3600
findtime = 600
maxretry = 5

[sshd]
enabled = true
port = ssh
filter = sshd
logpath = /var/log/auth.log
maxretry = 3

[nginx-http-auth]
enabled = true
port = http,https
filter = nginx-http-auth
logpath = /var/log/nginx/error.log

[nginx-noscript]
enabled = true
port = http,https
filter = nginx-noscript
logpath = /var/log/nginx/access.log
maxretry = 6

[nginx-limit-req]
enabled = true
port = http,https
filter = nginx-limit-req
logpath = /var/log/nginx/error.log
maxretry = 5
FAIL2BANEOF

systemctl enable fail2ban
systemctl restart fail2ban
success "Fail2Ban configured"

# ==============================================================================
# 18. INSTALL COMPOSER
# ==============================================================================

section "Composer Installation"

curl -sS https://getcomposer.org/installer | php -- --install-dir=/usr/local/bin --filename=composer
chmod +x /usr/local/bin/composer
success "Composer installed"

# ==============================================================================
# 19. CREATE APP SETUP HELPER SCRIPT
# ==============================================================================

section "Creating App Setup Helper Script"

cat > /usr/local/bin/laravel-app-setup <<'APPSETUPEOF'
#!/bin/bash
set -e

if [ $# -ne 2 ]; then
    echo "Usage: laravel-app-setup <app-name> <git-repo-url>"
    echo "Example: laravel-app-setup api https://github.com/user/laravel-api.git"
    exit 1
fi

APP_NAME=$1
GIT_REPO=$2
APP_USER="app-${APP_NAME}"
APP_DIR="/var/www/applications/${APP_NAME}"

echo "📦 Setting up Laravel app: ${APP_NAME}"

if ! id "$APP_USER" &>/dev/null; then
    echo "✗ User ${APP_USER} does not exist. Create the app first."
    exit 1
fi

if [ ! -d "${APP_DIR}/.git" ]; then
    echo "📥 Cloning repository..."
    sudo -u ${APP_USER} git clone ${GIT_REPO} ${APP_DIR}-temp
    sudo -u ${APP_USER} mv ${APP_DIR}-temp/* ${APP_DIR}/
    sudo -u ${APP_USER} rm -rf ${APP_DIR}-temp
fi

echo "📚 Installing Composer dependencies..."
cd ${APP_DIR}
sudo -u ${APP_USER} composer install --no-interaction --prefer-dist --optimize-autoloader

if [ ! -f "${APP_DIR}/.env" ]; then
    echo "⚙️  Generating .env file..."
    sudo -u ${APP_USER} cp ${APP_DIR}/.env.example ${APP_DIR}/.env
    
    if [ -f "${APP_DIR}/.db-credentials" ]; then
        source ${APP_DIR}/.db-credentials
        sed -i "s/DB_HOST=.*/DB_HOST=${DB_HOST}/" ${APP_DIR}/.env
        sed -i "s/DB_PORT=.*/DB_PORT=${DB_PORT}/" ${APP_DIR}/.env
        sed -i "s/DB_DATABASE=.*/DB_DATABASE=${DB_DATABASE}/" ${APP_DIR}/.env
        sed -i "s/DB_USERNAME=.*/DB_USERNAME=${DB_USERNAME}/" ${APP_DIR}/.env
        sed -i "s/DB_PASSWORD=.*/DB_PASSWORD=${DB_PASSWORD}/" ${APP_DIR}/.env
    fi
    
    sed -i 's/REDIS_HOST=.*/REDIS_HOST=127.0.0.1/' ${APP_DIR}/.env
    sed -i 's/REDIS_PORT=.*/REDIS_PORT=6379/' ${APP_DIR}/.env
    sed -i 's/CACHE_DRIVER=.*/CACHE_DRIVER=redis/' ${APP_DIR}/.env
    sed -i 's/SESSION_DRIVER=.*/SESSION_DRIVER=redis/' ${APP_DIR}/.env
    sed -i 's/QUEUE_CONNECTION=.*/QUEUE_CONNECTION=redis/' ${APP_DIR}/.env
fi

if ! grep -q "APP_KEY=base64:" ${APP_DIR}/.env; then
    echo "🔐 Generating application key..."
    sudo -u ${APP_USER} php ${APP_DIR}/artisan key:generate
fi

echo "🔒 Setting file permissions..."
chown -R ${APP_USER}:www-data ${APP_DIR}
find ${APP_DIR}/storage -type d -exec chmod 2775 {} \;
find ${APP_DIR}/bootstrap/cache -type d -exec chmod 2775 {} \; 2>/dev/null || true
find ${APP_DIR}/storage -type f -exec chmod 664 {} \;
find ${APP_DIR}/bootstrap/cache -type f -exec chmod 664 {} \; 2>/dev/null || true
chmod 755 ${APP_DIR}/public

if [ -f "${APP_DIR}/database/migrations" ]; then
    echo "🗄️  Running database migrations..."
    sudo -u ${APP_USER} php ${APP_DIR}/artisan migrate --force
fi

echo "⚡ Optimizing application..."
sudo -u ${APP_USER} php ${APP_DIR}/artisan config:cache
sudo -u ${APP_USER} php ${APP_DIR}/artisan route:cache
sudo -u ${APP_USER} php ${APP_DIR}/artisan view:cache 2>/dev/null || true

if [ ! -L "${APP_DIR}/public/storage" ]; then
    echo "🔗 Creating storage symlink..."
    sudo -u ${APP_USER} php ${APP_DIR}/artisan storage:link 2>/dev/null || true
fi

echo "✅ Setup complete for ${APP_NAME}!"
APPSETUPEOF

chmod +x /usr/local/bin/laravel-app-setup
success "App setup helper created"

# ==============================================================================
# 20. FINAL SUMMARY
# ==============================================================================

echo ""
echo -e "${GREEN}"
echo "=============================================="
echo "✅ PRODUCTION SERVER SETUP COMPLETE!"
echo "=============================================="
echo -e "${NC}"

echo -e "\n${BLUE}📋 CONFIGURATION SUMMARY${NC}"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "Server: $SERVER_HOST"
echo "Total Sites: $NUM_SITES"
echo ""

for ((i=0; i<NUM_SITES; i++)); do
    echo "Site: ${SITES[$i]}"
    echo "  Domain: ${SITE_DOMAINS[$i]}"
    echo "  User: app-${SITES[$i]}"
    echo "  Directory: /var/www/applications/${SITES[$i]}"
    echo "  Database: ${SITE_NEEDS_DB[$i]}"
    echo "  Queue Workers: ${SITE_NEEDS_QUEUE[$i]}"
    echo "  Redis Cache: ${SITE_NEEDS_REDIS[$i]}"
    echo ""
done

echo -e "${BLUE}🚀 NEXT STEPS${NC}"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

for ((i=0; i<NUM_SITES; i++)); do
    echo ""
    echo "Deploy ${SITES[$i]}:"
    echo "  laravel-app-setup ${SITES[$i]} https://github.com/user/repo.git"
done

echo ""
echo "Then monitor everything:"
echo "  laravel-monitor"
echo ""
