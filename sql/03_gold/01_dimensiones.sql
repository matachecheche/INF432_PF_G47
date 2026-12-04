/* ============================================================================
   INF432 · Proyecto final · Grupo 47
   03_gold/01_dimensiones.sql

   Capa ORO · 13 dimensiones conformadas.
   · Clave sustituta IDENTITY en todas (nunca se expone la clave del origen).
   · Miembro desconocido con clave -1 en todas (las FK de los hechos nunca
     quedan NULL: si algo no se resuelve, apunta a -1).
   · dim_producto es SCD TIPO 2 (versionado por fecha de vigencia).
   · El resto son SCD TIPO 1 (se sobrescribe el atributo).
   · dim_territorio y dim_producto se conforman con MAS DE UNA fuente.
   ============================================================================ */
USE INF432_PF_G47;
GO
SET NOCOUNT ON;
GO

/* --------------------------- 1. dim_fecha --------------------------------- */
IF OBJECT_ID(N'Oro.dim_fecha', N'U') IS NULL
CREATE TABLE Oro.dim_fecha (
    fecha_key       INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_oro_dim_fecha PRIMARY KEY,
    fecha           DATE          NOT NULL,
    anio            SMALLINT      NOT NULL,
    trimestre       TINYINT       NOT NULL,
    mes             TINYINT       NOT NULL,
    nombre_mes      NVARCHAR(12)  NOT NULL,
    anio_mes        CHAR(7)       NOT NULL,
    dia             TINYINT       NOT NULL,
    dia_semana      TINYINT       NOT NULL,   -- 1 = lunes ... 7 = domingo
    nombre_dia      NVARCHAR(12)  NOT NULL,
    es_fin_semana   BIT           NOT NULL,
    semana_iso      TINYINT       NOT NULL,
    anio_iso        SMALLINT      NOT NULL,
    semana_inicio   DATE          NOT NULL,   -- lunes de esa semana
    mes_inicio      DATE          NOT NULL,
    es_ultimo_dia_mes BIT         NOT NULL,
    es_feriado      BIT           NOT NULL,
    nombre_feriado  NVARCHAR(100) NULL,
    CONSTRAINT UQ_oro_dim_fecha_fecha UNIQUE (fecha)
);
GO

/* ------------------------- 2. dim_producto (SCD2) ------------------------- */
IF OBJECT_ID(N'Oro.dim_producto', N'U') IS NULL
CREATE TABLE Oro.dim_producto (
    producto_key      INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_oro_dim_producto PRIMARY KEY,
    product_id        INT           NOT NULL,          -- clave de negocio
    product_number    NVARCHAR(25)  NOT NULL,
    product_name      NVARCHAR(60)  NOT NULL,
    categoria         NVARCHAR(60)  NOT NULL,          -- de ProductCategory
    subcategoria      NVARCHAR(60)  NOT NULL,          -- de ProductSubcategory
    color             NVARCHAR(20)  NULL,
    talla             NVARCHAR(10)  NULL,
    linea             NVARCHAR(20)  NULL,
    clase             NVARCHAR(20)  NULL,
    estilo            NVARCHAR(20)  NULL,
    precio_lista      DECIMAL(19,4) NOT NULL,
    costo_estandar    DECIMAL(19,4) NOT NULL,
    dias_fabricacion  INT           NOT NULL,
    estado_venta      VARCHAR(20)   NOT NULL,
    es_fabricado      BIT           NOT NULL,
    es_producto_final BIT           NOT NULL,
    vigente_desde     DATE          NOT NULL,
    vigente_hasta     DATE          NOT NULL CONSTRAINT DF_oro_prod_hasta DEFAULT ('9999-12-31'),
    es_actual         BIT           NOT NULL CONSTRAINT DF_oro_prod_actual DEFAULT (1),
    version           INT           NOT NULL CONSTRAINT DF_oro_prod_ver DEFAULT (1),
    hash_atributos    VARBINARY(32) NOT NULL,
    CONSTRAINT UQ_oro_dim_producto_version UNIQUE (product_id, version)
);
GO

