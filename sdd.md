# SDD — El Buen Taco POS (v2.0 · detallado)

**Specification-Driven Development Document**
Tacos de Guisado · "El Buen Taco" — Punto de Venta para taquería estilo buffet

| Campo | Valor |
|-------|-------|
| Proyecto | El Buen Taco POS |
| Versión | 2.0 (expandida e investigada) |
| Fecha | Junio 2026 |
| Stack | React 18 + Vite + Capacitor · Spring Boot 3.5.x (Java 21) · MariaDB 11.4 LTS |
| Modelo de negocio | Taquería buffet — conteo de tacos por mesa |
| Modalidad | Cloud · offline-first · móvil-first |
| Metodología | Spec-Driven Development (SDD) |

> **Nota de versión de stack (investigada, jun-2026).** Pediste **Spring Boot 3**, y se respeta: se fija **Spring Boot 3.5.x** (última línea 3.x con soporte OSS hasta jun-2026) sobre **Java 21 LTS** para aprovechar *virtual threads* (Project Loom). Existe ya Spring Boot 4.0/4.1 (sobre Spring Framework 7, Java 17+), recomendado para proyectos nuevos; la migración 3.5 → 4.x es viable a futuro (principal fricción: Jackson 2→3). Se deja documentada como decisión D-12. MariaDB **11.4 LTS** es la serie de soporte largo vigente.

---

## Tabla de contenido

1. Visión, contexto y glosario
2. Actores, roles y permisos (RBAC)
3. Reglas de negocio (las del modelo buffet)
4. Arquitectura del sistema
5. Decisiones de arquitectura (ADR)
6. Modelo de dominio y base de datos (MariaDB)
7. Especificación funcional (9 capabilities, SHALL + Gherkin)
8. Contrato de API REST v1 (detallado)
9. Tiempo real (WebSocket/STOMP)
10. Motor offline-first y sincronización
11. Impresión térmica (ESC/POS, BT y red)
12. Seguridad
13. Frontend React (estructura, pantallas, estado)
14. Backend Spring Boot (estructura, paquetes, dependencias)
15. Requisitos no funcionales
16. Sistema de diseño (tokens de marca)
17. Observabilidad, respaldos y despliegue
18. Plan de implementación por fases
19. Estrategia de pruebas
20. Criterios de aceptación del MVP
21. Roadmap post-MVP
22. Riesgos y mitigaciones

---

## 1. Visión, contexto y glosario

### 1.1 Problema

"El Buen Taco" es una taquería de **guisados y asados** donde los comensales consumen tacos de forma continua durante su estancia (estilo buffet/al gusto). El mesero necesita **anotar con un solo toque** cada taco que toma cada persona, asignarlo a la **mesa** del grupo y, al final, **imprimir la cuenta conjunta o dividida** por comensal.

Los POS de restaurante tradicionales (flujo comanda→cocina por platillo, monitor de cocina, modificadores) son **excesivos** para este modelo: aquí la operación es un **conteo rápido y repetido de unidades**, no un despacho de órdenes a cocina. Esta diferencia es la que justifica un sistema propio en lugar de adaptar uno genérico (lección tomada de los cursos de Soft Restaurant 11: la rigidez de "área de impresión obligatoria por producto" y el flujo de comandero no encajan con el buffet).

### 1.2 Objetivos medibles

| # | Objetivo | Métrica de éxito |
|---|----------|------------------|
| O1 | Captura ultrarrápida | < 100 ms de respuesta percibida por toque (UI optimista) |
| O2 | Cuenta conjunta/dividida | 100% de mesas cobrables en ambos modos |
| O3 | Impresión | Ticket en < 3 s desde "imprimir" |
| O4 | Tiempo real | Cambio visible en otro dispositivo < 1 s con red |
| O5 | Resiliencia | 0 ventas perdidas tras corte de internet |
| O6 | Móvil | APK funcional en Android 9+ |

### 1.3 Alcance del MVP

**Incluye:** captura de tacos por mesa, comensales/asientos, cuenta conjunta y dividida, impresión térmica, roles, turnos y corte, reportes básicos, bitácora, operación offline y sync en tiempo real.

**Fuera de alcance (fase 2+):** CFDI/timbrado SAT (se deja folio + campo RFC), inventario/costeo, delivery (Uber/DiDi/Rappi), monitor de cocina (no aplica al buffet), programa de lealtad, multi-sucursal.

### 1.4 Glosario

| Término | Definición |
|---------|------------|
| **Línea (OrderLine)** | Registro de un taco/producto anotado. Evento inmutable con UUID |
| **Mesa (Table)** | Lugar físico donde se sienta un grupo. Contenedor de líneas |
| **Comensal/Asiento (Seat)** | Persona dentro de una mesa, para dividir cuenta |
| **Cuenta (Bill)** | Documento de cobro: conjunta (toda la mesa) o dividida (por asiento) |
| **Folio** | Consecutivo único de cuenta cobrada, para control administrativo |
| **Turno (Shift)** | Periodo de caja entre apertura y corte |
| **Tally** | Conteo por incremento de un toque |
| **Idempotente** | Operación que repetida produce el mismo resultado (no duplica) |

---

## 2. Actores, roles y permisos (RBAC)

### 2.1 Actores

- **Mesero:** anda con celular entre mesas, anota tacos.
- **Cajero:** opera en caja (tablet/PC), cobra, imprime, cierra turno.
- **Administrador:** dueño/encargado; configura catálogo, usuarios y ve reportes.

### 2.2 Matriz de permisos

| Acción | Mesero | Cajero | Admin |
|--------|:---:|:---:|:---:|
| Login por PIN | ✅ | ✅ | ✅ |
| Abrir mesa | ✅ | ✅ | ✅ |
| Anotar/anular taco | ✅ | ✅ | ✅ |
| Definir comensales | ✅ | ✅ | ✅ |
| Ver cuenta | ✅ | ✅ | ✅ |
| Dividir cuenta | ❌ | ✅ | ✅ |
| Cobrar / asignar folio | ❌ | ✅ | ✅ |
| Imprimir / reimprimir | ✅* | ✅ | ✅ |
| Reabrir cuenta | ❌ | ✅ | ✅ |
| Abrir/cerrar turno | ❌ | ✅ | ✅ |
| Corregir turno | ❌ | ❌ | ✅ |
| CRUD catálogo | ❌ | ❌ | ✅ |
| CRUD usuarios | ❌ | ❌ | ✅ |
| Ver reportes/bitácora | ❌ | parcial | ✅ |

