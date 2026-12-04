/* ============================================================================
   P4 · PRUEBA DE INTEGRIDAD Y DE REQUISITOS MINIMOS (R1..R9)
   Todo lo que el docente puede pedir comprobar en la defensa, en una sola
   pasada. Cada fila devuelve OK o REVISAR.
   ============================================================================ */
USE INF432_PF_G47;
GO
SET NOCOUNT ON;
GO
DECLARE @r TABLE (orden INT IDENTITY(1,1), prueba NVARCHAR(120), esperado NVARCHAR(60), obtenido NVARCHAR(60), estado VARCHAR(8));

INSERT INTO @r (prueba, esperado, obtenido, estado)
SELECT N'Filas en fact_venta_detalle (minimo 5000)', N'>= 5000',
       CAST(COUNT_BIG(*) AS NVARCHAR(30)), CASE WHEN COUNT_BIG(*) >= 5000 THEN 'OK' ELSE 'REVISAR' END
FROM Oro.fact_venta_detalle;

INSERT INTO @r (prueba, esperado, obtenido, estado)
SELECT N'Dimensiones en Oro (minimo 12)', N'>= 12', CAST(COUNT(*) AS NVARCHAR(30)),
       CASE WHEN COUNT(*) >= 12 THEN 'OK' ELSE 'REVISAR' END
FROM sys.tables t JOIN sys.schemas s ON s.schema_id = t.schema_id WHERE s.name = 'Oro' AND t.name LIKE 'dim[_]%';

INSERT INTO @r (prueba, esperado, obtenido, estado)
SELECT N'Tablas de hechos en Oro (minimo 5)', N'>= 5', CAST(COUNT(*) AS NVARCHAR(30)),
       CASE WHEN COUNT(*) >= 5 THEN 'OK' ELSE 'REVISAR' END
FROM sys.tables t JOIN sys.schemas s ON s.schema_id = t.schema_id WHERE s.name = 'Oro' AND t.name LIKE 'fact[_]%';

INSERT INTO @r (prueba, esperado, obtenido, estado)
SELECT N'Semanas de la serie de pronostico (minimo 36)', N'155', CAST(COUNT(*) AS NVARCHAR(30)),
       CASE WHEN COUNT(*) >= 36 THEN 'OK' ELSE 'REVISAR' END FROM Oro.vw_serie_semanal_online;

INSERT INTO @r (prueba, esperado, obtenido, estado)
SELECT N'Conciliacion LineTotal Plata -> Oro', N'diferencia = 0',
       CAST((SELECT SUM(venta_neta) FROM Oro.fact_venta_detalle) - (SELECT SUM(line_total) FROM Plata.sales_order_detail) AS NVARCHAR(30)),
       CASE WHEN ABS((SELECT SUM(venta_neta) FROM Oro.fact_venta_detalle) - (SELECT SUM(line_total) FROM Plata.sales_order_detail)) < 0.01
            THEN 'OK' ELSE 'REVISAR' END;

INSERT INTO @r (prueba, esperado, obtenido, estado)
SELECT N'Conciliacion TotalDue Plata -> Oro', N'diferencia = 0',
       CAST((SELECT SUM(total_pedido) FROM Oro.fact_venta_pedido) - (SELECT SUM(total_due) FROM Plata.sales_order_header) AS NVARCHAR(30)),
       CASE WHEN ABS((SELECT SUM(total_pedido) FROM Oro.fact_venta_pedido) - (SELECT SUM(total_due) FROM Plata.sales_order_header)) < 0.01
            THEN 'OK' ELSE 'REVISAR' END;

INSERT INTO @r (prueba, esperado, obtenido, estado)
SELECT N'Suma de lineas vs SubTotal de cabeceras (tolerancia 0.05)', N'|diferencia| < 0.05',
       CAST((SELECT SUM(venta_neta) FROM Oro.fact_venta_detalle) - (SELECT SUM(sub_total) FROM Oro.fact_venta_pedido) AS NVARCHAR(30)),
       CASE WHEN ABS((SELECT SUM(venta_neta) FROM Oro.fact_venta_detalle) - (SELECT SUM(sub_total) FROM Oro.fact_venta_pedido)) < 0.05
            THEN 'OK' ELSE 'REVISAR' END;

INSERT INTO @r (prueba, esperado, obtenido, estado)
SELECT N'Lineas con producto desconocido (-1)', N'0', CAST(COUNT(*) AS NVARCHAR(30)),
       CASE WHEN COUNT(*) = 0 THEN 'OK' ELSE 'REVISAR' END
FROM Oro.fact_venta_detalle WHERE producto_key = -1;

INSERT INTO @r (prueba, esperado, obtenido, estado)
SELECT N'Lineas con fecha de pedido desconocida (-1)', N'0', CAST(COUNT(*) AS NVARCHAR(30)),
       CASE WHEN COUNT(*) = 0 THEN 'OK' ELSE 'REVISAR' END
FROM Oro.fact_venta_detalle WHERE fecha_pedido_key = -1;

INSERT INTO @r (prueba, esperado, obtenido, estado)
SELECT N'Pedidos con cliente desconocido (-1)', N'0', CAST(COUNT(*) AS NVARCHAR(30)),
       CASE WHEN COUNT(*) = 0 THEN 'OK' ELSE 'REVISAR' END
FROM Oro.fact_venta_pedido WHERE cliente_key = -1;

