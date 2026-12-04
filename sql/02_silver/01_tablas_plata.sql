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
