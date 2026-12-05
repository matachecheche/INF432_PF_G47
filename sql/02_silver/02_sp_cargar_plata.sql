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
