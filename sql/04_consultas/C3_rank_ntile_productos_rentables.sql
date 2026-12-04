/* ============================================================================
   C3 · Decision D2 (que categorias y productos merecen presupuesto)
   Tecnica OLAP: RANK, DENSE_RANK, NTILE(4) y SUM acumulado con marco de ventana
   para la curva de Pareto (participacion acumulada).
   Pregunta: ¿cuales son los productos que mas margen dejan y que porcentaje del
   margen total concentran los primeros N productos?
   Lectura: si 20 productos concentran el 80 % del margen, el presupuesto y el
   stock deben protegerlos primero.
   ============================================================================ */
USE INF432_PF_G47;
GO
WITH agg AS (
    SELECT p.producto_key, p.product_number, p.product_name, p.categoria,
           venta_neta = SUM(v.venta_neta), margen_bruto = SUM(v.margen_bruto),
           unidades = SUM(CAST(v.cantidad AS INT))
    FROM Oro.fact_venta_detalle v
    JOIN Oro.dim_producto p ON p.producto_key = v.producto_key
    JOIN Oro.dim_fecha    f ON f.fecha_key = v.fecha_pedido_key
    WHERE f.fecha BETWEEN '2024-06-01' AND '2025-05-31'
    GROUP BY p.producto_key, p.product_number, p.product_name, p.categoria
)
SELECT TOP (30)
    product_number, product_name, categoria, unidades, venta_neta, margen_bruto,
    margen_pct        = CASE WHEN venta_neta = 0 THEN 0 ELSE margen_bruto / venta_neta END,
    ranking_margen    = RANK()       OVER (ORDER BY margen_bruto DESC),
    ranking_denso     = DENSE_RANK() OVER (ORDER BY categoria),
    cuartil_rentables = NTILE(4)     OVER (ORDER BY margen_bruto DESC),
    margen_acumulado  = SUM(margen_bruto) OVER (ORDER BY margen_bruto DESC ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW),
    pct_acumulado     = SUM(margen_bruto) OVER (ORDER BY margen_bruto DESC ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW)
                        / SUM(margen_bruto) OVER ()
FROM agg
ORDER BY margen_bruto DESC;
GO
