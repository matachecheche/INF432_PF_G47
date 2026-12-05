#!/usr/bin/env python3
r"""Prepara el entorno de Python del proyecto · INF432 · Grupo 47 · CicloVentas.

POR QUÉ EXISTE ESTE SCRIPT
--------------------------
`mineria/requirements.txt` fija las versiones exactas con las que se ejecutaron los
4 notebooks (pandas 2.2.3, scikit-learn 1.6.1, ...). Esas versiones publican binarios
(wheels) para Windows hasta Python 3.13. En Python 3.14 o superior pip no encuentra
wheel y trata de COMPILAR scikit-learn desde el código fuente, que termina en
`error: metadata-generation-failed`.

Este script se puede ejecutar con CUALQUIER Python (incluido 3.14): busca un
intérprete 3.11-3.13, crea con él la carpeta `.venv` e instala ahí las versiones
exactas. No toca el Python del sistema.

USO (PowerShell, desde la carpeta del proyecto)
----------------------------------------------
    python tools/00_preparar_entorno.py                 # entorno completo (.venv)
    python tools/00_preparar_entorno.py --detectar      # solo mirar, no instala nada
    python tools/00_preparar_entorno.py --solo-carga    # pyodbc+pandas en el Python actual
    python tools/00_preparar_entorno.py --recrear       # borra .venv y lo hace de nuevo
    python tools/00_preparar_entorno.py --python "C:\Python313\python.exe"

`--solo-carga` sirve para seguir con la Parte 2 del manual (cargar el DW) sin
esperar a tener el entorno de minería: la carga solo necesita pyodbc.
"""
from __future__ import annotations

import argparse
import os
import shutil
import subprocess
import sys
from pathlib import Path

RAIZ = Path(__file__).resolve().parents[1]
VENV = RAIZ / ".venv"
REQ = RAIZ / "mineria" / "requirements.txt"
SOPORTADAS = ((3, 13), (3, 12), (3, 11))   # orden de preferencia
MODULOS = ["pandas", "numpy", "scipy", "sklearn", "statsmodels", "pmdarima",
           "prophet", "matplotlib", "seaborn", "openpyxl", "pyodbc", "nbconvert"]

try:                                       # consola de Windows en cp1252
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
except Exception:
    pass


def titulo(t: str) -> None:
    print(f"\n=== {t} ===")


def run(argv: list[str], **kw) -> subprocess.CompletedProcess:
    return subprocess.run(argv, capture_output=True, text=True, **kw)


def sondear(argv: list[str]) -> tuple[tuple[int, int], str] | None:
    """Devuelve ((major, minor), ruta_del_ejecutable) si ese intérprete responde."""
    try:
        r = run(argv + ["-c", "import sys;print('%d.%d' % sys.version_info[:2]);print(sys.executable)"],
                timeout=60)
    except (OSError, subprocess.SubprocessError):
        return None
    if r.returncode != 0:
        return None
    lineas = [x.strip() for x in r.stdout.splitlines() if x.strip()]
    if len(lineas) < 2 or "." not in lineas[0]:
        return None
    try:
        mayor, menor = (int(x) for x in lineas[0].split(".")[:2])
    except ValueError:
        return None
    return (mayor, menor), lineas[1]


def candidatos() -> list[tuple[str, list[str]]]:
    """Intérpretes a probar, del más preferido al menos."""
    lista: list[tuple[str, list[str]]] = []
    actual = sys.version_info[:2]
    if actual in SOPORTADAS:
        lista.append((f"el Python actual ({actual[0]}.{actual[1]})", [sys.executable]))
    if os.name == "nt":
        for v in SOPORTADAS:
            etiqueta = f"py -V:{v[0]}.{v[1]}"
            lista.append((etiqueta, ["py", f"-V:{v[0]}.{v[1]}"]))
    else:
        for v in SOPORTADAS:
            lista.append((f"python{v[0]}.{v[1]}", [f"python{v[0]}.{v[1]}"]))
    return lista


