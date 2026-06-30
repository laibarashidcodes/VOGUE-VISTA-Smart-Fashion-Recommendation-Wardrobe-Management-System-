-- ==============================================================
-- Vogue Vista — FULL DATABASE SETUP (schema + data in one file)
-- ==============================================================
-- HOW TO RUN:
--   Option A (terminal):
--     mysql -u root -p < database.sql
--
--   Option B (MySQL Workbench):
--     File → Open SQL Script → select this file → click ⚡ Execute
-- ==============================================================

DROP DATABASE IF EXISTS Vogue_Vista;
CREATE DATABASE Vogue_Vista CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE Vogue_Vista;

-- ==============================================================
-- TABLE 1: users
-- ==============================================================
CREATE TABLE users (
    user_id       INT AUTO_INCREMENT PRIMARY KEY,
    username      VARCHAR(50)  NOT NULL,
    email         VARCHAR(100) NOT NULL,
    password_hash VARCHAR(255) NOT NULL,           -- bcrypt hash, never plain text
    created_at    TIMESTAMP DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT uq_username    UNIQUE (username),
    CONSTRAINT uq_email       UNIQUE (email),
    CONSTRAINT chk_username_len CHECK (CHAR_LENGTH(username) >= 3),
    CONSTRAINT chk_email_fmt    CHECK (email LIKE '%@%.%')
);

-- ==============================================================
-- TABLE 2: colors
-- ==============================================================
CREATE TABLE colors (
    color_id     INT AUTO_INCREMENT PRIMARY KEY,
    color_name   VARCHAR(50) NOT NULL UNIQUE,
    color_hex    VARCHAR(7)  NOT NULL,             -- e.g. #1B2A4A
    color_family VARCHAR(30) NOT NULL,             -- Neutral / Blue / Earth / Warm / Soft / Bright

    CONSTRAINT chk_hex CHECK (color_hex LIKE '#%' AND CHAR_LENGTH(color_hex) = 7)
);

-- ==============================================================
-- TABLE 3: clothing_categories
-- ==============================================================
CREATE TABLE clothing_categories (
    category_id   INT AUTO_INCREMENT PRIMARY KEY,
    category_name VARCHAR(50) NOT NULL UNIQUE
);

-- ==============================================================
-- TABLE 4: clothing_items  (main dataset — 90+ items)
-- ==============================================================
CREATE TABLE clothing_items (
    item_id        INT AUTO_INCREMENT PRIMARY KEY,
    item_name      VARCHAR(120) NOT NULL,
    category_id    INT NOT NULL,
    color_id       INT NOT NULL,
    fabric_weight  ENUM('light','medium','heavy') NOT NULL,
    style_type     ENUM('casual','formal','party','office','outdoor','sport') NOT NULL,
    min_temp_c     INT NOT NULL DEFAULT -10,       -- minimum temperature this item suits
    max_temp_c     INT NOT NULL DEFAULT 45,        -- maximum temperature this item suits
    is_waterproof  BOOLEAN DEFAULT FALSE,

    -- ----------------------------------------------------------------
    -- IMAGE FILENAME — store just the filename, e.g. "white_shirt.jpg"
    -- Put your image files in:  frontend/images/clothes/
    -- Example:  image_filename = 'white_linen_shirt.jpg'
    --           Full path on disk: frontend/images/clothes/white_linen_shirt.jpg
    --           In HTML you reference it as: images/clothes/white_linen_shirt.jpg
    -- UPDATE syntax (run in Workbench after adding your image):
    --   UPDATE clothing_items SET image_filename='yourfile.jpg' WHERE item_id=1;
    -- ----------------------------------------------------------------
    image_filename VARCHAR(200) DEFAULT NULL,

    CONSTRAINT fk_item_cat   FOREIGN KEY (category_id) REFERENCES clothing_categories(category_id),
    CONSTRAINT fk_item_color FOREIGN KEY (color_id)    REFERENCES colors(color_id),
    CONSTRAINT chk_temp      CHECK (min_temp_c < max_temp_c)
);

