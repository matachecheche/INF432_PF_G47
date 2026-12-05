# -*- coding: utf-8 -*-
r"""
INF432 · Proyecto final · Grupo 47
tools/04b_validar_semantica.py · comprobaciones que la sintaxis NO detecta.

sqlglot dice si el T-SQL está bien escrito; no dice si va a funcionar. SQL Server
usa «resolución diferida de nombres»: CREATE/ALTER PROCEDURE se crea aunque nombre
objetos que no existen, y el fallo aparece recién al ejecutarlo. Este script cubre
tres de esos casos sin necesitar servidor:

  A) CTE con más de un consumidor. Un CTE solo es visible para la sentencia
     INMEDIATAMENTE siguiente. Si dos sentencias lo usan, la segunda falla con
     «El nombre de objeto 'b' no es válido» (208). Se resuelve materializando el
     CTE en una tabla temporal (SELECT * INTO #t FROM (...) AS s).
  B) Referencias con esquema (Bronce./Plata./Oro./Control.) a objetos que ningún
     DDL del repositorio crea: erratas que serían el error 208 al ejecutar.
  C) SELECT * INTO #t FROM (derivada): todas las columnas de la derivada necesitan
     nombre; si una expresión no lleva alias, SQL Server rechaza el SELECT INTO.

Uso:  python tools/04b_validar_semantica.py
Sale con código 0 si todo pasa, 1 si hay hallazgos.
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

import sqlglot
from sqlglot import exp

RAIZ = Path(__file__).resolve().parents[1]
SQL = RAIZ / "sql"
ESQUEMAS = ("Bronce", "Plata", "Oro", "Control")


# ---------------------------------------------------------------- utilidades
def sin_cadenas_ni_comentarios(s: str) -> str:
    """Enmascara literales y comentarios conservando la longitud (para índices)."""
    out = list(s)
    i, n = 0, len(s)
    while i < n:
        if s[i] == "'":
            j = i + 1
            while j < n:
                if s[j] == "'":
                    if j + 1 < n and s[j + 1] == "'":
                        j += 2
                        continue
                    break
                j += 1
            for k in range(i, min(j + 1, n)):
                out[k] = " "
            i = j + 1
        elif s[i:i + 2] == "--":
            j = s.find("\n", i)
            j = n if j < 0 else j
            for k in range(i, j):
                out[k] = " "
            i = j
        elif s[i:i + 2] == "/*":
            j = s.find("*/", i + 2)
            j = n if j < 0 else j + 2
            for k in range(i, j):
                if out[k] != "\n":
                    out[k] = " "
            i = j
        else:
            i += 1
    return "".join(out)


def fin_parentesis(limpio: str, ini: int) -> int:
    prof, i = 1, ini
    while prof and i < len(limpio):
        if limpio[i] == "(":
            prof += 1
        elif limpio[i] == ")":
            prof -= 1
        i += 1
    return i


def cortes_sentencia(limpio: str) -> list[int]:
    return [i for i, c in enumerate(limpio) if c == ";"]


def cadenas_with(limpio: str):
    for m in re.finditer(r";\s*WITH\s+(\w+)\s+AS\s*\(", limpio, re.I):
        items = []
        fin = fin_parentesis(limpio, m.end())
        items.append(m.group(1))
        while True:
            m2 = re.match(r"\s*,\s*(\w+)\s+AS\s*\(", limpio[fin:])
            if not m2:
                break
            fin = fin_parentesis(limpio, fin + m2.end())
            items.append(m2.group(1))
        yield m.start(), fin, items


# ---------------------------------------------------------------- comprobaciones
def check_ctes(ruta: Path, texto: str) -> list[str]:
    limpio = sin_cadenas_ni_comentarios(texto)
    bloques = list(cadenas_with(limpio))
    cortes = cortes_sentencia(limpio)
    malos = []
    for k, (ini, fin, nombres) in enumerate(bloques):
        limite = bloques[k + 1][0] if k + 1 < len(bloques) else len(texto)
        region = limpio[fin:limite]
        fines = [x - fin for x in cortes if fin <= x < limite]
        sentencias, prev = [], 0
        for f in fines:
            sentencias.append(region[prev:f + 1])
            prev = f + 1
        pat = re.compile(r"\b(FROM|JOIN)\s+(" + "|".join(nombres) + r")\b", re.I)
        usadas = [x for x in sentencias if pat.search(x)]
        if len(usadas) > 1:
            linea = texto[:ini].count("\n") + 1
            malos.append(f"{ruta.relative_to(RAIZ)}:{linea} · el CTE {nombres} lo consumen "
                         f"{len(usadas)} sentencias; solo la primera lo ve. "
                         f"Materialízalo con SELECT * INTO #t FROM (...) AS s.")
    return malos


def objetos_creados(archivos: list[Path]) -> set[str]:
    creados: set[str] = set()
    pat = re.compile(
        r"\bCREATE\s+(?:OR\s+ALTER\s+)?(?:TABLE|VIEW|PROCEDURE|PROC|FUNCTION)\s+"
        r"([\w\[\]]+\.[\w\[\]]+)", re.I)
    pat_into = re.compile(r"\bINTO\s+((?:" + "|".join(ESQUEMAS) + r")\.\w+)", re.I)
    for a in archivos:
        t = a.read_text(encoding="utf-8-sig")
        for m in pat.finditer(t):
            creados.add(m.group(1).replace("[", "").replace("]", "").lower())
        for m in pat_into.finditer(t):
            creados.add(m.group(1).lower())
    return creados


def check_objetos(ruta: Path, texto: str, creados: set[str]) -> list[str]:
    limpio = sin_cadenas_ni_comentarios(texto)
    # Los CREATE PROCEDURE viven dentro de EXEC(N'...'): se enmascaran al limpiar
    # cadenas, así que se buscan también en el texto original.
    ref = re.compile(r"\b(" + "|".join(ESQUEMAS) + r")\.(\w+)\b", re.I)
    vistos, malos = set(), []
    for fuente in (limpio, texto):
        for m in ref.finditer(fuente):
            nombre = f"{m.group(1)}.{m.group(2)}".lower()
            if nombre in creados or nombre in vistos:
                continue
            vistos.add(nombre)
            linea = fuente[:m.start()].count("\n") + 1
            malos.append(f"{ruta.relative_to(RAIZ)}:{linea} · «{m.group(1)}.{m.group(2)}» "
                         f"no lo crea ningún DDL del repositorio (posible error 208).")
    return malos


def check_select_into(ruta: Path, texto: str) -> list[str]:
    malos = []
    for m in re.finditer(r"SELECT\s+\*\s+INTO\s+(#\w+)\s+FROM\s*\(", texto, re.I):
        limpio = sin_cadenas_ni_comentarios(texto)
        ini = m.end()
        fin = fin_parentesis(limpio, ini)
        cuerpo = texto[ini:fin - 1].strip()
        try:
            arbol = sqlglot.parse_one(cuerpo, read="tsql")
        except Exception:                                        # noqa: BLE001
            continue
        if not isinstance(arbol, exp.Select):
            continue
        for proy in arbol.expressions:
            # Vale si trae alias (Alias, o Subquery/Función con alias) o si es una
            # columna normal, cuyo nombre se hereda. `tid = (SELECT ...)` lo parsea
            # sqlglot como Subquery CON alias, no como Alias a secas.
            if isinstance(proy, (exp.Alias, exp.Column, exp.Star)) or proy.alias:
                continue
            linea = texto[:m.start()].count("\n") + 1
            malos.append(f"{ruta.relative_to(RAIZ)}:{linea} · SELECT * INTO {m.group(1)}: "
                         f"una columna de la derivada no tiene alias -> "
                         f"{proy.sql(dialect='tsql')[:60]}")
    return malos


def main() -> int:
    from consola import utf8
    utf8()
    archivos = sorted(SQL.rglob("*.sql"))
    creados = objetos_creados(archivos)
    a = b = c = 0
    detalles: list[str] = []
    for ruta in archivos:
        texto = ruta.read_text(encoding="utf-8-sig")
        h1 = check_ctes(ruta, texto)
        h2 = check_objetos(ruta, texto, creados)
        h3 = check_select_into(ruta, texto)
        a += len(h1); b += len(h2); c += len(h3)
        detalles += h1 + h2 + h3
    print("=" * 78)
    print(" VALIDACIÓN SEMÁNTICA T-SQL (sin servidor)")
    print("=" * 78)
    print(f"Archivos revisados            : {len(archivos)}")
    print(f"Objetos creados por los DDL   : {len(creados)}")
    print(f"A) CTE con varios consumidores: {a}")
    print(f"B) Objetos inexistentes       : {b}")
    print(f"C) SELECT INTO sin alias      : {c}")
    for d in detalles:
        print(f"\n  [HALLAZGO] {d}")
    total = a + b + c
    print("\nRESULTADO:", "PASS · sin hallazgos" if total == 0 else f"REVISAR · {total} hallazgos")
    return 0 if total == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
