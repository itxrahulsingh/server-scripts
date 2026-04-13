# Advanced Laravel Production Server Setup - Usage Guide

## 🎯 Overview

The **advanced setup script** allows you to:

✅ **Custom site names** - Use real names like `api`, `web-admin`, `mobile-api`, etc.
✅ **Flexible configuration** - Choose which sites need databases, queues, Redis
✅ **Scale to any size** - Setup 2 sites, 4 sites, or 10 sites
✅ **Mix & match** - Some sites use databases, others don't
✅ **Cost-effective** - Only install what you need

---

## 📊 Example Configurations

### Example 1: Mixed Setup (API + Web Admin + Mobile App)

```
API Service:
  - Name: api
  - Domain: api.company.com
  - Database: YES (API needs data)
  - Queue Workers: YES (async tasks)
  - Redis Cache: YES (high traffic)

Web Admin:
  - Name: web-admin
  - Domain: admin.company.com
  - Database: YES (user management)
  - Queue Workers: NO (not heavy)
  - Redis Cache: NO (low traffic)

Mobile App Backend:
  - Name: mobile-api
  - Domain: mobile.company.com
  - Database: YES (user data)
  - Queue Workers: YES (push notifications)
  - Redis Cache: YES (token caching)
```

### Example 2: Lightweight Setup (Static Site + One API)

```
Static Site:
  - Name: website
  - Domain: website.company.com
  - Database: NO (no dynamic data)
  - Queue Workers: NO
  - Redis Cache: NO

Main API:
  - Name: api
  - Domain: api.company.com
  - Database: YES
  - Queue Workers: YES
  - Redis Cache: YES
```

### Example 3: Full-Featured Setup (All Enabled)

```
All 3 sites with:
  - Database: YES
  - Queue Workers: YES
  - Redis Cache: YES
```

---

## 🚀 Quick Start with Advanced Script

### Step 1: Download and Make Executable

```bash
sudo chmod +x laravel-production-server-advanced.sh
```

### Step 2: Run the Script

```bash
sudo ./laravel-production-server-advanced.sh
```

### Step 3: Answer Interactive Questions

The script will ask you:

```
1. MySQL Root Password: [enter secure password]
2. Server Hostname: [e.g., api.company.com]
3. Admin Email: [e.g., admin@company.com]
4. Admin IPs: [optional, for SSH whitelist]
5. How many sites: [e.g., 3]

Then for EACH site:
  - Site name: [e.g., api]
  - Domain name: [e.g., api.company.com]
  - Create database? (y/n)
  - Enable queue workers? (y/n)
  - Use Redis cache? (y/n)
```

### Step 4: Review Configuration

```
Configuration Summary:
═════════════════════════════════════════════════════
api:
  Domain: api.company.com
  Database: yes
  Queue: yes
  Redis: yes

web-admin:
  Domain: admin.company.com
  Database: yes
  Queue: no
  Redis: no

mobile-api:
  Domain: mobile.company.com
  Database: yes
  Queue: yes
  Redis: yes
═════════════════════════════════════════════════════

Proceed with this configuration? (y/n)
```

### Step 5: Wait for Setup to Complete

The script will:
- ✅ Install all services
- ✅ Create application users
- ✅ Create PHP-FPM pools
- ✅ Create Nginx vhosts
- ✅ Setup databases (only for sites that need them)
- ✅ Setup queue workers (only for sites that need them)
- ✅ Configure SSL certificates
- ✅ Setup Supervisor (if queue workers are needed)
- ✅ Setup Redis (if any site needs cache)

### Step 6: Deploy Your Applications

```bash
# Deploy first app
laravel-app-setup api https://github.com/user/laravel-api.git

# Deploy second app
laravel-app-setup web-admin https://github.com/user/laravel-admin.git

# Deploy third app
laravel-app-setup mobile-api https://github.com/user/laravel-mobile.git
```

### Step 7: Monitor Everything

```bash
laravel-monitor
```

---

