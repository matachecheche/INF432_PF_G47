/* ============================================================================
   INF432 · Proyecto final · Grupo 47
   00_base_y_esquemas/02_tablas_control.sql

   Esquema Control: bitacora ETL, cifras de control y rechazos de la capa Plata.
   Estas tablas NO se borran al reconstruir las capas: son la evidencia
   historica de las cargas (dos cargas completas seguidas, exigidas por R4).
   ============================================================================ */
USE INF432_PF_G47;
GO
SET NOCOUNT ON;
GO

/* ---------------------------------------------------------------------------
   Control.carga: una fila por ejecucion de un procedimiento de carga.
   --------------------------------------------------------------------------- */
IF OBJECT_ID(N'Control.carga', N'U') IS NULL
CREATE TABLE Control.carga (
    carga_id  INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_control_carga PRIMARY KEY,
    proceso   VARCHAR(20)   NOT NULL,   -- BRONCE | PLATA | ORO_DIM | ORO_HECHO | COMPLETA
    inicio    DATETIME2(0)  NOT NULL CONSTRAINT DF_control_carga_ini DEFAULT (SYSDATETIME()),
    fin       DATETIME2(0)  NULL,
    estado    VARCHAR(12)   NOT NULL CONSTRAINT DF_control_carga_est DEFAULT ('EN_CURSO'),
    usuario   NVARCHAR(128) NOT NULL CONSTRAINT DF_control_carga_usr DEFAULT (SUSER_SNAME()),
    equipo    NVARCHAR(128) NULL CONSTRAINT DF_control_carga_eq  DEFAULT (HOST_NAME()),
    mensaje   NVARCHAR(2000) NULL,
    CONSTRAINT CK_control_carga_estado CHECK (estado IN ('EN_CURSO','OK','ERROR'))
);
GO

/* ---------------------------------------------------------------------------
   Control.cifra_control: conciliacion entre capas (filas y sumas de importe).
   diferencia = suma_destino - suma_origen ; debe ser 0.
   --------------------------------------------------------------------------- */
IF OBJECT_ID(N'Control.cifra_control', N'U') IS NULL
CREATE TABLE Control.cifra_control (
    cifra_id         BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_control_cifra PRIMARY KEY,
    carga_id         INT           NOT NULL CONSTRAINT FK_control_cifra_carga REFERENCES Control.carga(carga_id),
    capa             VARCHAR(10)   NOT NULL,   -- BRONCE | PLATA | ORO
    proceso          VARCHAR(60)   NOT NULL,   -- ej. 'Bronce->Plata'
    tabla            VARCHAR(80)   NOT NULL,
    filas_leidas     BIGINT        NOT NULL CONSTRAINT DF_control_cifra_le  DEFAULT (0),
    filas_rechazadas BIGINT        NOT NULL CONSTRAINT DF_control_cifra_re  DEFAULT (0),
    filas_cargadas   BIGINT        NOT NULL CONSTRAINT DF_control_cifra_ca  DEFAULT (0),
    suma_origen      DECIMAL(19,4) NULL,
    suma_destino     DECIMAL(19,4) NULL,
    diferencia       AS (suma_destino - suma_origen) PERSISTED,
    fecha            DATETIME2(0)  NOT NULL CONSTRAINT DF_control_cifra_f DEFAULT (SYSDATETIME())
);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_cifra_carga')
CREATE NONCLUSTERED INDEX IX_cifra_carga ON Control.cifra_control(carga_id, capa, tabla);
GO

/* ---------------------------------------------------------------------------
   Control.rechazo_plata: toda fila que no pasa una regla de calidad queda
   registrada con su clave de negocio, la regla y el valor crudo.
   --------------------------------------------------------------------------- */
IF OBJECT_ID(N'Control.rechazo_plata', N'U') IS NULL
CREATE TABLE Control.rechazo_plata (
    rechazo_id    BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_control_rechazo PRIMARY KEY,
    carga_id      INT            NOT NULL CONSTRAINT FK_control_rechazo_carga REFERENCES Control.carga(carga_id),
    tabla_origen  VARCHAR(80)    NOT NULL,
    clave_negocio NVARCHAR(120)  NULL,
    regla         VARCHAR(20)    NOT NULL,
    descripcion   NVARCHAR(300)  NOT NULL,
    valor_crudo   NVARCHAR(400)  NULL,
    fecha         DATETIME2(0)   NOT NULL CONSTRAINT DF_control_rechazo_f DEFAULT (SYSDATETIME())
);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_rechazo_regla')
CREATE NONCLUSTERED INDEX IX_rechazo_regla ON Control.rechazo_plata(tabla_origen, regla);
GO

/* ---------------------------------------------------------------------------
   Control.bitacora_etl: paso a paso, es la fuente del documento Bitacora ETL.
   --------------------------------------------------------------------------- */
IF OBJECT_ID(N'Control.bitacora_etl', N'U') IS NULL
CREATE TABLE Control.bitacora_etl (
    bitacora_id BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_control_bitacora PRIMARY KEY,
    carga_id    INT           NOT NULL CONSTRAINT FK_control_bitacora_carga REFERENCES Control.carga(carga_id),
    paso        INT           NOT NULL,
    capa        VARCHAR(10)   NOT NULL,
    objeto      VARCHAR(80)   NOT NULL,
    mensaje     NVARCHAR(1000) NOT NULL,
    filas       BIGINT        NULL,
    fecha       DATETIME2(0)  NOT NULL CONSTRAINT DF_control_bitacora_f DEFAULT (SYSDATETIME())
);
GO

/* ---------------------------------------------------------------------------
   Control.parametro: ruta de los archivos y parametros del modelo analitico.
   Se leen desde las vistas de Oro para que Python y SQL usen EXACTAMENTE la
   misma ventana temporal (nada de fechas escritas a mano en dos lugares).
   --------------------------------------------------------------------------- */
IF OBJECT_ID(N'Control.parametro', N'U') IS NULL
CREATE TABLE Control.parametro (
    clave       VARCHAR(60)   NOT NULL CONSTRAINT PK_control_parametro PRIMARY KEY,
    valor       NVARCHAR(400) NOT NULL,
    descripcion NVARCHAR(300) NOT NULL
);
GO

PRINT '00/02 OK: tablas de Control creadas (carga, cifra_control, rechazo_plata, bitacora_etl, parametro).';
GO
