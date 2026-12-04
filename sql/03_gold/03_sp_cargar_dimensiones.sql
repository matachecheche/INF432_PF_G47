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
