#!/bin/bash
set -e

# ==============================================================================
# LARAVEL PRODUCTION SERVER SETUP - 4 Sites, PHP 8.2, Queue Workers, Redis
# ==============================================================================

# COLORS
GREEN="\e[32m"; BLUE="\e[34m"; YELLOW="\e[33m"; RED="\e[31m"; NC="\e[0m"

function header() {
    echo -e "${BLUE}"
    echo "=============================================="
    echo " 🚀 LARAVEL PRODUCTION SERVER (8 Sites Ready)"
    echo "=============================================="
    echo -e "${NC}"
}

function section() {
    echo -e "\n${BLUE}→ $1${NC}"
}

function success() {
    echo -e "${GREEN}✓ $1${NC}"
}

function error() {
    echo -e "${RED}✗ $1${NC}"
    exit 1
}

header

# ==============================================================================
# 1. GATHER CONFIGURATION
# ==============================================================================

section "Initial Configuration"

read -p "$(echo -e ${YELLOW}MySQL Root Password: ${NC})" MYSQL_ROOT_PASS
[ -z "$MYSQL_ROOT_PASS" ] && error "MySQL password required"

read -p "$(echo -e ${YELLOW}Server Hostname (e.g., api.yourcompany.com): ${NC})" SERVER_HOST
[ -z "$SERVER_HOST" ] && error "Server hostname required"

read -p "$(echo -e ${YELLOW}Admin Email (for SSL): ${NC})" ADMIN_EMAIL
[ -z "$ADMIN_EMAIL" ] && error "Admin email required"

read -p "$(echo -e ${YELLOW}Whitelisted Admin IPs (comma-separated, or leave empty): ${NC})" ADMIN_IPS

success "Configuration gathered"

# ==============================================================================
# 2. SYSTEM UPDATES & BASE PACKAGES
# ==============================================================================

section "System Updates & Base Packages"

apt-get update && apt-get upgrade -y
apt-get install -y \
    software-properties-common curl unzip git wget \
    build-essential libssl-dev libcurl4-openssl-dev \
    nginx mysql-server redis-server supervisor \
    ufw fail2ban htop iotop nethogs \
    nano vim tmux screen \
    certbot python3-certbot-nginx \
    imagemagick ghostscript \
    cron logrotate

success "Base packages installed"

# ==============================================================================
# 3. PHP 8.2 INSTALLATION & CONFIGURATION
# ==============================================================================

section "PHP 8.2 Setup"

add-apt-repository ppa:ondrej/php -y
apt-get update

apt-get install -y \
    php8.2 php8.2-fpm php8.2-cli php8.2-mysql \
    php8.2-curl php8.2-mbstring php8.2-xml php8.2-zip \
    php8.2-bcmath php8.2-intl php8.2-gd php8.2-redis \
    php8.2-imagick php8.2-soap php8.2-json

success "PHP 8.2 installed with extensions"

# ==============================================================================
# 4. PHP-FPM GLOBAL CONFIGURATION
# ==============================================================================

section "PHP-FPM Optimization"

# PHP.ini optimization
INI="/etc/php/8.2/fpm/php.ini"
sed -i 's/memory_limit = .*/memory_limit = 512M/' $INI
sed -i 's/upload_max_filesize = .*/upload_max_filesize = 100M/' $INI
sed -i 's/post_max_size = .*/post_max_size = 100M/' $INI
sed -i 's/expose_php = On/expose_php = Off/' $INI
sed -i 's/display_errors = On/display_errors = Off/' $INI
sed -i 's/;cgi.fix_pathinfo=1/cgi.fix_pathinfo=0/' $INI

# PHP-FPM pool optimization
POOL_CONF="/etc/php/8.2/fpm/conf.d/z-pool-tuning.conf"
cat > $POOL_CONF <<'PHPEOF'
; Global FPM tuning
[www]
user = www-data
group = www-data

; Process manager settings
pm = dynamic
pm.max_children = 100
pm.start_servers = 20
pm.min_spare_servers = 10
pm.max_spare_servers = 30
pm.max_requests = 1000

; Socket and connection settings
listen.backlog = 4096
listen.allowed_clients = 127.0.0.1

