/* ============================================================================
   C4 · Decision D3 (a que clientes dirigir la campana de recompra)
   Tecnica OLAP: CTE de primera compra + funciones de ventana COUNT/AVG OVER
   PARTITION BY cohorte, y NTILE(10) para los deciles de valor del cliente.
   Pregunta: ¿que proporcion de clientes vuelve a comprar dentro de 365 dias,
   por cohorte de primera compra y por decil de valor?
   Lectura: la tasa de recompra por decil es el argumento para concentrar el
   incentivo en los deciles donde la probabilidad de retorno es mayor.
   ============================================================================ */
USE INF432_PF_G47;
GO
WITH pedidos AS (
    SELECT v.cliente_key, f.fecha, v.total_pedido, v.sales_order_id
    FROM Oro.fact_venta_pedido v
    JOIN Oro.dim_fecha f ON f.fecha_key = v.fecha_pedido_key
    WHERE v.cliente_key > 0
), primera AS (
    SELECT cliente_key,
           primera_fecha = MIN(fecha),
           total_pedidos = COUNT(*),
           monto         = SUM(total_pedido)
    FROM pedidos GROUP BY cliente_key
), recompra AS (
    SELECT p.cliente_key, p.primera_fecha, p.total_pedidos, p.monto,
           recompro_365 = MAX(CASE WHEN DATEDIFF(DAY, p.primera_fecha, x.fecha) BETWEEN 1 AND 365 THEN 1 ELSE 0 END)
    FROM primera p
    JOIN pedidos x ON x.cliente_key = p.cliente_key
    GROUP BY p.cliente_key, p.primera_fecha, p.total_pedidos, p.monto
), base AS (
    SELECT r.*, cohorte = CONVERT(CHAR(7), r.primera_fecha, 120),
           decil_valor = NTILE(10) OVER (ORDER BY r.monto DESC)
    FROM recompra r
    WHERE r.primera_fecha <= '2024-05-31'
)
SELECT
    decil_valor,
    clientes          = COUNT(*),
    recompradores     = SUM(recompro_365),
    tasa_recompra_pct = CAST(SUM(recompro_365) AS FLOAT) / COUNT(*),
    monto_promedio    = AVG(monto),
    pedidos_promedio  = AVG(CAST(total_pedidos AS FLOAT)),
    tasa_acumulada_pct      = CAST(SUM(SUM(recompro_365)) OVER (ORDER BY decil_valor ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS FLOAT)
                              / SUM(COUNT(*)) OVER (ORDER BY decil_valor ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW),
    clientes_acumulados     = SUM(COUNT(*)) OVER (ORDER BY decil_valor ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW)
FROM base
GROUP BY decil_valor
ORDER BY decil_valor;
GO