-- ==============================================================
-- TABLE 5: color_compatibility  (CORRECTED — pairs stored only once)
-- ==============================================================
CREATE TABLE color_compatibility (
    compat_id           INT AUTO_INCREMENT PRIMARY KEY,
    color_id_1          INT NOT NULL,
    color_id_2          INT NOT NULL,
    compatibility_score TINYINT NOT NULL DEFAULT 2,  -- 1=okay 2=good 3=great

    CONSTRAINT fk_cc1 FOREIGN KEY (color_id_1) REFERENCES colors(color_id),
    CONSTRAINT fk_cc2 FOREIGN KEY (color_id_2) REFERENCES colors(color_id),
    CONSTRAINT chk_no_self CHECK (color_id_1 <> color_id_2),
    CONSTRAINT chk_score   CHECK (compatibility_score BETWEEN 1 AND 3),
    CONSTRAINT chk_order   CHECK (color_id_1 < color_id_2),   -- store each pair only ONCE
    UNIQUE KEY uq_pair (color_id_1, color_id_2)
);

-- ==============================================================
-- TABLE 6: skin_tone_colors  (links skin tones to color families)
-- ==============================================================
CREATE TABLE skin_tone_colors (
    id                     INT AUTO_INCREMENT PRIMARY KEY,
    skin_tone              ENUM('fair','light','medium','olive','tan','deep') NOT NULL,
    preferred_color_family VARCHAR(30) NOT NULL,   -- maps to colors.color_family
    avoid_color_family     VARCHAR(30) DEFAULT NULL,

    UNIQUE KEY uq_tone_family (skin_tone, preferred_color_family)
);

-- ==============================================================
-- TABLE 7: user_wardrobe
-- ==============================================================
CREATE TABLE user_wardrobe (
    wardrobe_id INT AUTO_INCREMENT PRIMARY KEY,
    user_id     INT NOT NULL,
    item_id     INT NOT NULL,
    added_at    TIMESTAMP DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT fk_wrd_user FOREIGN KEY (user_id) REFERENCES users(user_id) ON DELETE CASCADE,
    CONSTRAINT fk_wrd_item FOREIGN KEY (item_id) REFERENCES clothing_items(item_id),
    UNIQUE KEY uq_user_item (user_id, item_id)
);

-- ==============================================================
-- TABLE 8: outfit_history
-- ==============================================================
CREATE TABLE outfit_history (
    history_id      INT AUTO_INCREMENT PRIMARY KEY,
    user_id         INT NOT NULL,
    event_type      ENUM('casual','formal','party','office','outdoor','sport') NOT NULL,
    skin_tone_used  VARCHAR(20) DEFAULT NULL,
    weather_temp_c  INT NOT NULL,
    weather_desc    VARCHAR(100),
    city_searched   VARCHAR(100),
    recommended_at  TIMESTAMP DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT fk_hist_user FOREIGN KEY (user_id) REFERENCES users(user_id) ON DELETE CASCADE
);

-- ==============================================================
-- TABLE 9: outfit_history_items
-- ==============================================================
CREATE TABLE outfit_history_items (
    id         INT AUTO_INCREMENT PRIMARY KEY,
    history_id INT NOT NULL,
    item_id    INT NOT NULL,

    CONSTRAINT fk_hi_hist FOREIGN KEY (history_id) REFERENCES outfit_history(history_id) ON DELETE CASCADE,
    CONSTRAINT fk_hi_item FOREIGN KEY (item_id)    REFERENCES clothing_items(item_id)
);

-- ==============================================================
-- TABLE 10: user_profiles  (stores skin tone preference per user)
-- ==============================================================
CREATE TABLE user_profiles (
    profile_id  INT AUTO_INCREMENT PRIMARY KEY,
    user_id     INT NOT NULL UNIQUE,
    skin_tone   ENUM('fair','light','medium','olive','tan','deep') DEFAULT NULL,
    updated_at  TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,

    CONSTRAINT fk_prof_user FOREIGN KEY (user_id) REFERENCES users(user_id) ON DELETE CASCADE
);

-- ==============================================================
-- INDEXES (speed up common queries)
-- ==============================================================
CREATE INDEX idx_items_style    ON clothing_items(style_type);
CREATE INDEX idx_items_category ON clothing_items(category_id);
CREATE INDEX idx_wardrobe_user  ON user_wardrobe(user_id);
CREATE INDEX idx_history_user   ON outfit_history(user_id);

-- ==============================================================
-- SEED: clothing_categories
-- ==============================================================
INSERT INTO clothing_categories (category_name) VALUES
('Top'),('Bottom'),('Outerwear'),('Footwear'),('Accessory');