; PHP settings
php_flag[display_errors] = off
php_flag[log_errors] = on
php_value[error_log] = /var/log/php8.2-fpm.log

; Session and cookies
php_value[session.save_handler] = redis
php_value[session.save_path] = "tcp://127.0.0.1:6379/1"
PHPEOF

systemctl restart php8.2-fpm
success "PHP-FPM configured with dynamic pool tuning"

# ==============================================================================
# 5. MYSQL HARDENING & PERFORMANCE
# ==============================================================================

section "MySQL Security & Performance"

# MySQL secure setup
mysql <<SQLEOF
ALTER USER 'root'@'localhost' IDENTIFIED WITH mysql_native_password BY '${MYSQL_ROOT_PASS}';
DELETE FROM mysql.user WHERE User='';
DROP DATABASE IF EXISTS test;
DELETE FROM mysql.db WHERE Db='test%';
FLUSH PRIVILEGES;
SQLEOF

# MySQL performance configuration
cat > /etc/mysql/mysql.conf.d/mysqld-production.cnf <<'MYSQLEOF'
[mysqld]
bind-address = 127.0.0.1
port = 3306

# InnoDB optimization
default-storage-engine = InnoDB
innodb_buffer_pool_size = 2G
innodb_log_file_size = 512M
innodb_flush_log_at_trx_commit = 2
innodb_flush_method = O_DIRECT
innodb_file_per_table = 1

# Connection optimization
max_connections = 500
max_allowed_packet = 64M
thread_cache_size = 100
table_open_cache = 2000
table_definition_cache = 1000

# Query optimization
slow_query_log = 1
slow_query_log_file = /var/log/mysql/slow.log
long_query_time = 2
log_queries_not_using_indexes = 1

# Memory optimization
tmp_table_size = 256M
max_heap_table_size = 256M
query_cache_type = 0
query_cache_size = 0

# Replication and backup (for future use)
server-id = 1
binlog_format = ROW
log_bin = /var/log/mysql/mysql-bin.log
expire_logs_days = 10
MYSQLEOF

systemctl restart mysql
success "MySQL hardened with performance tuning"

# ==============================================================================
# 6. REDIS CONFIGURATION
# ==============================================================================

section "Redis Setup"

cat > /etc/redis/redis.conf <<'REDISEOF'
bind 127.0.0.1
port 6379
daemonize yes
pidfile /var/run/redis/redis-server.pid
logfile /var/log/redis/redis-server.log

# Memory management
maxmemory 2gb
maxmemory-policy allkeys-lru

# Persistence
save 900 1
save 300 10
save 60 10000
appendonly yes
appendfsync everysec

# Performance
tcp-backlog 4096
timeout 0
tcp-keepalive 300

# Keyspace
notify-keyspace-events "Ex"

# Slow log
slowlog-log-slower-than 10000
slowlog-max-len 128

# Client output buffer limits
client-output-buffer-limit normal 0 0 0
client-output-buffer-limit replica 256mb 64mb 60
client-output-buffer-limit pubsub 32mb 8mb 60

# Threads
io-threads 4
io-threads-do-reads yes
REDISEOF

systemctl enable redis-server
systemctl restart redis-server
success "Redis configured for caching & sessions"

# ==============================================================================
# 7. NGINX CONFIGURATION - BASE
# ==============================================================================

section "Nginx Setup"

# Remove default config
rm -f /etc/nginx/sites-enabled/default
rm -f /etc/nginx/sites-available/default

# Global performance config
cat > /etc/nginx/conf.d/performance.conf <<'NGINXEOF'
# Global performance settings
worker_processes auto;
worker_connections 65535;
worker_rlimit_nofile 100000;

http {
    sendfile on;
    tcp_nopush on;
    tcp_nodelay on;

    # Timeouts
    keepalive_timeout 15;
    keepalive_requests 10000;
    client_body_timeout 10;
    client_header_timeout 10;
    send_timeout 10;

    # Compression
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

    # Client sizes
    client_max_body_size 100M;
    client_body_buffer_size 1M;

    # Upstream timeouts
    proxy_connect_timeout 60s;
    proxy_send_timeout 60s;
    proxy_read_timeout 60s;

    # Rate limiting
    limit_req_zone $binary_remote_addr zone=general:10m rate=50r/s;
    limit_req_zone $binary_remote_addr zone=api:10m rate=100r/s;
}
NGINXEOF

