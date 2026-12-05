# -*- coding: utf-8 -*-
"""
INF432 · Proyecto final · Grupo 47
tools/04_validar_sql.py · validación sintáctica de TODO el T-SQL sin servidor.

Divide cada archivo por lotes GO, quita las directivas SQLCMD (:r, :on error,
:setvar) y parsea cada sentencia con el dialecto tsql de sqlglot. No ejecuta nada:
sirve para detectar errores de sintaxis antes de abrir SQL Server Management Studio.

Uso:  python tools/04_validar_sql.py
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

import sqlglot

RAIZ = Path(__file__).resolve().parents[1]
SQL = RAIZ / "sql"
DIRECTIVA = re.compile(r"^\s*:(r|on|setvar|!!)", re.IGNORECASE)
GO = re.compile(r"^\s*GO\s*(\d+)?\s*$", re.IGNORECASE | re.MULTILINE)


def lotes(texto: str):
    limpio = "\n".join(l for l in texto.splitlines() if not DIRECTIVA.match(l))
    return [b.strip() for b in GO.split(limpio) if b and b.strip() and not b.strip().isdigit()]


def main() -> int:
    from consola import utf8
    utf8()
    archivos = sorted(SQL.rglob("*.sql"))
    total = errores = 0
    detalles = []
    for a in archivos:
        for i, lote in enumerate(lotes(a.read_text(encoding="utf-8-sig")), start=1):
            try:
                sentencias = sqlglot.parse(lote, read="tsql")
                total += sum(1 for s in sentencias if s is not None)
            except Exception as e:                      # noqa: BLE001
                errores += 1
                detalles.append((a.relative_to(RAIZ), i, str(e).split("\n")[0][:180], lote[:120]))
    print("=" * 78)
    print(" VALIDACIÓN SINTÁCTICA T-SQL (sqlglot, dialecto tsql)")
    print("=" * 78)
    print(f"Archivos revisados : {len(archivos)}")
    print(f"Sentencias parseadas: {total}")
    print(f"Lotes con error    : {errores}")
    for ruta, i, msg, frag in detalles:
        print(f"\n  [ERROR] {ruta} · lote {i}\n    {msg}\n    inicio: {frag}")
    print("\nRESULTADO:", "PASS · todo el T-SQL parsea" if errores == 0 else "REVISAR")
    return 0 if errores == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
