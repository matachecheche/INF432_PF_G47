/* ============================================================================
   INF432 · SISTEMAS PARA EL SOPORTE A LA TOMA DE DECISIONES · UAGRM FICCT
   PROYECTO FINAL · GRUPO 47 · CicloVentas
   ssms/ejecutar_todo_un_archivo.sql  ·  GENERADO por tools/12_generar_sql_unico.py

   COMO USARLO
   1. Abrir este archivo en SSMS (Archivo > Abrir > Archivo).
   2. Pulsar F5. NO hace falta activar el Modo SQLCMD: no hay directivas ':'.
   3. Los textos salen en la pestana Mensajes; las tablas de cifras, en Resultados.

   UNICA LINEA QUE HAY QUE EDITAR (solo si tu carpeta no es C:\INF432_PF_G47):
   busca usp_set_parametro y cambia la ruta de los datos. Debe ser la carpeta
   data\raw vista por el SERVIDOR de SQL Server. La barra final es opcional.

   Regenerar con otra carpeta:
       python tools/12_generar_sql_unico.py --raiz "D:\otra\INF432_PF_G47"

   Contenido: los 14 archivos de sql/ en el mismo orden que usa
   tools/02_cargar_dw.py. No editar a mano: regenerar.
   ============================================================================ */
SET NOCOUNT ON;
GO
PRINT '====================================================================';
PRINT ' INF432_PF_G47 · Reconstruccion completa del DW (archivo unico)';
PRINT ' Inicio: ' + CONVERT(VARCHAR(30), SYSDATETIME(), 120);
PRINT '====================================================================';
GO

/* ==================== 00_base_y_esquemas/01_crear_base_y_esquemas.sql ==================== */
/* ============================================================================
   INF432 · Sistemas para el Soporte a la Toma de Decisiones · UAGRM FICCT
   PROYECTO FINAL · GRUPO 47
   00_base_y_esquemas/01_crear_base_y_esquemas.sql

   Crea la base de datos del grupo y un esquema por capa, mas el esquema de
   control de cargas. Es el PRIMER script de la reconstruccion.

   Ejecutar con un login que tenga permiso CREATE DATABASE (sysadmin o
   dbcreator). Compatible con SQL Server 2019 / 2022 (incluida Express).
   ============================================================================ */
SET NOCOUNT ON;
GO

IF DB_ID(N'INF432_PF_G47') IS NULL
BEGIN
    PRINT 'Creando la base de datos INF432_PF_G47...';
    CREATE DATABASE INF432_PF_G47;
END
ELSE
    PRINT 'La base INF432_PF_G47 ya existe: se reutiliza (reconstruccion sobre base existente).';
GO

ALTER DATABASE INF432_PF_G47 SET RECOVERY SIMPLE;
GO
USE INF432_PF_G47;
GO
ALTER DATABASE INF432_PF_G47 SET READ_COMMITTED_SNAPSHOT ON WITH ROLLBACK IMMEDIATE;
GO

/* Un esquema por capa: la separacion es fisica, no solo un prefijo de nombre. */
IF SCHEMA_ID(N'Bronce')  IS NULL EXEC(N'CREATE SCHEMA Bronce  AUTHORIZATION dbo;');
GO
IF SCHEMA_ID(N'Plata')   IS NULL EXEC(N'CREATE SCHEMA Plata   AUTHORIZATION dbo;');
GO
IF SCHEMA_ID(N'Oro')     IS NULL EXEC(N'CREATE SCHEMA Oro     AUTHORIZATION dbo;');
GO
IF SCHEMA_ID(N'Control') IS NULL EXEC(N'CREATE SCHEMA Control AUTHORIZATION dbo;');
GO

PRINT '00/01 OK: base INF432_PF_G47 y esquemas Bronce, Plata, Oro y Control listos.';
GO

/* ==================== 00_base_y_esquemas/02_tablas_control.sql ==================== */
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

/* ==================== 00_base_y_esquemas/03_parametros_y_utilidades.sql ==================== */
/* ============================================================================
   INF432 · Proyecto final · Grupo 47
   00_base_y_esquemas/03_parametros_y_utilidades.sql

   Parametros del proyecto + procedimientos utilitarios de control.
   La ruta de los archivos y la ventana temporal viven AQUI, en una sola
   tabla, para que SQL, Python y Power BI usen exactamente los mismos limites.

   >>> UNICA LINEA QUE HAY QUE EDITAR EN TODO EL PROYECTO <<<
   La clave 'ruta_datos' debe apuntar a la carpeta data/raw del repositorio
   en la maquina donde corre el SERVICIO de SQL Server, con barra final.
   Se puede cambiar sin volver a ejecutar este script:
       EXEC Control.usp_set_parametro 'ruta_datos', N'D:\repo\INF432_PF_G47\data\raw\';
   ============================================================================ */
USE INF432_PF_G47;
GO
SET NOCOUNT ON;
GO

IF OBJECT_ID(N'Control.usp_set_parametro', N'P') IS NULL EXEC(N'CREATE PROCEDURE Control.usp_set_parametro AS SELECT 1;');
GO
ALTER PROCEDURE Control.usp_set_parametro
    @clave VARCHAR(60),
    @valor NVARCHAR(400)
AS
BEGIN
    SET NOCOUNT ON;
    MERGE Control.parametro AS destino
    USING (SELECT @clave AS clave, @valor AS valor) AS origen
       ON destino.clave = origen.clave
    WHEN MATCHED THEN UPDATE SET valor = origen.valor
    WHEN NOT MATCHED THEN INSERT (clave, valor, descripcion) VALUES (origen.clave, origen.valor, N'');
END
GO

