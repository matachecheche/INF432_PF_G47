/* ============================================================================
   INF432 · Proyecto final · Grupo 47
   03_gold/07_sp_resultados_mineria.sql

   R6: "Los resultados se guardan de vuelta en la capa Oro".
   Estos procedimientos son la unica puerta de escritura de los notebooks:
     1) Oro.usp_registrar_corrida  -> crea (o reutiliza) la fila de dimension
        dim_corrida_modelo con parametros y metricas en JSON.
     2) Oro.usp_limpiar_resultados -> borra los resultados anteriores de ESA
        corrida en los tres hechos de mineria.
     3) El notebook inserta las filas con executemany.
   Repetir 1-2-3 con el mismo codigo_corrida no duplica nada: la corrida se
   reemplaza completa. Esa es la idempotencia del lado Python.
   ============================================================================ */
USE INF432_PF_G47;
GO
SET NOCOUNT ON;
GO

IF OBJECT_ID(N'Oro.usp_registrar_corrida', N'P') IS NULL EXEC(N'CREATE PROCEDURE Oro.usp_registrar_corrida AS SELECT 1;');
GO
ALTER PROCEDURE Oro.usp_registrar_corrida
    @codigo_corrida NVARCHAR(60),
    @algoritmo      NVARCHAR(40),
    @version        NVARCHAR(20),
    @decision       VARCHAR(4),
    @serie          NVARCHAR(80)   = NULL,
    @semilla        INT            = 47,
    @horizonte      INT            = NULL,
    @parametros     NVARCHAR(1000) = N'{}',
    @metricas       NVARCHAR(1000) = N'{}',
    @notas          NVARCHAR(500)  = NULL,
    @corrida_key    INT            OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SELECT @corrida_key = corrida_key FROM Oro.dim_corrida_modelo WHERE codigo_corrida = @codigo_corrida;
    IF @corrida_key IS NULL
    BEGIN
        INSERT INTO Oro.dim_corrida_modelo (codigo_corrida, algoritmo, version, decision, serie, fecha_entrenamiento,
                                            semilla, horizonte, parametros, metricas, notas)
        VALUES (@codigo_corrida, @algoritmo, @version, @decision, @serie, SYSDATETIME(),
                @semilla, @horizonte, @parametros, @metricas, @notas);
        SET @corrida_key = CAST(SCOPE_IDENTITY() AS INT);
    END
    ELSE
        UPDATE Oro.dim_corrida_modelo
        SET algoritmo = @algoritmo, version = @version, decision = @decision, serie = @serie,
            fecha_entrenamiento = SYSDATETIME(), semilla = @semilla, horizonte = @horizonte,
            parametros = @parametros, metricas = @metricas, notas = @notas
        WHERE corrida_key = @corrida_key;
END
GO

IF OBJECT_ID(N'Oro.usp_limpiar_resultados', N'P') IS NULL EXEC(N'CREATE PROCEDURE Oro.usp_limpiar_resultados AS SELECT 1;');
GO
ALTER PROCEDURE Oro.usp_limpiar_resultados
    @codigo_corrida NVARCHAR(60)
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @k INT = (SELECT corrida_key FROM Oro.dim_corrida_modelo WHERE codigo_corrida = @codigo_corrida);
    IF @k IS NULL RETURN;
    DELETE FROM Oro.fact_pronostico        WHERE corrida_key = @k;
    DELETE FROM Oro.fact_segmento_producto WHERE corrida_key = @k;
    DELETE FROM Oro.fact_score_cliente     WHERE corrida_key = @k;
END
GO

/* ---------------------------------------------------------------------------
   Vista de resumen para Power BI y para la defensa: que modelos hay guardados
   --------------------------------------------------------------------------- */
IF OBJECT_ID(N'Oro.vw_resumen_corridas', N'V') IS NOT NULL DROP VIEW Oro.vw_resumen_corridas;
GO
CREATE VIEW Oro.vw_resumen_corridas AS
SELECT c.corrida_key, c.codigo_corrida, c.algoritmo, c.version, c.decision, c.serie,
       c.fecha_entrenamiento, c.semilla, c.horizonte, c.parametros, c.metricas,
       filas_pronostico = (SELECT COUNT_BIG(*) FROM Oro.fact_pronostico        p WHERE p.corrida_key = c.corrida_key),
       filas_segmentos  = (SELECT COUNT_BIG(*) FROM Oro.fact_segmento_producto s WHERE s.corrida_key = c.corrida_key),
       filas_scores     = (SELECT COUNT_BIG(*) FROM Oro.fact_score_cliente     f WHERE f.corrida_key = c.corrida_key)
FROM Oro.dim_corrida_modelo c
WHERE c.corrida_key > 0;
GO

PRINT '03/07 OK: procedimientos de escritura de resultados de mineria y vista de resumen creados.';
GO
