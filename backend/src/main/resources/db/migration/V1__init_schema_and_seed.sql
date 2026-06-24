-- El Buen Taco POS — V1 baseline schema + seed (Phase 0)
-- Verbatim from sdd.md §6.2 DDL + §6.4 seed + §6.5 views.
-- The schema (DATABASE elbuentaco) is created by docker-compose MARIADB_DATABASE;
-- Flyway connects to the existing DB, so NO CREATE DATABASE statement here.

-- ─────────────── Usuarios y seguridad ───────────────
CREATE TABLE users (
  id          BIGINT AUTO_INCREMENT PRIMARY KEY,
  name        VARCHAR(80)  NOT NULL,
  pin_hash    VARCHAR(255) NOT NULL,          -- BCrypt(PIN)
  role        ENUM('WAITER','CASHIER','ADMIN') NOT NULL,
  active      BOOLEAN NOT NULL DEFAULT TRUE,
  created_at  TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at  TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
) ENGINE=InnoDB;

-- ─────────────── Catálogo ───────────────
CREATE TABLE products (
  id          BIGINT AUTO_INCREMENT PRIMARY KEY,
  name        VARCHAR(80)  NOT NULL,
  price       DECIMAL(10,2) NOT NULL CHECK (price >= 0),
  category    ENUM('GUISADO','ASADA','EXTRA','BEBIDA','POSTRE') NOT NULL,
  active      BOOLEAN NOT NULL DEFAULT TRUE,
  sort_order  INT NOT NULL DEFAULT 0,
  created_at  TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  INDEX idx_prod_cat (category, active, sort_order)
) ENGINE=InnoDB;

-- ─────────────── Mesas y comensales ───────────────
CREATE TABLE tables (
  id          BIGINT AUTO_INCREMENT PRIMARY KEY,
  number      INT NOT NULL UNIQUE,
  status      ENUM('FREE','OCCUPIED','PRINTED','PAID') NOT NULL DEFAULT 'FREE',
  opened_by   BIGINT NULL,
  opened_at   TIMESTAMP NULL,
  guests      SMALLINT NULL,                  -- nº de comensales declarado
  CONSTRAINT fk_tbl_user FOREIGN KEY (opened_by) REFERENCES users(id),
  INDEX idx_tbl_status (status)
) ENGINE=InnoDB;

CREATE TABLE seats (
  id          BIGINT AUTO_INCREMENT PRIMARY KEY,
  table_id    BIGINT NOT NULL,
  label       VARCHAR(40) NOT NULL,           -- "Persona 1"
  CONSTRAINT fk_seat_tbl FOREIGN KEY (table_id) REFERENCES tables(id) ON DELETE CASCADE,
  INDEX idx_seat_tbl (table_id)
) ENGINE=InnoDB;

-- ─────────────── Log de líneas (idempotente) ───────────────
CREATE TABLE order_lines (
  id          CHAR(36) PRIMARY KEY,           -- UUID generado por el cliente
  table_id    BIGINT NOT NULL,
  seat_id     BIGINT NULL,                    -- NULL = compartido / de la mesa
  product_id  BIGINT NOT NULL,
  qty         SMALLINT NOT NULL DEFAULT 1 CHECK (qty <> 0),
  unit_price  DECIMAL(10,2) NOT NULL,         -- precio congelado (RN-02)
  waiter_id   BIGINT NOT NULL,
  voided      BOOLEAN NOT NULL DEFAULT FALSE,
  voided_by   BIGINT NULL,
  voided_at   TIMESTAMP NULL,
  client_ts   BIGINT NOT NULL,                -- epoch ms del cliente (LWW)
  created_at  TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_ol_tbl  FOREIGN KEY (table_id)   REFERENCES tables(id),
  CONSTRAINT fk_ol_seat FOREIGN KEY (seat_id)    REFERENCES seats(id),
  CONSTRAINT fk_ol_prod FOREIGN KEY (product_id) REFERENCES products(id),
  CONSTRAINT fk_ol_usr  FOREIGN KEY (waiter_id)  REFERENCES users(id),
  INDEX idx_ol_table (table_id, voided),
  INDEX idx_ol_created (created_at)
) ENGINE=InnoDB;

-- ─────────────── Turnos ───────────────
CREATE TABLE shifts (
  id          BIGINT AUTO_INCREMENT PRIMARY KEY,
  opened_by   BIGINT NOT NULL,
  opened_at   TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  closed_at   TIMESTAMP NULL,
  total_cash  DECIMAL(12,2) NOT NULL DEFAULT 0,
  total_card  DECIMAL(12,2) NOT NULL DEFAULT 0,
  total_transfer DECIMAL(12,2) NOT NULL DEFAULT 0,
  total_other DECIMAL(12,2) NOT NULL DEFAULT 0,
  declared_cash DECIMAL(12,2) NULL,           -- efectivo declarado en corte
  difference  DECIMAL(12,2) NULL,             -- faltante/sobrante
  CONSTRAINT fk_shift_user FOREIGN KEY (opened_by) REFERENCES users(id),
  INDEX idx_shift_open (closed_at)
) ENGINE=InnoDB;