/* --- Parametros del proyecto (idempotente: solo inserta los que faltan) --- */
DECLARE @p TABLE (clave VARCHAR(60), valor NVARCHAR(400), descripcion NVARCHAR(300));
INSERT INTO @p (clave, valor, descripcion) VALUES
 ('ruta_datos',            N'C:\INF432_PF_G47\data\raw\', N'Carpeta data/raw del repo, con barra final (EDITAR)'),
 ('fecha_inicio_dim_fecha',N'2019-01-01',                 N'Inicio de la dimension de fechas generada'),
 ('fecha_fin_dim_fecha',   N'2026-12-31',                 N'Fin de la dimension de fechas generada'),
 ('fecha_inicio_serie',    N'2022-06-06',                 N'Lunes de la primera semana completa de la serie'),
 ('fecha_fin_serie',       N'2025-05-31',                 N'Domingo de la ultima semana completa (jun-2025 truncado)'),
 ('semanas_prueba',        N'12',                         N'Semanas finales reservadas para prueba (holdout)'),
 ('corte_features',        N'2024-05-31',                 N'Corte temporal del clasificador: features hasta aqui'),
 ('fin_objetivo',          N'2024-08-29',                 N'Fin de la ventana objetivo de recompra (90 dias tras el corte)'),
 ('semilla',               N'47',                         N'Semilla aleatoria fija de todos los modelos'),
 ('horizonte_pronostico',  N'8',                          N'Semanas a pronosticar para la decision D1');
INSERT INTO Control.parametro (clave, valor, descripcion)
SELECT p.clave, p.valor, p.descripcion
FROM @p AS p
WHERE NOT EXISTS (SELECT 1 FROM Control.parametro AS d WHERE d.clave = p.clave);
GO

/* ---------------------------------------------------------------------------
   Utilitarios de control de carga
   --------------------------------------------------------------------------- */
IF OBJECT_ID(N'Control.usp_iniciar_carga', N'P') IS NULL EXEC(N'CREATE PROCEDURE Control.usp_iniciar_carga AS SELECT 1;');
GO
ALTER PROCEDURE Control.usp_iniciar_carga
    @proceso  VARCHAR(20),
    @carga_id INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    INSERT INTO Control.carga (proceso) VALUES (@proceso);
    SET @carga_id = CAST(SCOPE_IDENTITY() AS INT);
END
GO

IF OBJECT_ID(N'Control.usp_fin_carga', N'P') IS NULL EXEC(N'CREATE PROCEDURE Control.usp_fin_carga AS SELECT 1;');
GO
ALTER PROCEDURE Control.usp_fin_carga
    @carga_id INT,
    @estado   VARCHAR(12) = 'OK',
    @mensaje  NVARCHAR(2000) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE Control.carga SET fin = SYSDATETIME(), estado = @estado, mensaje = @mensaje
    WHERE carga_id = @carga_id;
END
GO

IF OBJECT_ID(N'Control.usp_bitacora', N'P') IS NULL EXEC(N'CREATE PROCEDURE Control.usp_bitacora AS SELECT 1;');
GO
ALTER PROCEDURE Control.usp_bitacora
    @carga_id INT, @paso INT, @capa VARCHAR(10), @objeto VARCHAR(80),
    @mensaje NVARCHAR(1000), @filas BIGINT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    INSERT INTO Control.bitacora_etl (carga_id, paso, capa, objeto, mensaje, filas)
    VALUES (@carga_id, @paso, @capa, @objeto, @mensaje, @filas);
END
GO

IF OBJECT_ID(N'Control.usp_cifra', N'P') IS NULL EXEC(N'CREATE PROCEDURE Control.usp_cifra AS SELECT 1;');
GO
ALTER PROCEDURE Control.usp_cifra
    @carga_id INT, @capa VARCHAR(10), @proceso VARCHAR(60), @tabla VARCHAR(80),
    @leidas BIGINT = 0, @rechazadas BIGINT = 0, @cargadas BIGINT = 0,
    @suma_origen DECIMAL(19,4) = NULL, @suma_destino DECIMAL(19,4) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    INSERT INTO Control.cifra_control
        (carga_id, capa, proceso, tabla, filas_leidas, filas_rechazadas, filas_cargadas, suma_origen, suma_destino)
    VALUES (@carga_id, @capa, @proceso, @tabla, @leidas, @rechazadas, @cargadas, @suma_origen, @suma_destino);
END
GO

PRINT '00/03 OK: parametros y utilitarios de control creados.';
PRINT '>>> Recuerde fijar la ruta real:  EXEC Control.usp_set_parametro ''ruta_datos'', N''C:\...\data\raw\'';';
GO

/* ==================== parametro ruta_datos ==================== */
USE INF432_PF_G47;
GO
EXEC Control.usp_set_parametro @clave = 'ruta_datos', @valor = N'C:\INF432_PF_G47\data\raw\';
GO

/* ==================== 01_bronze/01_tablas_bronce.sql ==================== */
/* ============================================================================
   INF432 · Proyecto final · Grupo 47
   01_bronze/01_tablas_bronce.sql

   Capa BRONCE: copia LITERAL de las fuentes. Todas las columnas son
   NVARCHAR(500) y conservan el nombre y el orden del archivo original.
   Aqui NO se limpia, NO se tipa, NO se deduplica y NO se agrega ninguna
   columna: el linaje (archivo, filas, fecha y carga_id) se registra en
   Control.cifra_control y Control.bitacora_etl.

   Re-ejecutable: DROP + CREATE. La carga de Bronce es full refresh.
   ============================================================================ */
USE INF432_PF_G47;
GO
SET NOCOUNT ON;
GO

IF OBJECT_ID(N'Bronce.aw_SalesOrderHeader', N'U') IS NOT NULL DROP TABLE Bronce.aw_SalesOrderHeader;
GO
CREATE TABLE Bronce.aw_SalesOrderHeader (
    [SalesOrderID] NVARCHAR(500) NULL,
    [RevisionNumber] NVARCHAR(500) NULL,
    [OrderDate] NVARCHAR(500) NULL,
    [DueDate] NVARCHAR(500) NULL,
    [ShipDate] NVARCHAR(500) NULL,
    [Status] NVARCHAR(500) NULL,
    [OnlineOrderFlag] NVARCHAR(500) NULL,
    [SalesOrderNumber] NVARCHAR(500) NULL,
    [PurchaseOrderNumber] NVARCHAR(500) NULL,
    [AccountNumber] NVARCHAR(500) NULL,
    [CustomerID] NVARCHAR(500) NULL,
    [SalesPersonID] NVARCHAR(500) NULL,
    [TerritoryID] NVARCHAR(500) NULL,
    [BillToAddressID] NVARCHAR(500) NULL,
    [ShipToAddressID] NVARCHAR(500) NULL,
    [ShipMethodID] NVARCHAR(500) NULL,
    [CreditCardID] NVARCHAR(500) NULL,
    [CreditCardApprovalCode] NVARCHAR(500) NULL,
    [CurrencyRateID] NVARCHAR(500) NULL,
    [SubTotal] NVARCHAR(500) NULL,
    [TaxAmt] NVARCHAR(500) NULL,
    [Freight] NVARCHAR(500) NULL,
    [TotalDue] NVARCHAR(500) NULL,
    [Comment] NVARCHAR(500) NULL,
    [rowguid] NVARCHAR(500) NULL,
    [ModifiedDate] NVARCHAR(500) NULL
);
GO

IF OBJECT_ID(N'Bronce.aw_SalesOrderDetail', N'U') IS NOT NULL DROP TABLE Bronce.aw_SalesOrderDetail;
GO
CREATE TABLE Bronce.aw_SalesOrderDetail (
    [SalesOrderID] NVARCHAR(500) NULL,
    [SalesOrderDetailID] NVARCHAR(500) NULL,
    [CarrierTrackingNumber] NVARCHAR(500) NULL,
    [OrderQty] NVARCHAR(500) NULL,
    [ProductID] NVARCHAR(500) NULL,
    [SpecialOfferID] NVARCHAR(500) NULL,
    [UnitPrice] NVARCHAR(500) NULL,
    [UnitPriceDiscount] NVARCHAR(500) NULL,
    [LineTotal] NVARCHAR(500) NULL,
    [rowguid] NVARCHAR(500) NULL,
    [ModifiedDate] NVARCHAR(500) NULL
);
GO

IF OBJECT_ID(N'Bronce.aw_Customer', N'U') IS NOT NULL DROP TABLE Bronce.aw_Customer;
GO
CREATE TABLE Bronce.aw_Customer (
    [CustomerID] NVARCHAR(500) NULL,
    [PersonID] NVARCHAR(500) NULL,
    [StoreID] NVARCHAR(500) NULL,
    [TerritoryID] NVARCHAR(500) NULL,
    [AccountNumber] NVARCHAR(500) NULL,
    [rowguid] NVARCHAR(500) NULL,
    [ModifiedDate] NVARCHAR(500) NULL
);
GO

IF OBJECT_ID(N'Bronce.aw_SalesTerritory', N'U') IS NOT NULL DROP TABLE Bronce.aw_SalesTerritory;
GO
CREATE TABLE Bronce.aw_SalesTerritory (
    [TerritoryID] NVARCHAR(500) NULL,
    [Name] NVARCHAR(500) NULL,
    [CountryRegionCode] NVARCHAR(500) NULL,
    [Group] NVARCHAR(500) NULL,
    [SalesYTD] NVARCHAR(500) NULL,
    [SalesLastYear] NVARCHAR(500) NULL,
    [CostYTD] NVARCHAR(500) NULL,
    [CostLastYear] NVARCHAR(500) NULL,
    [rowguid] NVARCHAR(500) NULL,
    [ModifiedDate] NVARCHAR(500) NULL
);
GO

IF OBJECT_ID(N'Bronce.aw_SalesPerson', N'U') IS NOT NULL DROP TABLE Bronce.aw_SalesPerson;
GO
CREATE TABLE Bronce.aw_SalesPerson (
    [BusinessEntityID] NVARCHAR(500) NULL,
    [TerritoryID] NVARCHAR(500) NULL,
    [SalesQuota] NVARCHAR(500) NULL,
    [Bonus] NVARCHAR(500) NULL,
    [CommissionPct] NVARCHAR(500) NULL,
    [SalesYTD] NVARCHAR(500) NULL,
    [SalesLastYear] NVARCHAR(500) NULL,
    [rowguid] NVARCHAR(500) NULL,
    [ModifiedDate] NVARCHAR(500) NULL
);
GO

IF OBJECT_ID(N'Bronce.aw_SalesPersonQuotaHistory', N'U') IS NOT NULL DROP TABLE Bronce.aw_SalesPersonQuotaHistory;
GO
CREATE TABLE Bronce.aw_SalesPersonQuotaHistory (
    [BusinessEntityID] NVARCHAR(500) NULL,
    [QuotaDate] NVARCHAR(500) NULL,
    [SalesQuota] NVARCHAR(500) NULL,
    [rowguid] NVARCHAR(500) NULL,
    [ModifiedDate] NVARCHAR(500) NULL
);
GO

IF OBJECT_ID(N'Bronce.aw_SpecialOffer', N'U') IS NOT NULL DROP TABLE Bronce.aw_SpecialOffer;
GO
CREATE TABLE Bronce.aw_SpecialOffer (
    [SpecialOfferID] NVARCHAR(500) NULL,
    [Description] NVARCHAR(500) NULL,
    [DiscountPct] NVARCHAR(500) NULL,
    [Type] NVARCHAR(500) NULL,
    [Category] NVARCHAR(500) NULL,
    [StartDate] NVARCHAR(500) NULL,
    [EndDate] NVARCHAR(500) NULL,
    [MinQty] NVARCHAR(500) NULL,
    [MaxQty] NVARCHAR(500) NULL,
    [rowguid] NVARCHAR(500) NULL,
    [ModifiedDate] NVARCHAR(500) NULL
);
GO

IF OBJECT_ID(N'Bronce.aw_SalesReason', N'U') IS NOT NULL DROP TABLE Bronce.aw_SalesReason;
GO
CREATE TABLE Bronce.aw_SalesReason (
    [SalesReasonID] NVARCHAR(500) NULL,
    [Name] NVARCHAR(500) NULL,
    [ReasonType] NVARCHAR(500) NULL,
    [ModifiedDate] NVARCHAR(500) NULL
);
GO

IF OBJECT_ID(N'Bronce.aw_SalesOrderHeaderSalesReason', N'U') IS NOT NULL DROP TABLE Bronce.aw_SalesOrderHeaderSalesReason;
GO
CREATE TABLE Bronce.aw_SalesOrderHeaderSalesReason (
    [SalesOrderID] NVARCHAR(500) NULL,
    [SalesReasonID] NVARCHAR(500) NULL,
    [ModifiedDate] NVARCHAR(500) NULL
);
GO

IF OBJECT_ID(N'Bronce.aw_Currency', N'U') IS NOT NULL DROP TABLE Bronce.aw_Currency;
GO
CREATE TABLE Bronce.aw_Currency (
    [CurrencyCode] NVARCHAR(500) NULL,
    [Name] NVARCHAR(500) NULL,
    [ModifiedDate] NVARCHAR(500) NULL
);
GO

IF OBJECT_ID(N'Bronce.aw_CurrencyRate', N'U') IS NOT NULL DROP TABLE Bronce.aw_CurrencyRate;
GO
CREATE TABLE Bronce.aw_CurrencyRate (
    [CurrencyRateID] NVARCHAR(500) NULL,
    [CurrencyRateDate] NVARCHAR(500) NULL,
    [FromCurrencyCode] NVARCHAR(500) NULL,
    [ToCurrencyCode] NVARCHAR(500) NULL,
    [AverageRate] NVARCHAR(500) NULL,
    [EndOfDayRate] NVARCHAR(500) NULL,
    [ModifiedDate] NVARCHAR(500) NULL
);
GO

IF OBJECT_ID(N'Bronce.aw_Product', N'U') IS NOT NULL DROP TABLE Bronce.aw_Product;
GO
CREATE TABLE Bronce.aw_Product (
    [ProductID] NVARCHAR(500) NULL,
    [Name] NVARCHAR(500) NULL,
    [ProductNumber] NVARCHAR(500) NULL,
    [MakeFlag] NVARCHAR(500) NULL,
    [FinishedGoodsFlag] NVARCHAR(500) NULL,
    [Color] NVARCHAR(500) NULL,
    [SafetyStockLevel] NVARCHAR(500) NULL,
    [ReorderPoint] NVARCHAR(500) NULL,
    [StandardCost] NVARCHAR(500) NULL,
    [ListPrice] NVARCHAR(500) NULL,
    [Size] NVARCHAR(500) NULL,
    [SizeUnitMeasureCode] NVARCHAR(500) NULL,
    [WeightUnitMeasureCode] NVARCHAR(500) NULL,
    [Weight] NVARCHAR(500) NULL,
    [DaysToManufacture] NVARCHAR(500) NULL,
    [ProductLine] NVARCHAR(500) NULL,
    [Class] NVARCHAR(500) NULL,
    [Style] NVARCHAR(500) NULL,
    [ProductSubcategoryID] NVARCHAR(500) NULL,
    [ProductModelID] NVARCHAR(500) NULL,
    [SellStartDate] NVARCHAR(500) NULL,
    [SellEndDate] NVARCHAR(500) NULL,
    [DiscontinuedDate] NVARCHAR(500) NULL,
    [rowguid] NVARCHAR(500) NULL,
    [ModifiedDate] NVARCHAR(500) NULL
);
GO

IF OBJECT_ID(N'Bronce.aw_ProductSubcategory', N'U') IS NOT NULL DROP TABLE Bronce.aw_ProductSubcategory;
GO
CREATE TABLE Bronce.aw_ProductSubcategory (
    [ProductSubcategoryID] NVARCHAR(500) NULL,
    [ProductCategoryID] NVARCHAR(500) NULL,
    [Name] NVARCHAR(500) NULL,
    [rowguid] NVARCHAR(500) NULL,
    [ModifiedDate] NVARCHAR(500) NULL
);
GO

IF OBJECT_ID(N'Bronce.aw_ProductCategory', N'U') IS NOT NULL DROP TABLE Bronce.aw_ProductCategory;
GO
CREATE TABLE Bronce.aw_ProductCategory (
    [ProductCategoryID] NVARCHAR(500) NULL,
    [Name] NVARCHAR(500) NULL,
    [rowguid] NVARCHAR(500) NULL,
    [ModifiedDate] NVARCHAR(500) NULL
);
GO

IF OBJECT_ID(N'Bronce.aw_ProductInventory', N'U') IS NOT NULL DROP TABLE Bronce.aw_ProductInventory;
GO
CREATE TABLE Bronce.aw_ProductInventory (
    [ProductID] NVARCHAR(500) NULL,
    [LocationID] NVARCHAR(500) NULL,
    [Shelf] NVARCHAR(500) NULL,
    [Bin] NVARCHAR(500) NULL,
    [Quantity] NVARCHAR(500) NULL,
    [rowguid] NVARCHAR(500) NULL,
    [ModifiedDate] NVARCHAR(500) NULL
);
GO

IF OBJECT_ID(N'Bronce.aw_Location', N'U') IS NOT NULL DROP TABLE Bronce.aw_Location;
GO
CREATE TABLE Bronce.aw_Location (
    [LocationID] NVARCHAR(500) NULL,
    [Name] NVARCHAR(500) NULL,
    [CostRate] NVARCHAR(500) NULL,
    [Availability] NVARCHAR(500) NULL,
    [ModifiedDate] NVARCHAR(500) NULL
);
GO

IF OBJECT_ID(N'Bronce.aw_ShipMethod', N'U') IS NOT NULL DROP TABLE Bronce.aw_ShipMethod;
GO
CREATE TABLE Bronce.aw_ShipMethod (
    [ShipMethodID] NVARCHAR(500) NULL,
    [Name] NVARCHAR(500) NULL,
    [ShipBase] NVARCHAR(500) NULL,
    [ShipRate] NVARCHAR(500) NULL,
    [rowguid] NVARCHAR(500) NULL,
    [ModifiedDate] NVARCHAR(500) NULL
);
GO

IF OBJECT_ID(N'Bronce.aw_CountryRegion', N'U') IS NOT NULL DROP TABLE Bronce.aw_CountryRegion;
GO
CREATE TABLE Bronce.aw_CountryRegion (
    [CountryRegionCode] NVARCHAR(500) NULL,
    [Name] NVARCHAR(500) NULL,
    [ModifiedDate] NVARCHAR(500) NULL
);
GO

IF OBJECT_ID(N'Bronce.plan_metas', N'U') IS NOT NULL DROP TABLE Bronce.plan_metas;
GO
CREATE TABLE Bronce.plan_metas (
    [Territorio]                NVARCHAR(500) NULL,
    [Mes]                       NVARCHAR(500) NULL,
    [Meta_Ingresos_USD]         NVARCHAR(500) NULL,
    [Presupuesto_Marketing_USD] NVARCHAR(500) NULL,
    [Zona_Comercial]            NVARCHAR(500) NULL,
    [Gerencia_Zona]             NVARCHAR(500) NULL,
    [Canal_Prioritario]         NVARCHAR(500) NULL,
    [Fecha_Revision]            NVARCHAR(500) NULL,
    [Observacion]               NVARCHAR(500) NULL
);
GO
IF OBJECT_ID(N'Bronce.feriados_us', N'U') IS NOT NULL DROP TABLE Bronce.feriados_us;
GO
CREATE TABLE Bronce.feriados_us (
    [fecha]          NVARCHAR(500) NULL,
    [nombre_feriado] NVARCHAR(500) NULL,
    [tipo]           NVARCHAR(500) NULL
);
GO
PRINT '01/01 OK: Bronce con 20 tablas (18 AdventureWorks OLTP + plan_metas + feriados_us).';
GO

/* ==================== 01_bronze/02_sp_cargar_bronce.sql ==================== */
/* ============================================================================
   INF432 · Proyecto final · Grupo 47
   01_bronze/02_sp_cargar_bronce.sql

   R2: "Cada fuente se carga sin cambios en la capa Bronce mediante un
   procedimiento almacenado".

   Bronce.usp_cargar_bronce
     · Lee la ruta de Control.parametro ('ruta_datos'), relativa al SERVIDOR.
     · Abre una carga en Control.carga.
     · TRUNCATE + BULK INSERT de las 20 tablas (full refresh => idempotente:
       ejecutarlo N veces deja exactamente las mismas filas).
     · Registra filas leidas por archivo en Control.cifra_control y el detalle
       paso a paso en Control.bitacora_etl.
     · Todo ocurre en una transaccion: si un archivo falla, no queda nada a
       medias y la carga se marca ERROR.

   Requisitos del login: ADMINISTER BULK OPERATIONS (o sysadmin) y permiso de
   lectura de la carpeta para la cuenta de servicio de SQL Server.
   ============================================================================ */
USE INF432_PF_G47;
GO
SET NOCOUNT ON;
GO

IF OBJECT_ID(N'Bronce.usp_cargar_bronce', N'P') IS NULL EXEC(N'CREATE PROCEDURE Bronce.usp_cargar_bronce AS SELECT 1;');
GO
ALTER PROCEDURE Bronce.usp_cargar_bronce
    @ruta NVARCHAR(400) = NULL      -- si no se pasa, se toma de Control.parametro
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @carga_id INT, @paso INT = 0, @sql NVARCHAR(MAX), @filas BIGINT, @archivo NVARCHAR(200);

    IF @ruta IS NULL
        SELECT @ruta = valor FROM Control.parametro WHERE clave = 'ruta_datos';
    IF @ruta IS NULL OR LTRIM(RTRIM(@ruta)) = ''
    BEGIN
        RAISERROR('Falta la ruta de datos. Ejecute: EXEC Control.usp_set_parametro ''ruta_datos'', N''C:\...\data\raw\'';', 16, 1);
        RETURN;
    END
    IF RIGHT(@ruta, 1) <> '\' SET @ruta = @ruta + '\';

    EXEC Control.usp_iniciar_carga @proceso = 'BRONCE', @carga_id = @carga_id OUTPUT;
    EXEC Control.usp_bitacora @carga_id, 0, 'BRONCE', 'usp_cargar_bronce',
         @mensaje = N'Inicio de carga de Bronce (full refresh). Ruta de origen registrada.', @filas = NULL;

    /* Tabla temporal con el mapa archivo -> tabla -> separador -> primera fila */
    DECLARE @mapa TABLE (orden INT IDENTITY(1,1), tabla SYSNAME, archivo NVARCHAR(200),
                         separador NVARCHAR(10), primera_fila INT, subcarpeta NVARCHAR(100));
    INSERT INTO @mapa (tabla, archivo, separador, primera_fila, subcarpeta) VALUES
     ('aw_SalesOrderHeader',            'SalesOrderHeader.csv',            N'\t', 1, 'adventureworks_oltp'),
     ('aw_SalesOrderDetail',            'SalesOrderDetail.csv',            N'\t', 1, 'adventureworks_oltp'),
     ('aw_Customer',                    'Customer.csv',                    N'\t', 1, 'adventureworks_oltp'),
     ('aw_SalesTerritory',              'SalesTerritory.csv',              N'\t', 1, 'adventureworks_oltp'),
     ('aw_SalesPerson',                 'SalesPerson.csv',                 N'\t', 1, 'adventureworks_oltp'),
     ('aw_SalesPersonQuotaHistory',     'SalesPersonQuotaHistory.csv',     N'\t', 1, 'adventureworks_oltp'),
     ('aw_SpecialOffer',                'SpecialOffer.csv',                N'\t', 1, 'adventureworks_oltp'),
     ('aw_SalesReason',                 'SalesReason.csv',                 N'\t', 1, 'adventureworks_oltp'),
     ('aw_SalesOrderHeaderSalesReason', 'SalesOrderHeaderSalesReason.csv', N'\t', 1, 'adventureworks_oltp'),
     ('aw_Currency',                    'Currency.csv',                    N'\t', 1, 'adventureworks_oltp'),
     ('aw_CurrencyRate',                'CurrencyRate.csv',                N'\t', 1, 'adventureworks_oltp'),
     ('aw_Product',                     'Product.csv',                     N'\t', 1, 'adventureworks_oltp'),
     ('aw_ProductSubcategory',          'ProductSubcategory.csv',          N'\t', 1, 'adventureworks_oltp'),
     ('aw_ProductCategory',             'ProductCategory.csv',             N'\t', 1, 'adventureworks_oltp'),
     ('aw_ProductInventory',            'ProductInventory.csv',            N'\t', 1, 'adventureworks_oltp'),
     ('aw_Location',                    'Location.csv',                    N'\t', 1, 'adventureworks_oltp'),
     ('aw_ShipMethod',                  'ShipMethod.csv',                  N'\t', 1, 'adventureworks_oltp'),
     ('aw_CountryRegion',               'CountryRegion.csv',               N'\t', 1, 'adventureworks_oltp'),
     ('plan_metas',                     'plan_comercial_metas.csv',        N',',  2, 'plan_comercial'),
     ('feriados_us',                    'feriados_us.csv',                 N',',  2, 'feriados_us');

    DECLARE @orden INT = 1, @max INT = (SELECT MAX(orden) FROM @mapa), @tabla SYSNAME,
            @sep NVARCHAR(10), @first INT, @sub NVARCHAR(100);

    BEGIN TRY
        BEGIN TRANSACTION;
        WHILE @orden <= @max
        BEGIN
            SELECT @tabla = tabla, @archivo = archivo, @sep = separador, @first = primera_fila, @sub = subcarpeta
            FROM @mapa WHERE orden = @orden;
            SET @paso = @orden;

            SET @sql = N'TRUNCATE TABLE Bronce.' + QUOTENAME(@tabla) + N';';
            EXEC sp_executesql @sql;

            /* ROWTERMINATOR 0x0a: los archivos del repo usan LF.
               CODEPAGE 65001 = UTF-8.

               FORMAT='CSV' + FIELDQUOTE en los archivos separados por coma:
               plan_comercial_metas.csv trae los importes entrecomillados con coma
               decimal ("USD 671.000,00"). Sin FORMAT='CSV' el BULK INSERT parte
               tambien dentro de las comillas, descoloca las columnas desde la 3a y
               todas las metas se rechazan (M03). Requiere SQL Server 2017+.
               Los 18 archivos de AdventureWorks van con tabulador y no llevan
               comillas, asi que a esos no se les aplica. */
            SET @sql = N'BULK INSERT Bronce.' + QUOTENAME(@tabla) + N' FROM ''' + @ruta + @sub + N'\' + @archivo + N'''
                        WITH (FIRSTROW = ' + CAST(@first AS NVARCHAR(10)) + N',
                              FIELDTERMINATOR = ''' + @sep + N''',
                              ROWTERMINATOR = ''0x0a'',
                              CODEPAGE = ''65001'',
                              ' + CASE WHEN @sep = N',' THEN N'FORMAT = ''CSV'', FIELDQUOTE = ''"'', ' ELSE N'' END + N'
                              TABLOCK, MAXERRORS = 0);';
            EXEC sp_executesql @sql;

            SET @sql = N'SELECT @f = COUNT_BIG(*) FROM Bronce.' + QUOTENAME(@tabla) + N';';
            EXEC sp_executesql @sql, N'@f BIGINT OUTPUT', @f = @filas OUTPUT;

            EXEC Control.usp_cifra @carga_id, 'BRONCE', 'Fuente->Bronce', @tabla,
                 @leidas = @filas, @rechazadas = 0, @cargadas = @filas,
                 @suma_origen = NULL, @suma_destino = NULL;
            EXEC Control.usp_bitacora @carga_id, @paso, 'BRONCE', @tabla,
                 @mensaje = N'BULK INSERT sin transformacion desde el archivo de origen.', @filas = @filas;

            SET @orden = @orden + 1;
        END
        COMMIT TRANSACTION;
        EXEC Control.usp_fin_carga @carga_id, 'OK', N'20 archivos cargados sin transformacion.';
        PRINT '01/02 OK: Bronce cargada. carga_id = ' + CAST(@carga_id AS VARCHAR(10));
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        DECLARE @err NVARCHAR(2000) = ERROR_MESSAGE();
        EXEC Control.usp_fin_carga @carga_id, 'ERROR', @err;
        EXEC Control.usp_bitacora @carga_id, @paso, 'BRONCE', 'usp_cargar_bronce', @mensaje = @err, @filas = NULL;
        THROW;
    END CATCH
END
GO

PRINT '01/02 OK: procedimiento Bronce.usp_cargar_bronce creado.';
GO

EXEC Bronce.usp_cargar_bronce;
GO

/* ==================== 02_silver/01_tablas_plata.sql ==================== */
/* ============================================================================
   INF432 · Proyecto final · Grupo 47
   02_silver/01_tablas_plata.sql

   Capa PLATA: una tabla por cada tabla de Bronce, ya tipada, estandarizada,
   sin duplicados y con integridad referencial declarada.
   Re-ejecutable: DROP + CREATE en orden inverso a las dependencias.
   ============================================================================ */
USE INF432_PF_G47;
GO
SET NOCOUNT ON;
GO

/* --- Hijas primero (por las claves foraneas) --- */
IF OBJECT_ID(N'Plata.sales_order_detail', N'U') IS NOT NULL DROP TABLE Plata.sales_order_detail;
IF OBJECT_ID(N'Plata.order_reason', N'U')       IS NOT NULL DROP TABLE Plata.order_reason;
IF OBJECT_ID(N'Plata.product_inventory', N'U') IS NOT NULL DROP TABLE Plata.product_inventory;
IF OBJECT_ID(N'Plata.sales_person_quota', N'U') IS NOT NULL DROP TABLE Plata.sales_person_quota;
IF OBJECT_ID(N'Plata.sales_order_header', N'U') IS NOT NULL DROP TABLE Plata.sales_order_header;
IF OBJECT_ID(N'Plata.currency_rate', N'U')     IS NOT NULL DROP TABLE Plata.currency_rate;
IF OBJECT_ID(N'Plata.product', N'U')           IS NOT NULL DROP TABLE Plata.product;
IF OBJECT_ID(N'Plata.product_subcategory', N'U') IS NOT NULL DROP TABLE Plata.product_subcategory;
IF OBJECT_ID(N'Plata.product_category', N'U')  IS NOT NULL DROP TABLE Plata.product_category;
IF OBJECT_ID(N'Plata.customer', N'U')          IS NOT NULL DROP TABLE Plata.customer;
IF OBJECT_ID(N'Plata.sales_person', N'U')      IS NOT NULL DROP TABLE Plata.sales_person;
IF OBJECT_ID(N'Plata.plan_metas', N'U')        IS NOT NULL DROP TABLE Plata.plan_metas;
IF OBJECT_ID(N'Plata.sales_territory', N'U')   IS NOT NULL DROP TABLE Plata.sales_territory;
IF OBJECT_ID(N'Plata.country_region', N'U')    IS NOT NULL DROP TABLE Plata.country_region;
IF OBJECT_ID(N'Plata.special_offer', N'U')     IS NOT NULL DROP TABLE Plata.special_offer;
IF OBJECT_ID(N'Plata.ship_method', N'U')       IS NOT NULL DROP TABLE Plata.ship_method;
IF OBJECT_ID(N'Plata.sales_reason', N'U')      IS NOT NULL DROP TABLE Plata.sales_reason;
IF OBJECT_ID(N'Plata.currency', N'U')          IS NOT NULL DROP TABLE Plata.currency;
IF OBJECT_ID(N'Plata.location', N'U')          IS NOT NULL DROP TABLE Plata.location;
IF OBJECT_ID(N'Plata.feriado', N'U')           IS NOT NULL DROP TABLE Plata.feriado;
GO

CREATE TABLE Plata.country_region (
    country_region_code CHAR(2)       NOT NULL CONSTRAINT PK_plata_country PRIMARY KEY,
    country_name        NVARCHAR(60)  NOT NULL
);
GO
CREATE TABLE Plata.sales_territory (
    territory_id        INT           NOT NULL CONSTRAINT PK_plata_territory PRIMARY KEY,
    territory_name      NVARCHAR(60)  NOT NULL,
    country_region_code CHAR(2)       NOT NULL CONSTRAINT FK_plataterr_country REFERENCES Plata.country_region(country_region_code),
    territory_group     NVARCHAR(50)  NOT NULL,
    sales_ytd           DECIMAL(19,4) NOT NULL,
    sales_last_year     DECIMAL(19,4) NOT NULL
);
GO
CREATE TABLE Plata.customer (
    customer_id    INT          NOT NULL CONSTRAINT PK_plata_customer PRIMARY KEY,
    person_id      INT          NULL,
    store_id       INT          NULL,
    territory_id   INT          NOT NULL CONSTRAINT FK_platacust_terr REFERENCES Plata.sales_territory(territory_id),
    account_number NVARCHAR(15) NOT NULL,
    tipo_cliente   VARCHAR(20)  NOT NULL CONSTRAINT CK_platacust_tipo
                     CHECK (tipo_cliente IN ('Persona','Tienda','Persona de tienda')),
    modified_date  DATETIME2(3) NOT NULL
);
GO
CREATE TABLE Plata.product_category (
    product_category_id INT          NOT NULL CONSTRAINT PK_plata_prodcat PRIMARY KEY,
    category_name       NVARCHAR(60) NOT NULL
);
GO
CREATE TABLE Plata.product_subcategory (
    product_subcategory_id INT          NOT NULL CONSTRAINT PK_plata_prodsub PRIMARY KEY,
    product_category_id    INT          NOT NULL CONSTRAINT FK_platasub_cat REFERENCES Plata.product_category(product_category_id),
    subcategory_name       NVARCHAR(60) NOT NULL
);
GO
CREATE TABLE Plata.product (
    product_id              INT           NOT NULL CONSTRAINT PK_plata_product PRIMARY KEY,
    product_name            NVARCHAR(60)  NOT NULL,
    product_number          NVARCHAR(25)  NOT NULL,
    make_flag               BIT           NOT NULL,
    finished_goods_flag     BIT           NOT NULL,
    color                   NVARCHAR(20)  NULL,
    safety_stock_level      SMALLINT      NOT NULL,
    reorder_point           SMALLINT      NOT NULL,
    standard_cost           DECIMAL(19,4) NOT NULL,
    list_price              DECIMAL(19,4) NOT NULL,
    size                    NVARCHAR(10)  NULL,
    size_unit_measure_code  CHAR(3)       NULL,
    weight                  DECIMAL(8,2)  NULL,
    days_to_manufacture     INT           NOT NULL,
    product_line            CHAR(1)       NULL,
    product_line_desc       NVARCHAR(20)  NULL,
    product_class           CHAR(1)       NULL,
    product_class_desc      NVARCHAR(20)  NULL,
    product_style           CHAR(1)       NULL,
    product_style_desc      NVARCHAR(20)  NULL,
    product_subcategory_id  INT           NULL CONSTRAINT FK_plataprod_sub REFERENCES Plata.product_subcategory(product_subcategory_id),
    sell_start_date         DATE          NOT NULL,
    sell_end_date           DATE          NULL,
    discontinued_date       DATE          NULL,
    estado_venta            VARCHAR(20)   NOT NULL,
    modified_date           DATETIME2(3)  NOT NULL,
    CONSTRAINT CK_plataprod_precio CHECK (list_price >= 0 AND standard_cost >= 0),
    CONSTRAINT CK_plataprod_fechas CHECK (sell_end_date IS NULL OR sell_end_date >= sell_start_date)
);
GO
CREATE TABLE Plata.currency (
    currency_code CHAR(3)      NOT NULL CONSTRAINT PK_plata_currency PRIMARY KEY,
    currency_name NVARCHAR(60) NOT NULL
);
GO
CREATE TABLE Plata.currency_rate (
    currency_rate_id   INT           NOT NULL CONSTRAINT PK_plata_currate PRIMARY KEY,
    rate_date          DATE          NOT NULL,
    from_currency_code CHAR(3)       NOT NULL,
    to_currency_code   CHAR(3)       NOT NULL CONSTRAINT FK_platarate_cur REFERENCES Plata.currency(currency_code),
    average_rate       DECIMAL(19,6) NOT NULL,
    end_of_day_rate    DECIMAL(19,6) NOT NULL
);
GO
CREATE TABLE Plata.ship_method (
    ship_method_id INT           NOT NULL CONSTRAINT PK_plata_ship PRIMARY KEY,
    ship_name      NVARCHAR(60)  NOT NULL,
    ship_base      DECIMAL(19,4) NOT NULL,
    ship_rate      DECIMAL(19,4) NOT NULL
);
GO
CREATE TABLE Plata.special_offer (
    special_offer_id INT           NOT NULL CONSTRAINT PK_plata_offer PRIMARY KEY,
    offer_description NVARCHAR(255) NOT NULL,
    discount_pct     DECIMAL(9,4)  NOT NULL,
    offer_type       NVARCHAR(60)  NOT NULL,
    offer_category   NVARCHAR(60)  NOT NULL,
    start_date       DATE          NOT NULL,
    end_date         DATE          NOT NULL,
    min_qty          INT           NOT NULL,
    max_qty          INT           NULL
);
GO
CREATE TABLE Plata.sales_person (
    business_entity_id INT           NOT NULL CONSTRAINT PK_plata_salesperson PRIMARY KEY,
    territory_id       INT           NULL CONSTRAINT FK_platasp_terr REFERENCES Plata.sales_territory(territory_id),
    sales_quota        DECIMAL(19,4) NULL,
    bonus              DECIMAL(19,4) NOT NULL,
    commission_pct     DECIMAL(9,4)  NOT NULL
);
GO
CREATE TABLE Plata.sales_person_quota (
    business_entity_id INT           NOT NULL CONSTRAINT FK_plataquota_sp REFERENCES Plata.sales_person(business_entity_id),
    quota_date         DATE          NOT NULL,
    sales_quota        DECIMAL(19,4) NOT NULL,
    CONSTRAINT PK_plata_quota PRIMARY KEY (business_entity_id, quota_date)
);
GO
CREATE TABLE Plata.sales_reason (
    sales_reason_id INT          NOT NULL CONSTRAINT PK_plata_reason PRIMARY KEY,
    reason_name     NVARCHAR(60) NOT NULL,
    reason_type     NVARCHAR(60) NOT NULL
);
GO
CREATE TABLE Plata.location (
    location_id  INT           NOT NULL CONSTRAINT PK_plata_location PRIMARY KEY,
    location_name NVARCHAR(60) NOT NULL,
    cost_rate    DECIMAL(19,4) NOT NULL,
    availability DECIMAL(8,2)  NOT NULL
);
GO
CREATE TABLE Plata.sales_order_header (
    sales_order_id      INT           NOT NULL CONSTRAINT PK_plata_soh PRIMARY KEY,
    revision_number     TINYINT       NOT NULL,
    order_date          DATETIME2(0)  NOT NULL,
    due_date            DATETIME2(0)  NOT NULL,
    ship_date           DATETIME2(0)  NULL,
    status              TINYINT       NOT NULL,
    online_order_flag   BIT           NOT NULL,
    sales_order_number  NVARCHAR(25)  NOT NULL,
    purchase_order_number NVARCHAR(25) NULL,
    account_number      NVARCHAR(15)  NOT NULL,
    customer_id         INT           NOT NULL CONSTRAINT FK_platasoh_cust REFERENCES Plata.customer(customer_id),
    sales_person_id     INT           NULL CONSTRAINT FK_platasoh_sp REFERENCES Plata.sales_person(business_entity_id),
    territory_id        INT           NOT NULL CONSTRAINT FK_platasoh_terr REFERENCES Plata.sales_territory(territory_id),
    ship_method_id      INT           NOT NULL CONSTRAINT FK_platasoh_ship REFERENCES Plata.ship_method(ship_method_id),
    currency_rate_id    INT           NULL CONSTRAINT FK_platasoh_rate REFERENCES Plata.currency_rate(currency_rate_id),
    sub_total           DECIMAL(19,4) NOT NULL,
    tax_amt             DECIMAL(19,4) NOT NULL,
    freight             DECIMAL(19,4) NOT NULL,
    total_due           DECIMAL(19,4) NOT NULL,
    modified_date       DATETIME2(3)  NOT NULL,
    CONSTRAINT CK_platasoh_importes CHECK (sub_total >= 0 AND tax_amt >= 0 AND freight >= 0),
    CONSTRAINT CK_platasoh_fechas   CHECK (due_date >= order_date AND (ship_date IS NULL OR ship_date >= order_date))
);
GO
CREATE TABLE Plata.sales_order_detail (
    sales_order_id        INT           NOT NULL CONSTRAINT FK_platasod_soh REFERENCES Plata.sales_order_header(sales_order_id),
    sales_order_detail_id INT           NOT NULL,
    carrier_tracking_number NVARCHAR(25) NULL,
    order_qty             SMALLINT      NOT NULL CONSTRAINT CK_platasod_qty CHECK (order_qty > 0),
    product_id            INT           NOT NULL CONSTRAINT FK_platasod_prod REFERENCES Plata.product(product_id),
    special_offer_id      INT           NOT NULL CONSTRAINT FK_platasod_offer REFERENCES Plata.special_offer(special_offer_id),
    unit_price            DECIMAL(19,4) NOT NULL CONSTRAINT CK_platasod_price CHECK (unit_price >= 0),
    unit_price_discount   DECIMAL(9,4)  NOT NULL CONSTRAINT CK_platasod_disc CHECK (unit_price_discount BETWEEN 0 AND 1),
    line_total            DECIMAL(19,4) NOT NULL,
    modified_date         DATETIME2(3)  NOT NULL,
    CONSTRAINT PK_plata_sod PRIMARY KEY (sales_order_id, sales_order_detail_id)
);
GO
CREATE TABLE Plata.order_reason (
    sales_order_id  INT NOT NULL CONSTRAINT FK_plataor_soh REFERENCES Plata.sales_order_header(sales_order_id),
    sales_reason_id INT NOT NULL CONSTRAINT FK_plataor_reason REFERENCES Plata.sales_reason(sales_reason_id),
    CONSTRAINT PK_plata_order_reason PRIMARY KEY (sales_order_id, sales_reason_id)
);
GO
CREATE TABLE Plata.product_inventory (
    product_id  INT      NOT NULL CONSTRAINT FK_platainv_prod REFERENCES Plata.product(product_id),
    location_id INT      NOT NULL CONSTRAINT FK_platainv_loc REFERENCES Plata.location(location_id),
    shelf       NVARCHAR(10) NOT NULL,
    bin         SMALLINT NOT NULL,
    quantity    SMALLINT NOT NULL CONSTRAINT CK_platainv_qty CHECK (quantity >= 0),
    CONSTRAINT PK_plata_inventory PRIMARY KEY (product_id, location_id)
);
GO
CREATE TABLE Plata.plan_metas (
    territory_id          INT           NOT NULL CONSTRAINT FK_platameta_terr REFERENCES Plata.sales_territory(territory_id),
    anio                  SMALLINT      NOT NULL,
    mes                   TINYINT       NOT NULL CONSTRAINT CK_platameta_mes CHECK (mes BETWEEN 1 AND 12),
    meta_ingresos         DECIMAL(19,4) NOT NULL CONSTRAINT CK_platameta_meta CHECK (meta_ingresos > 0),
    presupuesto_marketing DECIMAL(19,4) NOT NULL CONSTRAINT CK_platameta_ppto CHECK (presupuesto_marketing >= 0),
    zona_comercial        NVARCHAR(40)  NOT NULL,
    gerencia_zona         NVARCHAR(40)  NOT NULL,
    canal_prioritario     NVARCHAR(20)  NOT NULL,
    fecha_revision        DATE          NOT NULL,
    observacion           NVARCHAR(200) NULL,
    CONSTRAINT PK_plata_plan_metas PRIMARY KEY (territory_id, anio, mes)
);
GO
CREATE TABLE Plata.feriado (
    fecha         DATE          NOT NULL CONSTRAINT PK_plata_feriado PRIMARY KEY,
    nombre_feriado NVARCHAR(100) NOT NULL,
    tipo          NVARCHAR(20)  NOT NULL
);
GO

/* ---------------------------------------------------------------------------
   Catalogo de reglas de calidad (documentacion viva: se consulta en la defensa)
   --------------------------------------------------------------------------- */
IF OBJECT_ID(N'Control.regla_calidad', N'U') IS NULL
CREATE TABLE Control.regla_calidad (
    regla       VARCHAR(20)   NOT NULL CONSTRAINT PK_control_regla PRIMARY KEY,
    tabla       VARCHAR(80)   NOT NULL,
    descripcion NVARCHAR(300) NOT NULL,
    accion      VARCHAR(20)   NOT NULL,
    prioridad   INT           NOT NULL
);
GO
MERGE Control.regla_calidad AS d
USING (VALUES
 ('H01','sales_order_header','SalesOrderID no numerico o nulo','RECHAZAR',1),
 ('H02','sales_order_header','OrderDate no convertible a fecha','RECHAZAR',2),
 ('H03','sales_order_header','DueDate o ShipDate anterior a OrderDate','RECHAZAR',3),
 ('H04','sales_order_header','CustomerID inexistente en Plata.customer','RECHAZAR',4),
 ('H05','sales_order_header','TerritoryID o ShipMethodID inexistente','RECHAZAR',5),
 ('H06','sales_order_header','Importe negativo o no numerico','RECHAZAR',6),
 ('H07','sales_order_header','TotalDue <> SubTotal+TaxAmt+Freight (tolerancia 0,01)','RECHAZAR',7),
 ('H08','sales_order_header','SalesOrderID duplicado: se conserva ModifiedDate mas reciente','DEDUPLICAR',8),
 ('D01','sales_order_detail','Clave (SalesOrderID, SalesOrderDetailID) no numerica','RECHAZAR',1),
 ('D02','sales_order_detail','OrderQty menor o igual a cero','RECHAZAR',2),
 ('D03','sales_order_detail','UnitPrice negativo o descuento fuera de [0,1]','RECHAZAR',3),
 ('D04','sales_order_detail','LineTotal <> OrderQty*UnitPrice*(1-descuento) (tol. 0,01)','RECHAZAR',4),
 ('D05','sales_order_detail','Pedido huerfano: no existe en Plata.sales_order_header','RECHAZAR',5),
 ('D06','sales_order_detail','ProductID o SpecialOfferID inexistente','RECHAZAR',6),
 ('D07','sales_order_detail','Clave duplicada: se conserva ModifiedDate mas reciente','DEDUPLICAR',7),
 ('C01','customer','CustomerID no numerico','RECHAZAR',1),
 ('C02','customer','TerritoryID inexistente','RECHAZAR',2),
 ('C03','customer','CustomerID duplicado','DEDUPLICAR',3),
 ('P01','product','ProductID no numerico o precio no numerico','RECHAZAR',1),
 ('P02','product','SellEndDate anterior a SellStartDate','RECHAZAR',2),
 ('P03','product','Precio de lista o costo negativo','RECHAZAR',3),
 ('P04','product','ProductID duplicado','DEDUPLICAR',4),
 ('I01','product_inventory','Clave (ProductID, LocationID) huerfana','RECHAZAR',1),
 ('I02','product_inventory','Quantity negativa','RECHAZAR',2),
 ('I03','product_inventory','Clave duplicada','DEDUPLICAR',3),
 ('M01','plan_metas','Territorio no mapeable a Sales.SalesTerritory','RECHAZAR',1),
 ('M02','plan_metas','Mes no interpretable (formatos jun-2024, 2024/06, 06-2024, JUN 2024)','RECHAZAR',2),
 ('M03','plan_metas','Meta o presupuesto no numerico, vacio o no positivo','RECHAZAR',3),
 ('M04','plan_metas','Clave (territorio, anio, mes) duplicada: gana la revision mas reciente','DEDUPLICAR',4),
 ('F01','feriado','Fecha no convertible','RECHAZAR',1),
 ('F02','feriado','Fecha duplicada','DEDUPLICAR',2),
 ('G01','catalogos','Clave de catalogo no numerica o nombre vacio','RECHAZAR',1),
 ('G02','catalogos','Clave de catalogo duplicada','DEDUPLICAR',2)
) AS o(regla, tabla, descripcion, accion, prioridad)
ON d.regla = o.regla
WHEN MATCHED THEN UPDATE SET tabla = o.tabla, descripcion = o.descripcion, accion = o.accion, prioridad = o.prioridad
WHEN NOT MATCHED THEN INSERT (regla, tabla, descripcion, accion, prioridad)
     VALUES (o.regla, o.tabla, o.descripcion, o.accion, o.prioridad);
GO

PRINT '02/01 OK: 20 tablas de Plata + catalogo de 33 reglas de calidad.';
GO

/* ==================== 02_silver/02_sp_cargar_plata.sql ==================== */
/* ============================================================================
   INF432 · Proyecto final · Grupo 47
   02_silver/02_sp_cargar_plata.sql

   R3: Bronce -> Plata con tipos correctos, valores estandarizados, duplicados
   eliminados con regla documentada, filas invalidas registradas y cifras de
   control.

   Plata.usp_cargar_plata
     · Full refresh transaccional (DELETE en orden hijo->padre + INSERT).
     · Estandarizacion de texto: sin CHAR(13), sin espacios a los lados,
       espacios internos multiples colapsados a uno, mayusculas donde aplica.
     · Tipado con TRY_CONVERT: lo que no convierte se RECHAZA, nunca se
       convierte silenciosamente en NULL.
     · Deduplicacion: ROW_NUMBER() por clave de negocio, gana ModifiedDate
       (o Fecha_Revision en el plan comercial) mas reciente; empates resueltos
       por importe y por texto para que el resultado sea determinista.
     · Cada fila descartada queda en Control.rechazo_plata con su regla.
     · Cifras de control: filas leidas / rechazadas / cargadas y conciliacion
       de importes recalculada desde Bronce para las filas aceptadas.
   ============================================================================ */
USE INF432_PF_G47;
GO
SET NOCOUNT ON;
GO

IF OBJECT_ID(N'Plata.usp_cargar_plata', N'P') IS NULL EXEC(N'CREATE PROCEDURE Plata.usp_cargar_plata AS SELECT 1;');
GO
ALTER PROCEDURE Plata.usp_cargar_plata
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @carga_id INT, @paso INT = 0;
    DECLARE @leidas BIGINT, @rech BIGINT, @carg BIGINT, @so DECIMAL(19,4), @sd DECIMAL(19,4);
    DECLARE @fecha_ref DATE = (SELECT CAST(valor AS DATE) FROM Control.parametro WHERE clave = 'fecha_fin_serie');

    EXEC Control.usp_iniciar_carga @proceso = 'PLATA', @carga_id = @carga_id OUTPUT;

    BEGIN TRY
        BEGIN TRANSACTION;

        /* Se usa DELETE y no TRUNCATE porque las tablas de Plata declaran claves
           foraneas: SQL Server no permite TRUNCATE sobre una tabla referenciada
           por una FK. El orden es hijo -> padre para no violar ninguna FK. */
        DELETE FROM Plata.sales_order_detail;
        DELETE FROM Plata.order_reason;
        DELETE FROM Plata.product_inventory;
        DELETE FROM Plata.sales_person_quota;
        DELETE FROM Plata.sales_order_header;
        DELETE FROM Plata.currency_rate;
        DELETE FROM Plata.product;
        DELETE FROM Plata.product_subcategory;
        DELETE FROM Plata.product_category;
        DELETE FROM Plata.customer;
        DELETE FROM Plata.sales_person;
        DELETE FROM Plata.plan_metas;
        DELETE FROM Plata.sales_territory;
        DELETE FROM Plata.country_region;
        DELETE FROM Plata.special_offer;
        DELETE FROM Plata.ship_method;
        DELETE FROM Plata.sales_reason;
        DELETE FROM Plata.currency;
        DELETE FROM Plata.location;
        DELETE FROM Plata.feriado;

        /* =====================================================================
           1. Person.CountryRegion  (catalogo)
           ===================================================================== */
        SET @paso = 1;
        IF OBJECT_ID('tempdb..#c000') IS NOT NULL DROP TABLE #c000;
        SELECT * INTO #c000 FROM (
            SELECT codigo = UPPER(LTRIM(RTRIM(REPLACE(CountryRegionCode, CHAR(13), N'')))),
                   nombre = LTRIM(RTRIM(REPLACE(Name, CHAR(13), N''))),
                   rn = ROW_NUMBER() OVER (PARTITION BY UPPER(LTRIM(RTRIM(REPLACE(CountryRegionCode, CHAR(13), N''))))
                                           ORDER BY ModifiedDate DESC, Name ASC)
            FROM Bronce.aw_CountryRegion
        
        ) AS sb;
        INSERT INTO Control.rechazo_plata (carga_id, tabla_origen, clave_negocio, regla, descripcion, valor_crudo)
        SELECT @carga_id, 'country_region', codigo,
               CASE WHEN codigo IS NULL OR LEN(codigo) <> 2 OR nombre IS NULL OR nombre = N'' THEN 'G01' ELSE 'G02' END,
               CASE WHEN codigo IS NULL OR LEN(codigo) <> 2 OR nombre IS NULL OR nombre = N''
                    THEN N'Clave de pais invalida o nombre vacio' ELSE N'Clave de pais duplicada' END,
               CONCAT(N'codigo=', codigo, N'; nombre=', nombre)
        FROM #c000 b WHERE codigo IS NULL OR LEN(codigo) <> 2 OR nombre IS NULL OR nombre = N'' OR rn > 1;

        INSERT INTO Plata.country_region (country_region_code, country_name)
        SELECT codigo, nombre FROM #c000 b
        WHERE codigo IS NOT NULL AND LEN(codigo) = 2 AND nombre IS NOT NULL AND nombre <> N'' AND rn = 1;
        DROP TABLE #c000;

        SELECT @leidas = COUNT_BIG(*) FROM Bronce.aw_CountryRegion;
        SELECT @carg = COUNT_BIG(*) FROM Plata.country_region;
        SELECT @rech = COUNT_BIG(*) FROM Control.rechazo_plata WHERE carga_id = @carga_id AND tabla_origen = 'country_region';
        EXEC Control.usp_cifra @carga_id, 'PLATA', 'Bronce->Plata', 'country_region', @leidas, @rech, @carg, NULL, NULL;
        EXEC Control.usp_bitacora @carga_id, @paso, 'PLATA', 'country_region', N'Catalogo de paises tipado y estandarizado.', @carg;

        /* =====================================================================
           2. Sales.SalesTerritory
           ===================================================================== */
        SET @paso = 2;
        IF OBJECT_ID('tempdb..#c010') IS NOT NULL DROP TABLE #c010;
        SELECT * INTO #c010 FROM (
            SELECT tid = TRY_CONVERT(INT, LTRIM(RTRIM(REPLACE(TerritoryID, CHAR(13), N'')))),
                   nombre = LTRIM(RTRIM(REPLACE(Name, CHAR(13), N''))),
                   pais = UPPER(LTRIM(RTRIM(REPLACE(CountryRegionCode, CHAR(13), N'')))),
                   grupo = LTRIM(RTRIM(REPLACE([Group], CHAR(13), N''))),
                   ytd = TRY_CONVERT(DECIMAL(19,4), LTRIM(RTRIM(REPLACE(SalesYTD, CHAR(13), N'')))),
                   ly  = TRY_CONVERT(DECIMAL(19,4), LTRIM(RTRIM(REPLACE(SalesLastYear, CHAR(13), N'')))),
                   rn = ROW_NUMBER() OVER (PARTITION BY TRY_CONVERT(INT, LTRIM(RTRIM(REPLACE(TerritoryID, CHAR(13), N''))))
                                           ORDER BY ModifiedDate DESC, Name ASC)
            FROM Bronce.aw_SalesTerritory
        
        ) AS sb;
        INSERT INTO Control.rechazo_plata (carga_id, tabla_origen, clave_negocio, regla, descripcion, valor_crudo)
        SELECT @carga_id, 'sales_territory', CONVERT(NVARCHAR(20), tid),
               CASE WHEN tid IS NULL OR nombre IS NULL OR ytd IS NULL OR ly IS NULL THEN 'G01'
                    WHEN NOT EXISTS (SELECT 1 FROM Plata.country_region c WHERE c.country_region_code = b.pais) THEN 'G01'
                    ELSE 'G02' END,
               CASE WHEN tid IS NULL OR nombre IS NULL OR ytd IS NULL OR ly IS NULL THEN N'Clave, nombre o importe invalido'
                    WHEN NOT EXISTS (SELECT 1 FROM Plata.country_region c WHERE c.country_region_code = b.pais) THEN N'Pais inexistente'
                    ELSE N'Territorio duplicado' END,
               CONCAT(N'tid=', tid, N'; pais=', pais)
        FROM #c010 b WHERE tid IS NULL OR nombre IS NULL OR ytd IS NULL OR ly IS NULL
                  OR NOT EXISTS (SELECT 1 FROM Plata.country_region c WHERE c.country_region_code = b.pais) OR rn > 1;

        INSERT INTO Plata.sales_territory (territory_id, territory_name, country_region_code, territory_group, sales_ytd, sales_last_year)
        SELECT tid, nombre, pais, grupo, ytd, ly FROM #c010 b
        WHERE tid IS NOT NULL AND nombre IS NOT NULL AND ytd IS NOT NULL AND ly IS NOT NULL AND rn = 1
          AND EXISTS (SELECT 1 FROM Plata.country_region c WHERE c.country_region_code = b.pais);
        DROP TABLE #c010;

        SELECT @leidas = COUNT_BIG(*) FROM Bronce.aw_SalesTerritory;
        SELECT @carg = COUNT_BIG(*) FROM Plata.sales_territory;
        SELECT @rech = COUNT_BIG(*) FROM Control.rechazo_plata WHERE carga_id = @carga_id AND tabla_origen = 'sales_territory';
        EXEC Control.usp_cifra @carga_id, 'PLATA', 'Bronce->Plata', 'sales_territory', @leidas, @rech, @carg, NULL, NULL;
        EXEC Control.usp_bitacora @carga_id, @paso, 'PLATA', 'sales_territory', N'Territorios con FK a pais validada.', @carg;

        /* =====================================================================
           3. Sales.Customer  (sin datos personales: solo claves y tipo)
           ===================================================================== */
        SET @paso = 3;
        IF OBJECT_ID('tempdb..#c020') IS NOT NULL DROP TABLE #c020;
        SELECT * INTO #c020 FROM (
            SELECT cid = TRY_CONVERT(INT, LTRIM(RTRIM(REPLACE(CustomerID, CHAR(13), N'')))),
                   pid = TRY_CONVERT(INT, NULLIF(LTRIM(RTRIM(REPLACE(PersonID, CHAR(13), N''))), N'')),
                   sid = TRY_CONVERT(INT, NULLIF(LTRIM(RTRIM(REPLACE(StoreID, CHAR(13), N''))), N'')),
                   tid = TRY_CONVERT(INT, LTRIM(RTRIM(REPLACE(TerritoryID, CHAR(13), N'')))),
                   cta = UPPER(LTRIM(RTRIM(REPLACE(AccountNumber, CHAR(13), N'')))),
                   md  = TRY_CONVERT(DATETIME2(3), LTRIM(RTRIM(REPLACE(ModifiedDate, CHAR(13), N'')))),
                   rn = ROW_NUMBER() OVER (PARTITION BY TRY_CONVERT(INT, LTRIM(RTRIM(REPLACE(CustomerID, CHAR(13), N''))))
                                           ORDER BY ModifiedDate DESC, AccountNumber ASC)
            FROM Bronce.aw_Customer
        
        ) AS sb;
        INSERT INTO Control.rechazo_plata (carga_id, tabla_origen, clave_negocio, regla, descripcion, valor_crudo)
        SELECT @carga_id, 'customer', CONVERT(NVARCHAR(20), cid),
               CASE WHEN cid IS NULL THEN 'C01'
                    WHEN NOT EXISTS (SELECT 1 FROM Plata.sales_territory t WHERE t.territory_id = b.tid) THEN 'C02'
                    ELSE 'C03' END,
               CASE WHEN cid IS NULL THEN N'CustomerID no numerico'
                    WHEN NOT EXISTS (SELECT 1 FROM Plata.sales_territory t WHERE t.territory_id = b.tid) THEN N'TerritoryID inexistente'
                    ELSE N'CustomerID duplicado' END,
               CONCAT(N'cid=', cid, N'; tid=', tid)
        FROM #c020 b WHERE cid IS NULL
                  OR NOT EXISTS (SELECT 1 FROM Plata.sales_territory t WHERE t.territory_id = b.tid) OR rn > 1;

        INSERT INTO Plata.customer (customer_id, person_id, store_id, territory_id, account_number, tipo_cliente, modified_date)
        SELECT cid, pid, sid, tid, cta,
               CASE WHEN pid IS NOT NULL AND sid IS NOT NULL THEN 'Persona de tienda'
                    WHEN sid IS NOT NULL THEN 'Tienda' ELSE 'Persona' END, md
        FROM #c020 b WHERE cid IS NOT NULL AND rn = 1
          AND EXISTS (SELECT 1 FROM Plata.sales_territory t WHERE t.territory_id = b.tid);
        DROP TABLE #c020;

        SELECT @leidas = COUNT_BIG(*) FROM Bronce.aw_Customer;
        SELECT @carg = COUNT_BIG(*) FROM Plata.customer;
        SELECT @rech = COUNT_BIG(*) FROM Control.rechazo_plata WHERE carga_id = @carga_id AND tabla_origen = 'customer';
        EXEC Control.usp_cifra @carga_id, 'PLATA', 'Bronce->Plata', 'customer', @leidas, @rech, @carg, NULL, NULL;
        EXEC Control.usp_bitacora @carga_id, @paso, 'PLATA', 'customer',
             N'Clientes anonimizados: solo claves, cuenta y tipo. Sin nombres, correos ni telefonos.', @carg;

        /* =====================================================================
           4-5. Jerarquia de producto (categoria -> subcategoria)
           ===================================================================== */
        SET @paso = 4;
        IF OBJECT_ID('tempdb..#c030') IS NOT NULL DROP TABLE #c030;
        SELECT * INTO #c030 FROM (
            SELECT id = TRY_CONVERT(INT, LTRIM(RTRIM(REPLACE(ProductCategoryID, CHAR(13), N'')))),
                   nombre = LTRIM(RTRIM(REPLACE(Name, CHAR(13), N''))),
                   rn = ROW_NUMBER() OVER (PARTITION BY TRY_CONVERT(INT, LTRIM(RTRIM(REPLACE(ProductCategoryID, CHAR(13), N''))))
                                           ORDER BY ModifiedDate DESC, Name ASC)
            FROM Bronce.aw_ProductCategory
        
        ) AS sb;
        INSERT INTO Control.rechazo_plata (carga_id, tabla_origen, clave_negocio, regla, descripcion, valor_crudo)
        SELECT @carga_id, 'product_category', CONVERT(NVARCHAR(20), id),
               CASE WHEN id IS NULL OR nombre IS NULL OR nombre = N'' THEN 'G01' ELSE 'G02' END,
               CASE WHEN id IS NULL OR nombre IS NULL OR nombre = N'' THEN N'Clave o nombre invalido' ELSE N'Categoria duplicada' END,
               CONCAT(N'id=', id, N'; nombre=', nombre)
        FROM #c030 b WHERE id IS NULL OR nombre IS NULL OR nombre = N'' OR rn > 1;
        INSERT INTO Plata.product_category (product_category_id, category_name)
        SELECT id, nombre FROM #c030 b WHERE id IS NOT NULL AND nombre IS NOT NULL AND nombre <> N'' AND rn = 1;
        DROP TABLE #c030;

        SELECT @leidas = COUNT_BIG(*) FROM Bronce.aw_ProductCategory;
        SELECT @carg = COUNT_BIG(*) FROM Plata.product_category;
        SELECT @rech = COUNT_BIG(*) FROM Control.rechazo_plata WHERE carga_id = @carga_id AND tabla_origen = 'product_category';
        EXEC Control.usp_cifra @carga_id, 'PLATA', 'Bronce->Plata', 'product_category', @leidas, @rech, @carg, NULL, NULL;

        SET @paso = 5;
        IF OBJECT_ID('tempdb..#c040') IS NOT NULL DROP TABLE #c040;
        SELECT * INTO #c040 FROM (
            SELECT id = TRY_CONVERT(INT, LTRIM(RTRIM(REPLACE(ProductSubcategoryID, CHAR(13), N'')))),
                   cat = TRY_CONVERT(INT, LTRIM(RTRIM(REPLACE(ProductCategoryID, CHAR(13), N'')))),
                   nombre = LTRIM(RTRIM(REPLACE(Name, CHAR(13), N''))),
                   rn = ROW_NUMBER() OVER (PARTITION BY TRY_CONVERT(INT, LTRIM(RTRIM(REPLACE(ProductSubcategoryID, CHAR(13), N''))))
                                           ORDER BY ModifiedDate DESC, Name ASC)
            FROM Bronce.aw_ProductSubcategory
        
        ) AS sb;
        INSERT INTO Control.rechazo_plata (carga_id, tabla_origen, clave_negocio, regla, descripcion, valor_crudo)
        SELECT @carga_id, 'product_subcategory', CONVERT(NVARCHAR(20), id),
               CASE WHEN id IS NULL OR nombre IS NULL OR nombre = N'' THEN 'G01'
                    WHEN NOT EXISTS (SELECT 1 FROM Plata.product_category c WHERE c.product_category_id = b.cat) THEN 'G01'
                    ELSE 'G02' END,
               CASE WHEN id IS NULL OR nombre IS NULL OR nombre = N'' THEN N'Clave o nombre invalido'
                    WHEN NOT EXISTS (SELECT 1 FROM Plata.product_category c WHERE c.product_category_id = b.cat) THEN N'Categoria inexistente'
                    ELSE N'Subcategoria duplicada' END,
               CONCAT(N'id=', id, N'; cat=', cat)
        FROM #c040 b WHERE id IS NULL OR nombre IS NULL OR nombre = N''
                  OR NOT EXISTS (SELECT 1 FROM Plata.product_category c WHERE c.product_category_id = b.cat) OR rn > 1;
        INSERT INTO Plata.product_subcategory (product_subcategory_id, product_category_id, subcategory_name)
        SELECT id, cat, nombre FROM #c040 b WHERE id IS NOT NULL AND nombre IS NOT NULL AND nombre <> N'' AND rn = 1
          AND EXISTS (SELECT 1 FROM Plata.product_category c WHERE c.product_category_id = b.cat);
        DROP TABLE #c040;

        SELECT @leidas = COUNT_BIG(*) FROM Bronce.aw_ProductSubcategory;
        SELECT @carg = COUNT_BIG(*) FROM Plata.product_subcategory;
        SELECT @rech = COUNT_BIG(*) FROM Control.rechazo_plata WHERE carga_id = @carga_id AND tabla_origen = 'product_subcategory';
        EXEC Control.usp_cifra @carga_id, 'PLATA', 'Bronce->Plata', 'product_subcategory', @leidas, @rech, @carg, NULL, NULL;

        /* =====================================================================
           6. Production.Product  (limpieza real: NCHAR con espacios, codigos)
           ===================================================================== */
        SET @paso = 6;
        IF OBJECT_ID('tempdb..#c050') IS NOT NULL DROP TABLE #c050;
        SELECT * INTO #c050 FROM (
            SELECT pid = TRY_CONVERT(INT, LTRIM(RTRIM(REPLACE(ProductID, CHAR(13), N'')))),
                   nombre = LTRIM(RTRIM(REPLACE(Name, CHAR(13), N''))),
                   numero = UPPER(LTRIM(RTRIM(REPLACE(ProductNumber, CHAR(13), N'')))),
                   mk = TRY_CONVERT(BIT, LTRIM(RTRIM(REPLACE(MakeFlag, CHAR(13), N'')))),
                   fg = TRY_CONVERT(BIT, LTRIM(RTRIM(REPLACE(FinishedGoodsFlag, CHAR(13), N'')))),
                   color = NULLIF(LTRIM(RTRIM(REPLACE(Color, CHAR(13), N''))), N''),
                   ssl = TRY_CONVERT(SMALLINT, LTRIM(RTRIM(REPLACE(SafetyStockLevel, CHAR(13), N'')))),
                   rp  = TRY_CONVERT(SMALLINT, LTRIM(RTRIM(REPLACE(ReorderPoint, CHAR(13), N'')))),
                   cost = TRY_CONVERT(DECIMAL(19,4), LTRIM(RTRIM(REPLACE(StandardCost, CHAR(13), N'')))),
                   price = TRY_CONVERT(DECIMAL(19,4), LTRIM(RTRIM(REPLACE(ListPrice, CHAR(13), N'')))),
                   size = NULLIF(LTRIM(RTRIM(REPLACE(Size, CHAR(13), N''))), N''),
                   sum_ = NULLIF(UPPER(LTRIM(RTRIM(REPLACE(SizeUnitMeasureCode, CHAR(13), N'')))), N''),
                   weight = TRY_CONVERT(DECIMAL(8,2), NULLIF(LTRIM(RTRIM(REPLACE(Weight, CHAR(13), N''))), N'')),
                   dtm = TRY_CONVERT(INT, LTRIM(RTRIM(REPLACE(DaysToManufacture, CHAR(13), N'')))),
                   line = NULLIF(UPPER(LTRIM(RTRIM(REPLACE(ProductLine, CHAR(13), N'')))), N''),
                   class = NULLIF(UPPER(LTRIM(RTRIM(REPLACE(Class, CHAR(13), N'')))), N''),
                   style = NULLIF(UPPER(LTRIM(RTRIM(REPLACE(Style, CHAR(13), N'')))), N''),
                   sub = TRY_CONVERT(INT, NULLIF(LTRIM(RTRIM(REPLACE(ProductSubcategoryID, CHAR(13), N''))), N'')),
                   ssd = TRY_CONVERT(DATE, LTRIM(RTRIM(REPLACE(SellStartDate, CHAR(13), N'')))),
                   sed = TRY_CONVERT(DATE, NULLIF(LTRIM(RTRIM(REPLACE(SellEndDate, CHAR(13), N''))), N'')),
                   dis = TRY_CONVERT(DATE, NULLIF(LTRIM(RTRIM(REPLACE(DiscontinuedDate, CHAR(13), N''))), N'')),
                   md = TRY_CONVERT(DATETIME2(3), LTRIM(RTRIM(REPLACE(ModifiedDate, CHAR(13), N'')))),
                   rn = ROW_NUMBER() OVER (PARTITION BY TRY_CONVERT(INT, LTRIM(RTRIM(REPLACE(ProductID, CHAR(13), N''))))
                                           ORDER BY ModifiedDate DESC, ProductNumber ASC)
            FROM Bronce.aw_Product
        
        ) AS sb;
        INSERT INTO Control.rechazo_plata (carga_id, tabla_origen, clave_negocio, regla, descripcion, valor_crudo)
        SELECT @carga_id, 'product', CONVERT(NVARCHAR(20), pid),
               CASE WHEN pid IS NULL OR price IS NULL OR cost IS NULL OR ssd IS NULL THEN 'P01'
                    WHEN sed IS NOT NULL AND sed < ssd THEN 'P02'
                    WHEN price < 0 OR cost < 0 THEN 'P03' ELSE 'P04' END,
               CASE WHEN pid IS NULL OR price IS NULL OR cost IS NULL OR ssd IS NULL THEN N'Clave, precio o fecha de inicio invalidos'
                    WHEN sed IS NOT NULL AND sed < ssd THEN N'SellEndDate anterior a SellStartDate'
                    WHEN price < 0 OR cost < 0 THEN N'Precio o costo negativo' ELSE N'ProductID duplicado' END,
               CONCAT(N'pid=', pid, N'; price=', price, N'; cost=', cost)
        FROM #c050 b WHERE pid IS NULL OR price IS NULL OR cost IS NULL OR ssd IS NULL
                  OR (sed IS NOT NULL AND sed < ssd) OR price < 0 OR cost < 0 OR rn > 1;

        INSERT INTO Plata.product (product_id, product_name, product_number, make_flag, finished_goods_flag, color,
                safety_stock_level, reorder_point, standard_cost, list_price, size, size_unit_measure_code, weight,
                days_to_manufacture, product_line, product_line_desc, product_class, product_class_desc,
                product_style, product_style_desc, product_subcategory_id, sell_start_date, sell_end_date,
                discontinued_date, estado_venta, modified_date)
        SELECT pid, nombre, numero, ISNULL(mk, 0), ISNULL(fg, 0), color, ISNULL(ssl, 0), ISNULL(rp, 0), cost, price,
               size, sum_, weight, ISNULL(dtm, 0),
               line, CASE line WHEN 'R' THEN N'Carretera' WHEN 'M' THEN N'Montana' WHEN 'T' THEN N'Turismo'
                               WHEN 'S' THEN N'Estandar' ELSE NULL END,
               class, CASE class WHEN 'H' THEN N'Alta' WHEN 'M' THEN N'Media' WHEN 'L' THEN N'Baja' ELSE NULL END,
               style, CASE style WHEN 'U' THEN N'Unisex' WHEN 'M' THEN N'Hombre' WHEN 'W' THEN N'Mujer' ELSE NULL END,
               CASE WHEN EXISTS (SELECT 1 FROM Plata.product_subcategory s WHERE s.product_subcategory_id = b.sub)
                    THEN sub ELSE NULL END,
               ssd, sed, dis,
               CASE WHEN dis IS NOT NULL THEN 'Descatalogado'
                    WHEN sed IS NOT NULL AND sed < @fecha_ref THEN 'Fin de venta'
                    WHEN ssd > @fecha_ref THEN 'Programado' ELSE 'Activo' END,
               md
        FROM #c050 b WHERE pid IS NOT NULL AND price IS NOT NULL AND cost IS NOT NULL AND ssd IS NOT NULL
                  AND NOT (sed IS NOT NULL AND sed < ssd) AND price >= 0 AND cost >= 0 AND rn = 1;
        DROP TABLE #c050;

        SELECT @leidas = COUNT_BIG(*) FROM Bronce.aw_Product;
        SELECT @carg = COUNT_BIG(*) FROM Plata.product;
        SELECT @rech = COUNT_BIG(*) FROM Control.rechazo_plata WHERE carga_id = @carga_id AND tabla_origen = 'product';
        EXEC Control.usp_cifra @carga_id, 'PLATA', 'Bronce->Plata', 'product', @leidas, @rech, @carg, NULL, NULL;
        EXEC Control.usp_bitacora @carga_id, @paso, 'PLATA', 'product',
             N'NCHAR con espacios recortados, codigos R/M/T y H/M/L traducidos, estado de venta derivado.', @carg;

        /* =====================================================================
           7-8. Moneda y tipo de cambio
           ===================================================================== */
        SET @paso = 7;
        IF OBJECT_ID('tempdb..#c060') IS NOT NULL DROP TABLE #c060;
        SELECT * INTO #c060 FROM (
            SELECT cod = UPPER(LTRIM(RTRIM(REPLACE(CurrencyCode, CHAR(13), N'')))),
                   nombre = LTRIM(RTRIM(REPLACE(Name, CHAR(13), N''))),
                   rn = ROW_NUMBER() OVER (PARTITION BY UPPER(LTRIM(RTRIM(REPLACE(CurrencyCode, CHAR(13), N''))))
                                           ORDER BY ModifiedDate DESC, Name ASC)
            FROM Bronce.aw_Currency
        
        ) AS sb;
        INSERT INTO Control.rechazo_plata (carga_id, tabla_origen, clave_negocio, regla, descripcion, valor_crudo)
        SELECT @carga_id, 'currency', cod, CASE WHEN cod IS NULL OR LEN(cod) <> 3 OR nombre IS NULL OR nombre = N'' THEN 'G01' ELSE 'G02' END,
               CASE WHEN cod IS NULL OR LEN(cod) <> 3 OR nombre IS NULL OR nombre = N'' THEN N'Codigo o nombre invalido' ELSE N'Moneda duplicada' END,
               CONCAT(N'cod=', cod)
        FROM #c060 b WHERE cod IS NULL OR LEN(cod) <> 3 OR nombre IS NULL OR nombre = N'' OR rn > 1;
        INSERT INTO Plata.currency (currency_code, currency_name)
        SELECT cod, nombre FROM #c060 b WHERE cod IS NOT NULL AND LEN(cod) = 3 AND nombre IS NOT NULL AND nombre <> N'' AND rn = 1;
        DROP TABLE #c060;
        SELECT @leidas = COUNT_BIG(*) FROM Bronce.aw_Currency;
        SELECT @carg = COUNT_BIG(*) FROM Plata.currency;
        SELECT @rech = COUNT_BIG(*) FROM Control.rechazo_plata WHERE carga_id = @carga_id AND tabla_origen = 'currency';
        EXEC Control.usp_cifra @carga_id, 'PLATA', 'Bronce->Plata', 'currency', @leidas, @rech, @carg, NULL, NULL;

        SET @paso = 8;
        IF OBJECT_ID('tempdb..#c070') IS NOT NULL DROP TABLE #c070;
        SELECT * INTO #c070 FROM (
            SELECT id = TRY_CONVERT(INT, LTRIM(RTRIM(REPLACE(CurrencyRateID, CHAR(13), N'')))),
                   f = TRY_CONVERT(DATE, LTRIM(RTRIM(REPLACE(CurrencyRateDate, CHAR(13), N'')))),
                   fr = UPPER(LTRIM(RTRIM(REPLACE(FromCurrencyCode, CHAR(13), N'')))),
                   tc = UPPER(LTRIM(RTRIM(REPLACE(ToCurrencyCode, CHAR(13), N'')))),
                   av = TRY_CONVERT(DECIMAL(19,6), LTRIM(RTRIM(REPLACE(AverageRate, CHAR(13), N'')))),
                   eo = TRY_CONVERT(DECIMAL(19,6), LTRIM(RTRIM(REPLACE(EndOfDayRate, CHAR(13), N'')))),
                   rn = ROW_NUMBER() OVER (PARTITION BY TRY_CONVERT(INT, LTRIM(RTRIM(REPLACE(CurrencyRateID, CHAR(13), N''))))
                                           ORDER BY ModifiedDate DESC, CurrencyRateDate DESC)
            FROM Bronce.aw_CurrencyRate
        
        ) AS sb;
        INSERT INTO Control.rechazo_plata (carga_id, tabla_origen, clave_negocio, regla, descripcion, valor_crudo)
        SELECT @carga_id, 'currency_rate', CONVERT(NVARCHAR(20), id),
               CASE WHEN id IS NULL OR f IS NULL OR av IS NULL OR eo IS NULL THEN 'G01'
                    WHEN NOT EXISTS (SELECT 1 FROM Plata.currency c WHERE c.currency_code = b.tc) THEN 'G01' ELSE 'G02' END,
               CASE WHEN id IS NULL OR f IS NULL OR av IS NULL OR eo IS NULL THEN N'Clave, fecha o tasa invalida'
                    WHEN NOT EXISTS (SELECT 1 FROM Plata.currency c WHERE c.currency_code = b.tc) THEN N'Moneda destino inexistente'
                    ELSE N'Tipo de cambio duplicado' END,
               CONCAT(N'id=', id, N'; to=', tc)
        FROM #c070 b WHERE id IS NULL OR f IS NULL OR av IS NULL OR eo IS NULL
                  OR NOT EXISTS (SELECT 1 FROM Plata.currency c WHERE c.currency_code = b.tc) OR rn > 1;
        INSERT INTO Plata.currency_rate (currency_rate_id, rate_date, from_currency_code, to_currency_code, average_rate, end_of_day_rate)
        SELECT id, f, fr, tc, av, eo FROM #c070 b
        WHERE id IS NOT NULL AND f IS NOT NULL AND av IS NOT NULL AND eo IS NOT NULL AND rn = 1
          AND EXISTS (SELECT 1 FROM Plata.currency c WHERE c.currency_code = b.tc);
        DROP TABLE #c070;
        SELECT @leidas = COUNT_BIG(*) FROM Bronce.aw_CurrencyRate;
        SELECT @carg = COUNT_BIG(*) FROM Plata.currency_rate;
        SELECT @rech = COUNT_BIG(*) FROM Control.rechazo_plata WHERE carga_id = @carga_id AND tabla_origen = 'currency_rate';
        EXEC Control.usp_cifra @carga_id, 'PLATA', 'Bronce->Plata', 'currency_rate', @leidas, @rech, @carg, NULL, NULL;

        /* =====================================================================
           9-11. Envio, ofertas y vendedores
           ===================================================================== */
        SET @paso = 9;
        IF OBJECT_ID('tempdb..#c080') IS NOT NULL DROP TABLE #c080;
        SELECT * INTO #c080 FROM (
            SELECT id = TRY_CONVERT(INT, LTRIM(RTRIM(REPLACE(ShipMethodID, CHAR(13), N'')))),
                   nombre = LTRIM(RTRIM(REPLACE(Name, CHAR(13), N''))),
                   base = TRY_CONVERT(DECIMAL(19,4), LTRIM(RTRIM(REPLACE(ShipBase, CHAR(13), N'')))),
                   rate = TRY_CONVERT(DECIMAL(19,4), LTRIM(RTRIM(REPLACE(ShipRate, CHAR(13), N'')))),
                   rn = ROW_NUMBER() OVER (PARTITION BY TRY_CONVERT(INT, LTRIM(RTRIM(REPLACE(ShipMethodID, CHAR(13), N''))))
                                           ORDER BY ModifiedDate DESC, Name ASC)
            FROM Bronce.aw_ShipMethod
        
        ) AS sb;
        INSERT INTO Control.rechazo_plata (carga_id, tabla_origen, clave_negocio, regla, descripcion, valor_crudo)
        SELECT @carga_id, 'ship_method', CONVERT(NVARCHAR(20), id),
               CASE WHEN id IS NULL OR nombre IS NULL OR base IS NULL OR rate IS NULL THEN 'G01' ELSE 'G02' END,
               CASE WHEN id IS NULL OR nombre IS NULL OR base IS NULL OR rate IS NULL THEN N'Clave, nombre o tarifa invalida' ELSE N'Metodo de envio duplicado' END,
               CONCAT(N'id=', id)
        FROM #c080 b WHERE id IS NULL OR nombre IS NULL OR base IS NULL OR rate IS NULL OR rn > 1;
        INSERT INTO Plata.ship_method (ship_method_id, ship_name, ship_base, ship_rate)
        SELECT id, nombre, base, rate FROM #c080 b WHERE id IS NOT NULL AND nombre IS NOT NULL AND base IS NOT NULL AND rate IS NOT NULL AND rn = 1;
        DROP TABLE #c080;
        SELECT @leidas = COUNT_BIG(*) FROM Bronce.aw_ShipMethod;
        SELECT @carg = COUNT_BIG(*) FROM Plata.ship_method;
        SELECT @rech = COUNT_BIG(*) FROM Control.rechazo_plata WHERE carga_id = @carga_id AND tabla_origen = 'ship_method';
        EXEC Control.usp_cifra @carga_id, 'PLATA', 'Bronce->Plata', 'ship_method', @leidas, @rech, @carg, NULL, NULL;

        SET @paso = 10;
        IF OBJECT_ID('tempdb..#c090') IS NOT NULL DROP TABLE #c090;
        SELECT * INTO #c090 FROM (
            SELECT id = TRY_CONVERT(INT, LTRIM(RTRIM(REPLACE(SpecialOfferID, CHAR(13), N'')))),
                   descr = LTRIM(RTRIM(REPLACE(Description, CHAR(13), N''))),
                   dp = TRY_CONVERT(DECIMAL(9,4), LTRIM(RTRIM(REPLACE(DiscountPct, CHAR(13), N'')))),
                   tipo = LTRIM(RTRIM(REPLACE(Type, CHAR(13), N''))),
                   cat = LTRIM(RTRIM(REPLACE(Category, CHAR(13), N''))),
                   f1 = TRY_CONVERT(DATE, LTRIM(RTRIM(REPLACE(StartDate, CHAR(13), N'')))),
                   f2 = TRY_CONVERT(DATE, LTRIM(RTRIM(REPLACE(EndDate, CHAR(13), N'')))),
                   mn = TRY_CONVERT(INT, LTRIM(RTRIM(REPLACE(MinQty, CHAR(13), N'')))),
                   mx = TRY_CONVERT(INT, NULLIF(LTRIM(RTRIM(REPLACE(MaxQty, CHAR(13), N''))), N'')),
                   rn = ROW_NUMBER() OVER (PARTITION BY TRY_CONVERT(INT, LTRIM(RTRIM(REPLACE(SpecialOfferID, CHAR(13), N''))))
                                           ORDER BY ModifiedDate DESC, Description ASC)
            FROM Bronce.aw_SpecialOffer
        
        ) AS sb;
        INSERT INTO Control.rechazo_plata (carga_id, tabla_origen, clave_negocio, regla, descripcion, valor_crudo)
        SELECT @carga_id, 'special_offer', CONVERT(NVARCHAR(20), id),
               CASE WHEN id IS NULL OR descr IS NULL OR dp IS NULL OR f1 IS NULL OR f2 IS NULL OR mn IS NULL THEN 'G01'
                    WHEN f2 < f1 THEN 'G01' ELSE 'G02' END,
               CASE WHEN id IS NULL OR descr IS NULL OR dp IS NULL OR f1 IS NULL OR f2 IS NULL OR mn IS NULL THEN N'Clave, descuento o fechas invalidas'
                    WHEN f2 < f1 THEN N'EndDate anterior a StartDate' ELSE N'Oferta duplicada' END,
               CONCAT(N'id=', id)
        FROM #c090 b WHERE id IS NULL OR descr IS NULL OR dp IS NULL OR f1 IS NULL OR f2 IS NULL OR mn IS NULL OR f2 < f1 OR rn > 1;
        INSERT INTO Plata.special_offer (special_offer_id, offer_description, discount_pct, offer_type, offer_category, start_date, end_date, min_qty, max_qty)
        SELECT id, descr, dp, tipo, cat, f1, f2, mn, mx FROM #c090 b
        WHERE id IS NOT NULL AND descr IS NOT NULL AND dp IS NOT NULL AND f1 IS NOT NULL AND f2 IS NOT NULL AND mn IS NOT NULL AND f2 >= f1 AND rn = 1;
        DROP TABLE #c090;
        SELECT @leidas = COUNT_BIG(*) FROM Bronce.aw_SpecialOffer;
        SELECT @carg = COUNT_BIG(*) FROM Plata.special_offer;
        SELECT @rech = COUNT_BIG(*) FROM Control.rechazo_plata WHERE carga_id = @carga_id AND tabla_origen = 'special_offer';
        EXEC Control.usp_cifra @carga_id, 'PLATA', 'Bronce->Plata', 'special_offer', @leidas, @rech, @carg, NULL, NULL;

        SET @paso = 11;
        IF OBJECT_ID('tempdb..#c100') IS NOT NULL DROP TABLE #c100;
        SELECT * INTO #c100 FROM (
            SELECT id = TRY_CONVERT(INT, LTRIM(RTRIM(REPLACE(BusinessEntityID, CHAR(13), N'')))),
                   tid = TRY_CONVERT(INT, NULLIF(LTRIM(RTRIM(REPLACE(TerritoryID, CHAR(13), N''))), N'')),
                   quota = TRY_CONVERT(DECIMAL(19,4), NULLIF(LTRIM(RTRIM(REPLACE(SalesQuota, CHAR(13), N''))), N'')),
                   bonus = TRY_CONVERT(DECIMAL(19,4), LTRIM(RTRIM(REPLACE(Bonus, CHAR(13), N'')))),
                   com = TRY_CONVERT(DECIMAL(9,4), LTRIM(RTRIM(REPLACE(CommissionPct, CHAR(13), N'')))),
                   rn = ROW_NUMBER() OVER (PARTITION BY TRY_CONVERT(INT, LTRIM(RTRIM(REPLACE(BusinessEntityID, CHAR(13), N''))))
                                           ORDER BY ModifiedDate DESC, BusinessEntityID ASC)
            FROM Bronce.aw_SalesPerson
        
        ) AS sb;
        INSERT INTO Control.rechazo_plata (carga_id, tabla_origen, clave_negocio, regla, descripcion, valor_crudo)
        SELECT @carga_id, 'sales_person', CONVERT(NVARCHAR(20), id),
               CASE WHEN id IS NULL OR bonus IS NULL OR com IS NULL THEN 'G01' ELSE 'G02' END,
               CASE WHEN id IS NULL OR bonus IS NULL OR com IS NULL THEN N'Clave, bono o comision invalida' ELSE N'Vendedor duplicado' END,
               CONCAT(N'id=', id, N'; tid=', tid)
        FROM #c100 b WHERE id IS NULL OR bonus IS NULL OR com IS NULL OR rn > 1;
        INSERT INTO Plata.sales_person (business_entity_id, territory_id, sales_quota, bonus, commission_pct)
        SELECT id, CASE WHEN EXISTS (SELECT 1 FROM Plata.sales_territory t WHERE t.territory_id = b.tid) THEN tid ELSE NULL END,
               quota, bonus, com
        FROM #c100 b WHERE id IS NOT NULL AND bonus IS NOT NULL AND com IS NOT NULL AND rn = 1;
        DROP TABLE #c100;
        SELECT @leidas = COUNT_BIG(*) FROM Bronce.aw_SalesPerson;
        SELECT @carg = COUNT_BIG(*) FROM Plata.sales_person;
        SELECT @rech = COUNT_BIG(*) FROM Control.rechazo_plata WHERE carga_id = @carga_id AND tabla_origen = 'sales_person';
        EXEC Control.usp_cifra @carga_id, 'PLATA', 'Bronce->Plata', 'sales_person', @leidas, @rech, @carg, NULL, NULL;
        EXEC Control.usp_bitacora @carga_id, @paso, 'PLATA', 'sales_person',
             N'Vendedores identificados solo por clave interna: sin nombre ni documento (etica).', @carg;

        SET @paso = 12;
        IF OBJECT_ID('tempdb..#c110') IS NOT NULL DROP TABLE #c110;
        SELECT * INTO #c110 FROM (
            SELECT id = TRY_CONVERT(INT, LTRIM(RTRIM(REPLACE(BusinessEntityID, CHAR(13), N'')))),
                   f = TRY_CONVERT(DATE, LTRIM(RTRIM(REPLACE(QuotaDate, CHAR(13), N'')))),
                   q = TRY_CONVERT(DECIMAL(19,4), LTRIM(RTRIM(REPLACE(SalesQuota, CHAR(13), N'')))),
                   rn = ROW_NUMBER() OVER (PARTITION BY TRY_CONVERT(INT, LTRIM(RTRIM(REPLACE(BusinessEntityID, CHAR(13), N'')))),
                                                        TRY_CONVERT(DATE, LTRIM(RTRIM(REPLACE(QuotaDate, CHAR(13), N''))))
                                           ORDER BY ModifiedDate DESC, SalesQuota DESC)
            FROM Bronce.aw_SalesPersonQuotaHistory
        
        ) AS sb;
        INSERT INTO Control.rechazo_plata (carga_id, tabla_origen, clave_negocio, regla, descripcion, valor_crudo)
        SELECT @carga_id, 'sales_person_quota', CONCAT(id, N'|', CONVERT(NVARCHAR(10), f, 23)),
               CASE WHEN id IS NULL OR f IS NULL OR q IS NULL THEN 'G01'
                    WHEN NOT EXISTS (SELECT 1 FROM Plata.sales_person s WHERE s.business_entity_id = b.id) THEN 'G01' ELSE 'G02' END,
               CASE WHEN id IS NULL OR f IS NULL OR q IS NULL THEN N'Clave, fecha o cuota invalida'
                    WHEN NOT EXISTS (SELECT 1 FROM Plata.sales_person s WHERE s.business_entity_id = b.id) THEN N'Vendedor inexistente'
                    ELSE N'Cuota duplicada' END,
               CONCAT(N'id=', id, N'; f=', f)
        FROM #c110 b WHERE id IS NULL OR f IS NULL OR q IS NULL
                  OR NOT EXISTS (SELECT 1 FROM Plata.sales_person s WHERE s.business_entity_id = b.id) OR rn > 1;
        INSERT INTO Plata.sales_person_quota (business_entity_id, quota_date, sales_quota)
        SELECT id, f, q FROM #c110 b WHERE id IS NOT NULL AND f IS NOT NULL AND q IS NOT NULL AND rn = 1
          AND EXISTS (SELECT 1 FROM Plata.sales_person s WHERE s.business_entity_id = b.id);
        DROP TABLE #c110;
        SELECT @leidas = COUNT_BIG(*) FROM Bronce.aw_SalesPersonQuotaHistory;
        SELECT @carg = COUNT_BIG(*) FROM Plata.sales_person_quota;
        SELECT @rech = COUNT_BIG(*) FROM Control.rechazo_plata WHERE carga_id = @carga_id AND tabla_origen = 'sales_person_quota';
        EXEC Control.usp_cifra @carga_id, 'PLATA', 'Bronce->Plata', 'sales_person_quota', @leidas, @rech, @carg, NULL, NULL;

        /* =====================================================================
           13-14. Motivos de venta y ubicaciones de inventario
           ===================================================================== */
        SET @paso = 13;
        IF OBJECT_ID('tempdb..#c120') IS NOT NULL DROP TABLE #c120;
        SELECT * INTO #c120 FROM (
            SELECT id = TRY_CONVERT(INT, LTRIM(RTRIM(REPLACE(SalesReasonID, CHAR(13), N'')))),
                   nombre = LTRIM(RTRIM(REPLACE(Name, CHAR(13), N''))),
                   tipo = LTRIM(RTRIM(REPLACE(ReasonType, CHAR(13), N''))),
                   rn = ROW_NUMBER() OVER (PARTITION BY TRY_CONVERT(INT, LTRIM(RTRIM(REPLACE(SalesReasonID, CHAR(13), N''))))
                                           ORDER BY ModifiedDate DESC, Name ASC)
            FROM Bronce.aw_SalesReason
        
        ) AS sb;
        INSERT INTO Control.rechazo_plata (carga_id, tabla_origen, clave_negocio, regla, descripcion, valor_crudo)
        SELECT @carga_id, 'sales_reason', CONVERT(NVARCHAR(20), id),
               CASE WHEN id IS NULL OR nombre IS NULL OR nombre = N'' THEN 'G01' ELSE 'G02' END,
               CASE WHEN id IS NULL OR nombre IS NULL OR nombre = N'' THEN N'Clave o nombre invalido' ELSE N'Motivo duplicado' END,
               CONCAT(N'id=', id)
        FROM #c120 b WHERE id IS NULL OR nombre IS NULL OR nombre = N'' OR rn > 1;
        INSERT INTO Plata.sales_reason (sales_reason_id, reason_name, reason_type)
        SELECT id, nombre, tipo FROM #c120 b WHERE id IS NOT NULL AND nombre IS NOT NULL AND nombre <> N'' AND rn = 1;
        DROP TABLE #c120;
        SELECT @leidas = COUNT_BIG(*) FROM Bronce.aw_SalesReason;
        SELECT @carg = COUNT_BIG(*) FROM Plata.sales_reason;
        SELECT @rech = COUNT_BIG(*) FROM Control.rechazo_plata WHERE carga_id = @carga_id AND tabla_origen = 'sales_reason';
        EXEC Control.usp_cifra @carga_id, 'PLATA', 'Bronce->Plata', 'sales_reason', @leidas, @rech, @carg, NULL, NULL;

        SET @paso = 14;
        IF OBJECT_ID('tempdb..#c130') IS NOT NULL DROP TABLE #c130;
        SELECT * INTO #c130 FROM (
            SELECT id = TRY_CONVERT(INT, LTRIM(RTRIM(REPLACE(LocationID, CHAR(13), N'')))),
                   nombre = LTRIM(RTRIM(REPLACE(Name, CHAR(13), N''))),
                   cr = TRY_CONVERT(DECIMAL(19,4), LTRIM(RTRIM(REPLACE(CostRate, CHAR(13), N'')))),
                   av = TRY_CONVERT(DECIMAL(8,2), LTRIM(RTRIM(REPLACE(Availability, CHAR(13), N'')))),
                   rn = ROW_NUMBER() OVER (PARTITION BY TRY_CONVERT(INT, LTRIM(RTRIM(REPLACE(LocationID, CHAR(13), N''))))
                                           ORDER BY ModifiedDate DESC, Name ASC)
            FROM Bronce.aw_Location
        
        ) AS sb;
        INSERT INTO Control.rechazo_plata (carga_id, tabla_origen, clave_negocio, regla, descripcion, valor_crudo)
        SELECT @carga_id, 'location', CONVERT(NVARCHAR(20), id),
               CASE WHEN id IS NULL OR nombre IS NULL OR cr IS NULL OR av IS NULL THEN 'G01' ELSE 'G02' END,
               CASE WHEN id IS NULL OR nombre IS NULL OR cr IS NULL OR av IS NULL THEN N'Clave, nombre o capacidad invalida' ELSE N'Ubicacion duplicada' END,
               CONCAT(N'id=', id)
        FROM #c130 b WHERE id IS NULL OR nombre IS NULL OR cr IS NULL OR av IS NULL OR rn > 1;
        INSERT INTO Plata.location (location_id, location_name, cost_rate, availability)
        SELECT id, nombre, cr, av FROM #c130 b WHERE id IS NOT NULL AND nombre IS NOT NULL AND cr IS NOT NULL AND av IS NOT NULL AND rn = 1;
        DROP TABLE #c130;
        SELECT @leidas = COUNT_BIG(*) FROM Bronce.aw_Location;
        SELECT @carg = COUNT_BIG(*) FROM Plata.location;
        SELECT @rech = COUNT_BIG(*) FROM Control.rechazo_plata WHERE carga_id = @carga_id AND tabla_origen = 'location';
        EXEC Control.usp_cifra @carga_id, 'PLATA', 'Bronce->Plata', 'location', @leidas, @rech, @carg, NULL, NULL;

        /* =====================================================================
           15. Sales.SalesOrderHeader  (7 reglas de rechazo + deduplicacion)
           ===================================================================== */
        SET @paso = 15;
        IF OBJECT_ID('tempdb..#c140') IS NOT NULL DROP TABLE #c140;
        SELECT * INTO #c140 FROM (
            SELECT oid = TRY_CONVERT(INT, LTRIM(RTRIM(REPLACE(SalesOrderID, CHAR(13), N'')))),
                   rev = TRY_CONVERT(TINYINT, LTRIM(RTRIM(REPLACE(RevisionNumber, CHAR(13), N'')))),
                   od = TRY_CONVERT(DATETIME2(0), LTRIM(RTRIM(REPLACE(OrderDate, CHAR(13), N'')))),
                   dd = TRY_CONVERT(DATETIME2(0), LTRIM(RTRIM(REPLACE(DueDate, CHAR(13), N'')))),
                   sd = TRY_CONVERT(DATETIME2(0), NULLIF(LTRIM(RTRIM(REPLACE(ShipDate, CHAR(13), N''))), N'')),
                   st = TRY_CONVERT(TINYINT, LTRIM(RTRIM(REPLACE(Status, CHAR(13), N'')))),
                   onl = TRY_CONVERT(BIT, LTRIM(RTRIM(REPLACE(OnlineOrderFlag, CHAR(13), N'')))),
                   num = UPPER(LTRIM(RTRIM(REPLACE(SalesOrderNumber, CHAR(13), N'')))),
                   po = NULLIF(UPPER(LTRIM(RTRIM(REPLACE(PurchaseOrderNumber, CHAR(13), N'')))), N''),
                   cta = UPPER(LTRIM(RTRIM(REPLACE(AccountNumber, CHAR(13), N'')))),
                   cid = TRY_CONVERT(INT, LTRIM(RTRIM(REPLACE(CustomerID, CHAR(13), N'')))),
                   spid = TRY_CONVERT(INT, NULLIF(LTRIM(RTRIM(REPLACE(SalesPersonID, CHAR(13), N''))), N'')),
                   tid = TRY_CONVERT(INT, LTRIM(RTRIM(REPLACE(TerritoryID, CHAR(13), N'')))),
                   ship = TRY_CONVERT(INT, LTRIM(RTRIM(REPLACE(ShipMethodID, CHAR(13), N'')))),
                   crid = TRY_CONVERT(INT, NULLIF(LTRIM(RTRIM(REPLACE(CurrencyRateID, CHAR(13), N''))), N'')),
                   sub = TRY_CONVERT(DECIMAL(19,4), LTRIM(RTRIM(REPLACE(SubTotal, CHAR(13), N'')))),
                   tax = TRY_CONVERT(DECIMAL(19,4), LTRIM(RTRIM(REPLACE(TaxAmt, CHAR(13), N'')))),
                   frt = TRY_CONVERT(DECIMAL(19,4), LTRIM(RTRIM(REPLACE(Freight, CHAR(13), N'')))),
                   tot = TRY_CONVERT(DECIMAL(19,4), LTRIM(RTRIM(REPLACE(TotalDue, CHAR(13), N'')))),
                   md = TRY_CONVERT(DATETIME2(3), LTRIM(RTRIM(REPLACE(ModifiedDate, CHAR(13), N'')))),
                   rn = ROW_NUMBER() OVER (PARTITION BY TRY_CONVERT(INT, LTRIM(RTRIM(REPLACE(SalesOrderID, CHAR(13), N''))))
                                           ORDER BY ModifiedDate DESC, TotalDue DESC)
            FROM Bronce.aw_SalesOrderHeader
        
        ) AS sb;
        IF OBJECT_ID('tempdb..#c141') IS NOT NULL DROP TABLE #c141;
        SELECT * INTO #c141 FROM (
            SELECT b.*,
                   regla = CASE
                     WHEN oid IS NULL OR od IS NULL OR md IS NULL OR onl IS NULL OR st IS NULL THEN 'H01'
                     WHEN dd IS NULL THEN 'H02'
                     WHEN dd < od OR (sd IS NOT NULL AND sd < od) THEN 'H03'
                     WHEN NOT EXISTS (SELECT 1 FROM Plata.customer c WHERE c.customer_id = b.cid) THEN 'H04'
                     WHEN NOT EXISTS (SELECT 1 FROM Plata.sales_territory t WHERE t.territory_id = b.tid)
                       OR NOT EXISTS (SELECT 1 FROM Plata.ship_method s WHERE s.ship_method_id = b.ship) THEN 'H05'
                     WHEN sub IS NULL OR tax IS NULL OR frt IS NULL OR tot IS NULL OR sub < 0 OR tax < 0 OR frt < 0 THEN 'H06'
                     WHEN ABS(tot - (sub + tax + frt)) > 0.01 THEN 'H07'
                     WHEN rn > 1 THEN 'H08'
                     ELSE NULL END
            FROM #c140 b
        
        ) AS sm;
        INSERT INTO Control.rechazo_plata (carga_id, tabla_origen, clave_negocio, regla, descripcion, valor_crudo)
        SELECT @carga_id, 'sales_order_header', CONVERT(NVARCHAR(20), oid), regla,
               CASE regla
                 WHEN 'H01' THEN N'Clave, fecha de pedido, estado o canal no convertibles'
                 WHEN 'H02' THEN N'OrderDate o DueDate no convertible a fecha'
                 WHEN 'H03' THEN N'DueDate o ShipDate anterior a OrderDate'
                 WHEN 'H04' THEN N'CustomerID inexistente en Plata.customer'
                 WHEN 'H05' THEN N'TerritoryID o ShipMethodID inexistente'
                 WHEN 'H06' THEN N'Importe negativo o no numerico'
                 WHEN 'H07' THEN N'TotalDue no cuadra con SubTotal+TaxAmt+Freight'
                 ELSE N'Pedido duplicado: se conserva la version de ModifiedDate mas reciente' END,
               CONCAT(N'oid=', oid, N'; od=', CONVERT(NVARCHAR(30), od, 120), N'; tot=', tot)
        FROM #c141 m WHERE regla IS NOT NULL;

        INSERT INTO Plata.sales_order_header (sales_order_id, revision_number, order_date, due_date, ship_date, status,
                online_order_flag, sales_order_number, purchase_order_number, account_number, customer_id, sales_person_id,
                territory_id, ship_method_id, currency_rate_id, sub_total, tax_amt, freight, total_due, modified_date)
        SELECT oid, ISNULL(rev, 0), od, dd, sd, st, onl, num, po, cta, cid,
               CASE WHEN EXISTS (SELECT 1 FROM Plata.sales_person s WHERE s.business_entity_id = m.spid) THEN spid ELSE NULL END,
               tid, ship,
               CASE WHEN EXISTS (SELECT 1 FROM Plata.currency_rate r WHERE r.currency_rate_id = m.crid) THEN crid ELSE NULL END,
               sub, tax, frt, tot, md
        FROM #c141 m WHERE regla IS NULL;
        DROP TABLE #c141;
        DROP TABLE #c140;

        SELECT @leidas = COUNT_BIG(*) FROM Bronce.aw_SalesOrderHeader;
        SELECT @carg = COUNT_BIG(*) FROM Plata.sales_order_header;
        SELECT @rech = COUNT_BIG(*) FROM Control.rechazo_plata WHERE carga_id = @carga_id AND tabla_origen = 'sales_order_header';
        SELECT @so = SUM(TRY_CONVERT(DECIMAL(19,4), LTRIM(RTRIM(REPLACE(b.SubTotal, CHAR(13), N'')))))
        FROM Bronce.aw_SalesOrderHeader b
        JOIN Plata.sales_order_header p ON p.sales_order_id = TRY_CONVERT(INT, LTRIM(RTRIM(REPLACE(b.SalesOrderID, CHAR(13), N''))));
        SELECT @sd = SUM(sub_total) FROM Plata.sales_order_header;
        EXEC Control.usp_cifra @carga_id, 'PLATA', 'Bronce->Plata', 'sales_order_header', @leidas, @rech, @carg, @so, @sd;
        EXEC Control.usp_bitacora @carga_id, @paso, 'PLATA', 'sales_order_header',
             N'Pedidos tipados; conciliacion de SubTotal Bronce vs Plata.', @carg;

        /* =====================================================================
           16. Sales.SalesOrderDetail  (6 reglas + deduplicacion)
           ===================================================================== */
        SET @paso = 16;
        IF OBJECT_ID('tempdb..#c150') IS NOT NULL DROP TABLE #c150;
        SELECT * INTO #c150 FROM (
            SELECT oid = TRY_CONVERT(INT, LTRIM(RTRIM(REPLACE(SalesOrderID, CHAR(13), N'')))),
                   did = TRY_CONVERT(INT, LTRIM(RTRIM(REPLACE(SalesOrderDetailID, CHAR(13), N'')))),
                   trk = NULLIF(UPPER(LTRIM(RTRIM(REPLACE(CarrierTrackingNumber, CHAR(13), N'')))), N''),
                   qty = TRY_CONVERT(SMALLINT, LTRIM(RTRIM(REPLACE(OrderQty, CHAR(13), N'')))),
                   pid = TRY_CONVERT(INT, LTRIM(RTRIM(REPLACE(ProductID, CHAR(13), N'')))),
                   sof = TRY_CONVERT(INT, LTRIM(RTRIM(REPLACE(SpecialOfferID, CHAR(13), N'')))),
                   up  = TRY_CONVERT(DECIMAL(19,4), LTRIM(RTRIM(REPLACE(UnitPrice, CHAR(13), N'')))),
                   dsc = TRY_CONVERT(DECIMAL(9,4), LTRIM(RTRIM(REPLACE(UnitPriceDiscount, CHAR(13), N'')))),
                   lt  = TRY_CONVERT(DECIMAL(19,4), LTRIM(RTRIM(REPLACE(LineTotal, CHAR(13), N'')))),
                   md  = TRY_CONVERT(DATETIME2(3), LTRIM(RTRIM(REPLACE(ModifiedDate, CHAR(13), N'')))),
                   rn = ROW_NUMBER() OVER (PARTITION BY TRY_CONVERT(INT, LTRIM(RTRIM(REPLACE(SalesOrderID, CHAR(13), N'')))),
                                                        TRY_CONVERT(INT, LTRIM(RTRIM(REPLACE(SalesOrderDetailID, CHAR(13), N''))))
                                           ORDER BY ModifiedDate DESC, LineTotal DESC)
            FROM Bronce.aw_SalesOrderDetail
        
        ) AS sb;
        IF OBJECT_ID('tempdb..#c151') IS NOT NULL DROP TABLE #c151;
        SELECT * INTO #c151 FROM (
            SELECT b.*,
                   regla = CASE
                     WHEN oid IS NULL OR did IS NULL OR md IS NULL THEN 'D01'
                     WHEN qty IS NULL OR qty <= 0 THEN 'D02'
                     WHEN up IS NULL OR up < 0 OR dsc IS NULL OR dsc < 0 OR dsc > 1 THEN 'D03'
                     WHEN lt IS NULL OR ABS(lt - qty * up * (1 - dsc)) > 0.01 THEN 'D04'
                     WHEN NOT EXISTS (SELECT 1 FROM Plata.sales_order_header h WHERE h.sales_order_id = b.oid) THEN 'D05'
                     WHEN NOT EXISTS (SELECT 1 FROM Plata.product p WHERE p.product_id = b.pid)
                       OR NOT EXISTS (SELECT 1 FROM Plata.special_offer o WHERE o.special_offer_id = b.sof) THEN 'D06'
                     WHEN rn > 1 THEN 'D07'
                     ELSE NULL END
            FROM #c150 b
        
        ) AS sm;
        INSERT INTO Control.rechazo_plata (carga_id, tabla_origen, clave_negocio, regla, descripcion, valor_crudo)
        SELECT @carga_id, 'sales_order_detail', CONCAT(oid, N'|', did), regla,
               CASE regla
                 WHEN 'D01' THEN N'Clave de linea no numerica'
                 WHEN 'D02' THEN N'Cantidad menor o igual a cero'
                 WHEN 'D03' THEN N'Precio negativo o descuento fuera de [0,1]'
                 WHEN 'D04' THEN N'LineTotal no cuadra con cantidad x precio x (1 - descuento)'
                 WHEN 'D05' THEN N'Pedido huerfano'
                 WHEN 'D06' THEN N'Producto u oferta inexistente'
                 ELSE N'Linea duplicada: se conserva la version mas reciente' END,
               CONCAT(N'oid=', oid, N'; did=', did, N'; qty=', qty, N'; lt=', lt)
        FROM #c151 m WHERE regla IS NOT NULL;

        INSERT INTO Plata.sales_order_detail (sales_order_id, sales_order_detail_id, carrier_tracking_number, order_qty,
                product_id, special_offer_id, unit_price, unit_price_discount, line_total, modified_date)
        SELECT oid, did, trk, qty, pid, sof, up, dsc, lt, md FROM #c151 m WHERE regla IS NULL;
        DROP TABLE #c151;
        DROP TABLE #c150;

        SELECT @leidas = COUNT_BIG(*) FROM Bronce.aw_SalesOrderDetail;
        SELECT @carg = COUNT_BIG(*) FROM Plata.sales_order_detail;
        SELECT @rech = COUNT_BIG(*) FROM Control.rechazo_plata WHERE carga_id = @carga_id AND tabla_origen = 'sales_order_detail';
        SELECT @so = SUM(TRY_CONVERT(DECIMAL(19,4), LTRIM(RTRIM(REPLACE(b.LineTotal, CHAR(13), N'')))))
        FROM Bronce.aw_SalesOrderDetail b
        JOIN Plata.sales_order_detail p
          ON p.sales_order_id = TRY_CONVERT(INT, LTRIM(RTRIM(REPLACE(b.SalesOrderID, CHAR(13), N''))))
         AND p.sales_order_detail_id = TRY_CONVERT(INT, LTRIM(RTRIM(REPLACE(b.SalesOrderDetailID, CHAR(13), N''))));
        SELECT @sd = SUM(line_total) FROM Plata.sales_order_detail;
        EXEC Control.usp_cifra @carga_id, 'PLATA', 'Bronce->Plata', 'sales_order_detail', @leidas, @rech, @carg, @so, @sd;
        EXEC Control.usp_bitacora @carga_id, @paso, 'PLATA', 'sales_order_detail',
             N'Lineas tipadas; conciliacion de LineTotal Bronce vs Plata (cifra clave del proyecto).', @carg;

        /* =====================================================================
           17-18. Puente pedido-motivo e inventario
           ===================================================================== */
        SET @paso = 17;
        IF OBJECT_ID('tempdb..#c160') IS NOT NULL DROP TABLE #c160;
        SELECT * INTO #c160 FROM (
            SELECT oid = TRY_CONVERT(INT, LTRIM(RTRIM(REPLACE(SalesOrderID, CHAR(13), N'')))),
                   rid = TRY_CONVERT(INT, LTRIM(RTRIM(REPLACE(SalesReasonID, CHAR(13), N'')))),
                   rn = ROW_NUMBER() OVER (PARTITION BY TRY_CONVERT(INT, LTRIM(RTRIM(REPLACE(SalesOrderID, CHAR(13), N'')))),
                                                        TRY_CONVERT(INT, LTRIM(RTRIM(REPLACE(SalesReasonID, CHAR(13), N''))))
                                           ORDER BY ModifiedDate DESC)
            FROM Bronce.aw_SalesOrderHeaderSalesReason
        
        ) AS sb;
        INSERT INTO Control.rechazo_plata (carga_id, tabla_origen, clave_negocio, regla, descripcion, valor_crudo)
        SELECT @carga_id, 'order_reason', CONCAT(oid, N'|', rid),
               CASE WHEN oid IS NULL OR rid IS NULL THEN 'G01'
                    WHEN NOT EXISTS (SELECT 1 FROM Plata.sales_order_header h WHERE h.sales_order_id = b.oid)
                      OR NOT EXISTS (SELECT 1 FROM Plata.sales_reason r WHERE r.sales_reason_id = b.rid) THEN 'G01'
                    ELSE 'G02' END,
               CASE WHEN oid IS NULL OR rid IS NULL THEN N'Clave no numerica'
                    WHEN NOT EXISTS (SELECT 1 FROM Plata.sales_order_header h WHERE h.sales_order_id = b.oid)
                      OR NOT EXISTS (SELECT 1 FROM Plata.sales_reason r WHERE r.sales_reason_id = b.rid) THEN N'Pedido o motivo inexistente'
                    ELSE N'Relacion pedido-motivo duplicada' END,
               CONCAT(N'oid=', oid, N'; rid=', rid)
        FROM #c160 b WHERE oid IS NULL OR rid IS NULL
                  OR NOT EXISTS (SELECT 1 FROM Plata.sales_order_header h WHERE h.sales_order_id = b.oid)
                  OR NOT EXISTS (SELECT 1 FROM Plata.sales_reason r WHERE r.sales_reason_id = b.rid) OR rn > 1;
        INSERT INTO Plata.order_reason (sales_order_id, sales_reason_id)
        SELECT oid, rid FROM #c160 b WHERE oid IS NOT NULL AND rid IS NOT NULL AND rn = 1
          AND EXISTS (SELECT 1 FROM Plata.sales_order_header h WHERE h.sales_order_id = b.oid)
          AND EXISTS (SELECT 1 FROM Plata.sales_reason r WHERE r.sales_reason_id = b.rid);
        DROP TABLE #c160;
        SELECT @leidas = COUNT_BIG(*) FROM Bronce.aw_SalesOrderHeaderSalesReason;
        SELECT @carg = COUNT_BIG(*) FROM Plata.order_reason;
        SELECT @rech = COUNT_BIG(*) FROM Control.rechazo_plata WHERE carga_id = @carga_id AND tabla_origen = 'order_reason';
        EXEC Control.usp_cifra @carga_id, 'PLATA', 'Bronce->Plata', 'order_reason', @leidas, @rech, @carg, NULL, NULL;

        SET @paso = 18;
        IF OBJECT_ID('tempdb..#c170') IS NOT NULL DROP TABLE #c170;
        SELECT * INTO #c170 FROM (
            SELECT pid = TRY_CONVERT(INT, LTRIM(RTRIM(REPLACE(ProductID, CHAR(13), N'')))),
                   lid = TRY_CONVERT(INT, LTRIM(RTRIM(REPLACE(LocationID, CHAR(13), N'')))),
                   shelf = UPPER(LTRIM(RTRIM(REPLACE(Shelf, CHAR(13), N'')))),
                   bin = TRY_CONVERT(SMALLINT, LTRIM(RTRIM(REPLACE(Bin, CHAR(13), N'')))),
                   qty = TRY_CONVERT(SMALLINT, LTRIM(RTRIM(REPLACE(Quantity, CHAR(13), N'')))),
                   rn = ROW_NUMBER() OVER (PARTITION BY TRY_CONVERT(INT, LTRIM(RTRIM(REPLACE(ProductID, CHAR(13), N'')))),
                                                        TRY_CONVERT(INT, LTRIM(RTRIM(REPLACE(LocationID, CHAR(13), N''))))
                                           ORDER BY ModifiedDate DESC, Quantity DESC)
            FROM Bronce.aw_ProductInventory
        
        ) AS sb;
        INSERT INTO Control.rechazo_plata (carga_id, tabla_origen, clave_negocio, regla, descripcion, valor_crudo)
        SELECT @carga_id, 'product_inventory', CONCAT(pid, N'|', lid),
               CASE WHEN pid IS NULL OR lid IS NULL OR bin IS NULL OR qty IS NULL THEN 'I01'
                    WHEN NOT EXISTS (SELECT 1 FROM Plata.product p WHERE p.product_id = b.pid)
                      OR NOT EXISTS (SELECT 1 FROM Plata.location l WHERE l.location_id = b.lid) THEN 'I01'
                    WHEN qty < 0 THEN 'I02' ELSE 'I03' END,
               CASE WHEN pid IS NULL OR lid IS NULL OR bin IS NULL OR qty IS NULL THEN N'Clave, estante o cantidad invalida'
                    WHEN NOT EXISTS (SELECT 1 FROM Plata.product p WHERE p.product_id = b.pid)
                      OR NOT EXISTS (SELECT 1 FROM Plata.location l WHERE l.location_id = b.lid) THEN N'Producto o ubicacion inexistente'
                    WHEN qty < 0 THEN N'Cantidad negativa' ELSE N'Inventario duplicado' END,
               CONCAT(N'pid=', pid, N'; lid=', lid, N'; qty=', qty)
        FROM #c170 b WHERE pid IS NULL OR lid IS NULL OR bin IS NULL OR qty IS NULL OR qty < 0 OR rn > 1
                  OR NOT EXISTS (SELECT 1 FROM Plata.product p WHERE p.product_id = b.pid)
                  OR NOT EXISTS (SELECT 1 FROM Plata.location l WHERE l.location_id = b.lid);
        INSERT INTO Plata.product_inventory (product_id, location_id, shelf, bin, quantity)
        SELECT pid, lid, shelf, bin, qty FROM #c170 b
        WHERE pid IS NOT NULL AND lid IS NOT NULL AND bin IS NOT NULL AND qty IS NOT NULL AND qty >= 0 AND rn = 1
          AND EXISTS (SELECT 1 FROM Plata.product p WHERE p.product_id = b.pid)
          AND EXISTS (SELECT 1 FROM Plata.location l WHERE l.location_id = b.lid);
        DROP TABLE #c170;
        SELECT @leidas = COUNT_BIG(*) FROM Bronce.aw_ProductInventory;
        SELECT @carg = COUNT_BIG(*) FROM Plata.product_inventory;
        SELECT @rech = COUNT_BIG(*) FROM Control.rechazo_plata WHERE carga_id = @carga_id AND tabla_origen = 'product_inventory';
        EXEC Control.usp_cifra @carga_id, 'PLATA', 'Bronce->Plata', 'product_inventory', @leidas, @rech, @carg, NULL, NULL;

        /* =====================================================================
           19. Plan comercial (fuente 2, Excel): la limpieza mas exigente
           ===================================================================== */
        SET @paso = 19;
        IF OBJECT_ID('tempdb..#c180') IS NOT NULL DROP TABLE #c180;
        SELECT * INTO #c180 FROM (
            SELECT terr_txt = UPPER(REPLACE(REPLACE(REPLACE(LTRIM(RTRIM(REPLACE(Territorio, CHAR(13), N''))), N'  ', N' '), N'  ', N' '), N'  ', N' ')),
                   mes_txt  = UPPER(REPLACE(REPLACE(LTRIM(RTRIM(REPLACE(Mes, CHAR(13), N''))), N'/', N'-'), N' ', N'-')),
                   meta_txt = LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(UPPER(LTRIM(RTRIM(REPLACE(Meta_Ingresos_USD, CHAR(13), N'')))), N'USD', N''), N'.', N''), N',', N'.'))),
                   ppto_txt = LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(UPPER(LTRIM(RTRIM(REPLACE(Presupuesto_Marketing_USD, CHAR(13), N'')))), N'USD', N''), N'.', N''), N',', N'.'))),
                   zona = LTRIM(RTRIM(REPLACE(Zona_Comercial, CHAR(13), N''))),
                   gerencia = LTRIM(RTRIM(REPLACE(Gerencia_Zona, CHAR(13), N''))),
                   canal = LTRIM(RTRIM(REPLACE(Canal_Prioritario, CHAR(13), N''))),
                   rev_txt = LTRIM(RTRIM(REPLACE(Fecha_Revision, CHAR(13), N''))),
                   obs = LTRIM(RTRIM(REPLACE(Observacion, CHAR(13), N'')))
            FROM Bronce.plan_metas
        
        ) AS sn;
        IF OBJECT_ID('tempdb..#c181') IS NOT NULL DROP TABLE #c181;
        SELECT * INTO #c181 FROM (
            SELECT n.*,
                   pos = CHARINDEX(N'-', mes_txt),
                   prefijo = CASE WHEN CHARINDEX(N'-', mes_txt) > 1 THEN LEFT(mes_txt, CHARINDEX(N'-', mes_txt) - 1) END,
                   sufijo  = CASE WHEN CHARINDEX(N'-', mes_txt) > 0 THEN SUBSTRING(mes_txt, CHARINDEX(N'-', mes_txt) + 1, 10) END
            FROM #c180 n
        
        ) AS sp;
        IF OBJECT_ID('tempdb..#c182') IS NOT NULL DROP TABLE #c182;
        SELECT * INTO #c182 FROM (
            SELECT p.*,
                   tid = (SELECT t.territory_id FROM Plata.sales_territory t
                          WHERE UPPER(REPLACE(REPLACE(REPLACE(t.territory_name, N'  ', N' '), N'  ', N' '), N'  ', N' ')) = p.terr_txt),
                   anio = COALESCE(TRY_CONVERT(SMALLINT, CASE WHEN prefijo LIKE '[0-9][0-9][0-9][0-9]' THEN prefijo END),
                                   TRY_CONVERT(SMALLINT, CASE WHEN sufijo  LIKE '[0-9][0-9][0-9][0-9]' THEN sufijo  END)),
                   mes = COALESCE(CASE LEFT(ISNULL(prefijo, N''), 3)
                                    WHEN 'ENE' THEN 1 WHEN 'FEB' THEN 2 WHEN 'MAR' THEN 3 WHEN 'ABR' THEN 4
                                    WHEN 'MAY' THEN 5 WHEN 'JUN' THEN 6 WHEN 'JUL' THEN 7 WHEN 'AGO' THEN 8
                                    WHEN 'SEP' THEN 9 WHEN 'OCT' THEN 10 WHEN 'NOV' THEN 11 WHEN 'DIC' THEN 12 END,
                                  TRY_CONVERT(TINYINT, prefijo), TRY_CONVERT(TINYINT, sufijo)),
                   meta = TRY_CONVERT(DECIMAL(19,4), meta_txt),
                   ppto = TRY_CONVERT(DECIMAL(19,4), ppto_txt),
                   rev  = COALESCE(TRY_CONVERT(DATE, rev_txt, 103), TRY_CONVERT(DATE, rev_txt, 23))
            FROM #c181 p
        
        ) AS sq;
        IF OBJECT_ID('tempdb..#c183') IS NOT NULL DROP TABLE #c183;
        SELECT * INTO #c183 FROM (
            SELECT q.*,
                   regla = CASE
                     WHEN tid IS NULL THEN 'M01'
                     WHEN anio IS NULL OR mes IS NULL OR mes NOT BETWEEN 1 AND 12 OR anio NOT BETWEEN 2000 AND 2100 THEN 'M02'
                     WHEN meta IS NULL OR meta <= 0 OR ppto IS NULL OR ppto < 0 OR rev IS NULL THEN 'M03'
                     ELSE NULL END
            FROM #c182 q
        
        ) AS sm;
        IF OBJECT_ID('tempdb..#c184') IS NOT NULL DROP TABLE #c184;
        SELECT * INTO #c184 FROM (
            SELECT m.*, rn = ROW_NUMBER() OVER (PARTITION BY tid, anio, mes
                                                ORDER BY rev DESC, meta DESC, ppto DESC, zona ASC, gerencia ASC)
            FROM #c183 m WHERE regla IS NULL
        
        ) AS sd;
        INSERT INTO Control.rechazo_plata (carga_id, tabla_origen, clave_negocio, regla, descripcion, valor_crudo)
        SELECT @carga_id, 'plan_metas', CONCAT(terr_txt, N'|', mes_txt), regla,
               CASE regla
                 WHEN 'M01' THEN N'Territorio no mapeable al catalogo de territorios'
                 WHEN 'M02' THEN N'Mes no interpretable en ninguno de los 4 formatos admitidos'
                 ELSE N'Meta o presupuesto vacio, no numerico o no positivo' END,
               CONCAT(N'terr=', terr_txt, N'; mes=', mes_txt, N'; meta=', meta_txt, N'; ppto=', ppto_txt)
        FROM #c183 m WHERE regla IS NOT NULL;

        INSERT INTO Control.rechazo_plata (carga_id, tabla_origen, clave_negocio, regla, descripcion, valor_crudo)
        SELECT @carga_id, 'plan_metas', CONCAT(terr_txt, N'|', mes_txt), 'M04',
               N'Clave (territorio, anio, mes) duplicada: se conserva la revision mas reciente',
               CONCAT(N'rev=', CONVERT(NVARCHAR(10), rev, 23), N'; meta=', meta)
        FROM #c184 d WHERE rn > 1;

        INSERT INTO Plata.plan_metas (territory_id, anio, mes, meta_ingresos, presupuesto_marketing, zona_comercial,
                                      gerencia_zona, canal_prioritario, fecha_revision, observacion)
        SELECT tid, anio, mes, meta, ppto, zona, gerencia, canal, rev, NULLIF(obs, N'')
        FROM #c184 d WHERE rn = 1;
        DROP TABLE #c184;
        DROP TABLE #c183;
        DROP TABLE #c182;
        DROP TABLE #c181;
        DROP TABLE #c180;

        SELECT @leidas = COUNT_BIG(*) FROM Bronce.plan_metas;
        SELECT @carg = COUNT_BIG(*) FROM Plata.plan_metas;
        SELECT @rech = COUNT_BIG(*) FROM Control.rechazo_plata WHERE carga_id = @carga_id AND tabla_origen = 'plan_metas';
        EXEC Control.usp_cifra @carga_id, 'PLATA', 'Bronce->Plata', 'plan_metas', @leidas, @rech, @carg, NULL, NULL;
        EXEC Control.usp_bitacora @carga_id, @paso, 'PLATA', 'plan_metas',
             N'Excel del area comercial: 4 formatos de mes, importes con coma decimal, territorios con espacios y mayusculas, duplicados y filas invalidas.', @carg;

        /* =====================================================================
           20. Feriados (fuente 3)
           ===================================================================== */
        SET @paso = 20;
        IF OBJECT_ID('tempdb..#c190') IS NOT NULL DROP TABLE #c190;
        SELECT * INTO #c190 FROM (
            SELECT f = TRY_CONVERT(DATE, LTRIM(RTRIM(REPLACE(fecha, CHAR(13), N'')))),
                   nombre = LTRIM(RTRIM(REPLACE(nombre_feriado, CHAR(13), N''))),
                   tipo = LTRIM(RTRIM(REPLACE(tipo, CHAR(13), N''))),
                   rn = ROW_NUMBER() OVER (PARTITION BY TRY_CONVERT(DATE, LTRIM(RTRIM(REPLACE(fecha, CHAR(13), N''))))
                                           ORDER BY nombre_feriado ASC)
            FROM Bronce.feriados_us
        
        ) AS sb;
        INSERT INTO Control.rechazo_plata (carga_id, tabla_origen, clave_negocio, regla, descripcion, valor_crudo)
        SELECT @carga_id, 'feriado', CONVERT(NVARCHAR(10), f, 23),
               CASE WHEN f IS NULL OR nombre IS NULL OR nombre = N'' THEN 'F01' ELSE 'F02' END,
               CASE WHEN f IS NULL OR nombre IS NULL OR nombre = N'' THEN N'Fecha o nombre invalido' ELSE N'Fecha de feriado duplicada' END,
               CONCAT(N'f=', f, N'; nombre=', nombre)
        FROM #c190 b WHERE f IS NULL OR nombre IS NULL OR nombre = N'' OR rn > 1;
        INSERT INTO Plata.feriado (fecha, nombre_feriado, tipo)
        SELECT f, nombre, ISNULL(NULLIF(tipo, N''), N'Federal') FROM #c190 b
        WHERE f IS NOT NULL AND nombre IS NOT NULL AND nombre <> N'' AND rn = 1;
        DROP TABLE #c190;
        SELECT @leidas = COUNT_BIG(*) FROM Bronce.feriados_us;
        SELECT @carg = COUNT_BIG(*) FROM Plata.feriado;
        SELECT @rech = COUNT_BIG(*) FROM Control.rechazo_plata WHERE carga_id = @carga_id AND tabla_origen = 'feriado';
        EXEC Control.usp_cifra @carga_id, 'PLATA', 'Bronce->Plata', 'feriado', @leidas, @rech, @carg, NULL, NULL;
        EXEC Control.usp_bitacora @carga_id, @paso, 'PLATA', 'feriado', N'Calendario de feriados federales para dim_fecha y Prophet.', @carg;

        COMMIT TRANSACTION;
        EXEC Control.usp_fin_carga @carga_id, 'OK', N'20 tablas de Plata cargadas, tipadas y conciliadas.';
        PRINT '02/02 OK: Plata cargada. carga_id = ' + CAST(@carga_id AS VARCHAR(10));
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        DECLARE @err NVARCHAR(2000) = ERROR_MESSAGE();
        EXEC Control.usp_fin_carga @carga_id, 'ERROR', @err;
        EXEC Control.usp_bitacora @carga_id, @paso, 'PLATA', 'usp_cargar_plata', @mensaje = @err, @filas = NULL;
        THROW;
    END CATCH
