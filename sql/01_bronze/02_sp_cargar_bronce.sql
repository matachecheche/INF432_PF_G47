/* ============================================================================
   INF432 · Proyecto final · Grupo 47
   01_bronze/02_sp_cargar_bronce.sql

   R2: "Cada fuente se carga sin cambios en la capa Bronce mediante un
   procedimiento almacenado".

   Bronce.usp_cargar_bronce
     · Lee la ruta de Control.parametro ('ruta_datos'), relativa al SERVIDOR.
     · Abre una carga en Control.carga.
     · TRUNCATE + BULK INSERT de las 20 tablas (full refresh => idempotente:
       ejecutarlo N veces deja exactamente las mismas filas).
     · Registra filas leidas por archivo en Control.cifra_control y el detalle
       paso a paso en Control.bitacora_etl.
     · Todo ocurre en una transaccion: si un archivo falla, no queda nada a
       medias y la carga se marca ERROR.

   Requisitos del login: ADMINISTER BULK OPERATIONS (o sysadmin) y permiso de
   lectura de la carpeta para la cuenta de servicio de SQL Server.
   ============================================================================ */
USE INF432_PF_G47;
GO
SET NOCOUNT ON;
GO

IF OBJECT_ID(N'Bronce.usp_cargar_bronce', N'P') IS NULL EXEC(N'CREATE PROCEDURE Bronce.usp_cargar_bronce AS SELECT 1;');
GO
ALTER PROCEDURE Bronce.usp_cargar_bronce
    @ruta NVARCHAR(400) = NULL      -- si no se pasa, se toma de Control.parametro
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @carga_id INT, @paso INT = 0, @sql NVARCHAR(MAX), @filas BIGINT, @archivo NVARCHAR(200);

    IF @ruta IS NULL
        SELECT @ruta = valor FROM Control.parametro WHERE clave = 'ruta_datos';
    IF @ruta IS NULL OR LTRIM(RTRIM(@ruta)) = ''
    BEGIN
        RAISERROR('Falta la ruta de datos. Ejecute: EXEC Control.usp_set_parametro ''ruta_datos'', N''C:\...\data\raw\'';', 16, 1);
        RETURN;
    END
    IF RIGHT(@ruta, 1) <> '\' SET @ruta = @ruta + '\';

    EXEC Control.usp_iniciar_carga @proceso = 'BRONCE', @carga_id = @carga_id OUTPUT;
    EXEC Control.usp_bitacora @carga_id, 0, 'BRONCE', 'usp_cargar_bronce',
         @mensaje = N'Inicio de carga de Bronce (full refresh). Ruta de origen registrada.', @filas = NULL;

    /* Tabla temporal con el mapa archivo -> tabla -> separador -> primera fila */
    DECLARE @mapa TABLE (orden INT IDENTITY(1,1), tabla SYSNAME, archivo NVARCHAR(200),
                         separador NVARCHAR(10), primera_fila INT, subcarpeta NVARCHAR(100));
    INSERT INTO @mapa (tabla, archivo, separador, primera_fila, subcarpeta) VALUES
     ('aw_SalesOrderHeader',            'SalesOrderHeader.csv',            N'\t', 1, 'adventureworks_oltp'),
     ('aw_SalesOrderDetail',            'SalesOrderDetail.csv',            N'\t', 1, 'adventureworks_oltp'),
     ('aw_Customer',                    'Customer.csv',                    N'\t', 1, 'adventureworks_oltp'),
     ('aw_SalesTerritory',              'SalesTerritory.csv',              N'\t', 1, 'adventureworks_oltp'),
     ('aw_SalesPerson',                 'SalesPerson.csv',                 N'\t', 1, 'adventureworks_oltp'),
     ('aw_SalesPersonQuotaHistory',     'SalesPersonQuotaHistory.csv',     N'\t', 1, 'adventureworks_oltp'),
     ('aw_SpecialOffer',                'SpecialOffer.csv',                N'\t', 1, 'adventureworks_oltp'),
     ('aw_SalesReason',                 'SalesReason.csv',                 N'\t', 1, 'adventureworks_oltp'),
     ('aw_SalesOrderHeaderSalesReason', 'SalesOrderHeaderSalesReason.csv', N'\t', 1, 'adventureworks_oltp'),
     ('aw_Currency',                    'Currency.csv',                    N'\t', 1, 'adventureworks_oltp'),
     ('aw_CurrencyRate',                'CurrencyRate.csv',                N'\t', 1, 'adventureworks_oltp'),
     ('aw_Product',                     'Product.csv',                     N'\t', 1, 'adventureworks_oltp'),
     ('aw_ProductSubcategory',          'ProductSubcategory.csv',          N'\t', 1, 'adventureworks_oltp'),
     ('aw_ProductCategory',             'ProductCategory.csv',             N'\t', 1, 'adventureworks_oltp'),
     ('aw_ProductInventory',            'ProductInventory.csv',            N'\t', 1, 'adventureworks_oltp'),
     ('aw_Location',                    'Location.csv',                    N'\t', 1, 'adventureworks_oltp'),
     ('aw_ShipMethod',                  'ShipMethod.csv',                  N'\t', 1, 'adventureworks_oltp'),
     ('aw_CountryRegion',               'CountryRegion.csv',               N'\t', 1, 'adventureworks_oltp'),
     ('plan_metas',                     'plan_comercial_metas.csv',        N',',  2, 'plan_comercial'),
     ('feriados_us',                    'feriados_us.csv',                 N',',  2, 'feriados_us');

    DECLARE @orden INT = 1, @max INT = (SELECT MAX(orden) FROM @mapa), @tabla SYSNAME,
            @sep NVARCHAR(10), @first INT, @sub NVARCHAR(100);

    BEGIN TRY
        BEGIN TRANSACTION;
        WHILE @orden <= @max
        BEGIN
            SELECT @tabla = tabla, @archivo = archivo, @sep = separador, @first = primera_fila, @sub = subcarpeta
            FROM @mapa WHERE orden = @orden;
            SET @paso = @orden;

            SET @sql = N'TRUNCATE TABLE Bronce.' + QUOTENAME(@tabla) + N';';
            EXEC sp_executesql @sql;

            /* ROWTERMINATOR 0x0a: los archivos del repo usan LF.
               CODEPAGE 65001 = UTF-8.

               FORMAT='CSV' + FIELDQUOTE en los archivos separados por coma:
               plan_comercial_metas.csv trae los importes entrecomillados con coma
               decimal ("USD 671.000,00"). Sin FORMAT='CSV' el BULK INSERT parte
               tambien dentro de las comillas, descoloca las columnas desde la 3a y
               todas las metas se rechazan (M03). Requiere SQL Server 2017+.
               Los 18 archivos de AdventureWorks van con tabulador y no llevan
               comillas, asi que a esos no se les aplica. */
            SET @sql = N'BULK INSERT Bronce.' + QUOTENAME(@tabla) + N' FROM ''' + @ruta + @sub + N'\' + @archivo + N'''
                        WITH (FIRSTROW = ' + CAST(@first AS NVARCHAR(10)) + N',
                              FIELDTERMINATOR = ''' + @sep + N''',
                              ROWTERMINATOR = ''0x0a'',
                              CODEPAGE = ''65001'',
                              ' + CASE WHEN @sep = N',' THEN N'FORMAT = ''CSV'', FIELDQUOTE = ''"'', ' ELSE N'' END + N'
                              TABLOCK, MAXERRORS = 0);';
            EXEC sp_executesql @sql;

            SET @sql = N'SELECT @f = COUNT_BIG(*) FROM Bronce.' + QUOTENAME(@tabla) + N';';
            EXEC sp_executesql @sql, N'@f BIGINT OUTPUT', @f = @filas OUTPUT;

            EXEC Control.usp_cifra @carga_id, 'BRONCE', 'Fuente->Bronce', @tabla,
                 @leidas = @filas, @rechazadas = 0, @cargadas = @filas,
                 @suma_origen = NULL, @suma_destino = NULL;
            EXEC Control.usp_bitacora @carga_id, @paso, 'BRONCE', @tabla,
                 @mensaje = N'BULK INSERT sin transformacion desde el archivo de origen.', @filas = @filas;

            SET @orden = @orden + 1;
        END
        COMMIT TRANSACTION;
        EXEC Control.usp_fin_carga @carga_id, 'OK', N'20 archivos cargados sin transformacion.';
        PRINT '01/02 OK: Bronce cargada. carga_id = ' + CAST(@carga_id AS VARCHAR(10));
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        DECLARE @err NVARCHAR(2000) = ERROR_MESSAGE();
        EXEC Control.usp_fin_carga @carga_id, 'ERROR', @err;
        EXEC Control.usp_bitacora @carga_id, @paso, 'BRONCE', 'usp_cargar_bronce', @mensaje = @err, @filas = NULL;
        THROW;
    END CATCH
END
GO

PRINT '01/02 OK: procedimiento Bronce.usp_cargar_bronce creado.';
GO
