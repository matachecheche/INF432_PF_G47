/* ============================================================================
   C5 · Decision D4 (politica de inventario y reposicion por producto)
   Tecnica OLAP: SUM acumulado con marco de ventana (clasificacion ABC),
   CASE y union con el resultado de k-means guardado en Oro.
   Pregunta: ¿que productos tienen riesgo de quiebre (cobertura baja) y cuales
   tienen capital inmovilizado (cobertura alta), cruzado con su segmento?
   Lectura: la columna accion_sugerida es la orden de trabajo del almacen.
   ============================================================================ */
USE INF432_PF_G47;
GO
WITH m AS (
    SELECT * FROM Oro.vw_productos_metricas
), abc AS (
    SELECT m.*,
           venta_acumulada = SUM(venta_neta_12m) OVER (ORDER BY venta_neta_12m DESC ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW),
           venta_total     = SUM(venta_neta_12m) OVER (),
           posicion        = ROW_NUMBER() OVER (ORDER BY venta_neta_12m DESC)
    FROM m
)
SELECT TOP (40)
    a.product_number, a.product_name, a.categoria, a.unidades_12m, a.venta_neta_12m,
    clase_abc      = CASE WHEN a.venta_acumulada / a.venta_total <= 0.80 THEN 'A'
                          WHEN a.venta_acumulada / a.venta_total <= 0.95 THEN 'B' ELSE 'C' END,
    a.semanas_activas, a.cv_demanda, a.demanda_semanal, a.stock_actual, a.cobertura_semanas,
    s.etiqueta_segmento, s.punto_reorden_sugerido,
    accion_sugerida = CASE WHEN a.cobertura_semanas IS NULL THEN N'Sin demanda: revisar catalogo'
                           WHEN a.cobertura_semanas < 2  THEN N'URGENTE: reponer esta semana'
                           WHEN a.cobertura_semanas < 6  THEN N'Reponer en el proximo ciclo'
                           WHEN a.cobertura_semanas > 26 THEN N'Exceso de stock: promocionar o reducir compra'
                           ELSE N'Cobertura adecuada' END
FROM abc a
LEFT JOIN Oro.fact_segmento_producto s
       ON s.producto_key = a.producto_key
      AND s.corrida_key = (SELECT MAX(corrida_key) FROM Oro.dim_corrida_modelo
                           WHERE codigo_corrida = 'KMEANS_PROD_v1_G47')
ORDER BY a.venta_neta_12m DESC;
GO
