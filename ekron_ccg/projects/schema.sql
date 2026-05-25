-- ============================================================
--  CCG Game - MySQL schema
-- ============================================================
-- Run once:  mysql -u root -p < schema.sql
-- Then create an application user with limited privileges, e.g.:
--   CREATE USER 'ccg_app'@'localhost' IDENTIFIED BY 'change_me_strong';
--   GRANT SELECT, INSERT, UPDATE, DELETE ON ccg_game.* TO 'ccg_app'@'localhost';
--   FLUSH PRIVILEGES;
-- ============================================================

CREATE DATABASE IF NOT EXISTS ccg_game
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;

USE ccg_game;

-- Users / auth ------------------------------------------------
CREATE TABLE IF NOT EXISTS users (
  id            INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  email         VARCHAR(190) NOT NULL UNIQUE,
  username      VARCHAR(64)  NOT NULL UNIQUE,
  password_hash CHAR(64)     NOT NULL,    -- SHA-256 hex
  password_salt CHAR(32)     NOT NULL,    -- 16 random bytes hex
  created_at    TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
  last_login    TIMESTAMP    NULL DEFAULT NULL,
  INDEX idx_email (email)
) ENGINE=InnoDB;

-- Player profile (gold, gems, level, etc.) --------------------
CREATE TABLE IF NOT EXISTS player_profiles (
  user_id  INT UNSIGNED PRIMARY KEY,
  gold     INT UNSIGNED NOT NULL DEFAULT 100,
  gems     INT UNSIGNED NOT NULL DEFAULT 0,
  level    INT UNSIGNED NOT NULL DEFAULT 1,
  xp       INT UNSIGNED NOT NULL DEFAULT 0,
  CONSTRAINT fk_profile_user
    FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB;

-- Card catalogue ---------------------------------------------
CREATE TABLE IF NOT EXISTS cards (
  id          INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  code        VARCHAR(32)  NOT NULL UNIQUE,
  name        VARCHAR(128) NOT NULL,
  rarity      ENUM('common','uncommon','rare','epic','legendary')
              NOT NULL DEFAULT 'common',
  attack      INT NOT NULL DEFAULT 0,
  defense     INT NOT NULL DEFAULT 0,
  mana_cost   INT NOT NULL DEFAULT 1,
  description TEXT
) ENGINE=InnoDB;

-- Player's owned cards ---------------------------------------
CREATE TABLE IF NOT EXISTS user_cards (
  user_id  INT UNSIGNED NOT NULL,
  card_id  INT UNSIGNED NOT NULL,
  quantity INT UNSIGNED NOT NULL DEFAULT 1,
  PRIMARY KEY (user_id, card_id),
  CONSTRAINT fk_uc_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  CONSTRAINT fk_uc_card FOREIGN KEY (card_id) REFERENCES cards(id) ON DELETE CASCADE
) ENGINE=InnoDB;

-- Decks ------------------------------------------------------
CREATE TABLE IF NOT EXISTS decks (
  id         INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  user_id    INT UNSIGNED NOT NULL,
  name       VARCHAR(64)  NOT NULL,
  created_at TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_deck_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS deck_cards (
  deck_id  INT UNSIGNED NOT NULL,
  card_id  INT UNSIGNED NOT NULL,
  quantity INT UNSIGNED NOT NULL DEFAULT 1,
  PRIMARY KEY (deck_id, card_id),
  CONSTRAINT fk_dc_deck FOREIGN KEY (deck_id) REFERENCES decks(id) ON DELETE CASCADE,
  CONSTRAINT fk_dc_card FOREIGN KEY (card_id) REFERENCES cards(id) ON DELETE CASCADE
) ENGINE=InnoDB;
