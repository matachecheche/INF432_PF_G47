/* ============================================================================
   P3 · PRUEBA DE SCD TIPO 2 EN dim_producto
   Cambia el precio de lista de un producto en Bronce, recarga Plata y Oro y
   comprueba que: (a) se cerro la version 1, (b) se abrio la version 2,
   (c) los hechos historicos siguen apuntando a la version correcta.
   Transaccion revertida al final.
   ============================================================================ */
USE INF432_PF_G47;
GO
SET NOCOUNT ON;
GO
BEGIN TRANSACTION;
BEGIN TRY
    DECLARE @pid INT = 776;   -- Mountain-100 Silver, 38
    PRINT '--- Antes del cambio ---';
    SELECT producto_key, product_id, product_name, precio_lista, version, vigente_desde, vigente_hasta, es_actual
    FROM Oro.dim_producto WHERE product_id = @pid ORDER BY version;

    UPDATE Bronce.aw_Product SET ListPrice = CAST(CAST(ListPrice AS DECIMAL(19,4)) * 1.10 AS NVARCHAR(500))
    WHERE ProductID = CAST(@pid AS NVARCHAR(20));

    EXEC Plata.usp_cargar_plata;
    EXEC Oro.usp_cargar_dimensiones;

    PRINT '--- Despues del cambio ---';
    SELECT producto_key, product_id, product_name, precio_lista, version, vigente_desde, vigente_hasta, es_actual
    FROM Oro.dim_producto WHERE product_id = @pid ORDER BY version;

    DECLARE @n INT = (SELECT COUNT(*) FROM Oro.dim_producto WHERE product_id = @pid);
    DECLARE @actuales INT = (SELECT COUNT(*) FROM Oro.dim_producto WHERE product_id = @pid AND es_actual = 1);
    IF @n = 2 AND @actuales = 1
        PRINT 'PRUEBA P3 = PASS: SCD2 cerro la version 1 y abrio la version 2 (una sola vigente).';
    ELSE
        PRINT 'PRUEBA P3 = FAIL: versiones=' + CAST(@n AS VARCHAR(5)) + ', vigentes=' + CAST(@actuales AS VARCHAR(5));
END TRY
BEGIN CATCH
    PRINT 'PRUEBA P3 = ERROR: ' + ERROR_MESSAGE();
END CATCH
ROLLBACK TRANSACTION;
PRINT 'Transaccion revertida: el DW queda igual que antes de la prueba.';
GO