/* --------------------------- 3. dim_cliente ------------------------------- */
IF OBJECT_ID(N'Oro.dim_cliente', N'U') IS NULL
CREATE TABLE Oro.dim_cliente (
    cliente_key    INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_oro_dim_cliente PRIMARY KEY,
    customer_id    INT          NOT NULL,
    account_number NVARCHAR(15) NOT NULL,
    tipo_cliente   VARCHAR(20)  NOT NULL,
    territory_id   INT          NOT NULL,
    territorio     NVARCHAR(60) NOT NULL,
    pais           NVARCHAR(60) NOT NULL,
    fecha_registro DATE         NOT NULL,
    CONSTRAINT UQ_oro_dim_cliente_neg UNIQUE (customer_id)
);
GO

/* ------------------------- 4. dim_territorio ------------------------------ */
IF OBJECT_ID(N'Oro.dim_territorio', N'U') IS NULL
CREATE TABLE Oro.dim_territorio (
    territorio_key     INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_oro_dim_territorio PRIMARY KEY,
    territory_id       INT          NOT NULL,
    territory_name     NVARCHAR(60) NOT NULL,
    country_region_code CHAR(2)     NOT NULL,
    pais               NVARCHAR(60) NOT NULL,
    grupo_geografico   NVARCHAR(50) NOT NULL,   -- fuente operacional
    zona_comercial     NVARCHAR(40) NOT NULL,   -- fuente 2: plan comercial (Excel)
    gerencia_zona      NVARCHAR(40) NOT NULL,   -- fuente 2
    canal_prioritario  NVARCHAR(20) NOT NULL,   -- fuente 2
    CONSTRAINT UQ_oro_dim_territorio_neg UNIQUE (territory_id)
);
GO

/* --------------------------- 5. dim_canal --------------------------------- */
IF OBJECT_ID(N'Oro.dim_canal', N'U') IS NULL
CREATE TABLE Oro.dim_canal (
    canal_key         INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_oro_dim_canal PRIMARY KEY,
    online_order_flag SMALLINT     NOT NULL,   -- 0 = revendedor, 1 = online, -1 = desconocido
    canal_nombre      NVARCHAR(30) NOT NULL,
    canal_corto       NVARCHAR(12) NOT NULL,
    CONSTRAINT UQ_oro_dim_canal_neg UNIQUE (online_order_flag)
);
GO

/* -------------------------- 6. dim_vendedor ------------------------------- */
IF OBJECT_ID(N'Oro.dim_vendedor', N'U') IS NULL
CREATE TABLE Oro.dim_vendedor (
    vendedor_key       INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_oro_dim_vendedor PRIMARY KEY,
    business_entity_id INT           NOT NULL,
    territory_id       INT           NULL,
    territorio         NVARCHAR(60)  NULL,
    cuota_anual        DECIMAL(19,4) NULL,
    bono               DECIMAL(19,4) NOT NULL,
    pct_comision       DECIMAL(9,4)  NOT NULL,
    CONSTRAINT UQ_oro_dim_vendedor_neg UNIQUE (business_entity_id)
);
GO

/* --------------------------- 7. dim_oferta -------------------------------- */
IF OBJECT_ID(N'Oro.dim_oferta', N'U') IS NULL
CREATE TABLE Oro.dim_oferta (
    oferta_key       INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_oro_dim_oferta PRIMARY KEY,
    special_offer_id INT           NOT NULL,
    descripcion      NVARCHAR(255) NOT NULL,
    pct_descuento    DECIMAL(9,4)  NOT NULL,
    tipo             NVARCHAR(60)  NOT NULL,
    categoria        NVARCHAR(60)  NOT NULL,
    fecha_inicio     DATE          NOT NULL,
    fecha_fin        DATE          NOT NULL,
    min_qty          INT           NOT NULL,
    max_qty          INT           NULL,
    CONSTRAINT UQ_oro_dim_oferta_neg UNIQUE (special_offer_id)
);
GO