END
GO

PRINT '02/02 OK: procedimiento Plata.usp_cargar_plata creado.';
GO

EXEC Plata.usp_cargar_plata;
GO

/* ==================== 03_gold/01_dimensiones.sql ==================== */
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

/* ==================== 03_gold/02_hechos.sql ==================== */
/* ============================================================================
   INF432 · Proyecto final · Grupo 47
   03_gold/02_hechos.sql

   Capa ORO · 9 tablas de hechos. GRANO DECLARADO de cada una:

   F1 fact_venta_detalle      una fila por LINEA de pedido de venta
   F2 fact_venta_pedido       una fila por PEDIDO de venta (cabecera)
   F3 fact_meta_ventas        una fila por TERRITORIO y MES del plan comercial
   F4 fact_cuota_vendedor     una fila por VENDEDOR y TRIMESTRE de cuota
   F5 fact_inventario_snapshot una fila por PRODUCTO, UBICACION y fecha de corte
   F6 fact_motivo_pedido      una fila por PEDIDO y MOTIVO (hecho sin medidas)
   F7 fact_pronostico         una fila por CORRIDA, SEMANA y tipo de punto
   F8 fact_segmento_producto  una fila por CORRIDA y PRODUCTO (k-means)
   F9 fact_score_cliente      una fila por CORRIDA y CLIENTE (arbol de decision)

   Todas las claves foraneas son NOT NULL: lo que no se resuelve apunta al
   miembro desconocido (-1) de la dimension correspondiente.
   ============================================================================ */