# Security headers config
cat > /etc/nginx/conf.d/security.conf <<'NGINXEOF'
# Security headers
add_header X-Frame-Options "SAMEORIGIN" always;
add_header X-Content-Type-Options "nosniff" always;
add_header X-XSS-Protection "1; mode=block" always;
add_header Referrer-Policy "no-referrer-when-downgrade" always;
add_header Permissions-Policy "camera=(), microphone=(), geolocation=()" always;

# Hide Nginx version
server_tokens off;

# SSL defaults (per-vhost can override)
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
# 8. CREATE LARAVEL APPLICATION USERS & DIRECTORIES
# ==============================================================================

section "Application Directories & Users"

# Create base directory for all apps
APP_BASE="/var/www/applications"
mkdir -p $APP_BASE
chmod 755 $APP_BASE

# Function to setup per-app structure
setup_app_user() {
    local app_name=$1
    local app_user="app-${app_name}"
    
    # Create system user
    if ! id "$app_user" &>/dev/null; then
        useradd -r -s /bin/bash -d /var/www/applications/$app_name -m $app_user
        success "Created user: $app_user"
    fi
    
    # Create app directory
    APP_DIR="$APP_BASE/$app_name"
    mkdir -p $APP_DIR
    chown -R $app_user:www-data $APP_DIR
    chmod 2775 $APP_DIR
    
    # Create Laravel structure directories (placeholder)
    mkdir -p $APP_DIR/{storage,bootstrap,public,logs}
    chown -R $app_user:www-data $APP_DIR/storage $APP_DIR/bootstrap
    chmod 2775 $APP_DIR/storage $APP_DIR/bootstrap
    chmod 755 $APP_DIR/public
    
    success "Created app directory structure: $APP_DIR"
}

# Setup 4 apps
setup_app_user "site1"
setup_app_user "site2"
setup_app_user "site3"
setup_app_user "site4"

# ==============================================================================
# 9. CREATE PER-APP PHP-FPM POOLS
# ==============================================================================

section "PHP-FPM Per-App Pools"

create_app_pool() {
    local app_name=$1
    local app_user="app-${app_name}"
    local pool_file="/etc/php/8.2/fpm/pool.d/${app_name}.conf"
    
    cat > $pool_file <<POOLEOF
[${app_name}]
user = ${app_user}
group = www-data

listen = /run/php/php8.2-fpm-${app_name}.sock
listen.owner = www-data
listen.group = www-data
listen.mode = 0660

pm = dynamic
pm.max_children = 50
pm.start_servers = 10
pm.min_spare_servers = 5
pm.max_spare_servers = 20
pm.max_requests = 500

; Error logging
php_flag[log_errors] = on
php_value[error_log] = /var/log/php8.2-fpm-${app_name}.log

; Session and cache
php_value[session.save_handler] = redis
php_value[session.save_path] = "tcp://127.0.0.1:6379/1"

; Per-app max execution time
php_value[max_execution_time] = 60

; Upload limits for this app
php_value[upload_max_filesize] = 100M
php_value[post_max_size] = 100M

; Memory per app
php_value[memory_limit] = 512M

catch_workers_output = yes
POOLEOF

    success "Created pool: ${app_name}"
}

create_app_pool "site1"
create_app_pool "site2"
create_app_pool "site3"
create_app_pool "site4"

systemctl restart php8.2-fpm
success "All per-app pools created and restarted"

# ==============================================================================
# 10. CREATE PER-APP NGINX VHOST CONFIGS
# ==============================================================================

section "Nginx Virtual Host Configs"