-- ─────────────── Cuentas ───────────────
CREATE TABLE bills (
  id          BIGINT AUTO_INCREMENT PRIMARY KEY,
  table_id    BIGINT NOT NULL,
  shift_id    BIGINT NOT NULL,
  scope       ENUM('FULL','SPLIT') NOT NULL,
  seat_id     BIGINT NULL,                    -- si es cuenta dividida
  folio       BIGINT NOT NULL,                -- consecutivo (RN-05/10)
  subtotal    DECIMAL(12,2) NOT NULL,
  total       DECIMAL(12,2) NOT NULL,
  paid_with   ENUM('CASH','CARD','TRANSFER','OTHER') NULL,
  status      ENUM('OPEN','PRINTED','PAID','CANCELLED') NOT NULL DEFAULT 'OPEN',
  printed_at  TIMESTAMP NULL,
  paid_at     TIMESTAMP NULL,
  cancelled_reason VARCHAR(160) NULL,
  created_at  TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE KEY uk_folio (folio),
  CONSTRAINT fk_bill_tbl   FOREIGN KEY (table_id) REFERENCES tables(id),
  CONSTRAINT fk_bill_shift FOREIGN KEY (shift_id) REFERENCES shifts(id),
  CONSTRAINT fk_bill_seat  FOREIGN KEY (seat_id)  REFERENCES seats(id),
  INDEX idx_bill_shift (shift_id, status)
) ENGINE=InnoDB;

CREATE TABLE bill_lines (
  id            BIGINT AUTO_INCREMENT PRIMARY KEY,
  bill_id       BIGINT NOT NULL,
  order_line_id CHAR(36) NOT NULL,
  share_factor  DECIMAL(6,4) NOT NULL DEFAULT 1.0000,  -- para reparto de compartidos
  CONSTRAINT fk_bl_bill FOREIGN KEY (bill_id)       REFERENCES bills(id) ON DELETE CASCADE,
  CONSTRAINT fk_bl_ol   FOREIGN KEY (order_line_id) REFERENCES order_lines(id),
  INDEX idx_bl_bill (bill_id)
) ENGINE=InnoDB;

-- ─────────────── Folios (secuencia atómica) ───────────────
CREATE TABLE folio_counter (
  id          TINYINT PRIMARY KEY DEFAULT 1,
  next_folio  BIGINT NOT NULL DEFAULT 1,
  CHECK (id = 1)
) ENGINE=InnoDB;
INSERT INTO folio_counter (id, next_folio) VALUES (1, 1);

-- ─────────────── Impresoras ───────────────
CREATE TABLE printers (
  id          BIGINT AUTO_INCREMENT PRIMARY KEY,
  name        VARCHAR(60) NOT NULL,
  type        ENUM('NETWORK','BLUETOOTH') NOT NULL,
  address     VARCHAR(80) NOT NULL,           -- IP:puerto o MAC
  width_chars SMALLINT NOT NULL DEFAULT 32,   -- 32 (58mm) o 48 (80mm)
  is_default  BOOLEAN NOT NULL DEFAULT FALSE
) ENGINE=InnoDB;

-- ─────────────── Bitácora ───────────────
CREATE TABLE audit_log (
  id          BIGINT AUTO_INCREMENT PRIMARY KEY,
  user_id     BIGINT NOT NULL,
  action      VARCHAR(60) NOT NULL,           -- VOID_LINE, REOPEN_BILL, FIX_SHIFT, ...
  entity      VARCHAR(40) NOT NULL,
  entity_id   VARCHAR(40) NOT NULL,
  detail      JSON NULL,
  created_at  TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_audit_user FOREIGN KEY (user_id) REFERENCES users(id),
  INDEX idx_audit_created (created_at),
  INDEX idx_audit_action (action)
) ENGINE=InnoDB;

-- ─────────────── Seed: catálogo (21 productos) §6.4 ───────────────
INSERT INTO products (name, price, category, sort_order) VALUES
  -- Tacos de guisado
  ('Tacos de guisado',       25.00,'GUISADO',1),
  ('Taco de chile relleno',  28.00,'GUISADO',2),
  ('Taco de mole con pollo', 28.00,'GUISADO',3),
  ('Tostada de pata',        28.00,'GUISADO',4),
  ('Moreliana',              25.00,'GUISADO',5),
  ('Gordita de tierritas',   28.00,'GUISADO',6),
  ('Gordita de queso',       25.00,'GUISADO',7),
  -- Tacos de asada
  ('Longaniza',              28.00,'ASADA',1),
  ('Bistec',                 28.00,'ASADA',2),
  ('Suadero',                28.00,'ASADA',3),
  ('Milanesa',               28.00,'ASADA',4),
  -- Extras
  ('Huevo',                  10.00,'EXTRA',1),
  ('Queso',                  10.00,'EXTRA',2),
  ('Nopales',                10.00,'EXTRA',3),
  -- Bebidas
  ('Refresco',               25.00,'BEBIDA',1),
  ('Agua de fruta 500ml',    20.00,'BEBIDA',2),
  ('Café de olla',           20.00,'BEBIDA',3),
  ('Jugo de naranja',        35.00,'BEBIDA',4),
  ('Cerveza',                45.00,'BEBIDA',5),
  -- Postres
  ('Flan tradicional',       30.00,'POSTRE',1),
  ('Pastel de elote',        35.00,'POSTRE',2);

-- ─────────────── Vistas útiles §6.5 ───────────────

-- Total vivo por mesa (líneas no anuladas)
CREATE VIEW v_table_totals AS
SELECT t.id AS table_id, t.number,
       COALESCE(SUM(ol.unit_price * ol.qty),0) AS total,
       COUNT(ol.id) AS line_count
FROM tables t
LEFT JOIN order_lines ol ON ol.table_id = t.id AND ol.voided = FALSE
GROUP BY t.id, t.number;

-- Productos más vendidos del día
CREATE VIEW v_top_products_today AS
SELECT p.name, SUM(ol.qty) AS units, SUM(ol.unit_price*ol.qty) AS revenue
FROM order_lines ol
JOIN products p ON p.id = ol.product_id
WHERE ol.voided = FALSE AND DATE(ol.created_at) = CURDATE()
GROUP BY p.id, p.name
ORDER BY units DESC;