/* --------------------------- 8. dim_envio --------------------------------- */
IF OBJECT_ID(N'Oro.dim_envio', N'U') IS NULL
CREATE TABLE Oro.dim_envio (
    envio_key         INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_oro_dim_envio PRIMARY KEY,
    ship_method_id    INT           NOT NULL,
    nombre            NVARCHAR(60)  NOT NULL,
    tarifa_base       DECIMAL(19,4) NOT NULL,
    tarifa_por_unidad DECIMAL(19,4) NOT NULL,
    CONSTRAINT UQ_oro_dim_envio_neg UNIQUE (ship_method_id)
);
GO

/* ------------------------- 9. dim_ubicacion ------------------------------- */
IF OBJECT_ID(N'Oro.dim_ubicacion', N'U') IS NULL
CREATE TABLE Oro.dim_ubicacion (
    ubicacion_key INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_oro_dim_ubicacion PRIMARY KEY,
    location_id   INT           NOT NULL,
    nombre        NVARCHAR(60)  NOT NULL,
    tasa_costo    DECIMAL(19,4) NOT NULL,
    disponibilidad DECIMAL(8,2) NOT NULL,
    CONSTRAINT UQ_oro_dim_ubicacion_neg UNIQUE (location_id)
);
GO

/* -------------------------- 10. dim_moneda -------------------------------- */
IF OBJECT_ID(N'Oro.dim_moneda', N'U') IS NULL
CREATE TABLE Oro.dim_moneda (
    moneda_key    INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_oro_dim_moneda PRIMARY KEY,
    currency_code CHAR(3)      NOT NULL,
    nombre        NVARCHAR(60) NOT NULL,
    CONSTRAINT UQ_oro_dim_moneda_neg UNIQUE (currency_code)
);
GO

/* ---------------------- 11. dim_estado_pedido ----------------------------- */
IF OBJECT_ID(N'Oro.dim_estado_pedido', N'U') IS NULL
CREATE TABLE Oro.dim_estado_pedido (
    estado_key  INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_oro_dim_estado PRIMARY KEY,
    status_code TINYINT      NOT NULL,
    descripcion NVARCHAR(30) NOT NULL,
    CONSTRAINT UQ_oro_dim_estado_neg UNIQUE (status_code)
);
GO

/* -------------------------- 12. dim_motivo -------------------------------- */
IF OBJECT_ID(N'Oro.dim_motivo', N'U') IS NULL
CREATE TABLE Oro.dim_motivo (
    motivo_key      INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_oro_dim_motivo PRIMARY KEY,
    sales_reason_id INT          NOT NULL,
    nombre          NVARCHAR(60) NOT NULL,
    tipo            NVARCHAR(60) NOT NULL,
    CONSTRAINT UQ_oro_dim_motivo_neg UNIQUE (sales_reason_id)
);
GO

/* ---------------------- 13. dim_corrida_modelo ---------------------------- */
IF OBJECT_ID(N'Oro.dim_corrida_modelo', N'U') IS NULL
CREATE TABLE Oro.dim_corrida_modelo (
    corrida_key        INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_oro_dim_corrida PRIMARY KEY,
    codigo_corrida     NVARCHAR(60)  NOT NULL,
    algoritmo          NVARCHAR(40)  NOT NULL,
    version            NVARCHAR(20)  NOT NULL,
    decision           VARCHAR(4)    NOT NULL,
    serie              NVARCHAR(80)  NULL,
    fecha_entrenamiento DATETIME2(0) NOT NULL,
    semilla            INT           NOT NULL,
    horizonte          INT           NULL,
    parametros         NVARCHAR(1000) NOT NULL,
    metricas           NVARCHAR(1000) NOT NULL,
    notas              NVARCHAR(500) NULL,
    CONSTRAINT UQ_oro_dim_corrida_codigo UNIQUE (codigo_corrida)
);
GO