create_vhost() {
    local app_name=$1
    local domain=$2
    local doc_root="/var/www/applications/${app_name}/public"
    local fpm_sock="/run/php/php8.2-fpm-${app_name}.sock"
    
    cat > /etc/nginx/sites-available/${app_name}.conf <<VHOSTEOF
server {
    listen 80;
    listen [::]:80;
    server_name ${domain};
    root ${doc_root};
    index index.php;

    # Redirect to HTTPS
    return 301 https://\$server_name\$request_uri;
}

server {
    listen 443 ssl http2;
    listen [::]:443 ssl http2;
    server_name ${domain};
    root ${doc_root};
    index index.php;

    # SSL Certificates (generated by certbot)
    ssl_certificate /etc/letsencrypt/live/${domain}/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/${domain}/privkey.pem;
    
    # Additional SSL config from /etc/nginx/conf.d/security.conf applied globally
    add_header Strict-Transport-Security "max-age=31536000; includeSubDomains" always;

    # Logging
    access_log /var/log/nginx/${app_name}-access.log combined;
    error_log /var/log/nginx/${app_name}-error.log warn;

    # Rate limiting for API routes
    location /api/ {
        limit_req zone=api burst=100 nodelay;
        try_files \$uri \$uri/ /index.php?\$query_string;
    }

    # General rate limiting for other routes
    location / {
        limit_req zone=general burst=50 nodelay;
        try_files \$uri \$uri/ /index.php?\$query_string;
    }

    # Static assets - cache aggressively
    location ~* \.(jpg|jpeg|png|gif|ico|css|js|svg|woff|woff2|ttf|eot)$ {
        expires 1y;
        add_header Cache-Control "public, immutable";
        access_log off;
    }

    # Deny access to sensitive files
    location ~ /\. {
        deny all;
        access_log off;
        log_not_found off;
    }

    location ~ /\.env {
        deny all;
    }

    # PHP-FPM handler
    location ~ \.php$ {
        try_files \$uri =404;
        fastcgi_pass unix:${fpm_sock};
        fastcgi_index index.php;
        fastcgi_param SCRIPT_FILENAME \$document_root\$fastcgi_script_name;
        include fastcgi_params;
        
        # Performance improvements
        fastcgi_buffering on;
        fastcgi_buffers 8 16k;
        fastcgi_buffer_size 32k;
        fastcgi_busy_buffers_size 64k;
        fastcgi_temp_file_write_size 64k;

        # Connection limits
        fastcgi_connect_timeout 60s;
        fastcgi_send_timeout 300s;
        fastcgi_read_timeout 300s;
    }

    # Deny access to Laravel sensitive paths
    location ~ /storage/|/bootstrap/ {
        deny all;
    }
}
VHOSTEOF

    ln -sf /etc/nginx/sites-available/${app_name}.conf /etc/nginx/sites-enabled/${app_name}.conf
    success "Created vhost config: ${app_name}.conf"
}

# Example domains - USER TO CUSTOMIZE
echo -e "\n${YELLOW}Enter domains for 4 sites (format: site1.com site2.com site3.com site4.com)${NC}"
read SITE1_DOMAIN SITE2_DOMAIN SITE3_DOMAIN SITE4_DOMAIN

[ -z "$SITE1_DOMAIN" ] && SITE1_DOMAIN="api-site1.example.com"
[ -z "$SITE2_DOMAIN" ] && SITE2_DOMAIN="api-site2.example.com"
[ -z "$SITE3_DOMAIN" ] && SITE3_DOMAIN="api-site3.example.com"
[ -z "$SITE4_DOMAIN" ] && SITE4_DOMAIN="api-site4.example.com"

create_vhost "site1" "$SITE1_DOMAIN"
create_vhost "site2" "$SITE2_DOMAIN"
create_vhost "site3" "$SITE3_DOMAIN"
create_vhost "site4" "$SITE4_DOMAIN"

nginx -t && systemctl reload nginx
success "All vhosts configured and Nginx reloaded"

# ==============================================================================
# 11. SSL CERTIFICATES WITH CERTBOT
# ==============================================================================

section "SSL Certificate Setup"

# Email validation
if [ ! -z "$SITE1_DOMAIN" ]; then
    echo "Certbot will now request SSL certificates..."
    echo "Ensure your domains are pointing to this server's IP"
    sleep 3
    
    certbot certonly \
        --nginx \
        --non-interactive \
        --agree-tos \
        --email "$ADMIN_EMAIL" \
        -d "$SITE1_DOMAIN" \
        -d "$SITE2_DOMAIN" \
        -d "$SITE3_DOMAIN" \
        -d "$SITE4_DOMAIN" 2>&1 | grep -E "Successfully|ERROR|FAILED" || true
    
    success "SSL certificates requested (may fail if domains not configured)"
