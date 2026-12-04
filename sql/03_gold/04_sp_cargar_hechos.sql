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