\* El mesero puede imprimir la **cuenta para el cliente** (precuenta), pero no cobrar.

---

## 3. Reglas de negocio

Estas reglas son las que dan forma al dominio y deben implementarse como invariantes.

- **RN-01** Una mesa solo puede tener **una cuenta abierta** a la vez (la mesa); las cuentas divididas se generan al momento de cobrar.
- **RN-02** El **precio se congela** en el momento de anotar el taco (`unit_price` en la línea), no al cobrar. Cambiar el catálogo no altera cuentas vivas.
- **RN-03** Una línea **nunca se borra**; se **anula** (`voided=true`) y queda en bitácora. El total ignora las anuladas.
- **RN-04** El **total de una mesa** = Σ(`unit_price` × `qty`) de líneas no anuladas.
- **RN-05** Al **pagar** una cuenta se asigna **folio consecutivo único**, hora y forma de pago; la cuenta queda **inmutable**.
- **RN-06** Una cuenta cerrada solo puede **reabrirse antes del cierre de turno**, y la reapertura se audita.
- **RN-07** Al **dividir**, las líneas atribuidas a un asiento van a su cuenta; las líneas **sin asiento** (compartidas) se reparten equitativo o manual.
- **RN-08** La **suma de las cuentas divididas** debe ser **exactamente igual** al total de la mesa (sin centavos perdidos: el reparto ajusta el último para cuadrar).
- **RN-09** No se puede **cerrar turno** con mesas en estado `OCCUPIED` o cuentas `OPEN` sin resolver (aviso obligatorio).
- **RN-10** El **folio** es global y monotónico por sucursal; nunca se reutiliza aunque se cancele una cuenta.
- **RN-11** Toda operación de captura es **idempotente por UUID** generado en el cliente.
- **RN-12** Una mesa `PAID` se libera a `FREE` y queda lista para un nuevo grupo (sin arrastrar líneas).

---

## 4. Arquitectura del sistema

### 4.1 Vista de contenedores (C4 nivel 2)

```
┌──────────────────────────────────────────────────────────────┐
│                         DISPOSITIVOS                           │
│  ┌────────────────┐   ┌────────────────┐   ┌───────────────┐  │
│  │ Celular mesero │   │ Tablet/PC caja │   │ Panel admin   │  │
│  │ (APK Capacitor)│   │ (PWA/navegador)│   │ (navegador)   │  │
│  └───────┬────────┘   └───────┬────────┘   └──────┬────────┘  │
└──────────┼────────────────────┼───────────────────┼───────────┘
           │   HTTPS REST + WSS (STOMP)              │
           └────────────────────┴───────────────────┘
                                │
                 ┌──────────────▼───────────────┐
                 │   API GATEWAY / REVERSE PROXY │  (Nginx/Traefik, TLS)
                 └──────────────┬───────────────┘
                                │
              ┌─────────────────▼──────────────────┐
              │      SPRING BOOT 3.5 (Java 21)      │
              │  ┌──────────────────────────────┐  │
              │  │ Controllers (REST + WS)      │  │
              │  │ Services (@Transactional)    │  │
              │  │ Repositories (Spring Data)   │  │
              │  │ Security (JWT, RBAC)         │  │
              │  │ Realtime (STOMP broker)      │  │
              │  │ Printing dispatch (TCP)      │  │
              │  └──────────────────────────────┘  │
              └─────────────────┬──────────────────┘
                                │ JDBC (HikariCP)
                       ┌────────▼─────────┐
                       │   MariaDB 11.4   │
                       └────────┬─────────┘
                                │ dump/binlog
                       ┌────────▼─────────┐
                       │ Respaldo externo │ (S3/disco)
                       └──────────────────┘
```

### 4.2 Topología de impresión

```
Caja (tablet/PC) ──TCP 9100──> Impresora térmica de red (ESC/POS)
Celular mesero  ──Bluetooth──> Impresora térmica BT (precuenta)
```
El backend puede además ofrecer un endpoint que arme el payload ESC/POS y lo envíe a una impresora IP fija de cocina/caja, para reimpresiones centralizadas.


---

## 5. Decisiones de arquitectura (ADR)

| ID | Decisión | Justificación | Consecuencia |
|----|----------|---------------|--------------|
| **D-1** | Conteo como **log de eventos**, no contador mutable | Deshacer puntual, atribución por comensal, auditoría | Más filas, pero volumen trivial (cientos/día) |
| **D-2** | **Offline-first** con cola local | La venta no se detiene sin internet | Requiere reconciliación e idempotencia |
| **D-3** | **Idempotencia por UUID del cliente** | Reenvíos tras reconexión no duplican | El cliente genera el id; backend hace upsert |
| **D-4** | **Last-write-wins por timestamp** (no CRDT) | El POS no es edición colaborativa de un doc; cada línea es independiente. CRDT sería sobre-ingeniería | Conflictos raros y simples de resolver |
| **D-5** | **Dexie.js** sobre IndexedDB | API promesa, *live queries*, reduce ~70% el código vs IndexedDB crudo | Dependencia ligera |
| **D-6** | **Capacitor** (no React Native) | Reutiliza el mismo código web; un solo equipo | Animaciones no 100% nativas (aceptable para POS) |
| **D-7** | **WebSocket/STOMP** para tiempo real | Empuja cambios de mesa a todos los dispositivos | Manejar reconexión del socket |
| **D-8** | **JWT** corto + refresh | Sin estado en servidor, escala simple | Rotar y revocar en logout |
| **D-9** | **Flyway** para migraciones | Esquema versionado y reproducible | Disciplina de migraciones incrementales |
| **D-10** | **Virtual threads** (Java 21) en Tomcat | Alta concurrencia barata para I/O | `spring.threads.virtual.enabled=true` |
| **D-11** | **DECIMAL** para dinero, nunca float | Evita errores de redondeo en cuentas | Usar `BigDecimal` en Java |
| **D-12** | Fijar **Spring Boot 3.5.x** (no 4.x) | Requisito del cliente; 3.5 con soporte OSS | Plan de migración a 4.x documentado en roadmap |
| **D-13** | **SQLite nativo opcional** en móvil (Capacitor) a futuro | Mejor que IndexedDB para datasets grandes | MVP usa Dexie/IndexedDB; SQLite es optimización |

---