fi

# Enable auto-renewal
systemctl enable certbot.timer
systemctl start certbot.timer
success "SSL auto-renewal enabled"

# ==============================================================================
# 12. CREATE DATABASE USERS (One per app)
# ==============================================================================

section "Database User Setup"

create_db_user() {
    local site_name=$1
    local db_name="laravel_${site_name}"
    local db_user="user_${site_name}"
    local db_pass=$(openssl rand -base64 32)
    
    # Create database and user
    mysql <<DBEOF
CREATE DATABASE IF NOT EXISTS ${db_name} CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER IF NOT EXISTS '${db_user}'@'localhost' IDENTIFIED BY '${db_pass}';
GRANT ALL PRIVILEGES ON ${db_name}.* TO '${db_user}'@'localhost';
FLUSH PRIVILEGES;
DBEOF

    # Save credentials securely
    CRED_FILE="/var/www/applications/${site_name}/.db-credentials"
    cat > $CRED_FILE <<CREDEOF
DB_HOST=127.0.0.1
DB_PORT=3306
DB_DATABASE=${db_name}
DB_USERNAME=${db_user}
DB_PASSWORD=${db_pass}
CREDEOF

    chmod 600 $CRED_FILE
    chown app-${site_name}:www-data $CRED_FILE
    
    success "Database created: ${db_name}, User: ${db_user}"
}

create_db_user "site1"
create_db_user "site2"
create_db_user "site3"
create_db_user "site4"

# ==============================================================================
# 13. SUPERVISOR - QUEUE WORKERS & CRONS
# ==============================================================================

section "Supervisor Queue Workers Setup"

create_supervisor_config() {
    local app_name=$1
    local app_user="app-${app_name}"
    local app_dir="/var/www/applications/${app_name}"
    local log_dir="/var/log/supervisor"
    
    mkdir -p $log_dir
    
    cat > /etc/supervisor/conf.d/${app_name}-worker.conf <<SUPERVISOREOF
[program:laravel-${app_name}-queue]
process_name=%(program_name)s_%(process_num)02d
command=/usr/bin/php ${app_dir}/artisan queue:work redis --sleep=3 --tries=3 --timeout=90
autostart=true
autorestart=true
user=${app_user}
redirect_stderr=true
stdout_logfile=${log_dir}/${app_name}-queue.log
stopasgroup=true
stopwaitsecs=60
numprocs=4

[program:laravel-${app_name}-scheduler]
process_name=%(program_name)s
command=/bin/bash -c 'while [ true ]; do /usr/bin/php ${app_dir}/artisan schedule:run >> ${log_dir}/${app_name}-scheduler.log 2>&1; sleep 60; done'
autostart=true
autorestart=true
user=${app_user}
redirect_stderr=true
stdout_logfile=${log_dir}/${app_name}-scheduler.log
stopwaitsecs=10
SUPERVISOREOF

    success "Supervisor config created: ${app_name}"
}

create_supervisor_config "site1"
create_supervisor_config "site2"
create_supervisor_config "site3"
create_supervisor_config "site4"

systemctl enable supervisor
systemctl restart supervisor
success "Supervisor configured for queue workers"

# ==============================================================================
# 14. LOG ROTATION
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

