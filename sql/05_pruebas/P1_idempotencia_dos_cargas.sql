/* ============================================================================
   P1 · PRUEBA DE IDEMPOTENCIA (R4, R9 y lista de verificacion del enunciado)
   Ejecuta la carga completa Bronce -> Plata -> Oro UNA VEZ MAS sobre el DW ya
   cargado y compara, tabla por tabla, el numero de filas antes y despues.
   Resultado esperado: 0 diferencias y 0 versiones nuevas en dim_producto.
   Ademas deja en Control.cifra_control las cifras de DOS cargas seguidas,
   que es exactamente lo que pide la bitacora ETL.

   Nota tecnica: el conteo se hace con un cursor y sp_executesql con parametro
   de salida (no con INSERT ... EXEC de una UNION dinamica) para que el script
   sea portable y no dependa del numero de tablas.
   ============================================================================ */
USE INF432_PF_G47;
GO
SET NOCOUNT ON;
GO
DECLARE @esquema SYSNAME, @tabla SYSNAME, @n BIGINT, @sql NVARCHAR(500);

CREATE TABLE #antes (tabla NVARCHAR(200), n BIGINT);
CREATE TABLE #despues (tabla NVARCHAR(200), n BIGINT);

/* ---------- fotografia ANTES de la segunda carga ---------- */
DECLARE c1 CURSOR LOCAL FAST_FORWARD FOR
    SELECT s.name, t.name
    FROM sys.tables t JOIN sys.schemas s ON s.schema_id = t.schema_id
    WHERE s.name IN ('Bronce','Plata','Oro') AND t.name <> 'diccionario_datos'
    ORDER BY s.name, t.name;
OPEN c1;
FETCH NEXT FROM c1 INTO @esquema, @tabla;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @sql = N'SELECT @n = COUNT_BIG(*) FROM ' + QUOTENAME(@esquema) + N'.' + QUOTENAME(@tabla);
    EXEC sp_executesql @sql, N'@n BIGINT OUTPUT', @n OUTPUT;
    INSERT INTO #antes (tabla, n) VALUES (@esquema + N'.' + @tabla, @n);
    FETCH NEXT FROM c1 INTO @esquema, @tabla;
END
CLOSE c1; DEALLOCATE c1;

DECLARE @versiones_antes INT = (SELECT COUNT(*) FROM Oro.dim_producto);
DECLARE @scores_antes  INT = (SELECT COUNT(*) FROM Oro.fact_score_cliente);

PRINT '--- Re-ejecutando la carga completa (segunda corrida) ---';
EXEC Bronce.usp_cargar_bronce;
EXEC Plata.usp_cargar_plata;
EXEC Oro.usp_cargar_dimensiones;
EXEC Oro.usp_cargar_hechos;

/* ---------- fotografia DESPUES de la segunda carga ---------- */
DECLARE c2 CURSOR LOCAL FAST_FORWARD FOR
    SELECT s.name, t.name
    FROM sys.tables t JOIN sys.schemas s ON s.schema_id = t.schema_id
    WHERE s.name IN ('Bronce','Plata','Oro') AND t.name <> 'diccionario_datos'
    ORDER BY s.name, t.name;
OPEN c2;
FETCH NEXT FROM c2 INTO @esquema, @tabla;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @sql = N'SELECT @n = COUNT_BIG(*) FROM ' + QUOTENAME(@esquema) + N'.' + QUOTENAME(@tabla);
    EXEC sp_executesql @sql, N'@n BIGINT OUTPUT', @n OUTPUT;
    INSERT INTO #despues (tabla, n) VALUES (@esquema + N'.' + @tabla, @n);
    FETCH NEXT FROM c2 INTO @esquema, @tabla;
END
CLOSE c2; DEALLOCATE c2;

SELECT tabla = ISNULL(a.tabla, d.tabla), filas_antes = a.n, filas_despues = d.n,
       diferencia = ISNULL(d.n, 0) - ISNULL(a.n, 0)
FROM #antes a FULL JOIN #despues d ON d.tabla = a.tabla
ORDER BY tabla;

DECLARE @dif INT = (SELECT COUNT(*) FROM #antes a FULL JOIN #despues d ON d.tabla = a.tabla
                    WHERE ISNULL(a.n, -1) <> ISNULL(d.n, -1));
DECLARE @ver INT = (SELECT COUNT(*) FROM Oro.dim_producto) - @versiones_antes;
DECLARE @sc  INT = (SELECT COUNT(*) FROM Oro.fact_score_cliente) - @scores_antes;

PRINT '==================================================================';
PRINT 'Tablas con diferencia de filas : ' + CAST(@dif AS VARCHAR(10));
PRINT 'Versiones nuevas en dim_producto: ' + CAST(@ver AS VARCHAR(10));
PRINT 'Filas nuevas en fact_score_cliente: ' + CAST(@sc AS VARCHAR(10));
IF @dif = 0 AND @ver = 0 AND @sc = 0
    PRINT 'PRUEBA P1 = PASS: la carga es idempotente (mismas filas, sin versiones nuevas).';
ELSE
    PRINT 'PRUEBA P1 = FAIL: revisar el procedimiento de la capa correspondiente.';
PRINT '==================================================================';

DROP TABLE #antes; DROP TABLE #despues;
GO

/* Cifras de control de las dos cargas completas seguidas, por capa.
   Esta es la tabla que se copia a la bitacora ETL del informe. */
SELECT c.carga_id, c.proceso, c.inicio, c.fin, c.estado,
       f.capa, f.tabla, f.filas_leidas, f.filas_rechazadas, f.filas_cargadas,
       f.suma_origen, f.suma_destino, f.diferencia
FROM Control.carga c JOIN Control.cifra_control f ON f.carga_id = c.carga_id
WHERE c.carga_id >= (SELECT MAX(carga_id) - 3 FROM Control.carga)
ORDER BY c.carga_id, f.capa, f.tabla;
GO
