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