## 6. Modelo de dominio y base de datos (MariaDB 11.4)

### 6.1 Diagrama entidad-relación

```
users ──────< order_lines >────── products
  │  (waiter)      │ (seat opc.)
  │                ▼
  │             seats ──< tables
  │                          │
shifts ──< bills >───────────┘
            │  (1 cuenta → N bill_lines → N order_lines)
        bill_lines
audit_log (transversal)
printers (config de impresión)
```

### 6.2 DDL completo (con índices y constraints)

```sql
CREATE DATABASE elbuentaco
  CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE elbuentaco;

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
```

### 6.3 Función de folio atómico (evita duplicados bajo concurrencia)

```sql
-- Dentro de la transacción de pago:
START TRANSACTION;
UPDATE folio_counter SET next_folio = next_folio + 1 WHERE id = 1;
SELECT next_folio - 1 AS assigned_folio FROM folio_counter WHERE id = 1;
-- ... insertar bill con assigned_folio ...
COMMIT;
```

### 6.4 Seed del catálogo (menú real del negocio)

```sql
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
```

### 6.5 Vistas útiles

```sql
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
```


---

## 7. Especificación funcional (capabilities)

Cada requisito usa lenguaje **SHALL** + escenarios `GIVEN/WHEN/THEN`.

### 7.1 auth-roles

**REQ-AUTH-1 — Acceso por PIN.** El sistema SHALL autenticar con PIN numérico, devolviendo un JWT con el rol.
- GIVEN un mesero con PIN registrado
- WHEN ingresa su PIN
- THEN recibe token con permisos de captura AND queda como autor de sus líneas

**REQ-AUTH-2 — Autorización por rol.** El sistema SHALL aplicar la matriz RBAC (§2.2) en backend (403) y ocultar acciones no permitidas en la UI.

**REQ-AUTH-3 — Expiración y cierre.** El sistema SHALL expirar el token y permitir cerrar sesión, invalidando el refresh.

### 7.2 table-management

**REQ-TBL-1 — Apertura.** El sistema SHALL abrir una mesa por número registrando mesero y hora; pasa a `OCCUPIED`.

**REQ-TBL-2 — Comensales.** El sistema SHALL permitir definir N asientos (opcional) para habilitar división.
- GIVEN una mesa abierta
- WHEN el mesero indica 3 comensales
- THEN se crean 3 asientos seleccionables

**REQ-TBL-3 — Cierre y reuso.** El sistema SHALL liberar la mesa a `FREE` al pagarse, sin arrastrar líneas (RN-12).

**REQ-TBL-4 — Estado visible.** El sistema SHALL exponer el estado y total vivo de cada mesa para el grid.

### 7.3 order-capture

**REQ-ORD-1 — Conteo por toque.** El sistema SHALL registrar una línea por toque, congelando el precio (RN-02).
- GIVEN la mesa 7 abierta
- WHEN el mesero toca "Bistec" 4 veces
- THEN se crean 4 líneas AND el conteo muestra "Bistec ×4"

**REQ-ORD-2 — Deshacer/anular.** El sistema SHALL anular (no borrar) una línea, con autor y hora en bitácora (RN-03).

**REQ-ORD-3 — Atribución a comensal.** El sistema SHALL permitir asignar una línea a un asiento; si no, pertenece a la mesa.

**REQ-ORD-4 — Idempotencia.** El sistema SHALL aceptar el UUID del cliente y, si ya existe, no duplicar (RN-11).
- GIVEN una línea con UUID X ya registrada
- WHEN llega de nuevo el mismo UUID X
- THEN el servidor responde 200 con la línea existente, sin crear otra

### 7.4 menu-catalog

**REQ-CAT-1 — CRUD.** El admin SHALL crear, editar y desactivar productos (nombre, precio, categoría, orden).

**REQ-CAT-2 — Captura rápida.** El sistema SHALL exponer productos activos agrupados por categoría para botones grandes.

**REQ-CAT-3 — Integridad histórica.** El sistema SHALL conservar el precio en las líneas ya capturadas aunque cambie el catálogo (RN-02).

### 7.5 billing-checkout

**REQ-BILL-1 — Cálculo.** El total SHALL ser Σ(unit_price×qty) de líneas no anuladas (RN-04).
- GIVEN mesa con 4 bistec ($28) y 2 refrescos ($25)
- WHEN el cajero abre la cuenta
- THEN el total es $162.00

**REQ-BILL-2 — Cobro y folio.** El sistema SHALL asignar folio único, forma de pago y hora al pagar, dejando la cuenta inmutable (RN-05/10).

**REQ-BILL-3 — Reapertura.** El sistema SHALL permitir reabrir antes del cierre de turno, auditando (RN-06).

**REQ-BILL-4 — Cancelación.** El sistema SHALL permitir cancelar una cuenta con motivo, sin reutilizar el folio.

### 7.6 bill-split

**REQ-SPLIT-1 — Conjunta o separada.** El sistema SHALL cobrar la mesa como una cuenta o dividir por comensal (RN-07).
- GIVEN líneas atribuidas a 3 comensales
- WHEN el cajero divide
- THEN se generan 3 cuentas con total propio

**REQ-SPLIT-2 — Reparto de compartidos.** El sistema SHALL repartir líneas sin asiento equitativa o manualmente, y la suma de cuentas SHALL igualar el total de la mesa al centavo (RN-08).
- GIVEN 2 refrescos sin asiento en mesa de 2
- WHEN se divide con reparto equitativo
- THEN cada cuenta recibe $25 AND la suma = total de la mesa

### 7.7 ticket-printing

**REQ-PRINT-1 — Cuenta.** El sistema SHALL imprimir desglose, cantidades, total, mesa, fecha y folio en ESC/POS.

**REQ-PRINT-2 — Separados.** El sistema SHALL imprimir un ticket por cada cuenta dividida.

**REQ-PRINT-3 — Canales.** El sistema SHALL soportar impresión por red (TCP 9100) y Bluetooth (móvil).

**REQ-PRINT-4 — Reimpresión.** El sistema SHALL reimprimir sin generar nuevo folio (RN-10).

**REQ-PRINT-5 — Precuenta.** El sistema SHALL permitir al mesero imprimir una precuenta no fiscal (sin folio de cobro).

### 7.8 offline-sync

