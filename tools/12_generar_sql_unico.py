# -*- coding: utf-8 -*-
r"""
INF432 · Proyecto final · Grupo 47
tools/12_generar_sql_unico.py · genera UN solo .sql autocontenido para SSMS.

POR QUÉ EXISTE
--------------
`sql/ejecutar_todo.sql` usa la directiva `:r` para incluir los 14 archivos. Eso
obliga a activar el Modo SQLCMD y además depende de cómo SSMS resuelva las rutas:
con rutas relativas responde «No se encuentra el directorio en la ruta especificada
para el comando ':r'», porque las busca desde el directorio de trabajo de SSMS y no
desde la carpeta del script.

Este script concatena los 14 archivos en el orden correcto y produce
`ssms/ejecutar_todo_un_archivo.sql`, que:
  · NO necesita Modo SQLCMD (no lleva ninguna directiva ':'),
  · NO depende de rutas de archivos (solo de la ruta de los DATOS, en una línea),
  · se abre en SSMS y se ejecuta con F5 tal cual.

Uso:
    python tools/12_generar_sql_unico.py
    python tools/12_generar_sql_unico.py --raiz "D:\otro\INF432_PF_G47"
"""
from __future__ import annotations

import argparse
import sys
from pathlib import Path

RAIZ = Path(__file__).resolve().parents[1]
SQL = RAIZ / "sql"
DESTINO = RAIZ / "ssms" / "ejecutar_todo_un_archivo.sql"

ORDEN = [
    "00_base_y_esquemas/01_crear_base_y_esquemas.sql",
    "00_base_y_esquemas/02_tablas_control.sql",
    "00_base_y_esquemas/03_parametros_y_utilidades.sql",
    "01_bronze/01_tablas_bronce.sql",
    "01_bronze/02_sp_cargar_bronce.sql",
    "02_silver/01_tablas_plata.sql",
    "02_silver/02_sp_cargar_plata.sql",
    "03_gold/01_dimensiones.sql",
    "03_gold/02_hechos.sql",
    "03_gold/03_sp_cargar_dimensiones.sql",
    "03_gold/04_sp_cargar_hechos.sql",
    "03_gold/05_vistas_mineria.sql",
    "03_gold/06_indices_y_diccionario.sql",
    "03_gold/07_sp_resultados_mineria.sql",
]

BANNER = """PRINT '====================================================================';
PRINT ' INF432_PF_G47 · Reconstruccion completa del DW (archivo unico)';
PRINT ' Inicio: ' + CONVERT(VARCHAR(30), SYSDATETIME(), 120);
PRINT '====================================================================';
GO
"""

CIFRAS = """PRINT '====================================================================';
PRINT ' CIFRAS DE CONTROL DE LA CARGA  (la tabla sale en la pestana Resultados)';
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
"""


def bloque(rel: str) -> str:
    texto = (SQL / rel).read_text(encoding="utf-8-sig").rstrip()
    if not texto.upper().endswith("GO"):
        texto += "\nGO"
    return (f"\n/* ==================== {rel} ==================== */\n"
            f"{texto}\n")


def main() -> int:
    from consola import utf8
    utf8()
    ap = argparse.ArgumentParser(description="Concatena los 14 .sql en uno solo para SSMS.")
    ap.add_argument("--raiz", default=r"C:\INF432_PF_G47",
                    help=r"Carpeta del repositorio vista por el SERVIDOR (por defecto C:\INF432_PF_G47)")
    args = ap.parse_args()
    raiz = args.raiz.strip().strip('"').rstrip("\\/")

    partes = [f"""/* ============================================================================
   INF432 · SISTEMAS PARA EL SOPORTE A LA TOMA DE DECISIONES · UAGRM FICCT
   PROYECTO FINAL · GRUPO 47 · CicloVentas
   ssms/ejecutar_todo_un_archivo.sql  ·  GENERADO por tools/12_generar_sql_unico.py

   COMO USARLO
   1. Abrir este archivo en SSMS (Archivo > Abrir > Archivo).
   2. Pulsar F5. NO hace falta activar el Modo SQLCMD: no hay directivas ':'.
   3. Los textos salen en la pestana Mensajes; las tablas de cifras, en Resultados.

   UNICA LINEA QUE HAY QUE EDITAR (solo si tu carpeta no es {raiz}):
   busca usp_set_parametro y cambia la ruta de los datos. Debe ser la carpeta
   data\\raw vista por el SERVIDOR de SQL Server. La barra final es opcional.

   Regenerar con otra carpeta:
       python tools/12_generar_sql_unico.py --raiz "D:\\otra\\INF432_PF_G47"

   Contenido: los 14 archivos de sql/ en el mismo orden que usa
   tools/02_cargar_dw.py. No editar a mano: regenerar.
   ============================================================================ */
SET NOCOUNT ON;
GO
""", BANNER]

    for rel in ORDEN[:3]:
        partes.append(bloque(rel))

    partes.append(f"""
/* ==================== parametro ruta_datos ==================== */
USE INF432_PF_G47;
GO
EXEC Control.usp_set_parametro @clave = 'ruta_datos', @valor = N'{raiz}\\data\\raw\\';
GO
""")

    for rel in ORDEN[3:5]:
        partes.append(bloque(rel))
    partes.append("\nEXEC Bronce.usp_cargar_bronce;\nGO\n")

    for rel in ORDEN[5:7]:
        partes.append(bloque(rel))
    partes.append("\nEXEC Plata.usp_cargar_plata;\nGO\n")

    for rel in ORDEN[7:]:
        partes.append(bloque(rel))
    partes.append("\nEXEC Oro.usp_cargar_dimensiones;\nEXEC Oro.usp_cargar_hechos;\n"
                  "EXEC Oro.usp_generar_diccionario;\nGO\n")

    partes.append(CIFRAS)
    contenido = "".join(partes)

    DESTINO.parent.mkdir(parents=True, exist_ok=True)
    DESTINO.write_text(contenido, encoding="utf-8")
    lineas = contenido.count("\n") + 1
    print(f"Generado: {DESTINO.relative_to(RAIZ)}")
    print(f"  {len(ORDEN)} archivos concatenados · {lineas} líneas · {len(contenido)/1024:.0f} KB")
    print(f"  ruta_datos = {raiz}\\data\\raw\\")
    print("  Ábrelo en SSMS y pulsa F5. No necesita Modo SQLCMD.")
    if ":" in contenido.replace("::", ""):
        sospechas = [l for l in contenido.splitlines() if l.lstrip().startswith(":")]
        if sospechas:
            print(f"  [aviso] quedaron {len(sospechas)} líneas que empiezan por ':'")
            return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
