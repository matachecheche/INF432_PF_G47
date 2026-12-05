# -*- coding: utf-8 -*-
r"""
INF432 · Proyecto final · Grupo 47
tools/02_cargar_dw.py · reconstruye el DW completo en SQL Server desde cero.

Hace exactamente lo mismo que `sql/ejecutar_todo.sql` en Modo SQLCMD, pero desde
Python, para quien no quiera usar SSMS. Divide los archivos por lotes GO, resuelve
las directivas :r y ejecuta cada lote en orden, con transacción por archivo.

Requisitos:
    pip install pyodbc pandas
    ODBC Driver 17 u 18 for SQL Server instalado.

Uso (desde la raíz del repo):
    python tools/02_cargar_dw.py --servidor localhost --ruta-datos "C:\INF432_PF_G47\data\raw"
    python tools/02_cargar_dw.py --servidor localhost --autenticacion windows
    python tools/02_cargar_dw.py --servidor localhost --usuario sa --clave "..." --solo-mineria

La ruta de datos apunta a la carpeta data/raw del repo en la máquina donde corre
SQL Server (el BULK INSERT lo lee el SERVIDOR). La barra final es opcional: el
script la normaliza y el procedimiento la agrega si falta. En PowerShell conviene
NO poner la barra final, porque "\" dentro de comillas parte el argumento.
"""
from __future__ import annotations

import argparse
import re
import sys
import time
from pathlib import Path

RAIZ = Path(__file__).resolve().parents[1]
SQL = RAIZ / "sql"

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
CONSULTAS = sorted(p.relative_to(SQL).as_posix() for p in (SQL / "04_consultas").glob("*.sql"))
PRUEBAS = sorted(p.relative_to(SQL).as_posix() for p in (SQL / "05_pruebas").glob("*.sql"))

GO = re.compile(r"^\s*GO\s*(\d+)?\s*$", re.IGNORECASE | re.MULTILINE)
SETVAR = re.compile(r"^\s*:setvar\s+(\w+)\s+\"?([^\"\n]*)\"?\s*$", re.IGNORECASE)


def lotes(texto: str, variables: dict[str, str]):
    """Divide por GO, expande :r y sustituye $(variable) de SQLCMD."""
    out = []
    for bloque in GO.split(texto):
        if not bloque or not bloque.strip() or bloque.strip().isdigit():
            continue
        lineas = []
        for linea in bloque.splitlines():
            m = re.match(r"^\s*:r\s+\"?([^\"\n]+)\"?\s*$", linea, re.IGNORECASE)
            if m:
                hijo = (RAIZ / m.group(1).strip()).resolve()
                lineas.append(hijo.read_text(encoding="utf-8-sig"))
                continue
            if re.match(r"^\s*:(on|!!)", linea, re.IGNORECASE):
                continue
            mv = SETVAR.match(linea)
            if mv:
                variables[mv.group(1)] = mv.group(2)
                continue
            for k, v in variables.items():
                linea = linea.replace(f"$({k})", v)
            lineas.append(linea)
        cuerpo = "\n".join(lineas).strip()
        if cuerpo:
            out.extend(b.strip() for b in GO.split(cuerpo) if b and b.strip() and not b.strip().isdigit())
    return out


def conectar(args):
    import pyodbc
    from conexion_odbc import cadena_conexion, consejo_fallo, es_legacy
    base = "master" if args.base_maestra else args.base
    cs, driver = cadena_conexion(args.servidor, base, args.usuario, args.clave,
                                 getattr(args, "driver", None))
    if es_legacy(driver):
        print("[aviso] Solo está el controlador antiguo «SQL Server» (DBNETLIB). "
              "Instala ODBC Driver 18 for SQL Server (punto 1.5 del manual).")
    try:
        con = pyodbc.connect(cs, autocommit=True, timeout=15)
    except Exception as e:                                       # noqa: BLE001
        print(consejo_fallo(args.servidor, driver, e))
        raise SystemExit(2) from None
    print(f"[conexion] {args.servidor} · driver {driver} · base inicial {base}")
    return con


def ejecutar_archivo(con, rel: str, variables: dict[str, str]) -> float:
    ruta = SQL / rel
    t0 = time.perf_counter()
    n = 0
    for lote in lotes(ruta.read_text(encoding="utf-8-sig"), variables):
        cur = con.cursor()
        try:
            cur.execute(lote)
            while cur.nextset():
                pass
            n += 1
        except Exception as e:                                  # noqa: BLE001
            print(f"\n[ERROR] {rel} · lote {n + 1}\n{lote[:400]}\n{e}")
            raise
        finally:
            cur.close()
    dt = time.perf_counter() - t0
    print(f"  OK  {rel:<58} {n:>3} lotes  {dt:6.1f}s")
    return dt