**REQ-SYNC-1 — Operación offline.** El sistema SHALL permitir abrir mesas y capturar sin red, encolando localmente.
- GIVEN el dispositivo sin conexión
- WHEN el mesero anota tacos
- THEN se guardan en la cola local AND se muestra "N pendientes"

**REQ-SYNC-2 — Reconciliación idempotente.** El sistema SHALL drenar la cola al reconectar, en orden, sin duplicar (RN-11).

**REQ-SYNC-3 — Tiempo real.** El sistema SHALL reflejar cambios de mesa entre dispositivos < 1 s con red (WebSocket).

**REQ-SYNC-4 — Versionado de protocolo.** Cada ítem de la cola SHALL incluir versión de esquema, para que el servidor maneje clientes desactualizados tras offline prolongado.

**REQ-SYNC-5 — Resolución de conflictos.** Ante divergencia, el sistema SHALL aplicar last-write-wins por `client_ts` a nivel de línea (D-4).

### 7.9 shift-reports

**REQ-RPT-1 — Turno y corte.** El cajero SHALL abrir/cerrar turno; el corte SHALL totalizar por forma de pago y calcular faltante/sobrante.

**REQ-RPT-2 — Bloqueo de cierre.** El sistema SHALL impedir cerrar turno con mesas ocupadas/cuentas abiertas, avisando (RN-09).

**REQ-RPT-3 — Reportes.** El sistema SHALL ofrecer ventas por mesero y productos más vendidos.

**REQ-RPT-4 — Bitácora.** El sistema SHALL registrar anulaciones, reaperturas, cancelaciones y correcciones de turno.

---

## 8. Contrato de API REST v1

Base: `/api/v1` · Auth: `Authorization: Bearer <JWT>` · `Content-Type: application/json` · Errores: RFC 7807 (problem+json)

### 8.1 Tabla de endpoints

| Método | Ruta | Rol | Idempotente |
|--------|------|-----|:---:|
| POST | `/auth/login` | público | — |
| POST | `/auth/refresh` | público | — |
| POST | `/auth/logout` | auth | — |
| GET | `/products` | auth | sí |
| POST | `/products` | admin | no |
| PUT | `/products/{id}` | admin | sí |
| DELETE | `/products/{id}` | admin | sí (desactiva) |
| GET | `/tables` | auth | sí |
| POST | `/tables/{id}/open` | auth | sí |
| POST | `/tables/{id}/seats` | auth | sí |
| POST | `/tables/{id}/lines` | auth | **sí (UUID)** |
| POST | `/lines/{uuid}/void` | auth | sí |
| GET | `/tables/{id}/bill` | cajero | sí |
| POST | `/tables/{id}/bill/split` | cajero | no |
| POST | `/bills/{id}/print` | auth | sí |
| POST | `/bills/{id}/pay` | cajero | no |
| POST | `/bills/{id}/reopen` | cajero | no |
| POST | `/bills/{id}/cancel` | cajero | no |
| POST | `/shifts/open` | cajero | no |
| POST | `/shifts/{id}/close` | cajero | no |
| GET | `/reports/sales?date=` | admin | sí |
| GET | `/reports/top-products?date=` | admin | sí |
| GET | `/audit?from=&to=` | admin | sí |
| POST | `/sync/batch` | auth | **sí** |

### 8.2 Ejemplo — anotar taco (idempotente)

```http
POST /api/v1/tables/7/lines
Authorization: Bearer <jwt>

{
  "id": "b3f1c2a8-9d4e-4f2a-8c11-7e6d5a4b3c21",
  "productId": 9,
  "seatId": null,
  "qty": 1,
  "clientTs": 1750620131000
}
```
```json
// 201 Created  (200 si el UUID ya existía → idempotente)
{
  "id": "b3f1c2a8-9d4e-4f2a-8c11-7e6d5a4b3c21",
  "tableId": 7, "productId": 9, "productName": "Bistec",
  "unitPrice": 28.00, "qty": 1, "voided": false,
  "createdAt": "2026-06-22T19:42:11Z"
}
```

### 8.3 Ejemplo — sincronización por lotes (drenar cola offline)

```http
POST /api/v1/sync/batch
{
  "schemaVersion": 1,
  "operations": [
    {"type":"OPEN_TABLE","tableId":7,"clientTs":1750620100000},
    {"type":"ADD_LINE","id":"uuid-1","tableId":7,"productId":9,"qty":1,"clientTs":1750620131000},
    {"type":"VOID_LINE","id":"uuid-1","clientTs":1750620140000}
  ]
}
```
```json
// 200 OK — resultado por operación (idempotente)
{
  "results": [
    {"ref":"OPEN_TABLE:7","status":"APPLIED"},
    {"ref":"uuid-1","status":"APPLIED"},
    {"ref":"uuid-1:void","status":"APPLIED"}
  ],
  "serverTime": "2026-06-22T19:43:02Z"
}
```

### 8.4 Ejemplo — dividir cuenta

```http
POST /api/v1/tables/7/bill/split
{
  "mode": "BY_SEAT",
  "sharedDistribution": "EQUAL"   // EQUAL | MANUAL
}
```
```json
{
  "bills": [
    {"seatId":1,"label":"Persona 1","total":84.00,"folio":1201},
    {"seatId":2,"label":"Persona 2","total":53.00,"folio":1202},
    {"seatId":3,"label":"Persona 3","total":25.00,"folio":1203}
  ],
  "sumCheck": 162.00
}
```

### 8.5 Formato de error (RFC 7807)

```json
{
  "type":"https://elbuentaco/errors/forbidden",
  "title":"Acción no permitida para el rol",
  "status":403,
  "detail":"El rol WAITER no puede cobrar cuentas",
  "instance":"/api/v1/bills/55/pay"
}
```

---

## 9. Tiempo real (WebSocket / STOMP)

```
Endpoint:   /ws   (SockJS fallback)
Protocolo:  STOMP sobre Spring WebSocket
Topics:
  /topic/tables                → altas/cambios de estado de mesas (grid)
  /topic/tables/{id}           → líneas de una mesa concreta
  /topic/shift                 → apertura/cierre de turno
Mensajes (servidor → cliente):
  LINE_ADDED   { line, tableTotal }
  LINE_VOIDED  { lineId, tableTotal }
  TABLE_STATE  { tableId, status, total }
  BILL_PAID    { tableId, folio }
```

El cliente se **suscribe** al abrir una mesa y al ver el grid. Tras un cobro, el servidor emite `BILL_PAID` y `TABLE_STATE=FREE`. Reconexión automática con *backoff* exponencial; mientras tanto, el cliente sigue en modo optimista/offline.