USE INF432_PF_G47;
GO
SET NOCOUNT ON;
GO

IF OBJECT_ID(N'Oro.fact_score_cliente', N'U')     IS NOT NULL DROP TABLE Oro.fact_score_cliente;
IF OBJECT_ID(N'Oro.fact_segmento_producto', N'U') IS NOT NULL DROP TABLE Oro.fact_segmento_producto;
IF OBJECT_ID(N'Oro.fact_pronostico', N'U')        IS NOT NULL DROP TABLE Oro.fact_pronostico;
IF OBJECT_ID(N'Oro.fact_motivo_pedido', N'U')     IS NOT NULL DROP TABLE Oro.fact_motivo_pedido;
IF OBJECT_ID(N'Oro.fact_inventario_snapshot', N'U') IS NOT NULL DROP TABLE Oro.fact_inventario_snapshot;
IF OBJECT_ID(N'Oro.fact_cuota_vendedor', N'U')    IS NOT NULL DROP TABLE Oro.fact_cuota_vendedor;
IF OBJECT_ID(N'Oro.fact_meta_ventas', N'U')       IS NOT NULL DROP TABLE Oro.fact_meta_ventas;
IF OBJECT_ID(N'Oro.fact_venta_pedido', N'U')      IS NOT NULL DROP TABLE Oro.fact_venta_pedido;
IF OBJECT_ID(N'Oro.fact_venta_detalle', N'U')     IS NOT NULL DROP TABLE Oro.fact_venta_detalle;
GO

