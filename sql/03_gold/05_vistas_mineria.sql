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
