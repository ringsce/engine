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
-- email/password_hash/password_salt are nullable to allow platform-only
-- accounts (Game Center / Play Games sign-in, see
-- TGameDB.LoginOrRegisterByPlatformId in projects/unit_db.pas) that never
-- go through the manual register/login form and so never get a password.
-- username stays required either way - LoginOrRegisterByPlatformId always
-- fills it in, from the platform display name or a generated placeholder.
CREATE TABLE IF NOT EXISTS users (
  id                INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  email             VARCHAR(190) NULL UNIQUE,
  username          VARCHAR(64)  NOT NULL UNIQUE,
  password_hash     CHAR(64)     NULL,    -- SHA-256 hex
  password_salt     CHAR(32)     NULL,    -- 16 random bytes hex
  platform_provider VARCHAR(20)  NULL,    -- 'gamecenter' or 'playgames'
  platform_id       VARCHAR(255) NULL,    -- teamPlayerID / Play Games playerId
  created_at        TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
  last_login        TIMESTAMP    NULL DEFAULT NULL,
  INDEX idx_email (email),
  UNIQUE INDEX idx_platform_identity (platform_provider, platform_id)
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
-- Backs the /api/cards/manifest contract documented in
-- projects/apiconfig.pas and consumed by projects/cardcatalog.pas: `type`
-- matches EkronGame's TCardType (ctHero/ctWeapon/ctEffect/ctAlly/
-- ctVillain), image_url/image_hash map to the manifest's imageUrl/
-- imageHash (imageHash lets the client skip re-downloading unchanged
-- art). rarity/mana_cost/code/description are pre-existing columns the
-- client's manifest parser doesn't read, kept for backend/admin use.
CREATE TABLE IF NOT EXISTS cards (
  id          INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  code        VARCHAR(32)  NOT NULL UNIQUE,
  name        VARCHAR(128) NOT NULL,
  type        ENUM('hero','weapon','effect','ally','villain')
              NOT NULL DEFAULT 'hero',
  rarity      ENUM('common','uncommon','rare','epic','legendary')
              NOT NULL DEFAULT 'common',
  attack      INT NOT NULL DEFAULT 0,
  defense     INT NOT NULL DEFAULT 0,
  mana_cost   INT NOT NULL DEFAULT 1,
  image_url   VARCHAR(255) NULL,
  image_hash  VARCHAR(64)  NULL,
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

-- ============================================================
--  Migration for an already-deployed database
-- ============================================================
-- The CREATE TABLE statements above already include everything, for a
-- fresh install. If `ccg_game` predates the platform-login/card-catalog
-- columns, run this block instead - plain ALTER TABLE, not IF NOT
-- EXISTS-guarded (needs MySQL 8.0.29+, and unit_db.pas supports older
-- 8.x/9.x clients too), so only run each line once.
--
-- USE ccg_game;
--
-- ALTER TABLE users
--   MODIFY COLUMN email          VARCHAR(190) NULL,
--   MODIFY COLUMN password_hash  CHAR(64)     NULL,
--   MODIFY COLUMN password_salt  CHAR(32)     NULL,
--   ADD COLUMN platform_provider VARCHAR(20)  NULL AFTER password_salt,
--   ADD COLUMN platform_id       VARCHAR(255) NULL AFTER platform_provider,
--   ADD UNIQUE INDEX idx_platform_identity (platform_provider, platform_id);
--
-- ALTER TABLE cards
--   ADD COLUMN type ENUM('hero','weapon','effect','ally','villain')
--     NOT NULL DEFAULT 'hero' AFTER name,
--   ADD COLUMN image_url  VARCHAR(255) NULL AFTER mana_cost,
--   ADD COLUMN image_hash VARCHAR(64)  NULL AFTER image_url;