def buscar(explicito: str | None) -> tuple[list[str], tuple[int, int], str] | None:
    if explicito:
        info = sondear([explicito])
        if not info:
            print(f"[error] No pude ejecutar el intérprete indicado: {explicito}")
            return None
        ver, ruta = info
        if ver not in SOPORTADAS:
            print(f"[aviso] {ruta} es Python {ver[0]}.{ver[1]}; las versiones fijadas del "
                  f"proyecto están probadas en 3.11-3.13. Continúo bajo tu responsabilidad.")
        return [ruta], ver, ruta
    for etiqueta, argv in candidatos():
        info = sondear(argv)
        if info and info[0] in SOPORTADAS:
            return argv, info[0], info[1]
    return None


def instrucciones_python() -> None:
    titulo("No hay ningún Python 3.11-3.13 instalado")
    print("Las librerías del proyecto están fijadas a versiones que tienen binarios para")
    print("Windows hasta Python 3.13. Instala 3.13 SIN quitar el que ya tienes:")
    if os.name == "nt":
        print("\n  Opción A (gestor de Python, el que ya usas):")
        print("      py install 3.13")
        print("      py list")
        print("\n  Opción B (winget):")
        print("      winget install -e --id Python.Python.3.13")
        print("\n  Opción C (instalador clásico):")
        print("      https://www.python.org/downloads/release/python-3137/")
        print("      Descarga «Windows installer (64-bit)» y marca «Add python.exe to PATH».")
        print("\nDespués CIERRA PowerShell, ábrelo de nuevo y repite:")
    else:
        print("\n      sudo apt install python3.13 python3.13-venv")
        print("\nDespués repite:")
    print("      python tools/00_preparar_entorno.py")
    print("\nMientras tanto puedes cargar el DW (Parte 2), que solo necesita pyodbc:")
    print("      python tools/00_preparar_entorno.py --solo-carga")


def pip(py: list[str], args: list[str]) -> int:
    """Ejecuta pip mostrando la salida en vivo (la instalación tarda varios minutos)."""
    cmd = py + ["-m", "pip"] + args
    print("  $ " + " ".join(cmd), flush=True)
    return subprocess.call(cmd)


def verificar(py: list[str], completo: bool) -> bool:
    titulo("Comprobación final")
    codigo = (
        "import importlib, importlib.metadata as m\n"
        "mods = " + repr(MODULOS if completo else ["pandas", "pyodbc"]) + "\n"
        "faltan = []\n"
        "for nombre in mods:\n"
        "    try:\n"
        "        importlib.import_module(nombre)\n"
        "        dist = {'sklearn': 'scikit-learn'}.get(nombre, nombre)\n"
        "        print('  OK  %-14s %s' % (nombre, m.version(dist)))\n"
        "    except Exception as e:\n"
        "        faltan.append(nombre); print('  FALTA %-12s %s' % (nombre, e))\n"
        "try:\n"
        "    import pyodbc\n"
        "    d = [x for x in pyodbc.drivers() if 'SQL Server' in x and 'ODBC' in x]\n"
        "    print('  Controladores ODBC:', d if d else '(ninguno: instala ODBC Driver 18)')\n"
        "except Exception:\n"
        "    pass\n"
        "raise SystemExit(1 if faltan else 0)\n"
    )
    r = run(py + ["-c", codigo])
    print(r.stdout.rstrip() or r.stderr.rstrip())
    return r.returncode == 0


def solo_carga() -> int:
    titulo("Modo solo-carga: pyodbc + pandas en el Python actual")
    print(f"Intérprete: {sys.executable}  (Python {sys.version_info[0]}.{sys.version_info[1]})")
    print("Esto alcanza para la Parte 2 del manual (crear y cargar el DW).")
    if pip([sys.executable], ["install", "pyodbc", "pandas"]) != 0:
        print("\n[error] pip falló. Revisa tu conexión y vuelve a intentarlo.")
        return 3
    ok = verificar([sys.executable], completo=False)
    titulo("Siguiente paso")
    print('  python tools/02_cargar_dw.py --servidor "localhost\\SQLEXPRESS" --base-maestra '
          '--ruta-datos "C:\\INF432_PF_G47\\data\\raw" --con-consultas --con-pruebas')
    print("\nPara la minería (Parte 3) sigue faltando el entorno completo:")
    print("  python tools/00_preparar_entorno.py")
    return 0 if ok else 3