/* ---------------------- F1 · fact_venta_detalle --------------------------- */
CREATE TABLE Oro.fact_venta_detalle (
    venta_detalle_key     BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_oro_fvd PRIMARY KEY,
    sales_order_id        INT           NOT NULL,   -- dimension degenerada
    sales_order_detail_id INT           NOT NULL,   -- dimension degenerada
    fecha_pedido_key      INT           NOT NULL CONSTRAINT FK_oro_fvd_fped  REFERENCES Oro.dim_fecha(fecha_key),
    fecha_envio_key       INT           NOT NULL CONSTRAINT FK_oro_fvd_fenv  REFERENCES Oro.dim_fecha(fecha_key),
    producto_key          INT           NOT NULL CONSTRAINT FK_oro_fvd_prod  REFERENCES Oro.dim_producto(producto_key),
    cliente_key           INT           NOT NULL CONSTRAINT FK_oro_fvd_cli   REFERENCES Oro.dim_cliente(cliente_key),
    territorio_key        INT           NOT NULL CONSTRAINT FK_oro_fvd_terr  REFERENCES Oro.dim_territorio(territorio_key),
    canal_key             INT           NOT NULL CONSTRAINT FK_oro_fvd_canal REFERENCES Oro.dim_canal(canal_key),
    oferta_key            INT           NOT NULL CONSTRAINT FK_oro_fvd_ofe   REFERENCES Oro.dim_oferta(oferta_key),
    vendedor_key          INT           NOT NULL CONSTRAINT FK_oro_fvd_vend  REFERENCES Oro.dim_vendedor(vendedor_key),
    estado_pedido_key     INT           NOT NULL CONSTRAINT FK_oro_fvd_est   REFERENCES Oro.dim_estado_pedido(estado_key),
    cantidad              SMALLINT      NOT NULL,
    precio_unitario       DECIMAL(19,4) NOT NULL,
    pct_descuento         DECIMAL(9,4)  NOT NULL,
    importe_descuento     DECIMAL(19,4) NOT NULL,
    venta_neta            DECIMAL(19,4) NOT NULL,
    costo_total           DECIMAL(19,4) NOT NULL,
    margen_bruto          DECIMAL(19,4) NOT NULL,
    CONSTRAINT UQ_oro_fvd_neg UNIQUE (sales_order_id, sales_order_detail_id)
);
GO

/* ---------------------- F2 · fact_venta_pedido ---------------------------- */
CREATE TABLE Oro.fact_venta_pedido (
    pedido_key          BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_oro_fvp PRIMARY KEY,
    sales_order_id      INT           NOT NULL,
    fecha_pedido_key    INT           NOT NULL CONSTRAINT FK_oro_fvp_fped  REFERENCES Oro.dim_fecha(fecha_key),
    fecha_envio_key     INT           NOT NULL CONSTRAINT FK_oro_fvp_fenv  REFERENCES Oro.dim_fecha(fecha_key),
    fecha_venc_key      INT           NOT NULL CONSTRAINT FK_oro_fvp_fven  REFERENCES Oro.dim_fecha(fecha_key),
    cliente_key         INT           NOT NULL CONSTRAINT FK_oro_fvp_cli   REFERENCES Oro.dim_cliente(cliente_key),
    territorio_key      INT           NOT NULL CONSTRAINT FK_oro_fvp_terr  REFERENCES Oro.dim_territorio(territorio_key),
    canal_key           INT           NOT NULL CONSTRAINT FK_oro_fvp_canal REFERENCES Oro.dim_canal(canal_key),
    vendedor_key        INT           NOT NULL CONSTRAINT FK_oro_fvp_vend  REFERENCES Oro.dim_vendedor(vendedor_key),
    envio_key           INT           NOT NULL CONSTRAINT FK_oro_fvp_env   REFERENCES Oro.dim_envio(envio_key),
    moneda_key          INT           NOT NULL CONSTRAINT FK_oro_fvp_mon   REFERENCES Oro.dim_moneda(moneda_key),
    estado_pedido_key   INT           NOT NULL CONSTRAINT FK_oro_fvp_est   REFERENCES Oro.dim_estado_pedido(estado_key),
    num_lineas          INT           NOT NULL,
    unidades            INT           NOT NULL,
    sub_total           DECIMAL(19,4) NOT NULL,
    impuesto            DECIMAL(19,4) NOT NULL,
    flete               DECIMAL(19,4) NOT NULL,
    total_pedido        DECIMAL(19,4) NOT NULL,
    dias_envio          INT           NULL,
    tasa_cambio         DECIMAL(19,6) NULL,
    CONSTRAINT UQ_oro_fvp_neg UNIQUE (sales_order_id)
);
GO

/* ---------------------- F3 · fact_meta_ventas ----------------------------- */
CREATE TABLE Oro.fact_meta_ventas (
    meta_key              INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_oro_fmeta PRIMARY KEY,
    territorio_key        INT           NOT NULL CONSTRAINT FK_oro_fmeta_terr REFERENCES Oro.dim_territorio(territorio_key),
    fecha_key             INT           NOT NULL CONSTRAINT FK_oro_fmeta_fech REFERENCES Oro.dim_fecha(fecha_key),
    anio                  SMALLINT      NOT NULL,
    mes                   TINYINT       NOT NULL,
    meta_ingresos         DECIMAL(19,4) NOT NULL,
    presupuesto_marketing DECIMAL(19,4) NOT NULL,
    CONSTRAINT UQ_oro_fmeta_neg UNIQUE (territorio_key, fecha_key)
);
GO

/* ---------------------- F4 · fact_cuota_vendedor -------------------------- */
CREATE TABLE Oro.fact_cuota_vendedor (
    cuota_key        INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_oro_fcuota PRIMARY KEY,
    vendedor_key     INT           NOT NULL CONSTRAINT FK_oro_fcuota_vend REFERENCES Oro.dim_vendedor(vendedor_key),
    fecha_key        INT           NOT NULL CONSTRAINT FK_oro_fcuota_fech REFERENCES Oro.dim_fecha(fecha_key),
    cuota_trimestral DECIMAL(19,4) NOT NULL,
    CONSTRAINT UQ_oro_fcuota_neg UNIQUE (vendedor_key, fecha_key)
);
GO