/* ---------------------------------------------------------------------------
   Miembros desconocidos (-1). Idempotente: solo se insertan si faltan.
   --------------------------------------------------------------------------- */
SET IDENTITY_INSERT Oro.dim_fecha ON;
IF NOT EXISTS (SELECT 1 FROM Oro.dim_fecha WHERE fecha_key = -1)
INSERT INTO Oro.dim_fecha (fecha_key, fecha, anio, trimestre, mes, nombre_mes, anio_mes, dia, dia_semana, nombre_dia,
                           es_fin_semana, semana_iso, anio_iso, semana_inicio, mes_inicio, es_ultimo_dia_mes, es_feriado, nombre_feriado)
VALUES (-1, '1900-01-01', 1900, 1, 1, N'Desconocido', '1900-01', 1, 1, N'Desconocido', 0, 1, 1900, '1900-01-01', '1900-01-01', 0, 0, NULL);
SET IDENTITY_INSERT Oro.dim_fecha OFF;
GO

SET IDENTITY_INSERT Oro.dim_producto ON;
IF NOT EXISTS (SELECT 1 FROM Oro.dim_producto WHERE producto_key = -1)
INSERT INTO Oro.dim_producto (producto_key, product_id, product_number, product_name, categoria, subcategoria,
        color, talla, linea, clase, estilo, precio_lista, costo_estandar, dias_fabricacion, estado_venta,
        es_fabricado, es_producto_final, vigente_desde, vigente_hasta, es_actual, version, hash_atributos)
VALUES (-1, -1, N'DESC', N'Producto desconocido', N'Desconocido', N'Desconocido', NULL, NULL, NULL, NULL, NULL,
        0, 0, 0, 'Desconocido', 0, 0, '1900-01-01', '9999-12-31', 1, 1, 0x00);
SET IDENTITY_INSERT Oro.dim_producto OFF;
GO

SET IDENTITY_INSERT Oro.dim_cliente ON;
IF NOT EXISTS (SELECT 1 FROM Oro.dim_cliente WHERE cliente_key = -1)
INSERT INTO Oro.dim_cliente (cliente_key, customer_id, account_number, tipo_cliente, territory_id, territorio, pais, fecha_registro)
VALUES (-1, -1, N'AW00000000', 'Desconocido', -1, N'Desconocido', N'Desconocido', '1900-01-01');
SET IDENTITY_INSERT Oro.dim_cliente OFF;
GO

SET IDENTITY_INSERT Oro.dim_territorio ON;
IF NOT EXISTS (SELECT 1 FROM Oro.dim_territorio WHERE territorio_key = -1)
INSERT INTO Oro.dim_territorio (territorio_key, territory_id, territory_name, country_region_code, pais, grupo_geografico,
                                zona_comercial, gerencia_zona, canal_prioritario)
VALUES (-1, -1, N'Desconocido', 'XX', N'Desconocido', N'Desconocido', N'Sin plan', N'Sin asignar', N'Sin definir');
SET IDENTITY_INSERT Oro.dim_territorio OFF;
GO

SET IDENTITY_INSERT Oro.dim_canal ON;
IF NOT EXISTS (SELECT 1 FROM Oro.dim_canal WHERE canal_key = -1)
INSERT INTO Oro.dim_canal (canal_key, online_order_flag, canal_nombre, canal_corto)
VALUES (-1, -1, N'Canal desconocido', N'Desconocido');
SET IDENTITY_INSERT Oro.dim_canal OFF;
GO

SET IDENTITY_INSERT Oro.dim_vendedor ON;
IF NOT EXISTS (SELECT 1 FROM Oro.dim_vendedor WHERE vendedor_key = -1)
INSERT INTO Oro.dim_vendedor (vendedor_key, business_entity_id, territory_id, territorio, cuota_anual, bono, pct_comision)
VALUES (-1, -1, NULL, N'Venta sin vendedor (autoservicio)', NULL, 0, 0);
SET IDENTITY_INSERT Oro.dim_vendedor OFF;
GO