def main() -> int:
    ap = argparse.ArgumentParser(description="Reconstruye el DW INF432_PF_G47 en SQL Server.")
    ap.add_argument("--servidor", default="localhost")
    ap.add_argument("--base", default="INF432_PF_G47")
    ap.add_argument("--usuario", default=None)
    ap.add_argument("--clave", default=None)
    ap.add_argument("--ruta-datos", default=None,
                    help="Carpeta data/raw vista por el SERVIDOR. La barra final es opcional: "
                         "se normaliza sola. Ejemplo: C:\\INF432_PF_G47\\data\\raw")
    ap.add_argument("--base-maestra", action="store_true", help="Conectar a master (el script 01 crea la base)")
    ap.add_argument("--con-consultas", action="store_true", help="Ejecutar también C1..C7")
    ap.add_argument("--con-pruebas", action="store_true", help="Ejecutar también P1..P4")
    ap.add_argument("--solo-mineria", action="store_true", help="Solo volver a cargar capas (sin recrear DDL)")
    ap.add_argument("--driver", default=None,
                    help="Forzar un controlador ODBC concreto. Por defecto se prefiere "
                         "ODBC Driver 18, luego 17, y nunca el legacy «SQL Server» si hay otro.")
    ap.add_argument("--diagnostico", action="store_true",
                    help="No carga nada: prueba varias grafías de servidor y dice cuál conecta")
    args = ap.parse_args()

    if args.diagnostico:
        from conexion_odbc import probar
        probar(args.servidor, "master", args.usuario, args.clave, args.driver)
        return 0

    # Normalización de la ruta. En PowerShell una barra final dentro de comillas
    # ("C:\...\raw\") se pega a la comilla y parte el argumento; por eso aquí se
    # acepta la ruta con o sin barra final, y con / o con \.
    if args.ruta_datos:
        ruta = args.ruta_datos.strip().strip('"').strip("'")
        ruta = ruta.replace("/", "\\").rstrip("\\")
        if not ruta:
            raise SystemExit("[error] --ruta-datos quedó vacío. Ejemplo: "
                             '--ruta-datos "C:\\INF432_PF_G47\\data\\raw"')
        args.ruta_datos = ruta
        local = Path(ruta)
        try:
            existe = local.is_dir()
        except OSError:
            existe = False
        if existe:
            faltan = [t for t in ("adventureworks_oltp/SalesOrderDetail.csv",
                                  "plan_comercial/plan_comercial_metas.csv",
                                  "feriados_us/feriados_us.csv")
                      if not (local / t).exists()]
            if faltan:
                print(f"[aviso] En {ruta} faltan: {', '.join(faltan)}")
        else:
            print(f"[aviso] {ruta} no existe en ESTA máquina. Es válido solo si SQL Server "
                  "corre en otro equipo que sí ve esa carpeta.")
        print(f"[ruta] data/raw = {ruta}  (el procedimiento agrega la barra final)")

    variables = {}
    if args.ruta_datos:
        variables["ruta_datos"] = args.ruta_datos
    con = conectar(args)

    print("\n=== ESTRUCTURA Y PROCEDIMIENTOS ===")
    total = 0.0
    for rel in ORDEN:
        total += ejecutar_archivo(con, rel, variables)

    if args.ruta_datos:
        cur = con.cursor()
        cur.execute("EXEC Control.usp_set_parametro 'ruta_datos', ?", args.ruta_datos)
        cur.close()
        print(f"[parametro] ruta_datos = {args.ruta_datos}")
    else:
        print("[aviso] No se indicó --ruta-datos: la carga de archivos fallará hasta fijar 'ruta_datos'.")
        return 2

    print("\n=== CARGA DE LAS TRES CAPAS (primera corrida) ===")
    cur = con.cursor()
    for sp in ("Bronce.usp_cargar_bronce", "Plata.usp_cargar_plata",
               "Oro.usp_cargar_dimensiones", "Oro.usp_cargar_hechos"):
        t0 = time.perf_counter()
        cur.execute(f"EXEC {sp}")
        while cur.nextset():
            pass
        print(f"  OK  {sp:<58} {time.perf_counter() - t0:6.1f}s")
    cur.close()

    if args.con_consultas:
        print("\n=== CONSULTAS C1..C7 ===")
        for rel in CONSULTAS:
            ejecutar_archivo(con, rel, variables)
    if args.con_pruebas:
        print("\n=== PRUEBAS P1..P4 ===")
        for rel in PRUEBAS:
            ejecutar_archivo(con, rel, variables)

    print(f"\nListo. Tiempo de estructura: {total:.1f}s")
    print("Siguiente paso: ejecutar los notebooks de mineria/ y refrescar Power BI.")
    con.close()
    return 0


if __name__ == "__main__":
    sys.exit(main())
