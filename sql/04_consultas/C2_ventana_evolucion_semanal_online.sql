/* ============================================================================
   C2 · Decision D1 (cuanto comprar y con que capacidad de despacho)
   Tecnica OLAP: funciones de ventana LAG (1 y 52 periodos), AVG con marco
   movil de 4 semanas y SUM acumulado.
   Pregunta: ¿como evoluciona la venta semanal del canal Online, cual es la
   variacion intersemanal e interanual y hacia donde va la tendencia suave?
   Lectura: la media movil de 4 semanas es la que se compara con el pronostico;
   la variacion YoY (LAG 52) muestra el crecimiento real sin estacionalidad.
   ============================================================================ */
USE INF432_PF_G47;
GO
WITH s AS (
    SELECT semana_inicio, venta_neta, pedidos, unidades
    FROM Oro.vw_serie_semanal_online
)
SELECT
    semana_inicio,
    venta_neta,
    pedidos,
    venta_semana_anterior = LAG(venta_neta, 1)  OVER (ORDER BY semana_inicio),
    var_wow_pct           = CASE WHEN LAG(venta_neta, 1) OVER (ORDER BY semana_inicio) IS NULL
                                  OR LAG(venta_neta, 1) OVER (ORDER BY semana_inicio) = 0 THEN NULL
                                 ELSE venta_neta / LAG(venta_neta, 1) OVER (ORDER BY semana_inicio) - 1 END,
    venta_misma_semana_anio_anterior = LAG(venta_neta, 52) OVER (ORDER BY semana_inicio),
    var_yoy_pct           = CASE WHEN LAG(venta_neta, 52) OVER (ORDER BY semana_inicio) IS NULL
                                  OR LAG(venta_neta, 52) OVER (ORDER BY semana_inicio) = 0 THEN NULL
                                 ELSE venta_neta / LAG(venta_neta, 52) OVER (ORDER BY semana_inicio) - 1 END,
    media_movil_4         = AVG(venta_neta) OVER (ORDER BY semana_inicio ROWS BETWEEN 3 PRECEDING AND CURRENT ROW),
    acumulado_anio        = SUM(venta_neta) OVER (PARTITION BY YEAR(semana_inicio) ORDER BY semana_inicio
                                                  ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW),
    ranking_semanal       = RANK() OVER (ORDER BY venta_neta DESC)
FROM s
ORDER BY semana_inicio;
GO
