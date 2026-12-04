/* ============================================================================
   INF432 · Sistemas para el Soporte a la Toma de Decisiones · UAGRM FICCT
   PROYECTO FINAL · GRUPO 47
   00_base_y_esquemas/01_crear_base_y_esquemas.sql

   Crea la base de datos del grupo y un esquema por capa, mas el esquema de
   control de cargas. Es el PRIMER script de la reconstruccion.

   Ejecutar con un login que tenga permiso CREATE DATABASE (sysadmin o
   dbcreator). Compatible con SQL Server 2019 / 2022 (incluida Express).
   ============================================================================ */
SET NOCOUNT ON;
GO

IF DB_ID(N'INF432_PF_G47') IS NULL
BEGIN
    PRINT 'Creando la base de datos INF432_PF_G47...';
    CREATE DATABASE INF432_PF_G47;
END
ELSE
    PRINT 'La base INF432_PF_G47 ya existe: se reutiliza (reconstruccion sobre base existente).';
GO

ALTER DATABASE INF432_PF_G47 SET RECOVERY SIMPLE;
GO
USE INF432_PF_G47;
GO
ALTER DATABASE INF432_PF_G47 SET READ_COMMITTED_SNAPSHOT ON WITH ROLLBACK IMMEDIATE;
GO

/* Un esquema por capa: la separacion es fisica, no solo un prefijo de nombre. */
IF SCHEMA_ID(N'Bronce')  IS NULL EXEC(N'CREATE SCHEMA Bronce  AUTHORIZATION dbo;');
GO
IF SCHEMA_ID(N'Plata')   IS NULL EXEC(N'CREATE SCHEMA Plata   AUTHORIZATION dbo;');
GO
IF SCHEMA_ID(N'Oro')     IS NULL EXEC(N'CREATE SCHEMA Oro     AUTHORIZATION dbo;');
GO
IF SCHEMA_ID(N'Control') IS NULL EXEC(N'CREATE SCHEMA Control AUTHORIZATION dbo;');
GO

PRINT '00/01 OK: base INF432_PF_G47 y esquemas Bronce, Plata, Oro y Control listos.';
GO