/* ---------------------- F5 · fact_inventario_snapshot --------------------- */
CREATE TABLE Oro.fact_inventario_snapshot (
    inventario_key   INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_oro_finv PRIMARY KEY,
    producto_key     INT      NOT NULL CONSTRAINT FK_oro_finv_prod REFERENCES Oro.dim_producto(producto_key),
    ubicacion_key    INT      NOT NULL CONSTRAINT FK_oro_finv_ubi  REFERENCES Oro.dim_ubicacion(ubicacion_key),
    fecha_key        INT      NOT NULL CONSTRAINT FK_oro_finv_fech REFERENCES Oro.dim_fecha(fecha_key),
    unidades_stock   SMALLINT NOT NULL,
    punto_reorden    SMALLINT NOT NULL,
    stock_seguridad  SMALLINT NOT NULL,
    CONSTRAINT UQ_oro_finv_neg UNIQUE (producto_key, ubicacion_key, fecha_key)
);
GO

/* ---------------------- F6 · fact_motivo_pedido (sin medidas) ------------- */
CREATE TABLE Oro.fact_motivo_pedido (
    motivo_pedido_key BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_oro_fmp PRIMARY KEY,
    sales_order_id    INT NOT NULL,
    motivo_key        INT NOT NULL CONSTRAINT FK_oro_fmp_mot   REFERENCES Oro.dim_motivo(motivo_key),
    fecha_pedido_key  INT NOT NULL CONSTRAINT FK_oro_fmp_fech  REFERENCES Oro.dim_fecha(fecha_key),
    cliente_key       INT NOT NULL CONSTRAINT FK_oro_fmp_cli   REFERENCES Oro.dim_cliente(cliente_key),
    canal_key         INT NOT NULL CONSTRAINT FK_oro_fmp_canal REFERENCES Oro.dim_canal(canal_key),
    CONSTRAINT UQ_oro_fmp_neg UNIQUE (sales_order_id, motivo_key)
);
GO

/* ---------------------- F7 · fact_pronostico ------------------------------ */
CREATE TABLE Oro.fact_pronostico (
    pronostico_key BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_oro_fpron PRIMARY KEY,
    corrida_key    INT           NOT NULL CONSTRAINT FK_oro_fpron_corr REFERENCES Oro.dim_corrida_modelo(corrida_key),
    fecha_key      INT           NOT NULL CONSTRAINT FK_oro_fpron_fech REFERENCES Oro.dim_fecha(fecha_key),
    modelo         NVARCHAR(30)  NOT NULL,   -- PROPHET | ARIMA | REFERENCIA | REFERENCIA_ESTACIONAL
    semana_inicio  DATE          NOT NULL,
    tipo           VARCHAR(10)   NOT NULL,   -- AJUSTE | PRUEBA | FUTURO
    yhat           DECIMAL(19,4) NOT NULL,
    yhat_lo95      DECIMAL(19,4) NULL,
    yhat_hi95      DECIMAL(19,4) NULL,
    y_real         DECIMAL(19,4) NULL,
    error_abs      DECIMAL(19,4) NULL,
    CONSTRAINT UQ_oro_fpron_neg UNIQUE (corrida_key, semana_inicio, tipo),
    CONSTRAINT CK_oro_fpron_tipo CHECK (tipo IN ('AJUSTE','PRUEBA','FUTURO'))
);
GO

/* ---------------------- F8 · fact_segmento_producto ----------------------- */
CREATE TABLE Oro.fact_segmento_producto (
    segmento_key           INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_oro_fseg PRIMARY KEY,
    corrida_key            INT           NOT NULL CONSTRAINT FK_oro_fseg_corr REFERENCES Oro.dim_corrida_modelo(corrida_key),
    producto_key           INT           NOT NULL CONSTRAINT FK_oro_fseg_prod REFERENCES Oro.dim_producto(producto_key),
    fecha_key              INT           NOT NULL CONSTRAINT FK_oro_fseg_fech REFERENCES Oro.dim_fecha(fecha_key),
    cluster_id             INT           NOT NULL,
    etiqueta_segmento      NVARCHAR(40)  NOT NULL,
    distancia_centroide    DECIMAL(19,6) NOT NULL,
    unidades_12m           INT           NOT NULL,
    venta_neta_12m         DECIMAL(19,4) NOT NULL,
    margen_pct             DECIMAL(9,4)  NOT NULL,
    semanas_activas        INT           NOT NULL,
    cv_demanda             DECIMAL(9,4)  NOT NULL,
    stock_actual           INT           NOT NULL,
    demanda_semanal        DECIMAL(19,4) NOT NULL,
    cobertura_semanas      DECIMAL(9,2)  NULL,
    punto_reorden_sugerido INT           NOT NULL,
    CONSTRAINT UQ_oro_fseg_neg UNIQUE (corrida_key, producto_key)
);
GO

/* ---------------------- F9 · fact_score_cliente --------------------------- */
CREATE TABLE Oro.fact_score_cliente (
    score_key       INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_oro_fscore PRIMARY KEY,
    corrida_key     INT           NOT NULL CONSTRAINT FK_oro_fscore_corr REFERENCES Oro.dim_corrida_modelo(corrida_key),
    cliente_key     INT           NOT NULL CONSTRAINT FK_oro_fscore_cli  REFERENCES Oro.dim_cliente(cliente_key),
    fecha_corte_key INT           NOT NULL CONSTRAINT FK_oro_fscore_fech REFERENCES Oro.dim_fecha(fecha_key),
    conjunto        VARCHAR(6)    NOT NULL,   -- TRAIN | TEST
    prob_recompra   DECIMAL(9,6)  NOT NULL,
    clase_predicha  BIT           NOT NULL,
    clase_real      BIT           NOT NULL,
    recencia_dias   INT           NOT NULL,
    frecuencia      INT           NOT NULL,
    monto           DECIMAL(19,4) NOT NULL,
    ticket_promedio DECIMAL(19,4) NOT NULL,
    tenure_dias     INT           NOT NULL,
    hoja_arbol      INT           NULL,
    CONSTRAINT UQ_oro_fscore_neg UNIQUE (corrida_key, cliente_key),
    CONSTRAINT CK_oro_fscore_conj CHECK (conjunto IN ('TRAIN','TEST'))
);
GO

PRINT '03/02 OK: 9 tablas de hechos creadas con grano declarado, FK NOT NULL y claves de negocio unicas.';
GO

/* ==================== 03_gold/03_sp_cargar_dimensiones.sql ==================== */
/* ============================================================================
   INF432 · Proyecto final · Grupo 47
   03_gold/03_sp_cargar_dimensiones.sql

   Oro.usp_cargar_dimensiones · carga re-ejecutable (idempotente)
     · dim_fecha se GENERA con una tabla de numeros (no depende de ninguna
       fuente) y se completa con los feriados de la fuente 3.
     · dim_producto: SCD TIPO 2. La version 1 vale desde 1900-01-01 para que
       todos los hechos historicos encuentren su version; cada cambio de
       atributo cierra la version anterior y abre una nueva.
     · Resto de dimensiones: MERGE (SCD TIPO 1) por clave de negocio.
     · Ejecutarlo dos veces seguidas NO duplica filas ni crea versiones nuevas.
   ============================================================================ */
USE INF432_PF_G47;
GO
SET NOCOUNT ON;
GO

IF OBJECT_ID(N'Oro.usp_cargar_dimensiones', N'P') IS NULL EXEC(N'CREATE PROCEDURE Oro.usp_cargar_dimensiones AS SELECT 1;');
GO
ALTER PROCEDURE Oro.usp_cargar_dimensiones
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @carga_id INT, @carg BIGINT, @nuevas BIGINT, @cerradas BIGINT;
    DECLARE @hoy DATE = CAST(SYSDATETIME() AS DATE);
    DECLARE @f1 DATE = (SELECT CAST(valor AS DATE) FROM Control.parametro WHERE clave = 'fecha_inicio_dim_fecha');
    DECLARE @f2 DATE = (SELECT CAST(valor AS DATE) FROM Control.parametro WHERE clave = 'fecha_fin_dim_fecha');

    EXEC Control.usp_iniciar_carga @proceso = 'ORO_DIM', @carga_id = @carga_id OUTPUT;

    BEGIN TRY
        BEGIN TRANSACTION;

        /* =====================================================================
           1. dim_fecha GENERADA (2019-01-01 .. 2026-12-31) + feriados
           ===================================================================== */
        ;WITH numeros AS (
            SELECT TOP (DATEDIFF(DAY, @f1, @f2) + 1)
                   n = ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1
            FROM sys.all_objects a CROSS JOIN sys.all_objects b
        ), calendario AS (
            SELECT fecha = DATEADD(DAY, n, @f1),
                   ds = ((DATEPART(WEEKDAY, DATEADD(DAY, n, @f1)) + @@DATEFIRST - 2) % 7) + 1
            FROM numeros
        )
        INSERT INTO Oro.dim_fecha (fecha, anio, trimestre, mes, nombre_mes, anio_mes, dia, dia_semana, nombre_dia,
                                   es_fin_semana, semana_iso, anio_iso, semana_inicio, mes_inicio, es_ultimo_dia_mes,
                                   es_feriado, nombre_feriado)
        SELECT c.fecha, YEAR(c.fecha), DATEPART(QUARTER, c.fecha), MONTH(c.fecha),
               CASE MONTH(c.fecha) WHEN 1 THEN N'Enero' WHEN 2 THEN N'Febrero' WHEN 3 THEN N'Marzo'
                    WHEN 4 THEN N'Abril' WHEN 5 THEN N'Mayo' WHEN 6 THEN N'Junio' WHEN 7 THEN N'Julio'
                    WHEN 8 THEN N'Agosto' WHEN 9 THEN N'Septiembre' WHEN 10 THEN N'Octubre'
                    WHEN 11 THEN N'Noviembre' ELSE N'Diciembre' END,
               CONCAT(YEAR(c.fecha), '-', RIGHT('0' + CAST(MONTH(c.fecha) AS VARCHAR(2)), 2)),
               DAY(c.fecha), c.ds,
               CASE c.ds WHEN 1 THEN N'Lunes' WHEN 2 THEN N'Martes' WHEN 3 THEN N'Miercoles'
                    WHEN 4 THEN N'Jueves' WHEN 5 THEN N'Viernes' WHEN 6 THEN N'Sabado' ELSE N'Domingo' END,
               CASE WHEN c.ds >= 6 THEN 1 ELSE 0 END,
               DATEPART(ISO_WEEK, c.fecha),
               YEAR(DATEADD(DAY, 4 - c.ds, c.fecha)),
               DATEADD(DAY, 1 - c.ds, c.fecha),
               DATEFROMPARTS(YEAR(c.fecha), MONTH(c.fecha), 1),
               CASE WHEN c.fecha = EOMONTH(c.fecha) THEN 1 ELSE 0 END,
               CASE WHEN f.fecha IS NOT NULL THEN 1 ELSE 0 END,
               f.nombre_feriado
        FROM calendario c
        LEFT JOIN Plata.feriado f ON f.fecha = c.fecha
        WHERE NOT EXISTS (SELECT 1 FROM Oro.dim_fecha d WHERE d.fecha = c.fecha);

        SET @nuevas = @@ROWCOUNT;
        /* Los feriados pueden llegar despues: se refrescan sobre lo ya cargado. */
        UPDATE d SET es_feriado = CASE WHEN f.fecha IS NULL THEN 0 ELSE 1 END,
                     nombre_feriado = f.nombre_feriado
        FROM Oro.dim_fecha d LEFT JOIN Plata.feriado f ON f.fecha = d.fecha
        WHERE d.fecha_key > 0 AND (d.es_feriado <> CASE WHEN f.fecha IS NULL THEN 0 ELSE 1 END
                                 OR ISNULL(d.nombre_feriado, N'') <> ISNULL(f.nombre_feriado, N''));

        SELECT @carg = COUNT_BIG(*) FROM Oro.dim_fecha WHERE fecha_key > 0;
        EXEC Control.usp_cifra @carga_id, 'ORO', 'Plata->Oro', 'dim_fecha', @carg, 0, @carg, NULL, NULL;
        EXEC Control.usp_bitacora @carga_id, 1, 'ORO', 'dim_fecha',
             N'Dimension de fechas generada por procedimiento (no existe en la fuente) y cruzada con feriados.', @nuevas;

        /* =====================================================================
           2. dim_producto · SCD TIPO 2
              Se conforma con TRES tablas: Product + ProductSubcategory +
              ProductCategory, y traduce codigos de una letra a etiquetas.
           ===================================================================== */
        CREATE TABLE #producto_src (
            product_id INT, product_number NVARCHAR(25), product_name NVARCHAR(60),
            categoria NVARCHAR(60), subcategoria NVARCHAR(60), color NVARCHAR(20), talla NVARCHAR(10),
            linea NVARCHAR(20), clase NVARCHAR(20), estilo NVARCHAR(20),
            precio_lista DECIMAL(19,4), costo_estandar DECIMAL(19,4), dias_fabricacion INT,
            estado_venta VARCHAR(20), es_fabricado BIT, es_producto_final BIT, hash_atributos VARBINARY(32)
        );
        INSERT INTO #producto_src
        SELECT p.product_id, p.product_number, p.product_name,
               ISNULL(c.category_name, N'Sin categoria'), ISNULL(s.subcategory_name, N'Sin subcategoria'),
               p.color, p.size, p.product_line_desc, p.product_class_desc, p.product_style_desc,
               p.list_price, p.standard_cost, p.days_to_manufacture, p.estado_venta,
               p.make_flag, p.finished_goods_flag,
               HASHBYTES('SHA2_256', CONCAT_WS(N'|', p.product_name, ISNULL(c.category_name, N'-'),
                         ISNULL(s.subcategory_name, N'-'), ISNULL(p.color, N'-'), ISNULL(p.size, N'-'),
                         ISNULL(p.product_line_desc, N'-'), ISNULL(p.product_class_desc, N'-'),
                         ISNULL(p.product_style_desc, N'-'),
                         CAST(p.list_price AS NVARCHAR(30)), CAST(p.standard_cost AS NVARCHAR(30)),
                         CAST(p.days_to_manufacture AS NVARCHAR(10)), p.estado_venta,
                         CAST(p.make_flag AS NVARCHAR(2)), CAST(p.finished_goods_flag AS NVARCHAR(2))))
        FROM Plata.product p
        LEFT JOIN Plata.product_subcategory s ON s.product_subcategory_id = p.product_subcategory_id
        LEFT JOIN Plata.product_category    c ON c.product_category_id    = s.product_category_id;

        /* 2a. Cerrar la version vigente de los productos cuyos atributos cambiaron */
        UPDATE d SET vigente_hasta = DATEADD(DAY, -1, @hoy), es_actual = 0
        FROM Oro.dim_producto d
        JOIN #producto_src s ON s.product_id = d.product_id
        WHERE d.es_actual = 1 AND d.producto_key > 0 AND d.hash_atributos <> s.hash_atributos;
        SET @cerradas = @@ROWCOUNT;

        /* 2b. Abrir version nueva (o primera version) para los que no tienen vigente */
        INSERT INTO Oro.dim_producto (product_id, product_number, product_name, categoria, subcategoria, color, talla,
                linea, clase, estilo, precio_lista, costo_estandar, dias_fabricacion, estado_venta, es_fabricado,
                es_producto_final, vigente_desde, vigente_hasta, es_actual, version, hash_atributos)
        SELECT s.product_id, s.product_number, s.product_name, s.categoria, s.subcategoria, s.color, s.talla,
               s.linea, s.clase, s.estilo, s.precio_lista, s.costo_estandar, s.dias_fabricacion, s.estado_venta,
               s.es_fabricado, s.es_producto_final,
               CASE WHEN v.ultima IS NULL THEN '1900-01-01' ELSE @hoy END,
               '9999-12-31', 1, ISNULL(v.ultima, 0) + 1, s.hash_atributos
        FROM #producto_src s
        OUTER APPLY (SELECT MAX(version) AS ultima FROM Oro.dim_producto d
                     WHERE d.product_id = s.product_id AND d.producto_key > 0) v
        WHERE NOT EXISTS (SELECT 1 FROM Oro.dim_producto d
                          WHERE d.product_id = s.product_id AND d.es_actual = 1 AND d.producto_key > 0);
        SET @nuevas = @@ROWCOUNT;
        DROP TABLE #producto_src;

        SELECT @carg = COUNT_BIG(*) FROM Oro.dim_producto WHERE producto_key > 0;
        EXEC Control.usp_cifra @carga_id, 'ORO', 'Plata->Oro', 'dim_producto', @carg, 0, @carg, NULL, NULL;
        EXEC Control.usp_bitacora @carga_id, 2, 'ORO', 'dim_producto',
             N'SCD2: versiones cerradas y abiertas en esta corrida (0 y 0 si no hubo cambios).', @nuevas;
        EXEC Control.usp_bitacora @carga_id, 2, 'ORO', 'dim_producto',
             N'SCD2: versiones cerradas por cambio de atributo.', @cerradas;

        /* =====================================================================
           3. dim_territorio · dimension conformada por DOS fuentes
              (SalesTerritory + CountryRegion de la base operacional y el plan
               comercial en Excel, que aporta zona, gerencia y canal prioritario)
           ===================================================================== */
        MERGE Oro.dim_territorio AS d
        USING (
            SELECT t.territory_id, t.territory_name, t.country_region_code,
                   pais = ISNULL(cr.country_name, N'Desconocido'), t.territory_group,
                   zona_comercial    = ISNULL(pm.zona_comercial, N'Sin plan'),
                   gerencia_zona     = ISNULL(pm.gerencia_zona, N'Sin asignar'),
                   canal_prioritario = ISNULL(pm.canal_prioritario, N'Sin definir')
            FROM Plata.sales_territory t
            LEFT JOIN Plata.country_region cr ON cr.country_region_code = t.country_region_code
            OUTER APPLY (SELECT TOP (1) p.zona_comercial, p.gerencia_zona, p.canal_prioritario
                         FROM Plata.plan_metas p WHERE p.territory_id = t.territory_id
                         ORDER BY p.anio DESC, p.mes DESC) pm
        ) AS s
        ON d.territory_id = s.territory_id AND d.territorio_key > 0
        WHEN MATCHED AND (d.territory_name <> s.territory_name OR d.pais <> s.pais
                          OR d.grupo_geografico <> s.territory_group OR d.zona_comercial <> s.zona_comercial
                          OR d.gerencia_zona <> s.gerencia_zona OR d.canal_prioritario <> s.canal_prioritario)
            THEN UPDATE SET territory_name = s.territory_name, pais = s.pais, grupo_geografico = s.territory_group,
                            zona_comercial = s.zona_comercial, gerencia_zona = s.gerencia_zona,
                            canal_prioritario = s.canal_prioritario, country_region_code = s.country_region_code
        WHEN NOT MATCHED BY TARGET
            THEN INSERT (territory_id, territory_name, country_region_code, pais, grupo_geografico,
                         zona_comercial, gerencia_zona, canal_prioritario)
                 VALUES (s.territory_id, s.territory_name, s.country_region_code, s.pais, s.territory_group,
                         s.zona_comercial, s.gerencia_zona, s.canal_prioritario);

        SELECT @carg = COUNT_BIG(*) FROM Oro.dim_territorio WHERE territorio_key > 0;
        EXEC Control.usp_cifra @carga_id, 'ORO', 'Plata->Oro', 'dim_territorio', @carg, 0, @carg, NULL, NULL;
        EXEC Control.usp_bitacora @carga_id, 3, 'ORO', 'dim_territorio',
             N'Dimension conformada con dos fuentes: territories+paises (OLTP) y plan comercial (Excel).', @carg;

        /* =====================================================================
           4. dim_cliente (anonimizada: sin nombres ni contacto)
           ===================================================================== */
        MERGE Oro.dim_cliente AS d
        USING (
            SELECT c.customer_id, c.account_number, c.tipo_cliente, c.territory_id,
                   territorio = t.territory_name, pais = ISNULL(cr.country_name, N'Desconocido'),
                   fecha_registro = CAST(c.modified_date AS DATE)
            FROM Plata.customer c
            JOIN Plata.sales_territory t ON t.territory_id = c.territory_id
            LEFT JOIN Plata.country_region cr ON cr.country_region_code = t.country_region_code
        ) AS s
        ON d.customer_id = s.customer_id AND d.cliente_key > 0
        WHEN MATCHED AND (d.account_number <> s.account_number OR d.tipo_cliente <> s.tipo_cliente
                          OR d.territory_id <> s.territory_id OR d.territorio <> s.territorio OR d.pais <> s.pais)
            THEN UPDATE SET account_number = s.account_number, tipo_cliente = s.tipo_cliente,
                            territory_id = s.territory_id, territorio = s.territorio, pais = s.pais
        WHEN NOT MATCHED BY TARGET
            THEN INSERT (customer_id, account_number, tipo_cliente, territory_id, territorio, pais, fecha_registro)
                 VALUES (s.customer_id, s.account_number, s.tipo_cliente, s.territory_id, s.territorio, s.pais, s.fecha_registro);

        SELECT @carg = COUNT_BIG(*) FROM Oro.dim_cliente WHERE cliente_key > 0;
        EXEC Control.usp_cifra @carga_id, 'ORO', 'Plata->Oro', 'dim_cliente', @carg, 0, @carg, NULL, NULL;
        EXEC Control.usp_bitacora @carga_id, 4, 'ORO', 'dim_cliente', N'Clientes con territorio y pais; sin datos personales.', @carg;

        /* =====================================================================
           5. dim_canal y 11. dim_estado_pedido (catalogos generados)
           ===================================================================== */
        MERGE Oro.dim_canal AS d
        USING (VALUES (CAST(1 AS SMALLINT), N'Online (B2C)', N'Online'),
                      (CAST(0 AS SMALLINT), N'Revendedor (B2B)', N'Revendedor')) AS s(flag, nombre, corto)
        ON d.online_order_flag = s.flag AND d.canal_key > 0
        WHEN MATCHED AND (d.canal_nombre <> s.nombre OR d.canal_corto <> s.corto)
            THEN UPDATE SET canal_nombre = s.nombre, canal_corto = s.corto
        WHEN NOT MATCHED BY TARGET THEN INSERT (online_order_flag, canal_nombre, canal_corto) VALUES (s.flag, s.nombre, s.corto);

        MERGE Oro.dim_estado_pedido AS d
        USING (VALUES (CAST(1 AS TINYINT), N'En proceso'), (CAST(2 AS TINYINT), N'Aprobado'),
                      (CAST(3 AS TINYINT), N'En espera de stock'), (CAST(4 AS TINYINT), N'Rechazado'),
                      (CAST(5 AS TINYINT), N'Enviado'), (CAST(6 AS TINYINT), N'Cancelado')) AS s(codigo, descr)
        ON d.status_code = s.codigo AND d.estado_key > 0
        WHEN MATCHED AND d.descripcion <> s.descr THEN UPDATE SET descripcion = s.descr
        WHEN NOT MATCHED BY TARGET THEN INSERT (status_code, descripcion) VALUES (s.codigo, s.descr);

        SELECT @carg = COUNT_BIG(*) FROM Oro.dim_canal WHERE canal_key > 0;
        EXEC Control.usp_cifra @carga_id, 'ORO', 'Plata->Oro', 'dim_canal', @carg, 0, @carg, NULL, NULL;
        SELECT @carg = COUNT_BIG(*) FROM Oro.dim_estado_pedido WHERE estado_key > 0;
        EXEC Control.usp_cifra @carga_id, 'ORO', 'Plata->Oro', 'dim_estado_pedido', @carg, 0, @carg, NULL, NULL;

        /* =====================================================================
           6-10, 12. Dimensiones de catalogo (SCD 1)
           ===================================================================== */
        MERGE Oro.dim_vendedor AS d
        USING (SELECT sp.business_entity_id, sp.territory_id, t.territory_name AS territorio,
                      sp.sales_quota AS cuota_anual, sp.bonus, sp.commission_pct AS pct_comision
               FROM Plata.sales_person sp
               LEFT JOIN Plata.sales_territory t ON t.territory_id = sp.territory_id) AS s
        ON d.business_entity_id = s.business_entity_id AND d.vendedor_key > 0
        WHEN MATCHED AND (ISNULL(d.territory_id, -1) <> ISNULL(s.territory_id, -1)
                          OR ISNULL(d.cuota_anual, -1) <> ISNULL(s.cuota_anual, -1)
                          OR d.bono <> s.bonus OR d.pct_comision <> s.pct_comision)
            THEN UPDATE SET territory_id = s.territory_id, territorio = s.territorio, cuota_anual = s.cuota_anual,
                            bono = s.bonus, pct_comision = s.pct_comision
        WHEN NOT MATCHED BY TARGET
            THEN INSERT (business_entity_id, territory_id, territorio, cuota_anual, bono, pct_comision)
                 VALUES (s.business_entity_id, s.territory_id, s.territorio, s.cuota_anual, s.bonus, s.pct_comision);

        MERGE Oro.dim_oferta AS d
        USING (SELECT special_offer_id, offer_description AS descripcion, discount_pct AS pct_descuento,
                      offer_type AS tipo, offer_category AS categoria, start_date AS fecha_inicio,
                      end_date AS fecha_fin, min_qty, max_qty FROM Plata.special_offer) AS s
        ON d.special_offer_id = s.special_offer_id AND d.oferta_key > 0
        WHEN MATCHED AND (d.descripcion <> s.descripcion OR d.pct_descuento <> s.pct_descuento
                          OR d.fecha_fin <> s.fecha_fin OR ISNULL(d.max_qty, -1) <> ISNULL(s.max_qty, -1))
            THEN UPDATE SET descripcion = s.descripcion, pct_descuento = s.pct_descuento, tipo = s.tipo,
                            categoria = s.categoria, fecha_inicio = s.fecha_inicio, fecha_fin = s.fecha_fin,
                            min_qty = s.min_qty, max_qty = s.max_qty
        WHEN NOT MATCHED BY TARGET
            THEN INSERT (special_offer_id, descripcion, pct_descuento, tipo, categoria, fecha_inicio, fecha_fin, min_qty, max_qty)
                 VALUES (s.special_offer_id, s.descripcion, s.pct_descuento, s.tipo, s.categoria, s.fecha_inicio,
                         s.fecha_fin, s.min_qty, s.max_qty);

        MERGE Oro.dim_envio AS d
        USING (SELECT ship_method_id, ship_name AS nombre, ship_base AS tarifa_base, ship_rate AS tarifa_por_unidad
               FROM Plata.ship_method) AS s
        ON d.ship_method_id = s.ship_method_id AND d.envio_key > 0
        WHEN MATCHED AND (d.nombre <> s.nombre OR d.tarifa_base <> s.tarifa_base OR d.tarifa_por_unidad <> s.tarifa_por_unidad)
            THEN UPDATE SET nombre = s.nombre, tarifa_base = s.tarifa_base, tarifa_por_unidad = s.tarifa_por_unidad
        WHEN NOT MATCHED BY TARGET
            THEN INSERT (ship_method_id, nombre, tarifa_base, tarifa_por_unidad)
                 VALUES (s.ship_method_id, s.nombre, s.tarifa_base, s.tarifa_por_unidad);

        MERGE Oro.dim_ubicacion AS d
        USING (SELECT location_id, location_name AS nombre, cost_rate AS tasa_costo, availability AS disponibilidad
               FROM Plata.location) AS s
        ON d.location_id = s.location_id AND d.ubicacion_key > 0
        WHEN MATCHED AND (d.nombre <> s.nombre OR d.tasa_costo <> s.tasa_costo OR d.disponibilidad <> s.disponibilidad)
            THEN UPDATE SET nombre = s.nombre, tasa_costo = s.tasa_costo, disponibilidad = s.disponibilidad
        WHEN NOT MATCHED BY TARGET
            THEN INSERT (location_id, nombre, tasa_costo, disponibilidad)
                 VALUES (s.location_id, s.nombre, s.tasa_costo, s.disponibilidad);

        MERGE Oro.dim_moneda AS d
        USING (SELECT currency_code, currency_name AS nombre FROM Plata.currency) AS s
        ON d.currency_code = s.currency_code AND d.moneda_key > 0
        WHEN MATCHED AND d.nombre <> s.nombre THEN UPDATE SET nombre = s.nombre
        WHEN NOT MATCHED BY TARGET THEN INSERT (currency_code, nombre) VALUES (s.currency_code, s.nombre);

        MERGE Oro.dim_motivo AS d
        USING (SELECT sales_reason_id, reason_name AS nombre, reason_type AS tipo FROM Plata.sales_reason) AS s
        ON d.sales_reason_id = s.sales_reason_id AND d.motivo_key > 0
        WHEN MATCHED AND (d.nombre <> s.nombre OR d.tipo <> s.tipo) THEN UPDATE SET nombre = s.nombre, tipo = s.tipo
        WHEN NOT MATCHED BY TARGET THEN INSERT (sales_reason_id, nombre, tipo) VALUES (s.sales_reason_id, s.nombre, s.tipo);

        /* Cifras de control de las dimensiones de catalogo */
        INSERT INTO Control.cifra_control (carga_id, capa, proceso, tabla, filas_leidas, filas_rechazadas, filas_cargadas)
        SELECT @carga_id, 'ORO', 'Plata->Oro', t.tabla, t.n, 0, t.n
        FROM (VALUES ('dim_vendedor', (SELECT COUNT_BIG(*) FROM Oro.dim_vendedor WHERE vendedor_key > 0)),
                     ('dim_oferta',   (SELECT COUNT_BIG(*) FROM Oro.dim_oferta   WHERE oferta_key   > 0)),
                     ('dim_envio',    (SELECT COUNT_BIG(*) FROM Oro.dim_envio    WHERE envio_key    > 0)),
                     ('dim_ubicacion',(SELECT COUNT_BIG(*) FROM Oro.dim_ubicacion WHERE ubicacion_key > 0)),
                     ('dim_moneda',   (SELECT COUNT_BIG(*) FROM Oro.dim_moneda   WHERE moneda_key   > 0)),
                     ('dim_motivo',   (SELECT COUNT_BIG(*) FROM Oro.dim_motivo   WHERE motivo_key   > 0))
             ) AS t(tabla, n);

        COMMIT TRANSACTION;
        EXEC Control.usp_fin_carga @carga_id, 'OK', N'13 dimensiones cargadas (SCD1 y SCD2 en producto).';
        PRINT '03/03 OK: dimensiones de Oro cargadas. carga_id = ' + CAST(@carga_id AS VARCHAR(10));
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        IF OBJECT_ID('tempdb..#producto_src') IS NOT NULL DROP TABLE #producto_src;
        DECLARE @err NVARCHAR(2000) = ERROR_MESSAGE();
        EXEC Control.usp_fin_carga @carga_id, 'ERROR', @err;
        THROW;
    END CATCH