-- ==============================================================
-- SEED: colors  (18 colors)
-- ==============================================================
INSERT INTO colors (color_name, color_hex, color_family) VALUES
('White',        '#FFFFFF', 'Neutral'),   -- 1
('Black',        '#1A1A1A', 'Neutral'),   -- 2
('Cream',        '#F5F0E8', 'Neutral'),   -- 3
('Light Grey',   '#D0CFCF', 'Neutral'),   -- 4
('Charcoal',     '#3D3D3D', 'Neutral'),   -- 5
('Navy Blue',    '#1B2A4A', 'Blue'),      -- 6
('Sky Blue',     '#87CEEB', 'Blue'),      -- 7
('Denim Blue',   '#4A6FA5', 'Blue'),      -- 8
('Olive Green',  '#6B7A3E', 'Earth'),     -- 9
('Forest Green', '#2D5A27', 'Earth'),     -- 10
('Beige',        '#D4B896', 'Earth'),     -- 11
('Camel',        '#C19A6B', 'Earth'),     -- 12
('Rust',         '#B85C38', 'Warm'),      -- 13
('Burgundy',     '#722F37', 'Warm'),      -- 14
('Blush Pink',   '#F4A7B9', 'Soft'),      -- 15
('Lavender',     '#B39DDB', 'Soft'),      -- 16
('Mustard',      '#E3A020', 'Bright'),    -- 17
('Coral',        '#FF6B6B', 'Bright');    -- 18

-- ==============================================================
-- SEED: clothing_items  (90+ items)
-- category IDs: 1=Top 2=Bottom 3=Outerwear 4=Footwear 5=Accessory
-- color IDs:    see list above
-- ==============================================================

-- ── TOPS (category_id = 1) ──────────────────────────────────
INSERT INTO clothing_items (item_name,category_id,color_id,fabric_weight,style_type,min_temp_c,max_temp_c,is_waterproof) VALUES
('White Linen Shirt',           1,1,'light','casual',20,45,0),
('White Button-Down Shirt',     1,1,'light','office',18,35,0),
('White Off-Shoulder Top',      1,1,'light','party',22,40,0),
('Black Fitted Turtleneck',     1,2,'medium','formal',5,18,0),
('Black Sequin Blouse',         1,2,'light','party',15,30,0),
('Black Crop Top',              1,2,'light','casual',22,40,0),
('Cream Silk Blouse',           1,3,'light','formal',18,35,0),
('Cream Ribbed Knit Top',       1,3,'medium','casual',12,25,0),
('Light Grey Oversized Hoodie', 1,4,'medium','casual',10,22,0),
('Light Grey V-Neck Tee',       1,4,'light','casual',18,35,0),
('Charcoal Knit Sweater',       1,5,'heavy','office',2,15,0),
('Charcoal Zip-Up Hoodie',      1,5,'medium','casual',8,20,0),
('Navy Polo Shirt',             1,6,'light','casual',18,35,0),
('Navy Striped Tee',            1,6,'light','casual',18,36,0),
('Navy Formal Shirt',           1,6,'light','office',15,30,0),
('Sky Blue Oxford Shirt',       1,7,'light','office',15,30,0),
('Sky Blue Linen Shirt',        1,7,'light','casual',20,42,0),
('Denim Shirt (Blue)',          1,8,'medium','casual',12,25,0),
('Olive Utility Shirt',         1,9,'medium','outdoor',10,25,0),
('Olive Knit Pullover',         1,9,'medium','casual',8,20,0),
('Forest Green Knit Top',       1,10,'medium','casual',8,20,0),
('Forest Green Blouse',         1,10,'light','formal',15,28,0),
('Beige Linen Top',             1,11,'light','casual',22,45,0),
('Beige Relaxed Tee',           1,11,'light','casual',20,40,0),
('Camel Turtleneck Sweater',    1,12,'heavy','office',0,15,0),
('Camel Satin Blouse',          1,12,'light','party',15,28,0),
('Rust Graphic Tee',            1,13,'light','casual',20,40,0),
('Rust Ribbed Top',             1,13,'light','casual',18,35,0),
('Burgundy Velvet Top',         1,14,'medium','party',10,22,0),
('Burgundy Knit Sweater',       1,14,'medium','casual',5,18,0),
('Blush Pink Crop Top',         1,15,'light','party',22,40,0),
('Blush Pink Silk Blouse',      1,15,'light','formal',18,30,0),
('Lavender Satin Blouse',       1,16,'light','party',18,35,0),
('Lavender Linen Shirt',        1,16,'light','casual',20,40,0),
('Mustard Ribbed Top',          1,17,'light','casual',18,35,0),
('Mustard Oversized Shirt',     1,17,'medium','casual',15,28,0),
('Coral Strappy Top',           1,18,'light','casual',25,45,0),
('Coral Linen Shirt',           1,18,'light','casual',22,42,0);

