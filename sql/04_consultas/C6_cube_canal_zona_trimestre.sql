/* ============================================================================
   C6 · Decision D2 (presupuesto por canal y zona)
   Tecnica OLAP: GROUP BY CUBE con GROUPING_ID para etiquetar el nivel de cada
   fila, y razon de margen con funcion de ventana sobre el subtotal del canal.
   Pregunta: ¿como se reparte la venta y el margen entre canal Online y
   Revendedor en cada zona y trimestre, incluyendo todos los subtotales?
   Lectura: el CUBE entrega en una sola consulta el total, los totales por
   canal, por zona, por trimestre y todas sus combinaciones.
   ============================================================================ */
USE INF432_PF_G47;
GO
SELECT
    canal            = CASE WHEN GROUPING(c.canal_corto)     = 1 THEN N'TODOS' ELSE c.canal_corto END,
    zona_comercial   = CASE WHEN GROUPING(t.zona_comercial)  = 1 THEN N'TODAS' ELSE t.zona_comercial END,
    periodo          = CASE WHEN GROUPING(f.anio)            = 1 THEN N'TODOS'
                            ELSE CONCAT(f.anio, N'-T', DATEPART(QUARTER, f.fecha)) END,
    grouping_id      = GROUPING_ID(c.canal_corto, t.zona_comercial, f.anio),
    venta_neta       = SUM(v.venta_neta),
    margen_bruto     = SUM(v.margen_bruto),
    unidades         = SUM(CAST(v.cantidad AS INT)),
    margen_pct       = CASE WHEN SUM(v.venta_neta) = 0 THEN 0 ELSE SUM(v.margen_bruto) / SUM(v.venta_neta) END
FROM Oro.fact_venta_detalle v
JOIN Oro.dim_canal      c ON c.canal_key = v.canal_key
JOIN Oro.dim_territorio t ON t.territorio_key = v.territorio_key
JOIN Oro.dim_fecha      f ON f.fecha_key = v.fecha_pedido_key
WHERE f.fecha BETWEEN '2024-06-01' AND '2025-05-31'
GROUP BY CUBE (c.canal_corto, t.zona_comercial, f.anio), DATEPART(QUARTER, f.fecha)
ORDER BY grouping_id, canal, zona_comercial, periodo;
GO