---

## 10. Motor offline-first y sincronización

Basado en prácticas verificadas de 2026 (Dexie.js + cola en IndexedDB + endpoints idempotentes + LWW por timestamp). El POS **no es edición colaborativa**, así que NO se usan CRDTs: cada línea es un evento independiente y last-write-wins por `client_ts` basta (D-4).

### 10.1 Principios

1. **Local-first reads:** la UI lee siempre de Dexie/IndexedDB, nunca espera a la red para renderizar.
2. **Optimistic writes:** cada toque escribe local y muestra el resultado al instante; la mutación se encola.
3. **Background sync:** al volver la red, se drena la cola en orden.
4. **Idempotencia:** el `id` (UUID) viaja desde el cliente; el servidor hace upsert.
5. **Versionado de protocolo:** cada operación lleva `schemaVersion` para tolerar clientes viejos.

### 10.2 Esquema local (Dexie)

```ts
// db.ts
import Dexie, { Table } from 'dexie';

export interface LocalLine {
  id: string;            // UUID (idempotencia)
  tableId: number;
  seatId: number | null;
  productId: number;
  qty: number;
  unitPrice: number;
  clientTs: number;
  voided: boolean;
  syncState: 'PENDING' | 'SYNCED' | 'ERROR';
}
export interface SyncOp {
  ref: string;           // uuid o "OPEN_TABLE:7"
  type: 'OPEN_TABLE'|'ADD_LINE'|'VOID_LINE'|'CLOSE_TABLE';
  payload: unknown;
  schemaVersion: number;
  createdAt: number;
  attempts: number;
}

export class PosDB extends Dexie {
  lines!: Table<LocalLine, string>;
  queue!: Table<SyncOp, string>;
  constructor() {
    super('elbuentaco');
    this.version(1).stores({
      lines: 'id, tableId, syncState',
      queue: 'ref, type, createdAt'
    });
  }
}
export const db = new PosDB();
```

### 10.3 Flujo de captura optimista

```ts
async function addTaco(tableId: number, productId: number, seatId: number|null, price: number) {
  const line: LocalLine = {
    id: crypto.randomUUID(),
    tableId, seatId, productId, qty: 1, unitPrice: price,
    clientTs: Date.now(), voided: false, syncState: 'PENDING'
  };
  await db.lines.add(line);                 // 1) escribe local (UI ya reacciona via liveQuery)
  await enqueue({ ref: line.id, type: 'ADD_LINE', payload: line, schemaVersion: 1,
                  createdAt: Date.now(), attempts: 0 });
  drainQueue();                             // 2) intenta enviar; si no hay red, queda PENDING
}
```

### 10.4 Drenado de la cola (con reintentos y manejo de errores)

```ts
let draining = false;
async function drainQueue() {
  if (draining || !navigator.onLine) return;
  draining = true;
  try {
    const ops = await db.queue.orderBy('createdAt').toArray();
    for (const op of ops) {
      try {
        const res = await api.post('/sync/batch', { schemaVersion: 1, operations: [op.payload] });
        if (res.ok) {
          await db.queue.delete(op.ref);
          await db.lines.update(op.ref, { syncState: 'SYNCED' });
        }
      } catch (e: any) {
        if (e.status >= 400 && e.status < 500) {   // error de cliente: no reintentar
          await db.queue.delete(op.ref);
          await db.lines.update(op.ref, { syncState: 'ERROR' });
        } // 5xx / red: se deja en cola para el próximo intento
      }
    }
  } finally { draining = false; }
}
window.addEventListener('online', drainQueue);
setInterval(drainQueue, 15000);             // respaldo por si 'online' no dispara
```

> **Nota sobre `navigator.onLine`:** es poco fiable (da falsos positivos). El sistema verifica conectividad real con un *ping* ligero al backend (`GET /health`) antes de considerar que hay red.

### 10.5 Resolución de conflictos

- Conflicto típico: dos dispositivos anotan en la misma mesa. Como cada línea tiene UUID propio, **no hay colisión**: ambas se insertan.
- Conflicto real (mismo UUID con estado distinto, p.ej. una anulación llegó antes que el alta por reordenamiento): se aplica **last-write-wins por `client_ts`**; la anulación con `client_ts` mayor gana.
- El servidor expone `serverTime` para que el cliente detecte desfases de reloj y los corrija.

### 10.6 Observabilidad de la sync

- **Profundidad de cola** (`queue.count()`): si nunca baja, hay rechazo persistente del servidor.
- **Latencia offline→sync** (`syncedAt − createdAt`): indica si el background sync realmente dispara.
- Badge en UI: "En línea · sincronizado" / "Sin conexión · N pendientes".

---

## 11. Impresión térmica (ESC/POS)

Investigado (jun-2026). Dos rutas según dispositivo:

### 11.1 Móvil (mesero) — Bluetooth

Plugin recomendado: **`capacitor-thermal-printer`** (Malik12tree) — encoder ESC/POS de alto nivel, Android e iOS.

```ts
import { CapacitorThermalPrinter } from 'capacitor-thermal-printer';

await CapacitorThermalPrinter.connect({ address: macImpresora });
await CapacitorThermalPrinter.begin()
  .align('center').bold().doubleWidth()
  .text('EL BUEN TACO\n').clearFormatting()
  .text('Tacos de Guisado\n')
  .align('left')
  .text('Mesa 7   Folio 1201\n')
  .text('--------------------------------\n')
  .text('4 Bistec          $112.00\n')
  .text('2 Refresco         $50.00\n')
  .text('--------------------------------\n')
  .align('right').bold().text('TOTAL  $162.00\n').clearFormatting()
  .align('center').text('Gracias por su visita\n')
  .cutPaper().write();
```

Alternativa: `@capacitor-community/bluetooth-le` + `thermal-printer-encoder` (más bajo nivel, control fino de bytes ESC/POS).

### 11.2 Caja — impresora de red (TCP 9100)

El backend Spring Boot arma el payload ESC/POS y lo envía por socket a la IP de la impresora. Esto centraliza reimpresiones y no depende del navegador.

```java
// PrintService.java (esquema)
public void printNetwork(String ip, int port, byte[] escposPayload) {
    try (Socket s = new Socket(ip, port);
         OutputStream out = s.getOutputStream()) {
        out.write(escposPayload);
        out.flush();
    } catch (IOException e) { throw new PrintException("No se pudo imprimir", e); }
}
```