SET IDENTITY_INSERT Oro.dim_oferta ON;
IF NOT EXISTS (SELECT 1 FROM Oro.dim_oferta WHERE oferta_key = -1)
INSERT INTO Oro.dim_oferta (oferta_key, special_offer_id, descripcion, pct_descuento, tipo, categoria, fecha_inicio, fecha_fin, min_qty, max_qty)
VALUES (-1, -1, N'Oferta desconocida', 0, N'Desconocido', N'Desconocido', '1900-01-01', '9999-12-31', 0, NULL);
SET IDENTITY_INSERT Oro.dim_oferta OFF;
GO

SET IDENTITY_INSERT Oro.dim_envio ON;
IF NOT EXISTS (SELECT 1 FROM Oro.dim_envio WHERE envio_key = -1)
INSERT INTO Oro.dim_envio (envio_key, ship_method_id, nombre, tarifa_base, tarifa_por_unidad)
VALUES (-1, -1, N'Envio desconocido', 0, 0);
SET IDENTITY_INSERT Oro.dim_envio OFF;
GO

SET IDENTITY_INSERT Oro.dim_ubicacion ON;
IF NOT EXISTS (SELECT 1 FROM Oro.dim_ubicacion WHERE ubicacion_key = -1)
INSERT INTO Oro.dim_ubicacion (ubicacion_key, location_id, nombre, tasa_costo, disponibilidad)
VALUES (-1, -1, N'Ubicacion desconocida', 0, 0);
SET IDENTITY_INSERT Oro.dim_ubicacion OFF;
GO

SET IDENTITY_INSERT Oro.dim_moneda ON;
IF NOT EXISTS (SELECT 1 FROM Oro.dim_moneda WHERE moneda_key = -1)
INSERT INTO Oro.dim_moneda (moneda_key, currency_code, nombre)
VALUES (-1, 'XXX', N'Sin moneda (venta local en USD)');
SET IDENTITY_INSERT Oro.dim_moneda OFF;
GO

SET IDENTITY_INSERT Oro.dim_estado_pedido ON;
IF NOT EXISTS (SELECT 1 FROM Oro.dim_estado_pedido WHERE estado_key = -1)
INSERT INTO Oro.dim_estado_pedido (estado_key, status_code, descripcion) VALUES (-1, 255, N'Estado desconocido');
SET IDENTITY_INSERT Oro.dim_estado_pedido OFF;
GO

SET IDENTITY_INSERT Oro.dim_motivo ON;
IF NOT EXISTS (SELECT 1 FROM Oro.dim_motivo WHERE motivo_key = -1)
INSERT INTO Oro.dim_motivo (motivo_key, sales_reason_id, nombre, tipo) VALUES (-1, -1, N'Motivo no declarado', N'Desconocido');
SET IDENTITY_INSERT Oro.dim_motivo OFF;
GO

SET IDENTITY_INSERT Oro.dim_corrida_modelo ON;
IF NOT EXISTS (SELECT 1 FROM Oro.dim_corrida_modelo WHERE corrida_key = -1)
INSERT INTO Oro.dim_corrida_modelo (corrida_key, codigo_corrida, algoritmo, version, decision, serie, fecha_entrenamiento,
                                    semilla, horizonte, parametros, metricas, notas)
VALUES (-1, N'SIN_CORRIDA', N'Ninguno', N'0', 'D0', NULL, '1900-01-01', 0, NULL, N'{}', N'{}', N'Miembro desconocido');
SET IDENTITY_INSERT Oro.dim_corrida_modelo OFF;
GO

PRINT '03/01 OK: 13 dimensiones de Oro creadas, cada una con su miembro desconocido (-1).';
GO
