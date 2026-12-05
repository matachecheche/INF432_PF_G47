/* ============================================================================
   INF432 · SISTEMAS PARA EL SOPORTE A LA TOMA DE DECISIONES · UAGRM FICCT
   PROYECTO FINAL · GRUPO 47
   sql/ejecutar_todo.sql  ·  RECONSTRUCCION COMPLETA DEL DATA WAREHOUSE

   ---------------------------------------------------------------------------
   COMO EJECUTARLO (dos formas equivalentes)
   ---------------------------------------------------------------------------
   A) SSMS:  Menu Consulta > Modo SQLCMD (obligatorio, los :r lo necesitan).
      Abrir este archivo y ejecutar (F5). Si la carpeta del repo no es
      C:\INF432_PF_G47, Ctrl+H y reemplazarla en todo el archivo.
      Sin Modo SQLCMD: usar ssms/ejecutar_todo_un_archivo.sql.
      IMPORTANTE: abrir el archivo desde la raiz del repositorio o ejecutar
      primero  :setvar ...  no es necesario; los :r usan rutas relativas al
      directorio de trabajo de SSMS, que es la carpeta del script.

   B) Consola, desde la RAIZ del repositorio (recomendado para la defensa):
      sqlcmd -S localhost -E -i sql/ejecutar_todo.sql
      (usar -U/-P si la autenticacion es de SQL Server)

   C) Con el asistente de Python (hace lo mismo y ademas verifica):
      python tools/02_cargar_dw.py --servidor localhost --ruta-datos "C:\repo\INF432_PF_G47\data\raw"

   ---------------------------------------------------------------------------
   QUE HACE
   ---------------------------------------------------------------------------
     00  Crea la base, los 4 esquemas, las tablas de control y los parametros.
     01  Crea las 20 tablas de Bronce y su procedimiento; carga las 3 fuentes.
     02  Crea las 20 tablas de Plata y su procedimiento; limpia, tipa y concilia.
     03  Crea 13 dimensiones + 9 hechos + 6 vistas + indices + diccionario;
         carga dimensiones y hechos.
     Al terminar imprime el resumen de cifras de control.

   DESPUES de este script hay que ejecutar los 4 notebooks de mineria/ (ellos
   escriben los hechos F7, F8 y F9) y refrescar Power BI. Ese es el orden
   completo: SQL -> Python -> Power BI.
   ============================================================================ */
:on error exit
/* ---------------------------------------------------------------------------
   ANTES DE PULSAR F5:  menu Consulta > Modo SQLCMD  (debe quedar con un check).
   Sin ese modo las directivas :r no se procesan: SSMS las toma por T-SQL y
   responde «Sintaxis incorrecta cerca de ':'» (102), y el script NO incluye los
   archivos del repositorio. La guardia de abajo lo detecta y no ejecuta nada.
   --------------------------------------------------------------------------- */
:setvar ModoSQLCMD 1

/* ---------------------------------------------------------------------------
   RUTAS: las 14 directivas :r de abajo llevan la ruta ABSOLUTA y sin comillas,
   con backslashes. Las rutas relativas no sirven (SSMS las busca desde su propio
   directorio de trabajo) y las variables $(...) dentro de :r no las expanden
   todas las versiones de SSMS.

   Si tu carpeta no es C:\INF432_PF_G47: Ctrl+H y reemplaza C:\INF432_PF_G47 por
   la tuya en todo el archivo (15 coincidencias).

   ALTERNATIVA SIN MODO SQLCMD: ssms/ejecutar_todo_un_archivo.sql, generado con
   python tools/12_generar_sql_unico.py. Es un solo archivo, se abre y F5.
   --------------------------------------------------------------------------- */
GO
IF N'$(ModoSQLCMD)' <> N'1'
BEGIN
    RAISERROR(N'MODO SQLCMD APAGADO. Activa Consulta > Modo SQLCMD y vuelve a ejecutar (F5). Sin ese modo las directivas :r no incluyen los archivos y no se reconstruye nada.', 16, 1);
    SET NOEXEC ON;
