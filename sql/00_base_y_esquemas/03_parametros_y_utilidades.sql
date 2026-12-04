/* ============================================================================
   INF432 · Proyecto final · Grupo 47
   00_base_y_esquemas/03_parametros_y_utilidades.sql

   Parametros del proyecto + procedimientos utilitarios de control.
   La ruta de los archivos y la ventana temporal viven AQUI, en una sola
   tabla, para que SQL, Python y Power BI usen exactamente los mismos limites.

   >>> UNICA LINEA QUE HAY QUE EDITAR EN TODO EL PROYECTO <<<
   La clave 'ruta_datos' debe apuntar a la carpeta data/raw del repositorio
   en la maquina donde corre el SERVICIO de SQL Server, con barra final.
   Se puede cambiar sin volver a ejecutar este script:
       EXEC Control.usp_set_parametro 'ruta_datos', N'D:\repo\INF432_PF_G47\data\raw\';
   ============================================================================ */
USE INF432_PF_G47;
GO
SET NOCOUNT ON;
GO

IF OBJECT_ID(N'Control.usp_set_parametro', N'P') IS NULL EXEC(N'CREATE PROCEDURE Control.usp_set_parametro AS SELECT 1;');
GO
ALTER PROCEDURE Control.usp_set_parametro
    @clave VARCHAR(60),
    @valor NVARCHAR(400)
AS
BEGIN
    SET NOCOUNT ON;
    MERGE Control.parametro AS destino
    USING (SELECT @clave AS clave, @valor AS valor) AS origen
       ON destino.clave = origen.clave
    WHEN MATCHED THEN UPDATE SET valor = origen.valor
    WHEN NOT MATCHED THEN INSERT (clave, valor, descripcion) VALUES (origen.clave, origen.valor, N'');
END
GO

/* --- Parametros del proyecto (idempotente: solo inserta los que faltan) --- */
DECLARE @p TABLE (clave VARCHAR(60), valor NVARCHAR(400), descripcion NVARCHAR(300));
INSERT INTO @p (clave, valor, descripcion) VALUES
 ('ruta_datos',            N'C:\INF432_PF_G47\data\raw\', N'Carpeta data/raw del repo, con barra final (EDITAR)'),
 ('fecha_inicio_dim_fecha',N'2019-01-01',                 N'Inicio de la dimension de fechas generada'),
 ('fecha_fin_dim_fecha',   N'2026-12-31',                 N'Fin de la dimension de fechas generada'),
 ('fecha_inicio_serie',    N'2022-06-06',                 N'Lunes de la primera semana completa de la serie'),
 ('fecha_fin_serie',       N'2025-05-31',                 N'Domingo de la ultima semana completa (jun-2025 truncado)'),
 ('semanas_prueba',        N'12',                         N'Semanas finales reservadas para prueba (holdout)'),
 ('corte_features',        N'2024-05-31',                 N'Corte temporal del clasificador: features hasta aqui'),
 ('fin_objetivo',          N'2024-08-29',                 N'Fin de la ventana objetivo de recompra (90 dias tras el corte)'),
 ('semilla',               N'47',                         N'Semilla aleatoria fija de todos los modelos'),
 ('horizonte_pronostico',  N'8',                          N'Semanas a pronosticar para la decision D1');
INSERT INTO Control.parametro (clave, valor, descripcion)
SELECT p.clave, p.valor, p.descripcion
FROM @p AS p
WHERE NOT EXISTS (SELECT 1 FROM Control.parametro AS d WHERE d.clave = p.clave);
GO

/* ---------------------------------------------------------------------------
   Utilitarios de control de carga
   --------------------------------------------------------------------------- */
IF OBJECT_ID(N'Control.usp_iniciar_carga', N'P') IS NULL EXEC(N'CREATE PROCEDURE Control.usp_iniciar_carga AS SELECT 1;');
GO
ALTER PROCEDURE Control.usp_iniciar_carga
    @proceso  VARCHAR(20),
    @carga_id INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    INSERT INTO Control.carga (proceso) VALUES (@proceso);
    SET @carga_id = CAST(SCOPE_IDENTITY() AS INT);
END
GO

IF OBJECT_ID(N'Control.usp_fin_carga', N'P') IS NULL EXEC(N'CREATE PROCEDURE Control.usp_fin_carga AS SELECT 1;');
GO
ALTER PROCEDURE Control.usp_fin_carga
    @carga_id INT,
    @estado   VARCHAR(12) = 'OK',
    @mensaje  NVARCHAR(2000) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE Control.carga SET fin = SYSDATETIME(), estado = @estado, mensaje = @mensaje
    WHERE carga_id = @carga_id;
END
GO

IF OBJECT_ID(N'Control.usp_bitacora', N'P') IS NULL EXEC(N'CREATE PROCEDURE Control.usp_bitacora AS SELECT 1;');
GO
ALTER PROCEDURE Control.usp_bitacora
    @carga_id INT, @paso INT, @capa VARCHAR(10), @objeto VARCHAR(80),
    @mensaje NVARCHAR(1000), @filas BIGINT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    INSERT INTO Control.bitacora_etl (carga_id, paso, capa, objeto, mensaje, filas)
    VALUES (@carga_id, @paso, @capa, @objeto, @mensaje, @filas);
END
GO

IF OBJECT_ID(N'Control.usp_cifra', N'P') IS NULL EXEC(N'CREATE PROCEDURE Control.usp_cifra AS SELECT 1;');
GO
ALTER PROCEDURE Control.usp_cifra
    @carga_id INT, @capa VARCHAR(10), @proceso VARCHAR(60), @tabla VARCHAR(80),
    @leidas BIGINT = 0, @rechazadas BIGINT = 0, @cargadas BIGINT = 0,
    @suma_origen DECIMAL(19,4) = NULL, @suma_destino DECIMAL(19,4) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    INSERT INTO Control.cifra_control
        (carga_id, capa, proceso, tabla, filas_leidas, filas_rechazadas, filas_cargadas, suma_origen, suma_destino)
    VALUES (@carga_id, @capa, @proceso, @tabla, @leidas, @rechazadas, @cargadas, @suma_origen, @suma_destino);
END
GO

PRINT '00/03 OK: parametros y utilitarios de control creados.';
PRINT '>>> Recuerde fijar la ruta real:  EXEC Control.usp_set_parametro ''ruta_datos'', N''C:\...\data\raw\'';';
GO
