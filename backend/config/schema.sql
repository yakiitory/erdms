-- ============================================================
-- ERDMS - Electronic Records and Document Management System
-- ============================================================

-- ------------------------------------------------------------
-- USERS
-- Stores all system users (admin and standard users).
-- Role is stored here directly since it's a user attribute,
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS `users` (
  `id`           INT          AUTO_INCREMENT NOT NULL,
  `role`         ENUM('admin', 'user') NOT NULL DEFAULT 'user',
  `first_name`   VARCHAR(50)  NOT NULL,
  `last_name`    VARCHAR(50)  NOT NULL,
  `email`        VARCHAR(100) NOT NULL UNIQUE,
  `hash`         VARCHAR(255) NOT NULL,             -- bcrypt hash
  `is_active`    BOOLEAN      NOT NULL DEFAULT TRUE,
  `last_login`   DATETIME,
  `created_at`   DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- ------------------------------------------------------------
-- CATEGORIES
-- Normalized document categories.
-- Supports parent_id for subcategory hierarchy.
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS `categories` (
  `id`          INT          AUTO_INCREMENT NOT NULL,
  `name`        VARCHAR(100) NOT NULL UNIQUE,
  `description` TEXT,
  `parent_id`   INT          DEFAULT NULL,            -- NULL = top-level category
  PRIMARY KEY (`id`),
  FOREIGN KEY (`parent_id`) REFERENCES `categories`(`id`)
    ON UPDATE CASCADE
    ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- ------------------------------------------------------------
-- FOLDERS
-- Organizes documents into a folder hierarchy.
-- parent_id enables nested folders (self-referencing FK).
-- created_by links to the admin who created the folder.
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS `folders` (
  `id`          INT          AUTO_INCREMENT NOT NULL,
  `name`        VARCHAR(100) NOT NULL,
  `parent_id`   INT          DEFAULT NULL,            -- NULL = root-level folder
  `created_by`  INT          NOT NULL,
  `created_at`  DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  FOREIGN KEY (`parent_id`) REFERENCES `folders`(`id`)
    ON UPDATE CASCADE
    ON DELETE SET NULL,
  FOREIGN KEY (`created_by`) REFERENCES `users`(`id`)
    ON UPDATE CASCADE
    ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- ------------------------------------------------------------
-- DOCUMENTS
-- Core table for all uploaded files.
-- file_path stores the server-side path to the physical file.
-- category_id and folder_id are FKs
-- uploaded_by links to the uploader
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS `documents` (
  `id`           INT          AUTO_INCREMENT NOT NULL,
  `title`        VARCHAR(200) NOT NULL,
  `description`  TEXT,
  `file_path`    VARCHAR(500) NOT NULL,               -- relative path in uploads dir
  `file_name`    VARCHAR(255) NOT NULL,               -- original filename
  `file_size`    BIGINT       NOT NULL DEFAULT 0,     -- size in bytes
  `mime_type`    VARCHAR(100),                        -- e.g. application/pdf
  `category_id`  INT          NOT NULL,
  `folder_id`    INT          DEFAULT NULL,           -- NULL = uncategorized
  `uploaded_by`  INT          NOT NULL,
  `created_at`   DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at`   DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP
                              ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  FOREIGN KEY (`category_id`) REFERENCES `categories`(`id`)
    ON UPDATE CASCADE
    ON DELETE RESTRICT,
  FOREIGN KEY (`folder_id`) REFERENCES `folders`(`id`)
    ON UPDATE CASCADE
    ON DELETE SET NULL,
  FOREIGN KEY (`uploaded_by`) REFERENCES `users`(`id`)
    ON UPDATE CASCADE
    ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- ------------------------------------------------------------
-- DOCUMENT ACCESS PERMISSIONS
-- Controls which users can view/download specific documents.
-- Separating permissions into its own table avoids repeating
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS `document_permissions` (
  `document_id`   INT  NOT NULL,
  `user_id`       INT  NOT NULL,
  `can_view`      BOOLEAN NOT NULL DEFAULT TRUE,
  `can_download`  BOOLEAN NOT NULL DEFAULT TRUE,
  `granted_by`    INT  NOT NULL,                      -- admin who granted access
  `granted_at`    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`document_id`, `user_id`),
  FOREIGN KEY (`document_id`) REFERENCES `documents`(`id`)
    ON UPDATE CASCADE
    ON DELETE CASCADE,
  FOREIGN KEY (`user_id`) REFERENCES `users`(`id`)
    ON UPDATE CASCADE
    ON DELETE CASCADE,
  FOREIGN KEY (`granted_by`) REFERENCES `users`(`id`)
    ON UPDATE CASCADE
    ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- ------------------------------------------------------------
-- LOGS
-- Audit trail for all user actions in the system.
-- action stores the event type (LOGIN, LOGOUT, UPLOAD, etc.).
-- target_type + target_id form a polymorphic reference so one
-- log table covers all entity types without transitive deps.
-- ip_address stored directly
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS `logs` (
  `id`           INT          AUTO_INCREMENT NOT NULL,
  `user_id`      INT          NOT NULL,
  `action`       VARCHAR(50)  NOT NULL,               -- LOGIN, LOGOUT, UPLOAD, DOWNLOAD, DELETE, etc.
  `target_type`  VARCHAR(50)  DEFAULT NULL,           -- 'document', 'user', 'folder', etc.
  `target_id`    INT          DEFAULT NULL,           -- ID of the affected record
  `details`      TEXT         DEFAULT NULL,           -- optional extra context
  `ip_address`   VARCHAR(45)  DEFAULT NULL,           -- IPv4 or IPv6
  `created_at`   DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  FOREIGN KEY (`user_id`) REFERENCES `users`(`id`)
    ON UPDATE CASCADE
    ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