END
GO
SET NOCOUNT ON;
GO
PRINT '====================================================================';
PRINT ' INF432_PF_G47 · Reconstruccion completa del DW';
PRINT ' Inicio: ' + CONVERT(VARCHAR(30), SYSDATETIME(), 120);
PRINT '====================================================================';
GO

:r C:\INF432_PF_G47\sql\00_base_y_esquemas\01_crear_base_y_esquemas.sql
:r C:\INF432_PF_G47\sql\00_base_y_esquemas\02_tablas_control.sql
:r C:\INF432_PF_G47\sql\00_base_y_esquemas\03_parametros_y_utilidades.sql
GO

/* >>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>
   Ruta de los DATOS vista por el SERVIDOR. Si cambiaste la carpeta del repo,
   cambiala aqui tambien (o usa el Ctrl+H de arriba, que la incluye).
   La barra final es opcional: el procedimiento la agrega si falta.
   >>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>> */
USE INF432_PF_G47;
GO
EXEC Control.usp_set_parametro @clave = 'ruta_datos', @valor = N'C:\INF432_PF_G47\data\raw\';
GO

:r C:\INF432_PF_G47\sql\01_bronze\01_tablas_bronce.sql
:r C:\INF432_PF_G47\sql\01_bronze\02_sp_cargar_bronce.sql
GO
EXEC Bronce.usp_cargar_bronce;
GO

:r C:\INF432_PF_G47\sql\02_silver\01_tablas_plata.sql
:r C:\INF432_PF_G47\sql\02_silver\02_sp_cargar_plata.sql
GO
EXEC Plata.usp_cargar_plata;
GO

:r C:\INF432_PF_G47\sql\03_gold\01_dimensiones.sql
:r C:\INF432_PF_G47\sql\03_gold\02_hechos.sql
:r C:\INF432_PF_G47\sql\03_gold\03_sp_cargar_dimensiones.sql
:r C:\INF432_PF_G47\sql\03_gold\04_sp_cargar_hechos.sql
:r C:\INF432_PF_G47\sql\03_gold\05_vistas_mineria.sql
:r C:\INF432_PF_G47\sql\03_gold\06_indices_y_diccionario.sql
:r C:\INF432_PF_G47\sql\03_gold\07_sp_resultados_mineria.sql
GO
EXEC Oro.usp_cargar_dimensiones;
EXEC Oro.usp_cargar_hechos;
EXEC Oro.usp_generar_diccionario;
GO

PRINT '====================================================================';
PRINT ' CIFRAS DE CONTROL DE LA CARGA';
PRINT '====================================================================';
GO
SELECT f.carga_id, c.proceso, f.capa, f.tabla, f.filas_leidas, f.filas_rechazadas, f.filas_cargadas,
       f.suma_origen, f.suma_destino, f.diferencia
FROM Control.cifra_control f JOIN Control.carga c ON c.carga_id = f.carga_id
WHERE f.carga_id >= (SELECT MAX(carga_id) - 3 FROM Control.carga)
ORDER BY f.carga_id, f.capa, f.tabla;
GO
SELECT tabla_origen, regla, COUNT(*) AS filas_rechazadas, MIN(descripcion) AS descripcion
FROM Control.rechazo_plata
WHERE carga_id = (SELECT MAX(carga_id) FROM Control.carga WHERE proceso = 'PLATA' AND estado = 'OK')
GROUP BY tabla_origen, regla ORDER BY tabla_origen, regla;
GO
PRINT '====================================================================';
PRINT ' DW reconstruido. Siguiente paso: ejecutar los notebooks de mineria/';
PRINT ' y despues refrescar el informe de Power BI.';
PRINT ' Fin: ' + CONVERT(VARCHAR(30), SYSDATETIME(), 120);
PRINT '====================================================================';
GO

/* Reactiva la ejecucion por si la guardia de arriba la apago. */
SET NOEXEC OFF;
GO