-- ── BOTTOMS (category_id = 2) ───────────────────────────────
INSERT INTO clothing_items (item_name,category_id,color_id,fabric_weight,style_type,min_temp_c,max_temp_c,is_waterproof) VALUES
('Black Slim Trousers',         2,2,'medium','formal',5,30,0),
('Black Leather Trousers',      2,2,'medium','party',5,20,0),
('Black Midi Skirt',            2,2,'medium','formal',10,28,0),
('Black Mini Skirt',            2,2,'light','party',18,40,0),
('Navy Chinos',                 2,6,'medium','casual',10,30,0),
('Navy Tailored Shorts',        2,6,'light','casual',22,42,0),
('Light Grey Jeans',            2,4,'medium','casual',10,30,0),
('Light Grey Wide Leg Pants',   2,4,'medium','office',12,28,0),
('White Wide Leg Trousers',     2,1,'light','formal',18,35,0),
('White Linen Shorts',          2,1,'light','casual',25,45,0),
('Olive Cargo Pants',           2,9,'medium','outdoor',8,28,0),
('Olive Linen Trousers',        2,9,'light','casual',20,40,0),
('Beige Linen Trousers',        2,11,'light','casual',22,45,0),
('Beige Pleated Shorts',        2,11,'light','casual',24,45,0),
('Charcoal Suit Trousers',      2,5,'medium','office',5,25,0),
('Charcoal Joggers',            2,5,'medium','sport',5,25,0),
('Burgundy Midi Skirt',         2,14,'medium','party',10,25,0),
('Burgundy Flare Trousers',     2,14,'medium','formal',8,22,0),
('Blush Pink Mini Skirt',       2,15,'light','party',20,40,0),
('Blush Flowy Maxi Skirt',      2,15,'light','casual',20,40,0),
('Denim Jeans Blue',            2,8,'medium','casual',8,30,0),
('Denim Shorts',                2,8,'light','casual',22,45,0),
('Cream Maxi Skirt',            2,3,'light','casual',20,42,0),
('Mustard Pleated Skirt',       2,17,'light','casual',18,35,0),
('Forest Green Trousers',       2,10,'medium','office',8,25,0),
('Rust Corduroy Pants',         2,13,'medium','casual',5,20,0),
('Camel Wide Leg Trousers',     2,12,'medium','office',10,25,0),
('Lavender Satin Skirt',        2,16,'light','party',18,32,0),
('Sky Blue Linen Shorts',       2,7,'light','casual',24,45,0),
('Coral Linen Trousers',        2,18,'light','casual',22,42,0);

-- ── OUTERWEAR (category_id = 3) ─────────────────────────────
INSERT INTO clothing_items (item_name,category_id,color_id,fabric_weight,style_type,min_temp_c,max_temp_c,is_waterproof) VALUES
('Camel Wool Coat',             3,12,'heavy','formal',-5,12,0),
('Camel Trench Coat',           3,12,'heavy','office',0,14,0),
('Black Trench Coat',           3,2,'heavy','formal',0,15,1),
('Black Leather Jacket',        3,2,'medium','party',8,22,0),
('Black Puffer Jacket',         3,2,'heavy','casual',-10,10,0),
('Navy Puffer Jacket',          3,6,'heavy','casual',-10,10,0),
('Olive Raincoat',              3,9,'medium','outdoor',5,22,1),
('Olive Military Jacket',       3,9,'medium','casual',8,22,0),
('Denim Jacket',                3,8,'medium','casual',10,22,0),
('Charcoal Blazer',             3,5,'medium','office',10,25,0),
('Navy Blazer',                 3,6,'medium','office',10,25,0),
('Cream Knit Cardigan',         3,3,'medium','casual',12,22,0),
('Burgundy Wool Blazer',        3,14,'heavy','party',5,18,0),
('Forest Green Parka',          3,10,'heavy','outdoor',-10,10,1),
('Beige Linen Blazer',          3,11,'light','formal',18,30,0),
('Mustard Duster Coat',         3,17,'medium','casual',10,22,0);