### 11.3 Plantilla de ticket

| Bloque | Contenido |
|--------|-----------|
| Encabezado | Logo/nombre "EL BUEN TACO", "Tacos de Guisado" |
| Meta | Mesa, folio, fecha/hora, mesero, nº personas |
| Detalle | qty · producto · importe (alineado, fuente monoespaciada) |
| Total | TOTAL en doble alto/ancho |
| Pie | Forma de pago, "Gracias por su visita" |
| (Fase 2) | QR de facturación CFDI |

Ancho: 32 caracteres (papel 58 mm) o 48 (80 mm), configurable por impresora (`printers.width_chars`).

---

## 12. Seguridad

| Aspecto | Medida |
|---------|--------|
| Contraseñas/PIN | **BCrypt** (nunca texto plano). PIN de 4–6 dígitos por usuario |
| Sesión | **JWT** firmado (HS256/RS256), expiración corta + refresh token rotatorio |
| Autorización | **RBAC** server-side por endpoint (Spring Security `@PreAuthorize`) |
| Transporte | **HTTPS/TLS** obligatorio; HSTS en el proxy |
| CORS | Lista blanca de orígenes (dominio app + localhost dev) |
| Inyección | Spring Data JPA parametrizado; validación Bean Validation en DTOs |
| Rate limiting | En `/auth/login` para frenar fuerza bruta de PIN |
| Auditoría | `audit_log` de toda acción sensible con usuario y timestamp |
| Datos en reposo | MariaDB con cifrado de tablas opcional; respaldos cifrados |
| Secretos | Variables de entorno / vault, nunca en el repo |

### 12.1 Configuración Spring Security (esquema)

```java
@Configuration @EnableMethodSecurity
public class SecurityConfig {
  @Bean
  SecurityFilterChain chain(HttpSecurity http) throws Exception {
    http.csrf(c -> c.disable())                       // API stateless + JWT
        .cors(Customizer.withDefaults())
        .sessionManagement(s -> s.sessionCreationPolicy(STATELESS))
        .authorizeHttpRequests(a -> a
            .requestMatchers("/api/v1/auth/**","/ws/**","/actuator/health").permitAll()
            .anyRequest().authenticated())
        .addFilterBefore(jwtFilter, UsernamePasswordAuthenticationFilter.class);
    return http.build();
  }
}
// En servicios: @PreAuthorize("hasRole('CASHIER')") sobre pay(), close(), etc.
```


---

## 13. Frontend React

### 13.1 Stack y dependencias

| Pieza | Elección | Versión objetivo |
|-------|----------|------------------|
| Framework | React | 18.x |
| Build | Vite | 5.x |
| Lenguaje | TypeScript | 5.x |
| Móvil | Capacitor | 6.x |
| Estado UI | Zustand | 4.x |
| Estado servidor | TanStack Query | 5.x |
| Offline DB | Dexie.js | 4.x |
| Tiempo real | @stomp/stompjs + SockJS | — |
| Impresión | capacitor-thermal-printer | — |
| Estilos | Tailwind CSS | 3.x (tokens de marca §16) |
| Router | React Router | 6.x |
| Formularios | React Hook Form + Zod | — |
| Pruebas | Vitest + Testing Library + Playwright | — |

### 13.2 Estructura de carpetas

```
src/
├── app/                  # bootstrap, providers, router
├── features/
│   ├── auth/             # login PIN, guardas de rol
│   ├── tables/           # grid de mesas, apertura
│   ├── capture/          # pantalla de captura +1, comensales
│   ├── billing/          # cuenta, cobro
│   ├── split/            # división de cuenta
│   ├── printing/         # servicio ESC/POS BT
│   ├── shift/            # turno y corte
│   └── admin/            # catálogo, usuarios, reportes
├── shared/
│   ├── api/              # cliente REST (axios/fetch), tipos
│   ├── db/               # Dexie (db.ts), cola de sync
│   ├── realtime/         # STOMP client, hooks
│   ├── ui/               # componentes (Button, Tile, Badge)
│   └── design/           # tokens, tema Tailwind
└── main.tsx
```

### 13.3 Pantallas (detalle)

| # | Pantalla | Elementos clave |
|---|----------|-----------------|
| 1 | **Login PIN** | Teclado numérico grande, marca naranja, error claro |
| 2 | **Mesas (grid)** | Tarjetas con color por estado, total y conteo en badge, borde punteado si hay pendientes |
| 3 | **Captura** | Pestañas por categoría (Guisado/Asada/Extras/Bebidas/Postres), botones +1 (≥64px), selector de comensal activo, contador en vivo, botón deshacer, chip de conexión |
| 4 | **Cuenta** | Desglose, total destacado, "Imprimir conjunta" / "Dividir" |
| 5 | **División** | Tabs por comensal, líneas arrastrables/asignables, reparto de compartidos (equitativo/manual), verificación de suma |
| 6 | **Cobro** | Forma de pago, folio asignado, imprimir, cerrar mesa |
| 7 | **Turno/Corte** | Abrir/cerrar, totales por forma de pago, efectivo declarado, faltante/sobrante |
| 8 | **Admin** | CRUD catálogo, usuarios, reportes (ventas, top productos), bitácora |

### 13.4 Configuración Capacitor

```json
// capacitor.config.json
{
  "appId": "ai.ccsoft.elbuentaco",
  "appName": "El Buen Taco",
  "webDir": "dist",
  "server": { "androidScheme": "https" },
  "plugins": {
    "CapacitorThermalPrinter": {},
    "BluetoothLe": { "displayStrings": { "scanning": "Buscando impresora..." } }
  }
}
```

Permisos Android (AndroidManifest): `BLUETOOTH_SCAN` (neverForLocation), `BLUETOOTH_CONNECT`, `INTERNET`. `compileSdk`/`targetSdk` ≥ 34.

---

## 14. Backend Spring Boot 3.5

### 14.1 Dependencias (Maven)