END
GO

PRINT '03/03 OK: procedimiento Oro.usp_cargar_dimensiones creado.';
GO

/* ==================== 03_gold/04_sp_cargar_hechos.sql ==================== */
/* ============================================================================
   INF432 · Proyecto final · Grupo 47
   03_gold/04_sp_cargar_hechos.sql

   Oro.usp_cargar_hechos · carga re-ejecutable de los 6 hechos que vienen de
   Plata (F1..F6). Los 3 hechos de mineria (F7..F9) los escriben los notebooks
   con Oro.usp_registrar_corrida + borrado por corrida, tambien idempotentes.

   Estrategia de idempotencia:
     · F1, F2, F6 (volumen alto, recarga completa): TRUNCATE + INSERT dentro de
       una transaccion. Ninguna otra tabla referencia a estos hechos, por lo
       que TRUNCATE es legal y mucho mas rapido que DELETE.
     · F3, F4, F5 (volumen bajo): MERGE por clave de negocio.
   En ambos casos, ejecutar el procedimiento N veces deja el mismo resultado.

   Resolucion de claves sustitutas:
     · LEFT JOIN a cada dimension + ISNULL(..., -1): si algo no se resuelve,
       la fila NO se pierde, apunta al miembro desconocido y se cuenta.
     · dim_producto se resuelve por version vigente a la fecha del pedido
       (SCD2), de modo que el costo historico es el que correspondia entonces.
   ============================================================================ */
USE INF432_PF_G47;
GO
SET NOCOUNT ON;
GO

IF OBJECT_ID(N'Oro.usp_cargar_hechos', N'P') IS NULL EXEC(N'CREATE PROCEDURE Oro.usp_cargar_hechos AS SELECT 1;');
GO
ALTER PROCEDURE Oro.usp_cargar_hechos
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @carga_id INT, @leidas BIGINT, @carg BIGINT, @so DECIMAL(19,4), @sd DECIMAL(19,4), @desc BIGINT;
    DECLARE @fecha_ref DATE = (SELECT CAST(valor AS DATE) FROM Control.parametro WHERE clave = 'fecha_fin_serie');

    EXEC Control.usp_iniciar_carga @proceso = 'ORO_HECHO', @carga_id = @carga_id OUTPUT;

    BEGIN TRY
        BEGIN TRANSACTION;

        TRUNCATE TABLE Oro.fact_motivo_pedido;
        TRUNCATE TABLE Oro.fact_venta_detalle;
        TRUNCATE TABLE Oro.fact_venta_pedido;

        /* =====================================================================
           F1 · fact_venta_detalle · grano: una fila por linea de pedido
           ===================================================================== */
        INSERT INTO Oro.fact_venta_detalle (sales_order_id, sales_order_detail_id, fecha_pedido_key, fecha_envio_key,
                producto_key, cliente_key, territorio_key, canal_key, oferta_key, vendedor_key, estado_pedido_key,
                cantidad, precio_unitario, pct_descuento, importe_descuento, venta_neta, costo_total, margen_bruto)
        SELECT d.sales_order_id, d.sales_order_detail_id,
               ISNULL(fp.fecha_key, -1), ISNULL(fe.fecha_key, -1), ISNULL(pr.producto_key, -1),
               ISNULL(cl.cliente_key, -1), ISNULL(te.territorio_key, -1), ISNULL(ca.canal_key, -1),
               ISNULL(ofe.oferta_key, -1), ISNULL(ve.vendedor_key, -1), ISNULL(ep.estado_key, -1),
               d.order_qty, d.unit_price, d.unit_price_discount,
               CAST(d.order_qty * d.unit_price * d.unit_price_discount AS DECIMAL(19,4)),
               d.line_total,
               CAST(d.order_qty * ISNULL(pr.costo_estandar, 0) AS DECIMAL(19,4)),
               CAST(d.line_total - d.order_qty * ISNULL(pr.costo_estandar, 0) AS DECIMAL(19,4))
        FROM Plata.sales_order_detail d
        JOIN Plata.sales_order_header h ON h.sales_order_id = d.sales_order_id
        LEFT JOIN Oro.dim_fecha fp ON fp.fecha = CAST(h.order_date AS DATE)
        LEFT JOIN Oro.dim_fecha fe ON fe.fecha = CAST(h.ship_date AS DATE)
        LEFT JOIN Oro.dim_producto pr ON pr.product_id = d.product_id
             AND CAST(h.order_date AS DATE) >= pr.vigente_desde AND CAST(h.order_date AS DATE) <= pr.vigente_hasta
        LEFT JOIN Oro.dim_cliente cl ON cl.customer_id = h.customer_id
        LEFT JOIN Oro.dim_territorio te ON te.territory_id = h.territory_id
        LEFT JOIN Oro.dim_canal ca ON ca.online_order_flag = CAST(h.online_order_flag AS SMALLINT)
        LEFT JOIN Oro.dim_oferta ofe ON ofe.special_offer_id = d.special_offer_id
        LEFT JOIN Oro.dim_vendedor ve ON ve.business_entity_id = h.sales_person_id
        LEFT JOIN Oro.dim_estado_pedido ep ON ep.status_code = h.status;

        SELECT @leidas = COUNT_BIG(*) FROM Plata.sales_order_detail;
        SELECT @carg = COUNT_BIG(*), @sd = SUM(venta_neta) FROM Oro.fact_venta_detalle;
        SELECT @so = SUM(line_total) FROM Plata.sales_order_detail;
        EXEC Control.usp_cifra @carga_id, 'ORO', 'Plata->Oro', 'fact_venta_detalle', @leidas, 0, @carg, @so, @sd;
        SELECT @desc = COUNT_BIG(*) FROM Oro.fact_venta_detalle
        WHERE producto_key = -1 OR cliente_key = -1 OR territorio_key = -1 OR canal_key = -1
           OR fecha_pedido_key = -1 OR oferta_key = -1 OR estado_pedido_key = -1;
        EXEC Control.usp_bitacora @carga_id, 1, 'ORO', 'fact_venta_detalle',
             N'Lineas cargadas; filas que apuntan a algun miembro desconocido (-1).', @desc;

        /* =====================================================================
           F2 · fact_venta_pedido · grano: una fila por pedido
           ===================================================================== */
        INSERT INTO Oro.fact_venta_pedido (sales_order_id, fecha_pedido_key, fecha_envio_key, fecha_venc_key, cliente_key,
                territorio_key, canal_key, vendedor_key, envio_key, moneda_key, estado_pedido_key, num_lineas, unidades,
                sub_total, impuesto, flete, total_pedido, dias_envio, tasa_cambio)
        SELECT h.sales_order_id, ISNULL(fp.fecha_key, -1), ISNULL(fe.fecha_key, -1), ISNULL(fv.fecha_key, -1),
               ISNULL(cl.cliente_key, -1), ISNULL(te.territorio_key, -1), ISNULL(ca.canal_key, -1),
               ISNULL(ve.vendedor_key, -1), ISNULL(en.envio_key, -1), ISNULL(mo.moneda_key, -1),
               ISNULL(ep.estado_key, -1), ISNULL(l.num_lineas, 0), ISNULL(l.unidades, 0),
               h.sub_total, h.tax_amt, h.freight, h.total_due,
               CASE WHEN h.ship_date IS NULL THEN NULL ELSE DATEDIFF(DAY, h.order_date, h.ship_date) END,
               cr.average_rate
        FROM Plata.sales_order_header h
        OUTER APPLY (SELECT COUNT(*) AS num_lineas, SUM(CAST(order_qty AS INT)) AS unidades
                     FROM Plata.sales_order_detail d WHERE d.sales_order_id = h.sales_order_id) l
        LEFT JOIN Plata.currency_rate cr ON cr.currency_rate_id = h.currency_rate_id
        LEFT JOIN Oro.dim_fecha fp ON fp.fecha = CAST(h.order_date AS DATE)
        LEFT JOIN Oro.dim_fecha fe ON fe.fecha = CAST(h.ship_date AS DATE)
        LEFT JOIN Oro.dim_fecha fv ON fv.fecha = CAST(h.due_date AS DATE)
        LEFT JOIN Oro.dim_cliente cl ON cl.customer_id = h.customer_id
        LEFT JOIN Oro.dim_territorio te ON te.territory_id = h.territory_id
        LEFT JOIN Oro.dim_canal ca ON ca.online_order_flag = CAST(h.online_order_flag AS SMALLINT)
        LEFT JOIN Oro.dim_vendedor ve ON ve.business_entity_id = h.sales_person_id
        LEFT JOIN Oro.dim_envio en ON en.ship_method_id = h.ship_method_id
        LEFT JOIN Oro.dim_moneda mo ON mo.currency_code = cr.to_currency_code
        LEFT JOIN Oro.dim_estado_pedido ep ON ep.status_code = h.status;

        SELECT @leidas = COUNT_BIG(*) FROM Plata.sales_order_header;
        SELECT @carg = COUNT_BIG(*), @sd = SUM(total_pedido) FROM Oro.fact_venta_pedido;
        SELECT @so = SUM(total_due) FROM Plata.sales_order_header;
        EXEC Control.usp_cifra @carga_id, 'ORO', 'Plata->Oro', 'fact_venta_pedido', @leidas, 0, @carg, @so, @sd;

        /* Conciliacion cruzada: la suma de las lineas debe igualar la cabecera */
        SELECT @so = SUM(sub_total) FROM Oro.fact_venta_pedido;
        SELECT @sd = SUM(venta_neta) FROM Oro.fact_venta_detalle;
        EXEC Control.usp_cifra @carga_id, 'ORO', 'Oro->Oro', 'conciliacion_detalle_vs_cabecera',
             @carg, 0, @carg, @so, @sd;
        EXEC Control.usp_bitacora @carga_id, 2, 'ORO', 'fact_venta_pedido',
             N'Pedidos cargados y conciliados contra la suma de sus lineas.', @carg;

        /* =====================================================================
           F6 · fact_motivo_pedido · hecho sin medidas (puente muchos a muchos)
           ===================================================================== */
        INSERT INTO Oro.fact_motivo_pedido (sales_order_id, motivo_key, fecha_pedido_key, cliente_key, canal_key)
        SELECT r.sales_order_id, ISNULL(m.motivo_key, -1), ISNULL(fp.fecha_key, -1),
               ISNULL(cl.cliente_key, -1), ISNULL(ca.canal_key, -1)
        FROM Plata.order_reason r
        JOIN Plata.sales_order_header h ON h.sales_order_id = r.sales_order_id
        LEFT JOIN Oro.dim_motivo m ON m.sales_reason_id = r.sales_reason_id
        LEFT JOIN Oro.dim_fecha fp ON fp.fecha = CAST(h.order_date AS DATE)
        LEFT JOIN Oro.dim_cliente cl ON cl.customer_id = h.customer_id
        LEFT JOIN Oro.dim_canal ca ON ca.online_order_flag = CAST(h.online_order_flag AS SMALLINT);

        SELECT @leidas = COUNT_BIG(*) FROM Plata.order_reason;
        SELECT @carg = COUNT_BIG(*) FROM Oro.fact_motivo_pedido;
        EXEC Control.usp_cifra @carga_id, 'ORO', 'Plata->Oro', 'fact_motivo_pedido', @leidas, 0, @carg, NULL, NULL;

        /* =====================================================================
           F3 · fact_meta_ventas · grano: territorio x mes (fuente Excel)
           ===================================================================== */
        MERGE Oro.fact_meta_ventas AS d
        USING (SELECT ISNULL(t.territorio_key, -1) AS territorio_key, f.fecha_key,
                      p.anio, p.mes, p.meta_ingresos, p.presupuesto_marketing
               FROM Plata.plan_metas p
               LEFT JOIN Oro.dim_territorio t ON t.territory_id = p.territory_id
               JOIN Oro.dim_fecha f ON f.fecha = DATEFROMPARTS(p.anio, p.mes, 1)) AS s
        ON d.territorio_key = s.territorio_key AND d.fecha_key = s.fecha_key
        WHEN MATCHED AND (d.meta_ingresos <> s.meta_ingresos OR d.presupuesto_marketing <> s.presupuesto_marketing)
            THEN UPDATE SET meta_ingresos = s.meta_ingresos, presupuesto_marketing = s.presupuesto_marketing,
                            anio = s.anio, mes = s.mes
        WHEN NOT MATCHED BY TARGET
            THEN INSERT (territorio_key, fecha_key, anio, mes, meta_ingresos, presupuesto_marketing)
                 VALUES (s.territorio_key, s.fecha_key, s.anio, s.mes, s.meta_ingresos, s.presupuesto_marketing);

        SELECT @leidas = COUNT_BIG(*) FROM Plata.plan_metas;
        SELECT @carg = COUNT_BIG(*), @sd = SUM(meta_ingresos) FROM Oro.fact_meta_ventas;
        SELECT @so = SUM(meta_ingresos) FROM Plata.plan_metas;
        EXEC Control.usp_cifra @carga_id, 'ORO', 'Plata->Oro', 'fact_meta_ventas', @leidas, 0, @carg, @so, @sd;
        EXEC Control.usp_bitacora @carga_id, 3, 'ORO', 'fact_meta_ventas',
             N'Metas del plan comercial (fuente 2) por territorio y mes.', @carg;

        /* =====================================================================
           F4 · fact_cuota_vendedor · grano: vendedor x trimestre
           ===================================================================== */
        MERGE Oro.fact_cuota_vendedor AS d
        USING (SELECT ISNULL(v.vendedor_key, -1) AS vendedor_key, f.fecha_key, q.sales_quota AS cuota_trimestral
               FROM Plata.sales_person_quota q
               LEFT JOIN Oro.dim_vendedor v ON v.business_entity_id = q.business_entity_id
               JOIN Oro.dim_fecha f ON f.fecha = q.quota_date) AS s
        ON d.vendedor_key = s.vendedor_key AND d.fecha_key = s.fecha_key
        WHEN MATCHED AND d.cuota_trimestral <> s.cuota_trimestral THEN UPDATE SET cuota_trimestral = s.cuota_trimestral
        WHEN NOT MATCHED BY TARGET
            THEN INSERT (vendedor_key, fecha_key, cuota_trimestral) VALUES (s.vendedor_key, s.fecha_key, s.cuota_trimestral);

        SELECT @leidas = COUNT_BIG(*) FROM Plata.sales_person_quota;
        SELECT @carg = COUNT_BIG(*), @sd = SUM(cuota_trimestral) FROM Oro.fact_cuota_vendedor;
        SELECT @so = SUM(sales_quota) FROM Plata.sales_person_quota;
        EXEC Control.usp_cifra @carga_id, 'ORO', 'Plata->Oro', 'fact_cuota_vendedor', @leidas, 0, @carg, @so, @sd;

        /* =====================================================================
           F5 · fact_inventario_snapshot · grano: producto x ubicacion x corte
           ===================================================================== */
        MERGE Oro.fact_inventario_snapshot AS d
        USING (SELECT ISNULL(p.producto_key, -1) AS producto_key, ISNULL(u.ubicacion_key, -1) AS ubicacion_key,
                      f.fecha_key, i.quantity AS unidades_stock, pr.reorder_point AS punto_reorden,
                      pr.safety_stock_level AS stock_seguridad
               FROM Plata.product_inventory i
               JOIN Plata.product pr ON pr.product_id = i.product_id
               LEFT JOIN Oro.dim_producto p ON p.product_id = i.product_id AND p.es_actual = 1
               LEFT JOIN Oro.dim_ubicacion u ON u.location_id = i.location_id
               JOIN Oro.dim_fecha f ON f.fecha = @fecha_ref) AS s
        ON d.producto_key = s.producto_key AND d.ubicacion_key = s.ubicacion_key AND d.fecha_key = s.fecha_key
        WHEN MATCHED AND (d.unidades_stock <> s.unidades_stock OR d.punto_reorden <> s.punto_reorden
                          OR d.stock_seguridad <> s.stock_seguridad)
            THEN UPDATE SET unidades_stock = s.unidades_stock, punto_reorden = s.punto_reorden, stock_seguridad = s.stock_seguridad
        WHEN NOT MATCHED BY TARGET
            THEN INSERT (producto_key, ubicacion_key, fecha_key, unidades_stock, punto_reorden, stock_seguridad)
                 VALUES (s.producto_key, s.ubicacion_key, s.fecha_key, s.unidades_stock, s.punto_reorden, s.stock_seguridad);

        SELECT @leidas = COUNT_BIG(*) FROM Plata.product_inventory;
        SELECT @carg = COUNT_BIG(*), @sd = SUM(CAST(unidades_stock AS DECIMAL(19,4))) FROM Oro.fact_inventario_snapshot;
        SELECT @so = SUM(CAST(quantity AS DECIMAL(19,4))) FROM Plata.product_inventory;
        EXEC Control.usp_cifra @carga_id, 'ORO', 'Plata->Oro', 'fact_inventario_snapshot', @leidas, 0, @carg, @so, @sd;
        EXEC Control.usp_bitacora @carga_id, 4, 'ORO', 'fact_inventario_snapshot',
             N'Foto de inventario a la fecha de referencia del analisis (la fuente no tiene historia).', @carg;

        COMMIT TRANSACTION;
        EXEC Control.usp_fin_carga @carga_id, 'OK', N'6 hechos de negocio cargados y conciliados.';
        PRINT '03/04 OK: hechos de Oro cargados. carga_id = ' + CAST(@carga_id AS VARCHAR(10));
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        DECLARE @err NVARCHAR(2000) = ERROR_MESSAGE();
        EXEC Control.usp_fin_carga @carga_id, 'ERROR', @err;
        THROW;
    END CATCH
END
GO

PRINT '03/04 OK: procedimiento Oro.usp_cargar_hechos creado.';
GO

/* ==================== 03_gold/05_vistas_mineria.sql ==================== */
/* ============================================================================
   INF432 · Proyecto final · Grupo 47
   03_gold/05_vistas_mineria.sql

   R5 / R6: vistas de la capa Oro que alimentan a Python. Los notebooks leen
   EXCLUSIVAMENTE estas vistas (nunca Bronce, nunca Plata, nunca los archivos).
   Todas toman la ventana temporal de Control.parametro, de modo que SQL y
   Python no pueden discrepar en las fechas.
   ============================================================================ */
USE INF432_PF_G47;
GO
SET NOCOUNT ON;
GO

/* ---------------------------------------------------------------------------
   V1 · Serie semanal del canal Online para Prophet y ARIMA (decision D1)
      Grano: una fila por semana lunes-domingo, SIN huecos (rejilla completa).
      Ventana: 2022-06-06 .. 2025-05-31 = 155 semanas completas.
      Junio de 2025 se excluye porque el extracto esta truncado (evidencia en
      el informe: el ingreso por pedido cae 94 % y desaparecen Bicicletas y
      Componentes).
   --------------------------------------------------------------------------- */
IF OBJECT_ID(N'Oro.vw_serie_semanal_online', N'V') IS NOT NULL DROP VIEW Oro.vw_serie_semanal_online;
GO
CREATE VIEW Oro.vw_serie_semanal_online AS
WITH lim AS (
    SELECT f1 = CAST((SELECT valor FROM Control.parametro WHERE clave = 'fecha_inicio_serie') AS DATE),
           f2 = CAST((SELECT valor FROM Control.parametro WHERE clave = 'fecha_fin_serie')    AS DATE)
), semanas AS (
    /* Solo semanas COMPLETAS: el lunes >= f1 y el domingo <= f2. */
    SELECT DISTINCT f.semana_inicio, f.anio_iso, f.semana_iso
    FROM Oro.dim_fecha f CROSS JOIN lim l
    WHERE f.semana_inicio >= l.f1 AND f.semana_inicio <= DATEADD(DAY, -6, l.f2) AND f.fecha_key > 0
), agg AS (
    SELECT f.semana_inicio,
           venta_neta   = SUM(v.venta_neta),
           margen_bruto = SUM(v.margen_bruto),
           unidades     = SUM(CAST(v.cantidad AS INT)),
           pedidos      = COUNT(DISTINCT v.sales_order_id),
           clientes     = COUNT(DISTINCT v.cliente_key),
           lineas       = COUNT_BIG(*)
    FROM Oro.fact_venta_detalle v
    JOIN Oro.dim_fecha f ON f.fecha_key = v.fecha_pedido_key
    JOIN Oro.dim_canal c ON c.canal_key = v.canal_key AND c.online_order_flag = 1
    CROSS JOIN lim l
    WHERE f.fecha BETWEEN l.f1 AND l.f2
    GROUP BY f.semana_inicio
)
SELECT s.semana_inicio, s.anio_iso, s.semana_iso,
       venta_neta   = ISNULL(a.venta_neta, 0),
       margen_bruto = ISNULL(a.margen_bruto, 0),
       unidades     = ISNULL(a.unidades, 0),
       pedidos      = ISNULL(a.pedidos, 0),
       clientes     = ISNULL(a.clientes, 0),
       lineas       = ISNULL(a.lineas, 0)
FROM semanas s LEFT JOIN agg a ON a.semana_inicio = s.semana_inicio;
GO

/* ---------------------------------------------------------------------------
   V2 · Clientes RFM al corte temporal (decision D3, arbol de decision)
      Solo pedidos con fecha <= corte_features (2024-05-31).
   --------------------------------------------------------------------------- */
IF OBJECT_ID(N'Oro.vw_clientes_rfm', N'V') IS NOT NULL DROP VIEW Oro.vw_clientes_rfm;
GO
CREATE VIEW Oro.vw_clientes_rfm AS
WITH lim AS (
    SELECT corte = CAST((SELECT valor FROM Control.parametro WHERE clave = 'corte_features') AS DATE)
), det AS (
    SELECT v.cliente_key, v.sales_order_id, v.venta_neta, v.margen_bruto, v.cantidad, v.pct_descuento,
           f.fecha, p.categoria
    FROM Oro.fact_venta_detalle v
    JOIN Oro.dim_fecha f    ON f.fecha_key = v.fecha_pedido_key
    JOIN Oro.dim_producto p ON p.producto_key = v.producto_key
    CROSS JOIN lim l
    WHERE f.fecha <= l.corte AND v.cliente_key > 0
), env AS (
    SELECT v.cliente_key, dias_envio = AVG(CAST(v.dias_envio AS FLOAT))
    FROM Oro.fact_venta_pedido v
    JOIN Oro.dim_fecha f ON f.fecha_key = v.fecha_pedido_key
    CROSS JOIN lim l
    WHERE f.fecha <= l.corte AND v.cliente_key > 0
    GROUP BY v.cliente_key
)
SELECT d.cliente_key, c.account_number, c.tipo_cliente, c.territorio, c.pais,
       fecha_corte     = l.corte,
       recencia_dias   = DATEDIFF(DAY, MAX(d.fecha), l.corte),
       frecuencia      = COUNT(DISTINCT d.sales_order_id),
       monto           = SUM(d.venta_neta),
       ticket_promedio = SUM(d.venta_neta) / COUNT(DISTINCT d.sales_order_id),
       tenure_dias     = DATEDIFF(DAY, MIN(d.fecha), l.corte),
       unidades        = SUM(CAST(d.cantidad AS INT)),
       lineas          = COUNT_BIG(*),
       categorias      = COUNT(DISTINCT d.categoria),
       margen_pct      = CASE WHEN SUM(d.venta_neta) = 0 THEN 0 ELSE SUM(d.margen_bruto) / SUM(d.venta_neta) END,
       pct_descuento   = AVG(d.pct_descuento),
       dias_envio_prom = ISNULL(MAX(e.dias_envio), 0)
FROM det d
CROSS JOIN lim l
JOIN Oro.dim_cliente c ON c.cliente_key = d.cliente_key
LEFT JOIN env e ON e.cliente_key = d.cliente_key
GROUP BY d.cliente_key, c.account_number, c.tipo_cliente, c.territorio, c.pais, l.corte;
GO

/* ---------------------------------------------------------------------------
   V3 · Igual que V2 + etiqueta de recompra en los 90 dias POSTERIORES al corte.
      La etiqueta nunca usa informacion del futuro respecto de las variables:
      features <= 2024-05-31, etiqueta en (2024-06-01, 2024-08-29].
      90 dias es la ventana de la campana trimestral de retencion (decision D3).
   --------------------------------------------------------------------------- */
IF OBJECT_ID(N'Oro.vw_clientes_etiqueta', N'V') IS NOT NULL DROP VIEW Oro.vw_clientes_etiqueta;
GO
CREATE VIEW Oro.vw_clientes_etiqueta AS
WITH lim AS (
    SELECT corte = CAST((SELECT valor FROM Control.parametro WHERE clave = 'corte_features') AS DATE),
           fin   = CAST((SELECT valor FROM Control.parametro WHERE clave = 'fin_objetivo')   AS DATE)
), recompra AS (
    SELECT DISTINCT v.cliente_key
    FROM Oro.fact_venta_pedido v
    JOIN Oro.dim_fecha f ON f.fecha_key = v.fecha_pedido_key
    CROSS JOIN lim l
    WHERE f.fecha > l.corte AND f.fecha <= l.fin
)
SELECT r.*,
       clase_real = CAST(CASE WHEN x.cliente_key IS NULL THEN 0 ELSE 1 END AS BIT)
FROM Oro.vw_clientes_rfm r
CROSS JOIN lim l
LEFT JOIN recompra x ON x.cliente_key = r.cliente_key;
GO

/* ---------------------------------------------------------------------------
   V4 · Metricas de producto de las ultimas 52 semanas (decision D4, k-means)
      Incluye semanas sin venta (ceros reales) para medir bien la intermitencia.
   --------------------------------------------------------------------------- */