/var/log/nginx/site*-*.log {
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
# 15. FIREWALL CONFIGURATION
# ==============================================================================

section "Firewall Setup"

ufw default deny incoming
ufw default allow outgoing
ufw allow OpenSSH
ufw allow 80/tcp
ufw allow 443/tcp
ufw --force enable

# Optional: Admin IP whitelist for SSH
if [ ! -z "$ADMIN_IPS" ]; then
    IFS=',' read -ra IPS <<< "$ADMIN_IPS"
    for ip in "${IPS[@]}"; do
        ip=$(echo $ip | xargs) # trim whitespace
        ufw allow from $ip to any port 22
        success "SSH access allowed from: $ip"
    done
fi

success "Firewall configured"

# ==============================================================================
# 16. FAIL2BAN CONFIGURATION
# ==============================================================================

section "Fail2Ban Protection"

cat > /etc/fail2ban/jail.local <<'FAIL2BANEOF'
[DEFAULT]
bantime = 3600
findtime = 600
maxretry = 5
destemail = info@example.com
sendername = Fail2Ban
action = %(action_mwl)s

[sshd]
enabled = true
port = ssh
filter = sshd
logpath = /var/log/auth.log
maxretry = 3

[sshd-ddos]
enabled = true
port = ssh
filter = sshd-ddos
logpath = /var/log/auth.log
maxretry = 10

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

[nginx-badbots]
enabled = true
port = http,https
filter = nginx-badbots
logpath = /var/log/nginx/access.log
maxretry = 2

[nginx-noproxy]
enabled = true
port = http,https
filter = nginx-noproxy
logpath = /var/log/nginx/access.log
maxretry = 2

[nginx-limit-req]
enabled = true
port = http,https
filter = nginx-limit-req
logpath = /var/log/nginx/error.log
maxretry = 5
FAIL2BANEOF

systemctl enable fail2ban
systemctl restart fail2ban
success "Fail2Ban configured with multiple jails"

# ==============================================================================
# 17. INSTALL COMPOSER
# ==============================================================================

section "Composer Installation"

curl -sS https://getcomposer.org/installer | php -- --install-dir=/usr/local/bin --filename=composer

if [ -f /usr/local/bin/composer ]; then
    chmod +x /usr/local/bin/composer
    success "Composer installed globally"
else
    error "Failed to install Composer"
fi

# ==============================================================================
# 18. CREATE APP SETUP HELPER SCRIPT
# ==============================================================================

section "Creating App Setup Helper Script"

cat > /usr/local/bin/laravel-app-setup <<'APPSETUPEOF'
#!/bin/bash
set -e

if [ $# -ne 2 ]; then
    echo "Usage: laravel-app-setup <app-name> <git-repo-url>"
    echo "Example: laravel-app-setup site1 https://github.com/user/laravel-site1.git"
    exit 1
fi

APP_NAME=$1
GIT_REPO=$2
APP_USER="app-${APP_NAME}"
APP_DIR="/var/www/applications/${APP_NAME}"

echo "📦 Setting up Laravel app: ${APP_NAME}"

# Check if user exists
if ! id "$APP_USER" &>/dev/null; then
    echo "✗ User ${APP_USER} does not exist. Run main setup script first."
    exit 1
fi

# Clone repository
if [ ! -d "${APP_DIR}/.git" ]; then
    echo "📥 Cloning repository..."
    sudo -u ${APP_USER} git clone ${GIT_REPO} ${APP_DIR}-temp
    sudo -u ${APP_USER} mv ${APP_DIR}-temp/* ${APP_DIR}/
    sudo -u ${APP_USER} rm -rf ${APP_DIR}-temp
fi

# Install dependencies
echo "📚 Installing Composer dependencies..."
cd ${APP_DIR}
sudo -u ${APP_USER} composer install --no-interaction --prefer-dist --optimize-autoloader

# Copy environment file
if [ ! -f "${APP_DIR}/.env" ]; then
    echo "⚙️  Generating .env file..."
    sudo -u ${APP_USER} cp ${APP_DIR}/.env.example ${APP_DIR}/.env
    
    # Load database credentials
    if [ -f "${APP_DIR}/.db-credentials" ]; then
        source ${APP_DIR}/.db-credentials
        sed -i "s/DB_HOST=.*/DB_HOST=${DB_HOST}/" ${APP_DIR}/.env
        sed -i "s/DB_PORT=.*/DB_PORT=${DB_PORT}/" ${APP_DIR}/.env
        sed -i "s/DB_DATABASE=.*/DB_DATABASE=${DB_DATABASE}/" ${APP_DIR}/.env
        sed -i "s/DB_USERNAME=.*/DB_USERNAME=${DB_USERNAME}/" ${APP_DIR}/.env
        sed -i "s/DB_PASSWORD=.*/DB_PASSWORD=${DB_PASSWORD}/" ${APP_DIR}/.env
    fi
    
    # Redis configuration
    sed -i 's/REDIS_HOST=.*/REDIS_HOST=127.0.0.1/' ${APP_DIR}/.env
    sed -i 's/REDIS_PORT=.*/REDIS_PORT=6379/' ${APP_DIR}/.env
    sed -i 's/CACHE_DRIVER=.*/CACHE_DRIVER=redis/' ${APP_DIR}/.env
    sed -i 's/SESSION_DRIVER=.*/SESSION_DRIVER=redis/' ${APP_DIR}/.env
    sed -i 's/QUEUE_CONNECTION=.*/QUEUE_CONNECTION=redis/' ${APP_DIR}/.env
fi

# Generate app key if not exists
if ! grep -q "APP_KEY=base64:" ${APP_DIR}/.env; then
    echo "🔐 Generating application key..."
    sudo -u ${APP_USER} php ${APP_DIR}/artisan key:generate
fi

# Set file permissions
echo "🔒 Setting file permissions..."
chown -R ${APP_USER}:www-data ${APP_DIR}
find ${APP_DIR}/storage -type d -exec chmod 2775 {} \;
find ${APP_DIR}/bootstrap/cache -type d -exec chmod 2775 {} \;
find ${APP_DIR}/storage -type f -exec chmod 664 {} \;
find ${APP_DIR}/bootstrap/cache -type f -exec chmod 664 {} \;
chmod 755 ${APP_DIR}/public

# Run migrations
echo "🗄️  Running database migrations..."
sudo -u ${APP_USER} php ${APP_DIR}/artisan migrate --force

# Cache optimization
echo "⚡ Optimizing application..."
sudo -u ${APP_USER} php ${APP_DIR}/artisan config:cache
sudo -u ${APP_USER} php ${APP_DIR}/artisan route:cache
sudo -u ${APP_USER} php ${APP_DIR}/artisan view:cache

# Create storage link for public files
if [ ! -L "${APP_DIR}/public/storage" ]; then
    echo "🔗 Creating storage symlink..."
    sudo -u ${APP_USER} php ${APP_DIR}/artisan storage:link
fi

echo "✅ Setup complete for ${APP_NAME}!"
echo ""
echo "Next steps:"
echo "1. Review .env file: ${APP_DIR}/.env"
echo "2. Start queue workers: supervisorctl start laravel-${APP_NAME}-queue:"
echo "3. Monitor: supervisorctl status"
APPSETUPEOF

chmod +x /usr/local/bin/laravel-app-setup
success "App setup helper created: laravel-app-setup"

# ==============================================================================
# 19. FINAL SUMMARY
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
echo "MySQL Root: configured (password saved)"
echo "PHP: 8.2 with FPM (per-app pools)"
echo "Nginx: configured for 4 sites"
echo "Redis: running on port 6379"
echo "Supervisor: queue workers configured"
echo "SSL: ready for Certbot"
echo ""

echo -e "${BLUE}📂 APPLICATION DIRECTORIES${NC}"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "Site 1: /var/www/applications/site1 (User: app-site1)"
echo "Site 2: /var/www/applications/site2 (User: app-site2)"
echo "Site 3: /var/www/applications/site3 (User: app-site3)"
echo "Site 4: /var/www/applications/site4 (User: app-site4)"
echo ""

echo -e "${BLUE}🚀 NEXT STEPS${NC}"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "1. Deploy Laravel apps to directories:"
echo "   laravel-app-setup site1 https://github.com/user/repo.git"
echo ""
echo "2. Check status:"
echo "   systemctl status php8.2-fpm"
echo "   systemctl status nginx"
echo "   systemctl status redis-server"
echo "   supervisorctl status"
echo ""
echo "3. Monitor performance:"
echo "   htop"
echo "   iotop"
echo ""
echo "4. View logs:"
echo "   tail -f /var/log/nginx/site1-error.log"
echo "   tail -f /var/log/supervisor/site1-queue.log"
echo ""

echo -e "${YELLOW}⚠️  IMPORTANT${NC}"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "→ Update DNS records to point domains to this server"
echo "→ Database credentials saved in app directories"
echo "→ Configure SSL domains in certbot setup"
echo "→ Review Nginx configs for security headers"
echo "→ Enable firewall for production (ufw status)"
echo ""
