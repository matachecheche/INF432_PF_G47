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
