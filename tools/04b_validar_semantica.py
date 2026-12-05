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
  D) Alias con prefijo de tabla: `p.categoria = CASE ...` es «Sintaxis incorrecta
     cerca de '='» (102). El alias va sin prefijo: `categoria = CASE ...`.
  E) COUNT(DISTINCT x) OVER (...): T-SQL no lo admite (10759).
  F) BULK INSERT de archivos con coma sin FORMAT='CSV': los campos entrecomillados
     con comas internas se parten y las columnas se descolocan.
  G) SUM/AVG sobre una columna BIT: T-SQL lo rechaza; hay que usar CAST(col AS INT).
  H) Valores enumerados en el comentario de una columna que exceden su ancho.

Uso:  python tools/04b_validar_semantica.py
Sale con código 0 si todo pasa, 1 si hay hallazgos.
"""
from __future__ import annotations

import json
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


def lotes_go(texto: str):
    limpio = "\n".join(l for l in texto.splitlines()
                       if not re.match(r"^\s*:(r|on|setvar|!!)", l, re.I))
    return [b.strip() for b in re.split(r"^\s*GO\s*(?:\d+)?\s*$", limpio, flags=re.I | re.M)
            if b and b.strip() and not b.strip().isdigit()]


def regiones_proyeccion(limpio: str):
    """Trozos de lista de SELECT (hasta el FROM de nivel 0), sin cadenas ni comentarios."""
    for m in re.finditer(r"\bSELECT\b", limpio, re.I):
        i, n, prof = m.end(), len(limpio), 0
        while i < n:
            c = limpio[i]
            if c == "(":
                prof += 1
            elif c == ")":
                prof -= 1
                if prof < 0:
                    break
            elif prof == 0:
                if limpio[i] == ";":
                    break
                if re.match(r"FROM\b", limpio[i:], re.I) and (i == 0 or not limpio[i - 1].isalnum()):
                    break
            i += 1
        yield m.end(), limpio[m.end():i]


def items_proyeccion(region: str):
    """Divide la lista por comas de nivel 0 (los paréntesis no cuentan)."""
    prof, prev, i, n = 0, 0, 0, len(region)
    while i < n:
        c = region[i]
        if c == "(":
            prof += 1
        elif c == ")":
            prof -= 1
        elif c == "," and prof == 0:
            yield region[prev:i]
            prev = i + 1
        i += 1
    yield region[prev:]


def check_alias_calificado(ruta: Path, texto: str) -> list[str]:
    """D) `alias = expresión` no admite prefijo de tabla: `p.categoria = CASE ...`.

    SQL Server responde «Sintaxis incorrecta cerca de '='» (102). Hace falta mirarlo
    en el texto: sqlglot lo normaliza a `categoria` y borra el prefijo, así que del
    AST no se puede recuperar el error.
    """
    limpio = sin_cadenas_ni_comentarios(texto)
    malos, vistos = [], set()
    for pos, region in regiones_proyeccion(limpio):
        for item in items_proyeccion(region):
            item = re.sub(r"^\s*(DISTINCT|ALL)\b", "", item, flags=re.I)
            item = re.sub(r"^\s*TOP\s*\(\s*\d+\s*\)\s*(PERCENT\s*)?", "", item, flags=re.I)
            m = re.match(r"\s*(\w+)\.(\w+)\s*=(?!=)", item)
            if m:
                clave = (m.group(1), m.group(2))
                if clave in vistos:
                    continue
                vistos.add(clave)
                linea = texto[:pos].count("\n") + 1
                malos.append(f"{ruta.relative_to(RAIZ)}:{linea} · "
                             f"«{m.group(1)}.{m.group(2)} = ...» usa un alias con prefijo de "
                             f"tabla. Escribe solo «{m.group(2)} = ...» (error 102).")
    return malos


def check_distinct_over(ruta: Path, texto: str) -> list[str]:
    """E) T-SQL no admite COUNT(DISTINCT x) OVER (...): error 10759."""
    malos = []
    for lote in lotes_go(texto):
        try:
            sentencias = sqlglot.parse(lote, read="tsql")
        except Exception:                                        # noqa: BLE001
            continue
        for st in sentencias:
            if st is None:
                continue
            for w in st.find_all(exp.Window):
                f = w.this
                if isinstance(f, exp.AggFunc) and isinstance(f.this, exp.Distinct):
                    malos.append(f"{ruta.relative_to(RAIZ)} · {w.sql(dialect='tsql')[:70]} : "
                                 f"T-SQL no permite DISTINCT dentro de una ventana (10759).")
    return malos


def check_bulk_csv(ruta: Path, texto: str) -> list[str]:
    """F) BULK INSERT de archivos separados por coma sin FORMAT='CSV'.

    Sin FORMAT='CSV' + FIELDQUOTE, BULK INSERT parte también dentro de los campos
    entrecomillados. En plan_comercial_metas.csv los importes son "USD 671.000,00":
    se descolocan las columnas y todas las metas acaban rechazadas.
    """
    # Se quitan SOLO los comentarios (no las cadenas): el SQL dinámico vive dentro
    # de un literal, y un comentario que mencione FORMAT='CSV' daría falso negativo.
    cuerpo = re.sub(r"/\*.*?\*/", " ", texto, flags=re.S)
    cuerpo = re.sub(r"--[^\n]*", " ", cuerpo)
    if "BULK INSERT" not in cuerpo.upper():
        return []
    usa_coma = re.search(r"N','", cuerpo) is not None
    tiene_csv = re.search(r"FORMAT\s*=\s*'{1,2}CSV'{1,2}", cuerpo, re.I) is not None
    if usa_coma and not tiene_csv:
        return [f"{ruta.relative_to(RAIZ)} · carga archivos separados por coma pero el "
                f"BULK INSERT no lleva FORMAT='CSV' + FIELDQUOTE: los campos entrecomillados "
                f"con comas internas se parten y las columnas se descolocan."]
    return []


def columnas_bit(archivos: list[Path]) -> set[str]:
    """Nombres de columna declarados BIT en los DDL del proyecto."""
    bits: set[str] = set()
    for ruta in archivos:
        texto = ruta.read_text(encoding="utf-8-sig")
        for m in re.finditer(r"^\s*(\w+)\s+BIT\b", texto, re.I | re.M):
            bits.add(m.group(1).lower())
    return bits


def check_sum_bit(ruta: Path, texto: str, bits: set[str]) -> list[str]:
    """G) SUM/AVG directo sobre una columna BIT.

    T-SQL responde 'Operand data type bit is invalid for sum operator'. SQLite sí
    lo permite, así que el error solo aparece al ejecutar contra SQL Server.
    Se arregla con SUM(CAST(col AS INT)).
    """
    cuerpo = re.sub(r"/\*.*?\*/", " ", texto, flags=re.S)
    cuerpo = re.sub(r"--[^\n]*", " ", cuerpo)
    salida = []
    for m in re.finditer(r"\b(SUM|AVG)\s*\(\s*(\w+)\s*\)", cuerpo, re.I):
        if m.group(2).lower() in bits:
            salida.append(
                f"{ruta.relative_to(RAIZ)} · {m.group(0)}: '{m.group(2)}' es BIT y T-SQL no "
                f"admite {m.group(1).upper()}(bit). Usa {m.group(1).upper()}(CAST({m.group(2)} AS INT)).")
    return salida


def check_valores_en_comentario(ruta: Path, texto: str) -> list[str]:
    """H) Valores enumerados en el comentario de una columna que no caben en ella.

    Varias columnas documentan sus valores admitidos en un comentario con barras:
        modelo NVARCHAR(20) NOT NULL,  -- PROPHET | ARIMA | REFERENCIA
    Si una etiqueta del código crece (p. ej. REFERENCIA_ESTACIONAL, 21 caracteres)
    SQLite la acepta porque no aplica el ancho, pero SQL Server corta con
    'String or binary data would be truncated'. Aquí se detecta antes de ejecutar.
    """
    salida = []
    for m in re.finditer(
            r"^\s*(\w+)\s+N?VARCHAR\((\d+)\)[^\n]*?--\s*([^\n]+)", texto, re.I | re.M):
        col, ancho, comentario = m.group(1), int(m.group(2)), m.group(3)
        if "|" not in comentario:
            continue
        for valor in comentario.split("|"):
            valor = valor.strip()
            # solo etiquetas literales: mayusculas, digitos y guion bajo
            if not re.fullmatch(r"[A-Z0-9_]+", valor):
                continue
            if len(valor) > ancho:
                salida.append(
                    f"{ruta.relative_to(RAIZ)} · columna '{col}' es VARCHAR({ancho}) pero su "
                    f"comentario admite '{valor}' ({len(valor)} caracteres): SQL Server cortará "
                    f"con «String or binary data would be truncated». Ensancha la columna.")
    return salida


def main() -> int:
    from consola import utf8
    utf8()
    archivos = sorted(SQL.rglob("*.sql"))
    creados = objetos_creados(archivos)
    bits = columnas_bit(archivos)
    a = b = c = d = e = f = g = h = 0
    detalles: list[str] = []
    for ruta in archivos:
        texto = ruta.read_text(encoding="utf-8-sig")
        h1 = check_ctes(ruta, texto)
        h2 = check_objetos(ruta, texto, creados)
        h3 = check_select_into(ruta, texto)
        h4 = check_alias_calificado(ruta, texto)
        h5 = check_distinct_over(ruta, texto)
        h6 = check_bulk_csv(ruta, texto)
        h7 = check_sum_bit(ruta, texto, bits)
        h8 = check_valores_en_comentario(ruta, texto)
        a += len(h1); b += len(h2); c += len(h3); d += len(h4); e += len(h5); f += len(h6)
        g += len(h7); h += len(h8)
        detalles += h1 + h2 + h3 + h4 + h5 + h6 + h7 + h8
    # El SQL de los notebooks tambien se ejecuta contra SQL Server: se revisa G.
    for ruta in sorted((RAIZ / "mineria").glob("*.ipynb")):
        nb = json.loads(ruta.read_text(encoding="utf-8"))
        texto = "\n".join("".join(c["source"]) for c in nb["cells"] if c["cell_type"] == "code")
        hn = check_sum_bit(ruta, texto, bits)
        g += len(hn); detalles += hn
    print("=" * 78)
    print(" VALIDACIÓN SEMÁNTICA T-SQL (sin servidor)")
    print("=" * 78)
    print(f"Archivos revisados            : {len(archivos)}")
    print(f"Objetos creados por los DDL   : {len(creados)}")
    print(f"A) CTE con varios consumidores: {a}")
    print(f"B) Objetos inexistentes       : {b}")
    print(f"C) SELECT INTO sin alias      : {c}")
    print(f"D) Alias con prefijo de tabla : {d}")
    print(f"E) DISTINCT dentro de ventana : {e}")
    print(f"F) BULK INSERT coma sin CSV   : {f}")
    print(f"G) SUM/AVG sobre BIT          : {g}")
    print(f"H) Etiquetas que no caben     : {h}")
    for h in detalles:
        print(f"\n  [HALLAZGO] {h}")
    total = a + b + c + d + e + f + g + h
    print("\nRESULTADO:", "PASS · sin hallazgos" if total == 0 else f"REVISAR · {total} hallazgos")
    return 0 if total == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
