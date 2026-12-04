# -*- coding: utf-8 -*-
"""
INF432 · Proyecto final · Grupo 47
mineria/00_comun.py · conexión y utilidades comunes a los 4 notebooks.

Regla de oro del proyecto (R6/R7): Python lee ÚNICAMENTE de la capa Oro.
Este módulo es el único punto de acceso a datos de los notebooks.

Dos modos de ejecución:
  · sqlserver  -> conexión real a SQL Server (pyodbc). Es el modo de la entrega.
  · local      -> réplica SQLite generada por tools/replica_local.py, con los
                  mismos nombres de tablas y vistas. Sirve para revisar el
                  trabajo sin servidor. Se activa con la variable de entorno
                  INF432_MODO=local o con DW(modo="local").

Ningún notebook contiene rutas absolutas: todo es relativo a la raíz del repo.
Semilla fija del grupo: 47.
"""
from __future__ import annotations

import json
import os
import sqlite3
import sys
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
import pandas as pd

RAIZ = Path(__file__).resolve().parents[1]
FIG = RAIZ / "mineria" / "figuras"
PROC = RAIZ / "data" / "processed"
FIG.mkdir(parents=True, exist_ok=True)
PROC.mkdir(parents=True, exist_ok=True)
SEMILLA = 47

plt.rcParams.update({
    "figure.figsize": (10, 4.6), "figure.dpi": 110, "savefig.dpi": 150,
    "font.size": 10, "axes.titlesize": 12, "axes.labelsize": 10,
    "axes.grid": True, "grid.alpha": 0.3, "axes.spines.top": False,
    "axes.spines.right": False, "legend.frameon": False, "figure.autolayout": True,
})
COLOR = {"real": "#1f2937", "prophet": "#1d4ed8", "arima": "#b45309",
         "ref": "#059669", "ref2": "#9333ea", "train": "#94a3b8"}


class Stdev:
    """STDEV muestral para SQLite (SQL Server ya la trae)."""
    def __init__(self):
        self.v = []

    def step(self, x):
        if x is not None:
            self.v.append(float(x))

    def finalize(self):
        if len(self.v) < 2:
            return None
        m = sum(self.v) / len(self.v)
        return (sum((x - m) ** 2 for x in self.v) / (len(self.v) - 1)) ** 0.5


