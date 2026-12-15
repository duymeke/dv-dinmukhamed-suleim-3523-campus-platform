-- Schema for the internship offers app, created by the admin role.
-- The app (app_rw) never runs DDL: SQLAlchemy's create_all() sees that the
-- table exists and issues no CREATE, so app_rw needs only DML grants.
-- Keep this in sync with app/db.py (class Item).

CREATE DATABASE IF NOT EXISTS internships CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;

CREATE TABLE IF NOT EXISTS internships.items (
    id              INT          NOT NULL AUTO_INCREMENT,
    title           VARCHAR(200) NOT NULL,
    company         VARCHAR(200) NOT NULL DEFAULT '',
    location        VARCHAR(120) NOT NULL DEFAULT '',
    description     TEXT         NOT NULL,
    created_at      DATETIME     NOT NULL,
    attachment_key  VARCHAR(300) NULL,
    attachment_name VARCHAR(200) NULL,
    attachment_type VARCHAR(100) NULL,
    PRIMARY KEY (id)
) ENGINE = InnoDB;
