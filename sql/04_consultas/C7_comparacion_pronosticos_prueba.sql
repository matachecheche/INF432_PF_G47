/* ============================================================================
   C7 · Decision D1 (elegir el modelo de pronostico y traducirlo a compra)
   Tecnica OLAP: funciones de ventana para el error acumulado y AVG OVER por
   modelo, sobre los resultados que Python guardo en Oro.fact_pronostico.
   Pregunta: ¿que modelo se equivoca menos en las 12 semanas de prueba y cuanto
   se espera vender en las 8 semanas siguientes con su intervalo del 95 %?
   Lectura: esta consulta es la que se muestra en la defensa para probar que el
   pronostico vive en el DW y no en un CSV.
   ============================================================================ */
USE INF432_PF_G47;
GO
/* (a) Error semana a semana en el periodo de prueba, con acumulado por modelo */
SELECT p.modelo, p.semana_inicio, p.y_real, p.yhat, p.yhat_lo95, p.yhat_hi95,
       error            = p.yhat - p.y_real,
       error_abs        = ABS(p.yhat - p.y_real),
       error_pct        = CASE WHEN p.y_real = 0 THEN NULL ELSE ABS(p.yhat - p.y_real) / p.y_real END,
       dentro_intervalo = CASE WHEN p.y_real BETWEEN p.yhat_lo95 AND p.yhat_hi95 THEN 1 ELSE 0 END,
       error_abs_acum   = SUM(ABS(p.yhat - p.y_real)) OVER (PARTITION BY p.modelo ORDER BY p.semana_inicio
                                                           ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW),
       mape_movil_4     = AVG(CASE WHEN p.y_real = 0 THEN NULL ELSE ABS(p.yhat - p.y_real) / p.y_real END)
                              OVER (PARTITION BY p.modelo ORDER BY p.semana_inicio ROWS BETWEEN 3 PRECEDING AND CURRENT ROW)
FROM Oro.fact_pronostico p
WHERE p.tipo = 'PRUEBA'
ORDER BY p.modelo, p.semana_inicio;
GO
/* (b) Resumen por modelo (una fila por modelo) */
SELECT modelo,
       semanas  = COUNT(*),
       rmse     = SQRT(AVG(POWER(yhat - y_real, 2))),
       mape_pct = AVG(CASE WHEN y_real = 0 THEN NULL ELSE ABS(yhat - y_real) / y_real END) * 100
FROM Oro.fact_pronostico
WHERE tipo = 'PRUEBA'
GROUP BY modelo
ORDER BY rmse;
GO
/* (c) Horizonte de 8 semanas con intervalo del 95 %, y su lectura en unidades */
SELECT p.modelo, p.semana_inicio, p.yhat, p.yhat_lo95, p.yhat_hi95,
       pct_del_horizonte = p.yhat / SUM(p.yhat) OVER (PARTITION BY p.modelo),
       acumulado         = SUM(p.yhat) OVER (PARTITION BY p.modelo ORDER BY p.semana_inicio
                                             ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW)
FROM Oro.fact_pronostico p
WHERE p.tipo = 'FUTURO'
ORDER BY p.modelo, p.semana_inicio;
GO
