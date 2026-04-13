#!/bin/bash
# ==============================================================================
# LARAVEL APP MONITOR & DEPLOY HELPER
# ==============================================================================

# Colors
GREEN="\e[32m"; BLUE="\e[34m"; YELLOW="\e[33m"; RED="\e[31m"; CYAN="\e[36m"; NC="\e[0m"

function menu() {
    echo -e "\n${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${CYAN}   📊 LARAVEL PRODUCTION MONITOR & DEPLOY${NC}"
    echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo ""
    echo "1) 📊 System Status (All Services)"
    echo "2) 🔍 View Logs"
    echo "3) 🚀 Deploy Application"
    echo "4) 📈 Performance Metrics"
    echo "5) 🛑 Restart Services"
    echo "6) 🔐 Check Security"
    echo "7) 📦 Backup Database"
    echo "8) 🧹 Clear Cache & Logs"
    echo "9) 🐛 Debug App Issues"
    echo "0) Exit"
    echo ""
    read -p "Select option: " choice
}

function status_services() {
    clear
    echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${BLUE}SERVICE STATUS${NC}"
    echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    
    echo -e "\n${YELLOW}Nginx:${NC}"
    systemctl status nginx --no-pager | grep -E "Active|Loaded"
    
    echo -e "\n${YELLOW}PHP-FPM:${NC}"
    systemctl status php8.2-fpm --no-pager | grep -E "Active|Loaded"
    
    echo -e "\n${YELLOW}MySQL:${NC}"
    systemctl status mysql --no-pager | grep -E "Active|Loaded"
    
    echo -e "\n${YELLOW}Redis:${NC}"
    systemctl status redis-server --no-pager | grep -E "Active|Loaded"
    
    echo -e "\n${YELLOW}Supervisor:${NC}"
    systemctl status supervisor --no-pager | grep -E "Active|Loaded"
    
    echo -e "\n${YELLOW}Queue Workers:${NC}"
    supervisorctl status 2>/dev/null | grep "laravel-" || echo "Supervisor not running"
    
    echo -e "\n${YELLOW}Firewall:${NC}"
    ufw status | head -5
    
    read -p "Press Enter to continue..."
}

