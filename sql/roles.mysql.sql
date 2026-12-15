-- Least-privilege users for MySQL 8.4 (variant: db_engine = mysql).
-- __NAME__ placeholders are filled by db/init/03-roles.sh from the secret
-- manager / Kubernetes Secret. Real passwords are never committed.
--
--   admin   DDL on the app schema (migrations, schema.mysql.sql)
--   app_rw  DML only on the app tables; used by the app; cannot DROP
--   app_ro  SELECT only; used by Grafana and reporting
--   backup  what mysqldump needs, nothing more
--   exporter  what mysqld_exporter needs for metrics

CREATE USER IF NOT EXISTS 'admin'@'%'    IDENTIFIED BY '__ADMIN_PASSWORD__';
CREATE USER IF NOT EXISTS 'app_rw'@'%'   IDENTIFIED BY '__APP_RW_PASSWORD__' WITH MAX_USER_CONNECTIONS 50;
CREATE USER IF NOT EXISTS 'app_ro'@'%'   IDENTIFIED BY '__APP_RO_PASSWORD__' WITH MAX_USER_CONNECTIONS 10;
CREATE USER IF NOT EXISTS 'backup'@'%'   IDENTIFIED BY '__BACKUP_PASSWORD__' WITH MAX_USER_CONNECTIONS 2;
CREATE USER IF NOT EXISTS 'exporter'@'%' IDENTIFIED BY '__EXPORTER_PASSWORD__' WITH MAX_USER_CONNECTIONS 3;

GRANT ALL PRIVILEGES ON internships.* TO 'admin'@'%';
GRANT SELECT, INSERT, UPDATE, DELETE ON internships.items TO 'app_rw'@'%';
GRANT SELECT ON internships.* TO 'app_ro'@'%';
GRANT SELECT, LOCK TABLES, SHOW VIEW, EVENT, TRIGGER, PROCESS ON *.* TO 'backup'@'%';
GRANT PROCESS, REPLICATION CLIENT, SELECT ON *.* TO 'exporter'@'%';