class DW:
    """Puerta única a la capa Oro."""

    def __init__(self, modo: str | None = None, servidor: str | None = None,
                 base: str = "INF432_PF_G47", usuario: str | None = None, clave: str | None = None):
        modo = modo or os.environ.get("INF432_MODO", "auto")
        self.base = base
        self.con = None
        if modo in ("auto", "sqlserver"):
            try:
                import pyodbc  # noqa: F401
                servidor = servidor or os.environ.get("INF432_SERVIDOR", "localhost")
                usuario = usuario or os.environ.get("INF432_USUARIO")
                clave = clave or os.environ.get("INF432_CLAVE")
                self.con = self._conectar_sqlserver(servidor, base, usuario, clave)
                self.modo = "sqlserver"
                self.O, self.C = "Oro.", "Control."
            except Exception as e:
                if modo == "sqlserver":
                    raise
                print(f"[DW] SQL Server no disponible ({type(e).__name__}). Se usa la réplica local.")
        if self.con is None:
            ruta = RAIZ / "tools" / "local" / "dw_gold_local.sqlite"
            if not ruta.exists():
                raise FileNotFoundError(
                    f"No existe {ruta}. Ejecute antes:  python tools/replica_local.py")
            self.con = sqlite3.connect(ruta)
            self.con.create_aggregate("STDEV", 1, Stdev)
            self.modo = "local"
            self.O, self.C = "", ""
        print(f"[DW] Modo: {self.modo} · base: {base if self.modo == 'sqlserver' else 'réplica SQLite'}")

    @staticmethod
    def _conectar_sqlserver(servidor, base, usuario, clave):
        import pyodbc
        drivers = [d for d in pyodbc.drivers() if "SQL Server" in d]
        if not drivers:
            raise RuntimeError("No hay driver ODBC de SQL Server instalado (ODBC Driver 17/18 for SQL Server).")
        driver = sorted(drivers)[-1]
        if usuario:
            cs = (f"DRIVER={{{driver}}};SERVER={servidor};DATABASE={base};UID={usuario};PWD={clave};"
                  "TrustServerCertificate=yes;Encrypt=no")
        else:
            cs = (f"DRIVER={{{driver}}};SERVER={servidor};DATABASE={base};Trusted_Connection=yes;"
                  "TrustServerCertificate=yes;Encrypt=no")
        return pyodbc.connect(cs, autocommit=True)

    # ---------------- lectura ----------------
    def leer(self, sql: str) -> pd.DataFrame:
        sql = sql.replace("{O}", self.O).replace("{C}", self.C)
        return pd.read_sql(sql, self.con)

    def vista(self, nombre: str) -> pd.DataFrame:
        return self.leer(f"SELECT * FROM {{O}}{nombre}")

    def parametros(self) -> dict:
        df = self.leer("SELECT clave, valor FROM {C}parametro")
        return dict(zip(df.clave, df.valor))

    # ---------------- escritura de resultados ----------------
    def registrar_corrida(self, codigo, algoritmo, version, decision, serie=None,
                          horizonte=None, parametros=None, metricas=None, notas=None) -> int:
        pj = json.dumps(parametros or {}, ensure_ascii=False)[:1000]
        mj = json.dumps(metricas or {}, ensure_ascii=False)[:1000]
        if self.modo == "sqlserver":
            cur = self.con.cursor()
            cur.execute("""DECLARE @k INT;
                EXEC Oro.usp_registrar_corrida @codigo_corrida=?, @algoritmo=?, @version=?, @decision=?,
                     @serie=?, @semilla=?, @horizonte=?, @parametros=?, @metricas=?, @notas=?, @corrida_key=@k OUTPUT;
                SELECT @k;""", codigo, algoritmo, version, decision, serie, SEMILLA, horizonte, pj, mj, notas)
            row = cur.fetchone()
            while row is None and cur.nextset():
                row = cur.fetchone()
            k = int(row[0]); cur.close()
            return k
        cur = self.con.execute("SELECT corrida_key FROM dim_corrida_modelo WHERE codigo_corrida=?", (codigo,))
        r = cur.fetchone()
        if r:
            k = int(r[0])
            self.con.execute("""UPDATE dim_corrida_modelo SET algoritmo=?, version=?, decision=?, serie=?,
                fecha_entrenamiento=datetime('now'), semilla=?, horizonte=?, parametros=?, metricas=?, notas=?
                WHERE corrida_key=?""", (algoritmo, version, decision, serie, SEMILLA, horizonte, pj, mj, notas, k))
        else:
            k = int(self.con.execute("SELECT COALESCE(MAX(corrida_key),0)+1 FROM dim_corrida_modelo WHERE corrida_key > 0").fetchone()[0])
            self.con.execute("""INSERT INTO dim_corrida_modelo (corrida_key, codigo_corrida, algoritmo, version,
                decision, serie, fecha_entrenamiento, semilla, horizonte, parametros, metricas, notas)
                VALUES (?,?,?,?,?,?,datetime('now'),?,?,?,?,?)""",
                             (k, codigo, algoritmo, version, decision, serie, SEMILLA, horizonte, pj, mj, notas))
        self.con.commit()
        return k

    def limpiar(self, codigo: str) -> None:
        if self.modo == "sqlserver":
            self.con.cursor().execute("EXEC Oro.usp_limpiar_resultados @codigo_corrida=?", codigo)
            return
        r = self.con.execute("SELECT corrida_key FROM dim_corrida_modelo WHERE codigo_corrida=?", (codigo,)).fetchone()
        if r:
            for t in ("fact_pronostico", "fact_segmento_producto", "fact_score_cliente"):
                self.con.execute(f"DELETE FROM {t} WHERE corrida_key=?", (r[0],))
        self.con.commit()

    def insertar(self, tabla: str, df: pd.DataFrame) -> int:
        if df.empty:
            return 0
        d = df.copy()
        for c in d.columns:
            if pd.api.types.is_datetime64_any_dtype(d[c]):
                d[c] = d[c].dt.strftime("%Y-%m-%d")
        d = d.astype(object).where(pd.notna(d), None)
        cols = list(d.columns)
        if self.modo == "sqlserver":
            sql = (f"INSERT INTO Oro.{tabla} (" + ",".join(cols) + ") VALUES ("
                   + ",".join("?" * len(cols)) + ")")
            cur = self.con.cursor()
            cur.fast_executemany = True
            cur.executemany(sql, d.values.tolist())
            cur.close()
        else:
            pk = {"fact_pronostico": "pronostico_key", "fact_segmento_producto": "segmento_key",
                  "fact_score_cliente": "score_key"}[tabla]
            base = int(self.con.execute(f"SELECT COALESCE(MAX({pk}),0) FROM {tabla}").fetchone()[0])
            d.insert(0, pk, range(base + 1, base + 1 + len(d)))
            sql = (f"INSERT INTO {tabla} (" + ",".join(d.columns) + ") VALUES ("
                   + ",".join("?" * len(d.columns)) + ")")
            self.con.executemany(sql, d.values.tolist())
            self.con.commit()
        return len(d)

    def fecha_key(self, fechas) -> list[int]:
        """Resuelve la clave sustituta de dim_fecha para una lista de fechas."""
        f = pd.to_datetime(pd.Series(fechas)).dt.strftime("%Y-%m-%d")
        df = self.leer("SELECT fecha_key, fecha FROM {O}dim_fecha")
        mapa = dict(zip(df.fecha.astype(str).str[:10], df.fecha_key))
        return [int(mapa.get(x, -1)) for x in f]

    def cerrar(self):
        try:
            self.con.close()
        except Exception:
            pass