function view_logs() {
    clear
    echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${BLUE}LOG VIEWER${NC}"
    echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo ""
    echo "1) Nginx Access Logs"
    echo "2) Nginx Error Logs"
    echo "3) PHP-FPM Error Logs"
    echo "4) Laravel App Logs (site1)"
    echo "5) Queue Worker Logs"
    echo "6) MySQL Slow Query Log"
    echo "7) System Logs"
    echo "0) Back"
    echo ""
    read -p "Select log: " log_choice
    
    case $log_choice in
        1) tail -f /var/log/nginx/*-access.log ;;
        2) tail -f /var/log/nginx/*-error.log ;;
        3) tail -f /var/log/php8.2-fpm*.log ;;
        4) tail -f /var/www/applications/site1/storage/logs/*.log ;;
        5) tail -f /var/log/supervisor/*.log ;;
        6) tail -f /var/log/mysql/slow.log ;;
        7) journalctl -f ;;
    esac
}

function deploy_app() {
    clear
    echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${BLUE}APPLICATION DEPLOYMENT${NC}"
    echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo ""
    echo "Select site to deploy:"
    echo "1) site1"
    echo "2) site2"
    echo "3) site3"
    echo "4) site4"
    echo "0) Back"
    echo ""
    read -p "Choice: " site_num
    
    case $site_num in
        1) SITE="site1" ;;
        2) SITE="site2" ;;
        3) SITE="site3" ;;
        4) SITE="site4" ;;
        *) return ;;
    esac
    
    APP_DIR="/var/www/applications/${SITE}"
    APP_USER="app-${SITE}"
    
    echo ""
    echo -e "${YELLOW}Deploying ${SITE}...${NC}"
    
    # Git pull latest code
    echo "📥 Pulling latest code..."
    sudo -u ${APP_USER} git -C ${APP_DIR} pull origin main
    
    # Install dependencies
    echo "📚 Installing dependencies..."
    cd ${APP_DIR}
    sudo -u ${APP_USER} composer install --no-interaction --optimize-autoloader
    
    # Run migrations
    echo "🗄️ Running migrations..."
    sudo -u ${APP_USER} php ${APP_DIR}/artisan migrate --force
    
    # Cache optimization
    echo "⚡ Optimizing cache..."
    sudo -u ${APP_USER} php ${APP_DIR}/artisan config:cache
    sudo -u ${APP_USER} php ${APP_DIR}/artisan route:cache
    sudo -u ${APP_USER} php ${APP_DIR}/artisan view:cache
    
    # Reload PHP-FPM
    systemctl reload php8.2-fpm
    
    echo -e "${GREEN}✅ Deployment complete!${NC}"
    read -p "Press Enter to continue..."
}

function performance_metrics() {
    clear
    echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${BLUE}PERFORMANCE METRICS${NC}"
    echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    
    echo -e "\n${YELLOW}CPU & Memory:${NC}"
    free -h
    echo ""
    top -bn1 | head -20
    
    echo -e "\n${YELLOW}Disk Usage:${NC}"
    df -h /var/www/applications /var/log /var/lib/mysql
    
    echo -e "\n${YELLOW}Network Connections:${NC}"
    netstat -tln | grep -E "LISTEN|Proto"
    
    echo -e "\n${YELLOW}MySQL Connections:${NC}"
    mysql -u root -p$(grep 'password' /root/.mysql_secret 2>/dev/null || echo '') -e "SHOW PROCESSLIST;" 2>/dev/null | head -10
    
    echo -e "\n${YELLOW}Redis Memory:${NC}"
    redis-cli info memory 2>/dev/null | grep -E "used_memory|max_memory"
    
    read -p "Press Enter to continue..."
}

function restart_services() {
    clear
    echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${BLUE}RESTART SERVICES${NC}"
    echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo ""
    echo "1) Restart Nginx"
    echo "2) Restart PHP-FPM"
    echo "3) Restart MySQL"
    echo "4) Restart Redis"
    echo "5) Restart Supervisor (Queue Workers)"
    echo "6) Restart All Services"
    echo "0) Back"
    echo ""
    read -p "Choice: " restart_choice
    
    case $restart_choice in
        1) 
            echo "Restarting Nginx..."
            systemctl restart nginx && echo -e "${GREEN}✓ Nginx restarted${NC}"
            ;;
        2) 
            echo "Restarting PHP-FPM..."
            systemctl restart php8.2-fpm && echo -e "${GREEN}✓ PHP-FPM restarted${NC}"
            ;;
        3) 
            echo "Restarting MySQL..."
            systemctl restart mysql && echo -e "${GREEN}✓ MySQL restarted${NC}"
            ;;
        4) 
            echo "Restarting Redis..."
            systemctl restart redis-server && echo -e "${GREEN}✓ Redis restarted${NC}"
            ;;
        5) 
            echo "Restarting Supervisor..."
            systemctl restart supervisor && echo -e "${GREEN}✓ Supervisor restarted${NC}"
            ;;
        6) 
            echo "Restarting all services..."
            systemctl restart nginx php8.2-fpm mysql redis-server supervisor
            echo -e "${GREEN}✓ All services restarted${NC}"
            ;;
    esac
    
    sleep 2
}

function security_check() {
    clear
    echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${BLUE}SECURITY CHECKS${NC}"
    echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    
    echo -e "\n${YELLOW}Firewall Status:${NC}"
    ufw status
    
    echo -e "\n${YELLOW}SSL Certificate Expiry:${NC}"
    certbot certificates 2>/dev/null || echo "Certbot not configured"
    
    echo -e "\n${YELLOW}Failed Login Attempts (Last 24h):${NC}"
    grep "Failed password" /var/log/auth.log 2>/dev/null | tail -5 || echo "No failed attempts"
    
    echo -e "\n${YELLOW}Banned IPs (Fail2Ban):${NC}"
    fail2ban-client status sshd 2>/dev/null | grep "Banned IP" || echo "No IPs banned"
    
    echo -e "\n${YELLOW}PHP Security Headers (Nginx):${NC}"
    curl -sI https://localhost 2>/dev/null | grep -E "X-Frame|X-Content|Strict-Transport" || echo "Check manually"
    
    echo -e "\n${YELLOW}File Permissions Check:${NC}"
    ls -la /var/www/applications/site1/.env 2>/dev/null | awk '{print "Permissions:", $1, "- Owner:", $3, "- Group:", $4}'
    
    read -p "Press Enter to continue..."
}

function backup_database() {
    clear
    echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${BLUE}DATABASE BACKUP${NC}"
    echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo ""
    echo "Select database to backup:"
    echo "1) site1"
    echo "2) site2"
    echo "3) site3"
    echo "4) site4"
    echo "5) All databases"
    echo "0) Back"
    echo ""
    read -p "Choice: " backup_choice
    
    BACKUP_DIR="/var/backups/mysql"
    mkdir -p $BACKUP_DIR
    
    case $backup_choice in
        1|2|3|4)
            num=$((backup_choice))
            db_name="laravel_site${num}"
            file="${BACKUP_DIR}/${db_name}-$(date +%Y%m%d-%H%M%S).sql.gz"
            echo "Backing up ${db_name}..."
            mysqldump -u root ${db_name} 2>/dev/null | gzip > ${file}
            echo -e "${GREEN}✓ Backup saved: ${file}${NC}"
            ;;
        5)
            file="${BACKUP_DIR}/all-databases-$(date +%Y%m%d-%H%M%S).sql.gz"
            echo "Backing up all databases..."
            mysqldump -u root --all-databases 2>/dev/null | gzip > ${file}
            echo -e "${GREEN}✓ Backup saved: ${file}${NC}"
            ;;
    esac
    
    echo ""
    echo "Recent backups:"
    ls -lh $BACKUP_DIR | tail -5
    
    read -p "Press Enter to continue..."
}

function clear_cache() {
    clear
    echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${BLUE}CLEAR CACHE & LOGS${NC}"
    echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo ""
    echo "1) Clear all Laravel caches"
    echo "2) Clear specific app cache"
    echo "3) Truncate log files"
    echo "4) Clear Redis cache"
    echo "5) All of above"
    echo "0) Back"
    echo ""
    read -p "Choice: " clear_choice
    
    case $clear_choice in
        1|5)
            echo "Clearing Laravel caches..."
            for site in site1 site2 site3 site4; do
                if [ -d "/var/www/applications/$site" ]; then
                    sudo -u app-${site} php /var/www/applications/${site}/artisan cache:clear
                fi
            done
            echo -e "${GREEN}✓ Caches cleared${NC}"
            ;;
        2)
            read -p "Enter site name (site1-site4): " site_name
            if [ -d "/var/www/applications/$site_name" ]; then
                sudo -u app-${site_name} php /var/www/applications/${site_name}/artisan cache:clear
                echo -e "${GREEN}✓ ${site_name} cache cleared${NC}"
            fi
            ;;
        3|5)
            echo "Truncating logs..."
            truncate -s 0 /var/log/nginx/*.log 2>/dev/null
            truncate -s 0 /var/log/supervisor/*.log 2>/dev/null
            echo -e "${GREEN}✓ Logs cleared${NC}"
            ;;
        4|5)
            echo "Clearing Redis..."
            redis-cli FLUSHDB 2>/dev/null
            echo -e "${GREEN}✓ Redis cleared${NC}"
            ;;
    esac
    
    sleep 1
}

function debug_issues() {
    clear
    echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${BLUE}DEBUG APP ISSUES${NC}"
    echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo ""
    
    read -p "Enter site name (site1-site4): " site_name
    
    if [ ! -d "/var/www/applications/$site_name" ]; then
        echo -e "${RED}✗ Site not found${NC}"
        return
    fi
    
    APP_DIR="/var/www/applications/$site_name"
    
    echo -e "\n${YELLOW}Environment Check:${NC}"
    if [ -f "$APP_DIR/.env" ]; then
        echo "✓ .env file exists"
        grep -E "APP_KEY|DB_DATABASE|REDIS" "$APP_DIR/.env" | head -3
    else
        echo "✗ .env file missing"
    fi
    
    echo -e "\n${YELLOW}File Permissions:${NC}"
    stat -c "%A %U:%G %n" "$APP_DIR/.env" 2>/dev/null || echo "Cannot stat .env"
    
    echo -e "\n${YELLOW}Storage Directory:${NC}"
    stat -c "%A %U:%G %n" "$APP_DIR/storage" 2>/dev/null || echo "Cannot stat storage"
    
    echo -e "\n${YELLOW}Recent Errors:${NC}"
    tail -10 "$APP_DIR/storage/logs/laravel.log" 2>/dev/null | head -5
    
    echo -e "\n${YELLOW}Database Connection Test:${NC}"
    source "$APP_DIR/.db-credentials" 2>/dev/null
    mysql -h $DB_HOST -u $DB_USERNAME -p$DB_PASSWORD -e "SELECT VERSION();" 2>/dev/null || echo "✗ Cannot connect to database"
    
    read -p "Press Enter to continue..."
}

# Main loop
while true; do
    clear
    menu
    
    case $choice in
        1) status_services ;;
        2) view_logs ;;
        3) deploy_app ;;
        4) performance_metrics ;;
        5) restart_services ;;
        6) security_check ;;
        7) backup_database ;;
        8) clear_cache ;;
        9) debug_issues ;;
        0) 
            echo -e "${GREEN}Goodbye!${NC}"
            exit 0 
            ;;
        *) 
            echo -e "${RED}Invalid option${NC}"
            sleep 1
            ;;
    esac
done