INSERT INTO @r (prueba, esperado, obtenido, estado)
SELECT N'Productos con mas de una version vigente', N'0', CAST(COUNT(*) AS NVARCHAR(30)),
       CASE WHEN COUNT(*) = 0 THEN 'OK' ELSE 'REVISAR' END
FROM (SELECT product_id FROM Oro.dim_producto WHERE es_actual = 1 AND producto_key > 0
      GROUP BY product_id HAVING COUNT(*) > 1) x;

INSERT INTO @r (prueba, esperado, obtenido, estado)
SELECT N'Miembro desconocido presente en las 13 dimensiones', N'13', CAST(COUNT(*) AS NVARCHAR(30)),
       CASE WHEN COUNT(*) = 13 THEN 'OK' ELSE 'REVISAR' END
FROM (
  SELECT 1 AS x FROM Oro.dim_fecha WHERE fecha_key = -1 UNION ALL
  SELECT 1 FROM Oro.dim_producto WHERE producto_key = -1 UNION ALL
  SELECT 1 FROM Oro.dim_cliente WHERE cliente_key = -1 UNION ALL
  SELECT 1 FROM Oro.dim_territorio WHERE territorio_key = -1 UNION ALL
  SELECT 1 FROM Oro.dim_canal WHERE canal_key = -1 UNION ALL
  SELECT 1 FROM Oro.dim_vendedor WHERE vendedor_key = -1 UNION ALL
  SELECT 1 FROM Oro.dim_oferta WHERE oferta_key = -1 UNION ALL
  SELECT 1 FROM Oro.dim_envio WHERE envio_key = -1 UNION ALL
  SELECT 1 FROM Oro.dim_ubicacion WHERE ubicacion_key = -1 UNION ALL
  SELECT 1 FROM Oro.dim_moneda WHERE moneda_key = -1 UNION ALL
  SELECT 1 FROM Oro.dim_estado_pedido WHERE estado_key = -1 UNION ALL
  SELECT 1 FROM Oro.dim_motivo WHERE motivo_key = -1 UNION ALL
  SELECT 1 FROM Oro.dim_corrida_modelo WHERE corrida_key = -1) d;

INSERT INTO @r (prueba, esperado, obtenido, estado)
SELECT N'Rechazos registrados en la fuente 2 (plan comercial)', N'14', CAST(COUNT(*) AS NVARCHAR(30)),
       CASE WHEN COUNT(*) = 14 THEN 'OK' ELSE 'REVISAR' END
FROM Control.rechazo_plata WHERE tabla_origen = 'plan_metas'
  AND carga_id = (SELECT MAX(carga_id) FROM Control.carga WHERE proceso = 'PLATA' AND estado = 'OK');

INSERT INTO @r (prueba, esperado, obtenido, estado)
SELECT N'Metas cargadas en Oro (10 territorios x 12 meses)', N'120', CAST(COUNT(*) AS NVARCHAR(30)),
       CASE WHEN COUNT(*) = 120 THEN 'OK' ELSE 'REVISAR' END FROM Oro.fact_meta_ventas;

INSERT INTO @r (prueba, esperado, obtenido, estado)
SELECT N'Dias cubiertos por dim_fecha', N'2922', CAST(COUNT(*) AS NVARCHAR(30)),
       CASE WHEN COUNT(*) = 2922 THEN 'OK' ELSE 'REVISAR' END FROM Oro.dim_fecha WHERE fecha_key > 0;

INSERT INTO @r (prueba, esperado, obtenido, estado)
SELECT N'Feriados marcados en dim_fecha', N'60', CAST(COUNT(*) AS NVARCHAR(30)),
       CASE WHEN COUNT(*) = 60 THEN 'OK' ELSE 'REVISAR' END FROM Oro.dim_fecha WHERE es_feriado = 1;

INSERT INTO @r (prueba, esperado, obtenido, estado)
SELECT N'Modelos de pronostico guardados en Oro (Prophet, ARIMA, 2 referencias)', N'4 modelos',
       CAST(COUNT(DISTINCT modelo) AS NVARCHAR(30)),
       CASE WHEN COUNT(DISTINCT modelo) = 4 THEN 'OK' ELSE 'REVISAR' END
FROM Oro.fact_pronostico;

INSERT INTO @r (prueba, esperado, obtenido, estado)
SELECT N'Segmentos de producto guardados en Oro', N'> 0', CAST(COUNT(*) AS NVARCHAR(30)),
       CASE WHEN COUNT(*) > 0 THEN 'OK' ELSE 'REVISAR' END FROM Oro.fact_segmento_producto;

INSERT INTO @r (prueba, esperado, obtenido, estado)
SELECT N'Scores de cliente guardados en Oro', N'> 0', CAST(COUNT(*) AS NVARCHAR(30)),
       CASE WHEN COUNT(*) > 0 THEN 'OK' ELSE 'REVISAR' END FROM Oro.fact_score_cliente;

SELECT orden, prueba, esperado, obtenido, estado FROM @r ORDER BY orden;
SELECT resumen = CASE WHEN SUM(CASE WHEN estado = 'OK' THEN 0 ELSE 1 END) = 0
                      THEN N'PRUEBA P4 = PASS: todos los requisitos minimos verificados.'
                      ELSE N'PRUEBA P4 = REVISAR: ' + CAST(SUM(CASE WHEN estado = 'OK' THEN 0 ELSE 1 END) AS NVARCHAR(5)) + N' puntos a corregir.' END
FROM @r;
GO