```xml
<parent>
  <groupId>org.springframework.boot</groupId>
  <artifactId>spring-boot-starter-parent</artifactId>
  <version>3.5.11</version>           <!-- última 3.x con soporte OSS -->
</parent>
<properties><java.version>21</java.version></properties>

<dependencies>
  <dependency><groupId>org.springframework.boot</groupId>
    <artifactId>spring-boot-starter-web</artifactId></dependency>
  <dependency><groupId>org.springframework.boot</groupId>
    <artifactId>spring-boot-starter-data-jpa</artifactId></dependency>
  <dependency><groupId>org.springframework.boot</groupId>
    <artifactId>spring-boot-starter-security</artifactId></dependency>
  <dependency><groupId>org.springframework.boot</groupId>
    <artifactId>spring-boot-starter-validation</artifactId></dependency>
  <dependency><groupId>org.springframework.boot</groupId>
    <artifactId>spring-boot-starter-websocket</artifactId></dependency>
  <dependency><groupId>org.springframework.boot</groupId>
    <artifactId>spring-boot-starter-actuator</artifactId></dependency>
  <dependency><groupId>org.mariadb.jdbc</groupId>
    <artifactId>mariadb-java-client</artifactId></dependency>
  <dependency><groupId>org.flywaydb</groupId>
    <artifactId>flyway-mysql</artifactId></dependency>
  <dependency><groupId>io.jsonwebtoken</groupId>
    <artifactId>jjwt-api</artifactId><version>0.12.x</version></dependency>
</dependencies>
```

### 14.2 Estructura de paquetes

```
ai.ccsoft.elbuentaco
├── config/         # Security, WebSocket, Cors, OpenApi
├── auth/           # controller, service, jwt
├── product/        # entity, repo, service, controller, dto
├── table/          # mesas y asientos
├── order/          # order_lines (captura), sync batch
├── billing/        # bills, split, pago, folio
├── printing/       # ESC/POS builder + dispatch TCP
├── shift/          # turnos y corte
├── report/         # reportes y bitácora
└── common/         # excepciones, RFC7807, auditoría
```

### 14.3 application.yml (esquema)

```yaml
spring:
  datasource:
    url: jdbc:mariadb://localhost:3306/elbuentaco
    username: ${DB_USER}
    password: ${DB_PASS}
    hikari: { maximum-pool-size: 20 }
  jpa:
    hibernate.ddl-auto: validate          # el esquema lo maneja Flyway
    properties.hibernate.dialect: org.hibernate.dialect.MariaDBDialect
  flyway: { enabled: true }
  threads:
    virtual: { enabled: true }            # virtual threads (Java 21)
server:
  port: 8080
app:
  jwt: { secret: ${JWT_SECRET}, access-ttl: 900, refresh-ttl: 1209600 }
  cors: { allowed-origins: "https://app.elbuentaco.mx,http://localhost:5173" }
```

### 14.4 Entidad JPA de ejemplo (precio congelado, BigDecimal)

```java
@Entity @Table(name = "order_lines")
public class OrderLine {
  @Id private String id;                       // UUID del cliente
  @ManyToOne private TableEntity table;
  @ManyToOne private Seat seat;                // nullable
  @ManyToOne private Product product;
  private short qty;
  @Column(precision = 10, scale = 2)
  private BigDecimal unitPrice;                // congelado (RN-02)
  @ManyToOne private User waiter;
  private boolean voided;
  private Long clientTs;
  @CreationTimestamp private Instant createdAt;
}
```

---

## 15. Requisitos no funcionales

| Categoría | Requisito |
|-----------|-----------|
| Rendimiento | Toque < 100 ms (UI optimista); API p95 < 200 ms con red |
| Concurrencia | Virtual threads; soportar ≥ 30 dispositivos simultáneos |
| Disponibilidad offline | Captura indefinida sin red; reconciliación al volver |
| Integridad | Folios únicos atómicos; dinero en DECIMAL/BigDecimal |
| Seguridad | BCrypt, JWT, RBAC, HTTPS, rate limit en login |
| Auditoría | Toda acción sensible registrada |
| Compatibilidad | Android 9+ / iOS 14+ / navegador moderno |
| i18n/l10n | MXN, `es-MX`, utf8mb4 |
| Accesibilidad | WCAG AA; botones ≥ 44px; alto contraste |
| Respaldos | Dump diario + binlog; restauración probada |
| Mantenibilidad | Cobertura de pruebas ≥ 70% en servicios críticos |

---

## 16. Sistema de diseño (tokens de marca)

Derivado del logo (naranja **`#FF741F`**, negro, blanco) y del menú real.

```css
:root{
  --brand-orange:#FF741F; --brand-black:#1A1A1A; --brand-white:#FFFFFF;
  --orange-50:#FFF3EB; --orange-300:#FFA866; --orange-500:#FF741F;
  --orange-600:#E8631A; --orange-700:#C44E12;
  --bg:#FAF7F4; --surface:#FFFFFF; --surface-2:#F2EEE9;
  --border:#E3DCD3; --text:#1A1A1A; --text-muted:#6B6259;
  --success:#2E9E5B; --warning:#E0A82E; --danger:#D64545; --info:#2E73C4;
  --radius-md:14px; --radius-lg:22px; --radius-pill:999px;
  --shadow-1:0 1px 3px rgba(196,78,18,.08);
  --shadow-2:0 6px 16px rgba(196,78,18,.14);
}
```

**Estados de mesa por color:** libre = crema · ocupada = naranja · impresa = amarillo (`--warning`) · pagada = verde (`--success`) · sin sincronizar = borde azul punteado.

**Pestañas por categoría:** Guisado = naranja · Asada = `--orange-700` · Extras = `--orange-300` · Bebidas = `--info` · Postres = `--success`.

**Reglas:** botones de captura ≥ 64px; números tabulares en totales; naranja sólido solo en login/encabezados (no fondos completos, fatiga en turnos largos); texto negro sobre crema; sombras cálidas, nunca negras.

---

## 17. Observabilidad, respaldos y despliegue

### 17.1 Observabilidad
- **Actuator** + Micrometer: `/actuator/health`, métricas de JVM, HikariCP, latencia HTTP.
- Métrica de negocio: profundidad de cola de sync por dispositivo (expuesta por el cliente vía telemetría opcional).
- Logs estructurados (JSON) para auditoría y depuración.

### 17.2 Respaldos (lección de los cursos: el negocio es dueño de su información)
- `mysqldump`/`mariabackup` **diario** a almacenamiento externo (S3-compatible o disco fuera del servidor).
- **binlog** activado para *point-in-time recovery*.
- Restauración **probada** periódicamente (un respaldo no verificado no es respaldo).