-- ── FOOTWEAR (category_id = 4) ──────────────────────────────
INSERT INTO clothing_items (item_name,category_id,color_id,fabric_weight,style_type,min_temp_c,max_temp_c,is_waterproof) VALUES
('White Sneakers',              4,1,'light','casual',10,45,0),
('White Mule Heels',            4,1,'light','party',15,38,0),
('Black Heels',                 4,2,'light','party',10,40,0),
('Black Oxford Shoes',          4,2,'medium','formal',0,35,0),
('Black Chelsea Boots',         4,2,'medium','office',0,20,0),
('Black Strappy Sandals',       4,2,'light','party',22,42,0),
('Camel Ankle Boots',           4,12,'medium','casual',2,18,0),
('Camel Block Heel Sandals',    4,12,'light','casual',22,42,0),
('Navy Loafers',                4,6,'light','office',10,35,0),
('Beige Strappy Sandals',       4,11,'light','casual',25,45,0),
('Olive Combat Boots',          4,9,'heavy','outdoor',-5,18,1),
('Rust Block Heels',            4,13,'medium','party',10,28,0),
('Cream Ballet Flats',          4,3,'light','casual',15,38,0),
('Grey Running Sneakers',       4,4,'light','sport',5,35,0),
('Burgundy Loafers',            4,14,'medium','office',5,25,0);

-- ── ACCESSORIES (category_id = 5) ────────────────────────────
INSERT INTO clothing_items (item_name,category_id,color_id,fabric_weight,style_type,min_temp_c,max_temp_c,is_waterproof) VALUES
('Black Leather Belt',          5,2,'light','formal',0,45,0),
('Black Leather Tote Bag',      5,2,'medium','office',0,45,0),
('Camel Scarf',                 5,12,'medium','casual',0,15,0),
('Navy Baseball Cap',           5,6,'light','casual',15,45,0),
('Cream Wide Brim Hat',         5,3,'light','casual',22,45,0),
('Charcoal Wool Beanie',        5,5,'heavy','casual',-10,12,0),
('Mustard Gold Hoop Earrings',  5,17,'light','party',0,45,0),
('Black Sunglasses',            5,2,'light','outdoor',18,45,0),
('Lavender Silk Scarf',         5,16,'light','formal',10,30,0),
('Olive Crossbody Bag',         5,9,'medium','casual',0,45,0),
('Blush Mini Bag',              5,15,'light','party',0,45,0),
('Beige Straw Hat',             5,11,'light','casual',25,45,0);

-- ==============================================================
-- SEED: skin_tone_colors  (what colors flatter each skin tone)
-- ==============================================================
INSERT INTO skin_tone_colors (skin_tone, preferred_color_family, avoid_color_family) VALUES
-- Fair skin: looks great in jewel tones, deep colors, soft pastels
('fair', 'Soft',    'Neutral'),
('fair', 'Blue',    NULL),
('fair', 'Warm',    NULL),
('fair', 'Bright',  NULL),
-- Light skin: versatile — most families work
('light', 'Neutral', NULL),
('light', 'Blue',    NULL),
('light', 'Soft',    NULL),
('light', 'Earth',   NULL),
-- Medium skin: earth tones, warm colors, bright
('medium', 'Earth',  NULL),
('medium', 'Warm',   NULL),
('medium', 'Bright', NULL),
('medium', 'Neutral', NULL),
-- Olive skin: greens, earth, warm tones are beautiful
('olive', 'Earth',   NULL),
('olive', 'Warm',    NULL),
('olive', 'Blue',    NULL),
('olive', 'Neutral', NULL),
-- Tan skin: bright colors, white, bold earth tones pop
('tan', 'Bright',  NULL),
('tan', 'Neutral', NULL),
('tan', 'Earth',   NULL),
('tan', 'Warm',    NULL),
-- Deep skin: bold brights, rich earth tones, jewel tones
('deep', 'Bright', NULL),
('deep', 'Warm',   NULL),
('deep', 'Earth',  NULL),
('deep', 'Soft',   NULL);