## 🎨 Custom Site Name Examples

Instead of `site1`, `site2`, `site3`, you can use:

### E-commerce Site
```
sites:
  - api-gateway (main API, database: yes, queue: yes)
  - payment-service (payments only, database: yes, queue: yes)
  - admin-panel (admin area, database: no - uses api DB, queue: no)
  - website (static site, database: no, queue: no)
```

### SaaS Platform
```
sites:
  - core-api (database: yes, queue: yes, redis: yes)
  - auth-service (database: yes, queue: no, redis: yes)
  - webhooks (database: no, queue: yes, redis: no)
  - public-website (database: no, queue: no, redis: no)
```

### Multi-tenant System
```
sites:
  - tenant-api (database: yes, queue: yes)
  - admin-console (database: yes, queue: no)
  - billing-service (database: yes, queue: yes)
  - reporting-engine (database: yes, queue: yes)
```

---

## 📂 What Gets Created

### Directories
```
/var/www/applications/
├── api/
├── web-admin/
├── mobile-api/
└── [any custom names]
```

### System Users
```
app-api
app-web-admin
app-mobile-api
[one user per site]
```

### Databases (only if you chose YES)
```
laravel_api
laravel_web_admin
laravel_mobile_api
[only for sites that need databases]
```

### PHP-FPM Pools
```
/etc/php/8.2/fpm/pool.d/api.conf
/etc/php/8.2/fpm/pool.d/web-admin.conf
/etc/php/8.2/fpm/pool.d/mobile-api.conf
[one pool per site]
```

### Nginx Vhosts
```
/etc/nginx/sites-available/api.conf
/etc/nginx/sites-available/web-admin.conf
/etc/nginx/sites-available/mobile-api.conf
[one vhost per site]
```

### Supervisor Programs (only if you chose queue workers)
```
laravel-api-queue.conf (4 workers)
laravel-api-scheduler.conf (1 scheduler)
laravel-mobile-api-queue.conf (4 workers)
laravel-mobile-api-scheduler.conf (1 scheduler)
[only for sites that need queue workers]
```

---

## 💡 Configuration Tips

### API-only Site (No Web Interface)
```
Name: api
Database: YES (you'll be querying data)
Queue: YES (async tasks like notifications)
Redis: YES (token caching, rate limiting)
```

### Static Site (Blog, Marketing Website)
```
Name: website
Database: NO (or maybe 1 DB connection for CMS)
Queue: NO (no background jobs)
Redis: NO (not needed)
```

### Admin Panel (Internal Use)
```
Name: admin
Database: YES (user management, permissions)
Queue: NO (light usage)
Redis: NO (can use shared database connection)
```

### Lightweight Microservice
```
Name: service-x
Database: YES (stores its own data)
Queue: NO (if not async)
Redis: YES (for inter-service caching)
```

### Heavy Processing Service
```
Name: worker-service
Database: NO (or minimal)
Queue: YES (processes jobs)
Redis: YES (job tracking, caching)
```

---

## 🔍 Checking What Was Created

### List all sites
```bash
ls -la /var/www/applications/
```

### Check which databases exist
```bash
mysql -u root -p -e "SHOW DATABASES;"
```

### Check PHP-FPM pools
```bash
ls -la /etc/php/8.2/fpm/pool.d/
```

### Check Nginx vhosts
```bash
ls -la /etc/nginx/sites-available/
```

### Check queue workers (if created)
```bash
sudo supervisorctl status
```

### Check Redis (if installed)
```bash
redis-cli ping
# Should return: PONG
```

---

## 🚀 Deploying Each Site

Each site is deployed the same way, but with its custom name:

```bash
# Deploy the API service
laravel-app-setup api https://github.com/company/laravel-api.git

# Deploy the web admin
laravel-app-setup web-admin https://github.com/company/laravel-admin.git

# Deploy the mobile backend
laravel-app-setup mobile-api https://github.com/company/laravel-mobile.git
```