IF OBJECT_ID(N'Oro.vw_productos_metricas', N'V') IS NOT NULL DROP VIEW Oro.vw_productos_metricas;
GO
CREATE VIEW Oro.vw_productos_metricas AS
WITH lim AS (
    SELECT fin = CAST((SELECT valor FROM Control.parametro WHERE clave = 'fecha_fin_serie') AS DATE)
), ultima AS (
    SELECT ult_semana = f.semana_inicio FROM Oro.dim_fecha f CROSS JOIN lim l WHERE f.fecha = l.fin
), semanas AS (
    SELECT DISTINCT f.semana_inicio
    FROM Oro.dim_fecha f CROSS JOIN ultima u
    WHERE f.semana_inicio > DATEADD(WEEK, -52, u.ult_semana) AND f.semana_inicio <= u.ult_semana AND f.fecha_key > 0
), vendidos AS (
    SELECT DISTINCT v.producto_key
    FROM Oro.fact_venta_detalle v
    JOIN Oro.dim_fecha f ON f.fecha_key = v.fecha_pedido_key
    CROSS JOIN ultima u
    WHERE f.semana_inicio > DATEADD(WEEK, -52, u.ult_semana) AND f.semana_inicio <= u.ult_semana AND v.producto_key > 0
), rejilla AS (
    SELECT v.producto_key, s.semana_inicio FROM vendidos v CROSS JOIN semanas s
), dem AS (
    SELECT v.producto_key, f.semana_inicio, u = SUM(CAST(v.cantidad AS INT)), m = SUM(v.venta_neta), g = SUM(v.margen_bruto)
    FROM Oro.fact_venta_detalle v
    JOIN Oro.dim_fecha f ON f.fecha_key = v.fecha_pedido_key
    CROSS JOIN ultima u
    WHERE f.semana_inicio > DATEADD(WEEK, -52, u.ult_semana) AND f.semana_inicio <= u.ult_semana
    GROUP BY v.producto_key, f.semana_inicio
), semanal AS (
    SELECT r.producto_key, r.semana_inicio, ISNULL(d.u, 0) AS u, ISNULL(d.m, 0) AS m, ISNULL(d.g, 0) AS g
    FROM rejilla r LEFT JOIN dem d ON d.producto_key = r.producto_key AND d.semana_inicio = r.semana_inicio
), stats AS (
    SELECT producto_key,
           unidades_12m    = SUM(u),
           venta_neta_12m  = SUM(m),
           margen_12m      = SUM(g),
           semanas_activas = SUM(CASE WHEN u > 0 THEN 1 ELSE 0 END),
           media_semanal   = AVG(CAST(u AS FLOAT)),
           sd_semanal      = ISNULL(STDEV(CAST(u AS FLOAT)), 0)
    FROM semanal GROUP BY producto_key
), stock AS (
    SELECT i.producto_key, stock_actual = SUM(CAST(i.unidades_stock AS INT)),
           punto_reorden = MAX(CAST(i.punto_reorden AS INT)), stock_seguridad = MAX(CAST(i.stock_seguridad AS INT))
    FROM Oro.fact_inventario_snapshot i GROUP BY i.producto_key
)
SELECT p.producto_key, p.product_id, p.product_number, p.product_name, p.categoria, p.subcategoria,
       p.precio_lista, p.costo_estandar, p.dias_fabricacion, p.estado_venta,
       s.unidades_12m, s.venta_neta_12m,
       margen_pct      = CASE WHEN s.venta_neta_12m = 0 THEN 0 ELSE s.margen_12m / s.venta_neta_12m END,
       s.semanas_activas,
       cv_demanda      = CASE WHEN s.media_semanal = 0 THEN 0 ELSE s.sd_semanal / s.media_semanal END,
       demanda_semanal = CAST(s.unidades_12m / 52.0 AS DECIMAL(19,4)),
       precio_promedio = CASE WHEN s.unidades_12m = 0 THEN 0 ELSE s.venta_neta_12m / s.unidades_12m END,
       stock_actual    = ISNULL(k.stock_actual, 0),
       punto_reorden   = ISNULL(k.punto_reorden, 0),
       stock_seguridad = ISNULL(k.stock_seguridad, 0),
       cobertura_semanas = CASE WHEN s.unidades_12m = 0 THEN NULL
                               ELSE CAST(ISNULL(k.stock_actual, 0) / (s.unidades_12m / 52.0) AS DECIMAL(9,2)) END
FROM stats s
JOIN Oro.dim_producto p ON p.producto_key = s.producto_key AND p.es_actual = 1
LEFT JOIN stock k ON k.producto_key = s.producto_key;
GO

/* ---------------------------------------------------------------------------
   V5 · Cumplimiento de meta por territorio y mes (decision D2)
   --------------------------------------------------------------------------- */
IF OBJECT_ID(N'Oro.vw_cumplimiento_meta', N'V') IS NOT NULL DROP VIEW Oro.vw_cumplimiento_meta;
GO
CREATE VIEW Oro.vw_cumplimiento_meta AS
WITH real_mensual AS (
    SELECT v.territorio_key, f.mes_inicio, venta_real = SUM(v.venta_neta), margen_real = SUM(v.margen_bruto)
    FROM Oro.fact_venta_detalle v
    JOIN Oro.dim_fecha f ON f.fecha_key = v.fecha_pedido_key
    GROUP BY v.territorio_key, f.mes_inicio
)
SELECT t.territorio_key, t.territory_name, t.pais, t.zona_comercial, t.gerencia_zona, t.canal_prioritario,
       f.fecha_key, f.anio, f.mes, f.anio_mes, m.meta_ingresos, m.presupuesto_marketing,
       venta_real   = ISNULL(r.venta_real, 0),
       margen_real  = ISNULL(r.margen_real, 0),
       cumplimiento = CASE WHEN m.meta_ingresos = 0 THEN NULL ELSE ISNULL(r.venta_real, 0) / m.meta_ingresos END,
       desvio_usd   = ISNULL(r.venta_real, 0) - m.meta_ingresos
FROM Oro.fact_meta_ventas m
JOIN Oro.dim_territorio t ON t.territorio_key = m.territorio_key
JOIN Oro.dim_fecha f      ON f.fecha_key = m.fecha_key
LEFT JOIN real_mensual r  ON r.territorio_key = m.territorio_key AND r.mes_inicio = f.mes_inicio;
GO

/* ---------------------------------------------------------------------------
   V6 · Ventas mensuales por categoria y canal (consultas y Power BI)
   --------------------------------------------------------------------------- */
IF OBJECT_ID(N'Oro.vw_ventas_categoria_mes', N'V') IS NOT NULL DROP VIEW Oro.vw_ventas_categoria_mes;
GO
CREATE VIEW Oro.vw_ventas_categoria_mes AS
SELECT f.anio, f.mes, f.anio_mes, f.mes_inicio, p.categoria, p.subcategoria, c.canal_corto,
       t.territory_name, t.zona_comercial,
       venta_neta = SUM(v.venta_neta), margen_bruto = SUM(v.margen_bruto),
       unidades = SUM(CAST(v.cantidad AS INT)), pedidos = COUNT(DISTINCT v.sales_order_id),
       importe_descuento = SUM(v.importe_descuento)
FROM Oro.fact_venta_detalle v
JOIN Oro.dim_fecha f      ON f.fecha_key = v.fecha_pedido_key
JOIN Oro.dim_producto p   ON p.producto_key = v.producto_key
JOIN Oro.dim_canal c      ON c.canal_key = v.canal_key
JOIN Oro.dim_territorio t ON t.territorio_key = v.territorio_key
GROUP BY f.anio, f.mes, f.anio_mes, f.mes_inicio, p.categoria, p.subcategoria, c.canal_corto,
         t.territory_name, t.zona_comercial;
GO

PRINT '03/05 OK: 6 vistas de Oro creadas (4 para mineria, 2 para informes y consultas).';
GO

/* ==================== 03_gold/06_indices_y_diccionario.sql ==================== */
/* ============================================================================
   INF432 · Proyecto final · Grupo 47
   03_gold/06_indices_y_diccionario.sql

   Diseno fisico (R4): indices por patron de acceso + diccionario de datos
   consultable. El diccionario se genera desde los metadatos del propio motor,
   asi que nunca puede quedar desactualizado respecto del esquema real.
   ============================================================================ */
USE INF432_PF_G47;
GO
SET NOCOUNT ON;
GO

/* ---------------------------------------------------------------------------
   Indices de la capa Oro
   · Los hechos se filtran casi siempre por fecha y se agregan por producto,
     cliente, canal o territorio: indice por cada FK de uso analitico.
   · fact_venta_detalle lleva ademas un indice COLUMNSTORE no agrupado: es la
     tabla de 121 317 filas sobre la que se hacen los SUM masivos de Power BI
     y de las consultas ROLLUP.
   · dim_producto necesita buscar por clave de negocio + vigencia (SCD2).
   --------------------------------------------------------------------------- */
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_fvd_fecha')
    CREATE NONCLUSTERED INDEX IX_fvd_fecha ON Oro.fact_venta_detalle(fecha_pedido_key) INCLUDE (venta_neta, cantidad, margen_bruto);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_fvd_producto')
    CREATE NONCLUSTERED INDEX IX_fvd_producto ON Oro.fact_venta_detalle(producto_key, fecha_pedido_key);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_fvd_cliente')
    CREATE NONCLUSTERED INDEX IX_fvd_cliente ON Oro.fact_venta_detalle(cliente_key, fecha_pedido_key);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_fvd_canal_fecha')
    CREATE NONCLUSTERED INDEX IX_fvd_canal_fecha ON Oro.fact_venta_detalle(canal_key, fecha_pedido_key) INCLUDE (venta_neta);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_fvd_territorio')
    CREATE NONCLUSTERED INDEX IX_fvd_territorio ON Oro.fact_venta_detalle(territorio_key, fecha_pedido_key);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'CS_fvd_analitico')
    CREATE NONCLUSTERED COLUMNSTORE INDEX CS_fvd_analitico ON Oro.fact_venta_detalle
        (fecha_pedido_key, producto_key, cliente_key, territorio_key, canal_key, oferta_key, vendedor_key,
         cantidad, precio_unitario, pct_descuento, importe_descuento, venta_neta, costo_total, margen_bruto);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_fvp_fecha')
    CREATE NONCLUSTERED INDEX IX_fvp_fecha ON Oro.fact_venta_pedido(fecha_pedido_key);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_fvp_cliente')
    CREATE NONCLUSTERED INDEX IX_fvp_cliente ON Oro.fact_venta_pedido(cliente_key, fecha_pedido_key);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_fvp_canal')
    CREATE NONCLUSTERED INDEX IX_fvp_canal ON Oro.fact_venta_pedido(canal_key, fecha_pedido_key);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_fecha_semana')
    CREATE NONCLUSTERED INDEX IX_fecha_semana ON Oro.dim_fecha(semana_inicio) INCLUDE (fecha_key, anio_iso, semana_iso);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_fecha_mes')
    CREATE NONCLUSTERED INDEX IX_fecha_mes ON Oro.dim_fecha(mes_inicio) INCLUDE (fecha_key, anio, mes, anio_mes);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_prod_negocio_vigencia')
    CREATE NONCLUSTERED INDEX IX_prod_negocio_vigencia ON Oro.dim_producto(product_id, vigente_desde, vigente_hasta) INCLUDE (producto_key, costo_estandar);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_prod_actual')
    CREATE NONCLUSTERED INDEX IX_prod_actual ON Oro.dim_producto(es_actual, product_id);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_prod_categoria')
    CREATE NONCLUSTERED INDEX IX_prod_categoria ON Oro.dim_producto(categoria, subcategoria);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_cli_territorio')
    CREATE NONCLUSTERED INDEX IX_cli_territorio ON Oro.dim_cliente(territorio, pais);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_fpron_corrida')
    CREATE NONCLUSTERED INDEX IX_fpron_corrida ON Oro.fact_pronostico(corrida_key, semana_inicio);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_fscore_corrida')
    CREATE NONCLUSTERED INDEX IX_fscore_corrida ON Oro.fact_score_cliente(corrida_key, conjunto);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_fseg_corrida')
    CREATE NONCLUSTERED INDEX IX_fseg_corrida ON Oro.fact_segmento_producto(corrida_key, cluster_id);
GO

/* ---------------------------------------------------------------------------
   Diccionario de datos de la capa Oro
   --------------------------------------------------------------------------- */
IF OBJECT_ID(N'Oro.diccionario_datos', N'U') IS NULL
CREATE TABLE Oro.diccionario_datos (
    diccionario_id INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_oro_dicc PRIMARY KEY,
    tabla       SYSNAME       NOT NULL,
    columna     SYSNAME       NOT NULL,
    tipo        NVARCHAR(60)  NOT NULL,
    permite_null BIT          NOT NULL,
    rol         VARCHAR(24)   NOT NULL,
    descripcion NVARCHAR(400) NOT NULL,
    origen      NVARCHAR(200) NOT NULL,
    CONSTRAINT UQ_oro_dicc UNIQUE (tabla, columna)
);
GO

IF OBJECT_ID(N'Oro.usp_generar_diccionario', N'P') IS NULL EXEC(N'CREATE PROCEDURE Oro.usp_generar_diccionario AS SELECT 1;');
GO
ALTER PROCEDURE Oro.usp_generar_diccionario
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @desc TABLE (tabla SYSNAME, columna SYSNAME, descripcion NVARCHAR(400), origen NVARCHAR(200));
    INSERT INTO @desc VALUES
     ('fact_venta_detalle','venta_neta',       N'Importe neto de la linea (cantidad x precio x (1 - descuento)). Medida aditiva.', N'Plata.sales_order_detail.line_total'),
     ('fact_venta_detalle','cantidad',         N'Unidades vendidas en la linea. Medida aditiva.',                                  N'Plata.sales_order_detail.order_qty'),
     ('fact_venta_detalle','precio_unitario',  N'Precio unitario facturado. Medida NO aditiva (usar promedio ponderado).',         N'Plata.sales_order_detail.unit_price'),
     ('fact_venta_detalle','pct_descuento',    N'Descuento aplicado a la linea, entre 0 y 1. No aditiva.',                         N'Plata.sales_order_detail.unit_price_discount'),
     ('fact_venta_detalle','importe_descuento',N'Importe descontado = cantidad x precio x descuento. Aditiva.',                    N'Derivada en Oro'),
     ('fact_venta_detalle','costo_total',      N'Costo estandar de la version del producto vigente a la fecha del pedido.',        N'Oro.dim_producto.costo_estandar (SCD2) x cantidad'),
     ('fact_venta_detalle','margen_bruto',     N'venta_neta - costo_total. Aditiva.',                                              N'Derivada en Oro'),
     ('fact_venta_detalle','sales_order_id',   N'Dimension degenerada: numero de pedido, permite contar pedidos distintos.',       N'Plata.sales_order_header.sales_order_id'),
     ('fact_venta_detalle','sales_order_detail_id', N'Dimension degenerada: numero de linea dentro del pedido.',                   N'Plata.sales_order_detail.sales_order_detail_id'),
     ('fact_venta_pedido','total_pedido',      N'Total del pedido con impuestos y flete. Aditiva a nivel de pedido.',              N'Plata.sales_order_header.total_due'),
     ('fact_venta_pedido','sub_total',         N'Suma de las lineas del pedido; concilia con fact_venta_detalle.venta_neta.',      N'Plata.sales_order_header.sub_total'),
     ('fact_venta_pedido','impuesto',          N'Impuesto del pedido. Solo existe a nivel de cabecera.',                           N'Plata.sales_order_header.tax_amt'),
     ('fact_venta_pedido','flete',             N'Flete del pedido. Solo existe a nivel de cabecera.',                              N'Plata.sales_order_header.freight'),
     ('fact_venta_pedido','dias_envio',        N'Dias entre pedido y envio (lead time). No aditiva: promediar.',                   N'DATEDIFF(DAY, order_date, ship_date)'),
     ('fact_venta_pedido','num_lineas',        N'Cantidad de lineas del pedido.',                                                  N'COUNT de Plata.sales_order_detail'),
     ('fact_venta_pedido','tasa_cambio',       N'Tasa media del dia hacia la moneda del pedido; NULL si la venta es en USD.',      N'Plata.currency_rate.average_rate'),
     ('fact_meta_ventas','meta_ingresos',      N'Meta de ingresos del territorio para el mes (fuente 2, Excel comercial).',        N'Plata.plan_metas.meta_ingresos'),
     ('fact_meta_ventas','presupuesto_marketing', N'Presupuesto de marketing asignado al territorio y mes.',                       N'Plata.plan_metas.presupuesto_marketing'),
     ('fact_cuota_vendedor','cuota_trimestral',N'Cuota de venta del vendedor para el trimestre.',                                  N'Plata.sales_person_quota.sales_quota'),
     ('fact_inventario_snapshot','unidades_stock', N'Existencias al corte. Medida SEMIADITIVA: no sumar entre fechas.',           N'Plata.product_inventory.quantity'),
     ('fact_inventario_snapshot','punto_reorden',  N'Punto de reorden del producto segun la fuente.',                             N'Plata.product.reorder_point'),
     ('fact_inventario_snapshot','stock_seguridad',N'Stock de seguridad del producto segun la fuente.',                           N'Plata.product.safety_stock_level'),
     ('fact_pronostico','yhat',                N'Valor pronosticado o ajustado de la semana, en USD.',                             N'Python: Prophet / ARIMA / referencia estacional'),
     ('fact_pronostico','yhat_lo95',           N'Limite inferior del intervalo del 95 %.',                                         N'Python'),
     ('fact_pronostico','yhat_hi95',           N'Limite superior del intervalo del 95 %.',                                         N'Python'),
     ('fact_pronostico','y_real',              N'Valor observado de la semana (NULL en el futuro).',                               N'Oro.vw_serie_semanal_online.venta_neta'),
     ('fact_pronostico','tipo',                N'AJUSTE (entrenamiento), PRUEBA (holdout) o FUTURO (horizonte).',                  N'Python'),
     ('fact_segmento_producto','cluster_id',   N'Identificador del cluster k-means (0..k-1).',                                     N'Python: k-means'),
     ('fact_segmento_producto','etiqueta_segmento', N'Nombre de negocio del cluster, asignado por su perfil.',                     N'Python'),
     ('fact_segmento_producto','cv_demanda',   N'Coeficiente de variacion de la demanda semanal (sd / media).',                    N'Oro.vw_productos_metricas'),
     ('fact_segmento_producto','cobertura_semanas', N'Semanas de cobertura = stock actual / demanda semanal.',                     N'Oro.vw_productos_metricas'),
     ('fact_segmento_producto','punto_reorden_sugerido', N'Punto de reorden propuesto = demanda semanal x (lead time + 1) + stock de seguridad.', N'Python'),
     ('fact_score_cliente','prob_recompra',    N'Probabilidad estimada de recompra en los 90 dias posteriores al corte.',         N'Python: arbol de decision'),
     ('fact_score_cliente','clase_predicha',   N'Clase predicha con umbral 0,5.',                                                  N'Python'),
     ('fact_score_cliente','clase_real',       N'Etiqueta observada: 1 si el cliente compro en los 90 dias posteriores al corte.',                   N'Oro.vw_clientes_etiqueta'),
     ('fact_score_cliente','conjunto',         N'TRAIN o TEST: particion estratificada 70/30 con semilla 47.',                     N'Python'),
     ('dim_producto','vigente_desde',          N'Inicio de vigencia de la version (SCD2).',                                        N'Oro: control de versiones'),
     ('dim_producto','vigente_hasta',          N'Fin de vigencia de la version; 9999-12-31 si es la actual.',                       N'Oro: control de versiones'),
     ('dim_producto','es_actual',              N'1 si es la version vigente hoy.',                                                 N'Oro: control de versiones'),
     ('dim_producto','hash_atributos',         N'SHA-256 de los atributos rastreados: detecta el cambio que abre version.',        N'Oro: HASHBYTES'),
     ('dim_territorio','zona_comercial',       N'Zona del plan comercial (A nucleo, B crecimiento, C emergente).',                 N'Plata.plan_metas.zona_comercial (fuente 2)'),
     ('dim_territorio','grupo_geografico',     N'Agrupacion geografica de la base operacional.',                                   N'Plata.sales_territory.territory_group (fuente 1)'),
     ('dim_fecha','semana_inicio',             N'Lunes de la semana: grano de la serie de pronostico.',                            N'Generada en Oro'),
     ('dim_fecha','es_feriado',                N'1 si es feriado federal de EE. UU. (fuente 3).',                                  N'Plata.feriado'),
     ('dim_corrida_modelo','codigo_corrida',   N'Identificador reproducible de la corrida del modelo.',                            N'Python'),
     ('dim_corrida_modelo','metricas',         N'Metricas de evaluacion en JSON (RMSE, MAPE, AUC, silueta...).',                   N'Python');

    MERGE Oro.diccionario_datos AS d
    USING (
        SELECT tabla = t.name, columna = c.name,
               tipo = ty.name + CASE WHEN ty.name IN ('nvarchar','varchar','char')
                                          THEN '(' + (CASE WHEN c.max_length = -1 THEN 'max'
                                                           ELSE CAST(c.max_length / CASE WHEN ty.name = 'nvarchar' THEN 2 ELSE 1 END AS VARCHAR(10))
                                                      END) + ')'
                                     WHEN ty.name IN ('decimal','numeric') THEN '(' + CAST(c.precision AS VARCHAR(5)) + ',' + CAST(c.scale AS VARCHAR(5)) + ')'
                                     ELSE '' END,
               permite_null = c.is_nullable,
               rol = CASE WHEN c.is_identity = 1 AND c.name LIKE '%_key' THEN 'Clave sustituta (PK)'
                          WHEN c.name LIKE '%_key' AND c.is_identity = 0 THEN 'Clave foranea'
                          WHEN c.name LIKE '%_key' THEN 'Clave'
                          WHEN t.name LIKE 'fact%' THEN 'Medida o degenerada'
                          ELSE 'Atributo' END,
               descripcion = ISNULL(x.descripcion,
                    CASE WHEN c.name LIKE '%_key' AND c.is_identity = 1 THEN N'Clave sustituta generada por el DW; -1 = miembro desconocido.'
                         WHEN c.name LIKE '%_key' THEN N'Clave foranea a la dimension correspondiente; -1 = desconocido.'
                         WHEN c.name = 'product_id' THEN N'Clave de negocio del producto en el sistema origen.'
                         WHEN c.name = 'customer_id' THEN N'Clave de negocio del cliente en el sistema origen.'
                         WHEN c.name = 'territory_id' THEN N'Clave de negocio del territorio en el sistema origen.'
                         ELSE N'Columna ' + c.name + N' de ' + t.name + N'.' END),
               origen = ISNULL(x.origen, CASE WHEN t.name LIKE 'dim%' THEN N'Capa Plata (ver mapeo en la bitacora ETL)'
                                              ELSE N'Capa Plata / derivada en Oro' END)
        FROM sys.tables t
        JOIN sys.schemas s ON s.schema_id = t.schema_id AND s.name = 'Oro'
        JOIN sys.columns c ON c.object_id = t.object_id
        JOIN sys.types  ty ON ty.user_type_id = c.user_type_id
        LEFT JOIN @desc x ON x.tabla = t.name AND x.columna = c.name
        WHERE t.name <> 'diccionario_datos'
    ) AS o
    ON d.tabla = o.tabla AND d.columna = o.columna
    WHEN MATCHED THEN UPDATE SET tipo = o.tipo, permite_null = o.permite_null, rol = o.rol,
                                 descripcion = o.descripcion, origen = o.origen
    WHEN NOT MATCHED THEN INSERT (tabla, columna, tipo, permite_null, rol, descripcion, origen)
         VALUES (o.tabla, o.columna, o.tipo, o.permite_null, o.rol, o.descripcion, o.origen);

    DELETE FROM Oro.diccionario_datos
    WHERE NOT EXISTS (SELECT 1 FROM sys.columns c JOIN sys.tables t ON t.object_id = c.object_id
                      JOIN sys.schemas s ON s.schema_id = t.schema_id AND s.name = 'Oro'
                      WHERE t.name = Oro.diccionario_datos.tabla AND c.name = Oro.diccionario_datos.columna);

    PRINT '03/06 OK: diccionario de datos regenerado desde sys.columns.';
END
GO
EXEC Oro.usp_generar_diccionario;
GO

PRINT '03/06 OK: indices de la capa Oro creados y diccionario de datos generado.';
GO

/* ==================== 03_gold/07_sp_resultados_mineria.sql ==================== */
/* ============================================================================
   INF432 · Proyecto final · Grupo 47
   03_gold/07_sp_resultados_mineria.sql

   R6: "Los resultados se guardan de vuelta en la capa Oro".
   Estos procedimientos son la unica puerta de escritura de los notebooks:
     1) Oro.usp_registrar_corrida  -> crea (o reutiliza) la fila de dimension
        dim_corrida_modelo con parametros y metricas en JSON.
     2) Oro.usp_limpiar_resultados -> borra los resultados anteriores de ESA
        corrida en los tres hechos de mineria.
     3) El notebook inserta las filas con executemany.
   Repetir 1-2-3 con el mismo codigo_corrida no duplica nada: la corrida se
   reemplaza completa. Esa es la idempotencia del lado Python.
   ============================================================================ */
USE INF432_PF_G47;
GO
SET NOCOUNT ON;
GO

IF OBJECT_ID(N'Oro.usp_registrar_corrida', N'P') IS NULL EXEC(N'CREATE PROCEDURE Oro.usp_registrar_corrida AS SELECT 1;');
GO
ALTER PROCEDURE Oro.usp_registrar_corrida
    @codigo_corrida NVARCHAR(60),
    @algoritmo      NVARCHAR(40),
    @version        NVARCHAR(20),
    @decision       VARCHAR(4),
    @serie          NVARCHAR(80)   = NULL,
    @semilla        INT            = 47,
    @horizonte      INT            = NULL,
    @parametros     NVARCHAR(1000) = N'{}',
    @metricas       NVARCHAR(1000) = N'{}',
    @notas          NVARCHAR(500)  = NULL,
    @corrida_key    INT            OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SELECT @corrida_key = corrida_key FROM Oro.dim_corrida_modelo WHERE codigo_corrida = @codigo_corrida;
    IF @corrida_key IS NULL
    BEGIN
        INSERT INTO Oro.dim_corrida_modelo (codigo_corrida, algoritmo, version, decision, serie, fecha_entrenamiento,
                                            semilla, horizonte, parametros, metricas, notas)
        VALUES (@codigo_corrida, @algoritmo, @version, @decision, @serie, SYSDATETIME(),
                @semilla, @horizonte, @parametros, @metricas, @notas);
        SET @corrida_key = CAST(SCOPE_IDENTITY() AS INT);
    END
    ELSE
        UPDATE Oro.dim_corrida_modelo
        SET algoritmo = @algoritmo, version = @version, decision = @decision, serie = @serie,
            fecha_entrenamiento = SYSDATETIME(), semilla = @semilla, horizonte = @horizonte,
            parametros = @parametros, metricas = @metricas, notas = @notas
        WHERE corrida_key = @corrida_key;
END
GO

IF OBJECT_ID(N'Oro.usp_limpiar_resultados', N'P') IS NULL EXEC(N'CREATE PROCEDURE Oro.usp_limpiar_resultados AS SELECT 1;');
GO
ALTER PROCEDURE Oro.usp_limpiar_resultados
    @codigo_corrida NVARCHAR(60)
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @k INT = (SELECT corrida_key FROM Oro.dim_corrida_modelo WHERE codigo_corrida = @codigo_corrida);
    IF @k IS NULL RETURN;
    DELETE FROM Oro.fact_pronostico        WHERE corrida_key = @k;
    DELETE FROM Oro.fact_segmento_producto WHERE corrida_key = @k;
    DELETE FROM Oro.fact_score_cliente     WHERE corrida_key = @k;
END
GO

/* ---------------------------------------------------------------------------
   Vista de resumen para Power BI y para la defensa: que modelos hay guardados
   --------------------------------------------------------------------------- */
IF OBJECT_ID(N'Oro.vw_resumen_corridas', N'V') IS NOT NULL DROP VIEW Oro.vw_resumen_corridas;
GO
CREATE VIEW Oro.vw_resumen_corridas AS
SELECT c.corrida_key, c.codigo_corrida, c.algoritmo, c.version, c.decision, c.serie,
       c.fecha_entrenamiento, c.semilla, c.horizonte, c.parametros, c.metricas,
       filas_pronostico = (SELECT COUNT_BIG(*) FROM Oro.fact_pronostico        p WHERE p.corrida_key = c.corrida_key),
       filas_segmentos  = (SELECT COUNT_BIG(*) FROM Oro.fact_segmento_producto s WHERE s.corrida_key = c.corrida_key),
       filas_scores     = (SELECT COUNT_BIG(*) FROM Oro.fact_score_cliente     f WHERE f.corrida_key = c.corrida_key)
FROM Oro.dim_corrida_modelo c
WHERE c.corrida_key > 0;
GO

PRINT '03/07 OK: procedimientos de escritura de resultados de mineria y vista de resumen creados.';
GO

EXEC Oro.usp_cargar_dimensiones;
EXEC Oro.usp_cargar_hechos;
EXEC Oro.usp_generar_diccionario;
GO
PRINT '====================================================================';
PRINT ' CIFRAS DE CONTROL DE LA CARGA  (la tabla sale en la pestana Resultados)';
PRINT '====================================================================';
GO
SELECT f.carga_id, c.proceso, f.capa, f.tabla, f.filas_leidas, f.filas_rechazadas, f.filas_cargadas,
       f.suma_origen, f.suma_destino, f.diferencia
FROM Control.cifra_control f JOIN Control.carga c ON c.carga_id = f.carga_id
WHERE f.carga_id >= (SELECT MAX(carga_id) - 3 FROM Control.carga)
ORDER BY f.carga_id, f.capa, f.tabla;
GO
SELECT tabla_origen, regla, COUNT(*) AS filas_rechazadas, MIN(descripcion) AS descripcion
FROM Control.rechazo_plata
WHERE carga_id = (SELECT MAX(carga_id) FROM Control.carga WHERE proceso = 'PLATA' AND estado = 'OK')
GROUP BY tabla_origen, regla ORDER BY tabla_origen, regla;
GO
PRINT '====================================================================';
PRINT ' DW reconstruido. Siguiente paso: ejecutar los notebooks de mineria/';
PRINT ' y despues refrescar el informe de Power BI.';
PRINT ' Fin: ' + CONVERT(VARCHAR(30), SYSDATETIME(), 120);
PRINT '====================================================================';
GO