### 17.3 Despliegue
```
Docker Compose:
  - mariadb:11.4         (volumen persistente + backup sidecar)
  - backend (Spring Boot, jar / imagen)
  - nginx/traefik        (TLS, reverse proxy, /api y /ws)
Frontend:
  - web: build estático servido por el proxy o CDN
  - móvil: APK/IPA vía `npx cap build`
CI/CD:
  - build + test + imagen; migraciones Flyway al desplegar
```

---

## 18. Plan de implementación por fases

### Fase 0 — Setup (semana 1)
- [ ] Repos backend/frontend, CI básico
- [ ] Docker Compose (MariaDB), Flyway con migración inicial + seed del menú
- [ ] Scaffold React+Vite+Capacitor+Tailwind con tokens de marca

### Fase 1 — Fundaciones (semanas 2-3)
- [ ] Entidades JPA + repos + migraciones
- [ ] Auth PIN→JWT, RBAC, guardas en frontend
- [ ] CRUD de catálogo (admin)
- [ ] Cliente REST + tipos compartidos

### Fase 2 — Mesas y captura (semanas 4-5)
- [ ] Grid de mesas con estado y total vivo
- [ ] Abrir mesa, definir comensales
- [ ] Captura +1 idempotente (UUID) con UI optimista
- [ ] Deshacer/anular con bitácora; atribución a comensal
- [ ] Dexie + cola local + indicador de conexión

### Fase 3 — Cuenta, división, impresión (semanas 6-7)
- [ ] Cálculo de cuenta desde el log
- [ ] Conjunta + división por comensal + reparto de compartidos (cuadre al centavo)
- [ ] ESC/POS: BT (móvil) y TCP (caja), reimpresión, precuenta
- [ ] Cobro con folio atómico, reapertura, cancelación

### Fase 4 — Sync, tiempo real, turnos, reportes (semanas 8-9)
- [ ] `/sync/batch` idempotente + drenado + LWW + versionado
- [ ] WebSocket/STOMP: grid y mesa en tiempo real, reconexión
- [ ] Turno/corte con bloqueo por mesas abiertas
- [ ] Reportes (ventas por mesero, top productos), bitácora

### Fase 5 — Endurecimiento y builds (semana 10)
- [ ] Pruebas E2E (mesero→cajero) y de sync offline (modo avión)
- [ ] Rate limiting, HTTPS, respaldos probados
- [ ] Build Android (APK firmado) e iOS
- [ ] Manual de operación + capacitación

---

## 19. Estrategia de pruebas

| Nivel | Herramienta | Qué cubre |
|-------|-------------|-----------|
| Unitario backend | JUnit 5 + Mockito | Servicios: cálculo de total, división, folio atómico |
| Integración backend | Spring Boot Test + Testcontainers (MariaDB) | Repos, migraciones, transacciones |
| Contrato API | Spring REST Docs / OpenAPI | Esquema de endpoints |
| Unitario frontend | Vitest + Testing Library | Componentes, hooks de captura |
| Sync offline | Playwright (modo offline) | Captura sin red → reconexión sin duplicar |
| E2E | Playwright | Flujo mesero→cajero→impresión |
| Carga | k6/Gatling | 30 dispositivos, ráfagas de captura |

**Casos críticos a probar explícitamente:** idempotencia (reenviar mismo UUID), cuadre exacto de división, no perder ventas tras corte de red, no cerrar turno con mesas abiertas, folios únicos bajo concurrencia.

---

## 20. Criterios de aceptación del MVP

1. Un mesero abre mesa, anota tacos con un toque y el total se actualiza en vivo (< 100 ms percibido).
2. La captura funciona en modo avión y sincroniza sin duplicar al reconectar.
3. Dos dispositivos ven la misma mesa actualizarse en tiempo real (< 1 s) con red.
4. El cajero cobra la mesa conjunta **o** dividida por comensal; la suma de divididas iguala el total al centavo.
5. Se imprime ticket por BT (móvil) y por red (caja); se puede reimprimir sin nuevo folio.
6. Cada anulación, reapertura y cancelación queda en bitácora.
7. El cierre de turno produce corte por forma de pago y bloquea si hay mesas abiertas.
8. La app compila y corre como APK en Android 9+.

---

## 21. Roadmap post-MVP

| Prioridad | Épica | Notas |
|-----------|-------|-------|
| Alta | **CFDI 4.0 / timbrado SAT** | Folio ya existe; integrar PAC y QR en ticket (aprovecha tu expertise phpCfdi/SAT) |
| Alta | **SQLite nativo** en móvil (Capacitor) | Mejor que IndexedDB para historiales grandes |
| Media | **Inventario ligero** | Descontar insumos por receta (modelo del Cap. 3 del curso) |
| Media | **Multi-sucursal** | `branch_id` en folios y reportes |
| Media | **Migración a Spring Boot 4** | Spring Framework 7, Java 25; principal fricción Jackson 2→3 |
| Baja | **Delivery** | Canales Uber/DiDi/Rappi con intermediario de pagos |
| Baja | **Lealtad / clientes frecuentes** | Catálogo de clientes con teléfono (modelo del Cap. 5) |
| Baja | **Analytics** | Panel de tendencias de venta |

---

## 22. Riesgos y mitigaciones

| Riesgo | Impacto | Mitigación |
|--------|---------|------------|
| Reloj de dispositivo desfasado afecta LWW | Conflictos mal resueltos | Usar `serverTime` para corregir desfase; `client_ts` solo como desempate |
| Impresoras BT con compatibilidad variable | Tickets no salen | Estandarizar modelo de impresora; fallback a impresión por red |
| Cola de sync que no drena | Ventas "atrapadas" | Métrica de profundidad + alerta + reintento con backoff |
| `navigator.onLine` poco fiable | Falsos "en línea" | Ping real a `/health` antes de drenar |
| Pérdida de datos del servidor | Catastrófico | Respaldos diarios + binlog + restauración probada |
| Spring Boot 3.5 fin de soporte OSS | CVEs sin parche | Plan de migración a 4.x en roadmap; o soporte extendido |
| Fuerza bruta de PIN | Acceso indebido | Rate limit + bloqueo temporal + PIN de longitud suficiente |

---

*SDD v2.0 · El Buen Taco POS · React 18 + Capacitor · Spring Boot 3.5 (Java 21) · MariaDB 11.4 · Investigado y detallado en junio 2026. Derivado de los contextos del curso Soft Restaurant 11, el menú del negocio y la identidad de marca "El Buen Taco".*