Each deployment:
- Clones the repository
- Installs dependencies
- Generates .env with database credentials (if database was created)
- Sets proper permissions
- Runs migrations
- Creates storage symlink
- Caches configuration

---

## 📊 Resource Allocation

All sites share the same server resources, so total capacity is the same.

But you can tune per-site:

```bash
# Increase workers for high-traffic site
sudo nano /etc/php/8.2/fpm/pool.d/api.conf
# Change: pm.max_children = 100

# Less for low-traffic site
sudo nano /etc/php/8.2/fpm/pool.d/admin.conf
# Change: pm.max_children = 30

# Restart
sudo systemctl restart php8.2-fpm
```

---

## 🔐 Security Considerations

### Database Isolation
Each site's database user can ONLY access their own database:
```sql
-- api user can only access laravel_api
GRANT ALL ON laravel_api.* TO user_api@localhost;

-- admin user can only access laravel_admin
GRANT ALL ON laravel_admin.* TO user_admin@localhost;
```

### File System Isolation
Each site runs as its own user:
```
app-api   owns  /var/www/applications/api/
app-admin owns  /var/www/applications/admin/
```

They can't access each other's files.

### Queue Worker Isolation
If multiple sites have queue workers, each site's queue only processes its own jobs:
```
laravel-api-queue processes API jobs
laravel-admin-queue processes ADMIN jobs
(separate workers, separate jobs)
```

---

## 📈 Scaling Up Later

You can add more sites to the same server:

```bash
# Add a new site later
# Create user, directories, configs manually, then:

laravel-app-setup new-service https://github.com/user/new-service.git

# Or rerun the advanced setup to add sites interactively
```

---

## 🛠️ Common Customizations

### I want Redis for one site only

When asked:
```
For api (need Redis): YES
For admin (need Redis): NO
```

Redis will be installed and configured, but admin will use file/database caching.

### I want only 2 sites, one with queue workers

When asked:
```
How many sites: 2

Site 1:
  Name: api
  Queue: YES

Site 2:
  Name: website
  Queue: NO
```

Supervisor will only create queue workers for `api`.

### I want a static site (no Laravel)

You can still use the setup for non-Laravel sites:

```bash
# Create the user and directories
# But deploy a different type of app (Next.js, Hugo, etc.)
# The Nginx vhost and PHP pool will still work
```

---

## 📞 Troubleshooting

### Site returns 404
- Check it was deployed: `laravel-app-setup site-name repo-url`
- Check file permissions: `ls -la /var/www/applications/site-name/`
- Check Nginx log: `tail -f /var/log/nginx/site-name-error.log`

### Database connection error
- Check database was created: `mysql -e "SHOW DATABASES;"`
- Check credentials in .env match .db-credentials
- Check user can connect: `mysql -u user_site -p laravel_site`

### Queue jobs not processing
- Check site was configured with queue: YES
- Check supervisor is running: `sudo supervisorctl status`
- Check logs: `tail -f /var/log/supervisor/site-queue.log`

### Redis not working
- Check it was installed: `redis-cli ping`
- Check site was configured with redis: YES
- Check it's in .env: `grep REDIS /var/www/applications/site/.env`

---

## ✅ Verification Checklist

After setup, verify each site:

```bash
# Check directory exists
ls -la /var/www/applications/api/

# Check user exists
id app-api

# Check database exists (if needed)
mysql -u user_api -p -e "USE laravel_api; SHOW TABLES;"

# Check PHP-FPM pool exists
ls -la /etc/php/8.2/fpm/pool.d/api.conf

# Check Nginx vhost exists
ls -la /etc/nginx/sites-enabled/api.conf

# Check queue workers (if needed)
sudo supervisorctl status | grep api

# Check site is accessible
curl -I https://api.company.com
```

---

## 🎯 You're All Set!

The advanced setup gives you:
✅ Full control over site names
✅ Flexible feature selection
✅ Cost optimization (only install what you need)
✅ Scalable to any number of sites
✅ Production-grade security

**Start deploying!** 🚀