def main() -> int:
    ap = argparse.ArgumentParser(
        description="Crea .venv con Python 3.11-3.13 e instala las versiones exactas del proyecto.")
    ap.add_argument("--detectar", action="store_true", help="solo informa qué intérpretes hay; no instala")
    ap.add_argument("--solo-carga", action="store_true", help="instala pyodbc+pandas en el Python actual")
    ap.add_argument("--recrear", action="store_true", help="borra .venv antes de crearlo")
    ap.add_argument("--python", dest="python", default=None, help="ruta a un python.exe concreto")
    args = ap.parse_args()

    print("INF432 · Grupo 47 · preparación del entorno de Python")
    print(f"Proyecto: {RAIZ}")
    print(f"Python que ejecuta este script: {sys.version_info[0]}.{sys.version_info[1]} "
          f"({sys.executable})")

    if args.solo_carga:
        return solo_carga()

    titulo("Buscando un intérprete 3.11-3.13")
    for etiqueta, argv in candidatos():
        info = sondear(argv)
        if info:
            marca = "sirve" if info[0] in SOPORTADAS else "demasiado nuevo"
            print(f"  {etiqueta:28s} Python {info[0][0]}.{info[0][1]}  -> {marca}")
        else:
            print(f"  {etiqueta:28s} no disponible")

    elegido = buscar(args.python)
    if args.detectar:
        print("\n(--detectar: no se instaló nada)")
        return 0 if elegido else 2
    if not elegido:
        instrucciones_python()
        return 2

    argv, ver, ruta = elegido
    print(f"\nElegido: Python {ver[0]}.{ver[1]}  ->  {ruta}")

    if args.recrear and VENV.exists():
        titulo("Borrando el .venv anterior")
        shutil.rmtree(VENV)
        print("  borrado")

    py_venv = VENV / ("Scripts/python.exe" if os.name == "nt" else "bin/python")
    if not py_venv.exists():
        titulo("Creando el entorno .venv")
        r = run(argv + ["-m", "venv", str(VENV)])
        if r.returncode != 0 or not py_venv.exists():
            print(r.stdout + r.stderr)
            print("[error] No se pudo crear .venv. En Linux instala python3-venv.")
            return 3
        print(f"  creado en {VENV}")
    else:
        info = sondear([str(py_venv)])
        if info and info[0] not in SOPORTADAS:
            print(f"\n[aviso] .venv ya existe con Python {info[0][0]}.{info[0][1]}. "
                  f"Bórralo y repite: python tools/00_preparar_entorno.py --recrear")
            return 3
        titulo("Usando el .venv que ya existe")

    py = [str(py_venv)]
    titulo("Instalando las librerías (3 a 10 minutos)")
    if pip(py, ["install", "--upgrade", "pip"]) != 0:
        print("[aviso] No se pudo actualizar pip; continúo con el que trae el entorno.")
    if pip(py, ["install", "-r", str(REQ)]) != 0:
        print("\n[error] La instalación falló. Si el mensaje habla de compilar scikit-learn,")
        print("        el .venv no se creó con Python 3.11-3.13. Repite con --recrear.")
        print("        Para avanzar con la carga del DW: --solo-carga")
        return 3

    ok = verificar(py, completo=True)

    titulo("Listo: cómo usarlo")
    if os.name == "nt":
        print("  1) Activa el entorno (una vez por cada ventana de PowerShell):")
        print("         .venv\\Scripts\\Activate.ps1")
        print("     Si PowerShell dice que los scripts están deshabilitados:")
        print("         Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass")
        print("     y vuelve a ejecutar la línea de arriba.")
        print("  2) Comprueba que el prompt empieza por (.venv) y que:")
        print("         python -c \"import sys; print(sys.executable)\"")
        print("     responde ...\\INF432_PF_G47\\.venv\\Scripts\\python.exe")
        print("  3) A partir de ahí, TODOS los comandos del manual se escriben igual")
        print("     (python tools\\..., jupyter nbconvert ...).")
        print("\n  Sin activar el entorno también funciona, escribiendo la ruta completa:")
        print("         .venv\\Scripts\\python.exe tools\\03_verificar_sqlserver.py --sqlserver")
    else:
        print("      source .venv/bin/activate")
        print("      python tools/03_verificar_sqlserver.py --sqlserver")
    return 0 if ok else 3


if __name__ == "__main__":
    sys.exit(main())