def metricas_pronostico(real, pred) -> dict:
    real = np.asarray(real, dtype=float)
    pred = np.asarray(pred, dtype=float)
    ok = real != 0
    return {
        "rmse": float(np.sqrt(np.mean((real - pred) ** 2))),
        "mae": float(np.mean(np.abs(real - pred))),
        "mape_pct": float(np.mean(np.abs((real[ok] - pred[ok]) / real[ok])) * 100),
        "smape_pct": float(np.mean(2 * np.abs(real - pred) / (np.abs(real) + np.abs(pred))) * 100),
        "sesgo": float(np.mean(pred - real)),
    }


def _sin_titulo_superior(ruta):
    """Quita la banda del título superior del PNG.

    Los notebooks titulan cada figura para poder leerlas sueltas, pero el informe y
    las diapositivas ya ponen su propio epígrafe numerado. Si se dejara el título
    dentro de la imagen habría dos numeraciones distintas para la misma figura.
    Se recorta solo la primera banda de texto, hasta el primer hueco en blanco.
    """
    import numpy as np
    from PIL import Image
    img = Image.open(ruta)
    g = np.array(img.convert("L"))
    tinta = (g < 200).sum(axis=1)
    con = np.where(tinta > 2)[0]
    if len(con) == 0:
        return
    top = int(con[0])
    corte, run = None, 0
    for y in range(top, min(g.shape[0], int(g.shape[0] * 0.20))):
        if tinta[y] <= 2:
            run += 1
            if run >= 6:
                corte = y - run + 1
                break
        else:
            run = 0
    if corte and corte > top:
        img.crop((0, corte, img.width, img.height)).save(ruta)


def guardar_fig(nombre: str, fig=None):
    f = fig or plt.gcf()
    ruta = FIG / nombre
    f.savefig(ruta, bbox_inches="tight", facecolor="white")
    _sin_titulo_superior(ruta)
    print(f"[figura] {ruta.relative_to(RAIZ)}")
    return ruta


def guardar_json(nombre: str, obj):
    ruta = PROC / nombre
    ruta.write_text(json.dumps(obj, indent=2, ensure_ascii=False, default=str), encoding="utf-8")
    print(f"[datos] {ruta.relative_to(RAIZ)}")
    return ruta


def cabecera(titulo: str):
    print("=" * 78)
    print(f" {titulo}")
    print(" INF432 · Proyecto final · Grupo 47 · semilla 47")
    print("=" * 78)
