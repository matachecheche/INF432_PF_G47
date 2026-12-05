/* ============================================================================
   C1 · Decision D2 (asignar metas y presupuesto por territorio y categoria)
   Tecnica OLAP: GROUP BY ROLLUP (subtotales jerarquicos) + funcion de ventana
   SUM() OVER () para la participacion sobre el total.
   Pregunta: ¿que zonas, territorios y categorias aportan la venta y el margen,
   y cuanto pesan sobre el total del periodo del plan?
   Lectura: el nivel de agregacion se identifica con GROUPING(); las filas de
   subtotal son las que el gerente usa para reasignar presupuesto.
   ============================================================================ */
USE INF432_PF_G47;
GO
SELECT
    zona_comercial   = CASE WHEN GROUPING(t.zona_comercial)  = 1 THEN N'>> TOTAL GENERAL' ELSE t.zona_comercial END,
    territory_name   = CASE WHEN GROUPING(t.territory_name)  = 1 THEN N'>> Subtotal zona'  ELSE t.territory_name END,
    categoria        = CASE WHEN GROUPING(p.categoria)       = 1 THEN N'>> Subtotal territorio' ELSE p.categoria END,
    nivel            = GROUPING(t.zona_comercial) * 4 + GROUPING(t.territory_name) * 2 + GROUPING(p.categoria),
    venta_neta       = SUM(v.venta_neta),
    margen_bruto     = SUM(v.margen_bruto),
    margen_pct       = CASE WHEN SUM(v.venta_neta) = 0 THEN 0 ELSE SUM(v.margen_bruto) / SUM(v.venta_neta) END,
    pct_sobre_total  = SUM(v.venta_neta) / SUM(SUM(v.venta_neta)) OVER ()
FROM Oro.fact_venta_detalle v
JOIN Oro.dim_territorio t ON t.territorio_key = v.territorio_key
JOIN Oro.dim_producto   p ON p.producto_key   = v.producto_key
JOIN Oro.dim_fecha      f ON f.fecha_key      = v.fecha_pedido_key
WHERE f.fecha BETWEEN '2024-06-01' AND '2025-05-31'
GROUP BY ROLLUP (t.zona_comercial, t.territory_name, p.categoria)
ORDER BY GROUPING(t.zona_comercial), zona_comercial, GROUPING(t.territory_name), venta_neta DESC,
         GROUPING(p.categoria), p.categoria;
GO