-- ==============================================================
-- SEED: color_compatibility  (CORRECTED — pairs normalized, no duplicates)
-- Rule: color_id_1 < color_id_2 always
-- Score: 1=okay, 2=good, 3=great
-- ==============================================================
INSERT INTO color_compatibility (color_id_1, color_id_2, compatibility_score) VALUES
-- ─── White (1) with others ───
(1,2,3),   -- White + Black
(1,3,3),   -- White + Cream
(1,6,3),   -- White + Navy
(1,7,3),   -- White + Sky Blue
(1,8,3),   -- White + Denim Blue
(1,9,3),   -- White + Olive
(1,10,3),  -- White + Forest Green
(1,11,3),  -- White + Beige
(1,12,3),  -- White + Camel
(1,13,3),  -- White + Rust
(1,14,3),  -- White + Burgundy
(1,15,3),  -- White + Blush Pink
(1,16,3),  -- White + Lavender
(1,17,3),  -- White + Mustard
(1,18,3),  -- White + Coral

-- ─── Black (2) with others ───
(2,4,3),   -- Black + Light Grey
(2,5,3),   -- Black + Charcoal
(2,6,3),   -- Black + Navy
(2,7,3),   -- Black + Sky Blue
(2,8,3),   -- Black + Denim Blue
(2,9,3),   -- Black + Olive
(2,13,3),  -- Black + Rust
(2,14,3),  -- Black + Burgundy
(2,15,3),  -- Black + Blush Pink
(2,16,3),  -- Black + Lavender
(2,17,3),  -- Black + Mustard
(2,18,3),  -- Black + Coral

-- ─── Cream (3) with others ───
(3,7,2),   -- Cream + Sky Blue
(3,6,3),   -- Cream + Navy
(3,8,3),   -- Cream + Denim Blue
(3,9,3),   -- Cream + Olive
(3,10,3),  -- Cream + Forest Green
(3,11,3),  -- Cream + Beige
(3,12,3),  -- Cream + Camel
(3,15,3),  -- Cream + Blush Pink
(3,16,2),  -- Cream + Lavender

-- ─── Light Grey (4) with others ───
(4,6,3),   -- Light Grey + Navy
(4,9,2),   -- Light Grey + Olive
(4,14,3),  -- Light Grey + Burgundy

-- ─── Charcoal (5) with others ───
(5,6,3),   -- Charcoal + Navy
(5,13,2),  -- Charcoal + Rust
(5,14,2),  -- Charcoal + Burgundy

-- ─── Navy (6) with others ───
(6,11,3),  -- Navy + Beige
(6,12,3),  -- Navy + Camel
(6,17,2),  -- Navy + Mustard
(6,18,2),  -- Navy + Coral

-- ─── Sky Blue (7) with others ───
(7,11,2),  -- Sky Blue + Beige

-- ─── Denim Blue (8) with others ───
(8,11,3),  -- Denim + Beige
(8,13,2),  -- Denim + Rust

-- ─── Olive (9) with others ───
(9,11,3),  -- Olive + Beige
(9,12,3),  -- Olive + Camel
(9,13,2),  -- Olive + Rust

-- ─── Forest Green (10) with others ───
(10,11,3), -- Forest + Beige
(10,12,3), -- Forest + Camel

-- ─── Beige (11) with others ───
(11,12,3), -- Beige + Camel
(11,17,2), -- Beige + Mustard
(11,18,2), -- Beige + Coral

-- ─── Camel (12) with others ───
(12,13,2), -- Camel + Rust
(12,14,2), -- Camel + Burgundy

-- ─── Rust (13) with others ───
(13,14,2), -- Rust + Burgundy
(13,17,2), -- Rust + Mustard

-- ─── Burgundy (14) with others ───
(14,16,2), -- Burgundy + Lavender

-- ─── Blush Pink (15) with others ───
(15,16,3); -- Blush + Lavender

-- ==============================================================
-- ✅ DATABASE SETUP COMPLETE
-- ==============================================================
-- Quick verification queries (optional — run after setup):
--   SELECT COUNT(*) AS total_items FROM clothing_items;          -- should be 100+
--   SELECT COUNT(*) AS total_pairs FROM color_compatibility;     -- should be ~60
--   SELECT COUNT(*) AS total_colors FROM colors;                 -- should be 18
--
-- 🔎 To check if two colors are compatible (any order), use:
--   SELECT compatibility_score
--   FROM color_compatibility
--   WHERE color_id_1 = LEAST(:c1, :c2)
--     AND color_id_2 = GREATEST(:c1, :c2);
-- ==============================================================