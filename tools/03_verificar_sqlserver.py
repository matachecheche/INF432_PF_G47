# -*- coding: utf-8 -*-
"""
INF432 · Proyecto final · Grupo 47
tools/03_verificar_sqlserver.py · compara el SQL Server real contra las cifras
verificadas por la réplica local (`data/processed/cifras_control_esperadas.json`).

Es la prueba de que el DW construido en SQL Server reproduce EXACTAMENTE los
números del informe. Sale con código 0 si todo coincide, 1 si hay diferencias.

Uso:
    python tools/03_verificar_sqlserver.py --servidor localhost
    python tools/03_verificar_sqlserver.py --servidor localhost --usuario sa --clave "..."
    python tools/03_verificar_sqlserver.py --local          # verifica la réplica SQLite
    python tools/03_verificar_sqlserver.py --local --sellar-mineria
        # actualiza en el JSON las cifras de las tablas de minería (que la réplica
        # crea vacías y que llenan los notebooks) y verifica en la misma corrida
"""
from __future__ import annotations

import argparse
import json
import sqlite3
import sys
from pathlib import Path

import pandas as pd

RAIZ = Path(__file__).resolve().parents[1]
ESPERADO = RAIZ / "data" / "processed" / "cifras_control_esperadas.json"
SALIDA = RAIZ / "data" / "processed" / "verificacion_sqlserver.csv"


class Stdev:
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


def conectar_local():
    """La réplica local persiste Oro en SQLite; Bronce y Plata quedan registrados en
    Control.cifra_control (no se duplican como tablas). Se anexa Control para poder
    verificar las tres capas con la misma evidencia que publica la bitácora."""
    con = sqlite3.connect(RAIZ / "tools" / "local" / "dw_gold_local.sqlite")
    con.create_aggregate("STDEV", 1, Stdev)
    con.execute("ATTACH DATABASE ? AS ctrl", (str(RAIZ / "tools" / "local" / "control_local.sqlite"),))
    return con, "", ""


def conectar_sql(args):
    from conexion_odbc import conectar as conectar_odbc
    con, _driver, servidor = conectar_odbc(args.servidor, args.base, args.usuario, args.clave,
                                           getattr(args, "driver", None))
    args.servidor = servidor
    return con, "Oro.", "Control."


def main() -> int:
    from consola import utf8
    utf8()
    ap = argparse.ArgumentParser()
    ap.add_argument("--servidor", default="localhost")
    ap.add_argument("--base", default="INF432_PF_G47")
    ap.add_argument("--usuario", default=None)
    ap.add_argument("--clave", default=None)
    ap.add_argument("--local", action="store_true")
    ap.add_argument("--sellar-mineria", action="store_true",
                    help="toma del DW el conteo de las tablas de minería y lo guarda en el JSON")
    args = ap.parse_args()

    esp = json.loads(ESPERADO.read_text(encoding="utf-8"))
    con, O, C = conectar_local() if args.local else conectar_sql(args)
    print(f"[verificacion] modo {'local (réplica SQLite)' if args.local else 'SQL Server ' + args.servidor}")

    # Las tablas de resultados de minería las crea la réplica vacías y las llenan los
    # notebooks; con --sellar-mineria se toma su conteo real como cifra esperada.
    if args.sellar_mineria:
        for t in ("dim_corrida_modelo", "fact_pronostico", "fact_segmento_producto", "fact_score_cliente"):
            q = f"SELECT COUNT_BIG(*) FROM {{O}}{t}".replace("{O}", O)
            if args.local:
                q = q.replace("COUNT_BIG(", "COUNT(")      # SQLite no tiene COUNT_BIG
            v = int(pd.read_sql(q, con).iloc[0, 0])
            esp["oro_filas"][t] = v
            print(f"[sellar] {t} = {v}")
        ESPERADO.write_text(json.dumps(esp, ensure_ascii=False, indent=2), encoding="utf-8")

    filas = []

    ULT = "(SELECT MAX(carga_id) FROM ctrl.carga)"

    def ctrl_cifra(capa, tabla, campo="filas_cargadas"):
        return (f"SELECT {campo} FROM ctrl.cifra_control WHERE capa='{capa}' "
                f"AND tabla='{tabla}' AND carga_id={ULT}")

    def check(grupo, nombre, esperado, sql, tol=0.0, sql_local=None):
        try:
            q = (sql_local if (args.local and sql_local) else sql).replace("{O}", O).replace("{C}", C)
            if args.local:
                q = q.replace("COUNT_BIG(", "COUNT(").replace("TRY_CONVERT(", "CAST(")
            real = pd.read_sql(q, con).iloc[0, 0]
        except Exception as e:                                  # noqa: BLE001
            filas.append(dict(grupo=grupo, verificacion=nombre, esperado=esperado,
                              obtenido=f"ERROR: {str(e)[:60]}", estado="ERROR"))
            return
        if real is None:
            ok = False
        elif isinstance(esperado, (int, float)) and isinstance(real, (int, float)):
            ok = abs(float(real) - float(esperado)) <= tol
        else:
            ok = str(real) == str(esperado)
        filas.append(dict(grupo=grupo, verificacion=nombre, esperado=esperado, obtenido=real,
                          estado="OK" if ok else "DIFERENCIA"))

    for tabla, n in esp["bronce_filas"].items():
        nom = tabla if tabla in ("plan_metas", "feriados_us") else f"aw_{tabla}"
        check("BRONCE", f"filas {nom}", n, f"SELECT COUNT_BIG(*) FROM Bronce.{nom}",
              sql_local=ctrl_cifra("BRONCE", nom))
    for tabla, n in esp["plata_filas"].items():
        check("PLATA", f"filas {tabla}", n, f"SELECT COUNT_BIG(*) FROM Plata.{tabla}",
              sql_local=ctrl_cifra("PLATA", tabla))
    for tabla, n in esp["oro_filas"].items():
        check("ORO", f"filas {tabla}", n, f"SELECT COUNT_BIG(*) FROM {{O}}{tabla}")

    check("IMPORTES", "LineTotal en Bronce", esp["suma_linetotal_bronce"],
          "SELECT SUM(TRY_CONVERT(DECIMAL(19,4), LineTotal)) FROM Bronce.aw_SalesOrderDetail",
          tol=0.05, sql_local=ctrl_cifra("PLATA", "sales_order_detail", "suma_origen"))
    check("IMPORTES", "line_total en Plata", esp["suma_linetotal_plata"],
          "SELECT SUM(line_total) FROM Plata.sales_order_detail",
          tol=0.05, sql_local=ctrl_cifra("PLATA", "sales_order_detail", "suma_destino"))
    check("IMPORTES", "venta_neta en Oro", esp["suma_ventaneta_oro"],
          "SELECT SUM(venta_neta) FROM {O}fact_venta_detalle", tol=0.05)
    check("IMPORTES", "margen_bruto en Oro", esp["suma_margen_oro"],
          "SELECT SUM(margen_bruto) FROM {O}fact_venta_detalle", tol=0.05)
    check("IMPORTES", "total_due en Plata", esp["suma_totaldue_plata"],
          "SELECT SUM(total_due) FROM Plata.sales_order_header",
          tol=0.05, sql_local="SELECT SUM(total_pedido) FROM {O}fact_venta_pedido")
    check("IMPORTES", "sub_total en Oro", esp["suma_subtotal_oro"],
          "SELECT SUM(sub_total) FROM {O}fact_venta_pedido", tol=0.05)

    check("SERIE", "semanas de la serie", esp["serie_semanas"], "SELECT COUNT(*) FROM {O}vw_serie_semanal_online")
    check("SERIE", "venta total de la serie", esp["serie_venta_total"], "SELECT SUM(venta_neta) FROM {O}vw_serie_semanal_online", tol=0.05)
    check("SERIE", "primera semana", esp["serie_desde"][:10], "SELECT MIN(semana_inicio) FROM {O}vw_serie_semanal_online")
    check("SERIE", "ultima semana", esp["serie_hasta"][:10], "SELECT MAX(semana_inicio) FROM {O}vw_serie_semanal_online")
    check("CLIENTES", "clientes con etiqueta", esp["clientes_etiqueta"], "SELECT COUNT(*) FROM {O}vw_clientes_etiqueta")
    # clase_real es BIT: T-SQL no admite SUM(bit), hay que convertir a INT.
    check("CLIENTES", "recompradores (90 dias)", esp["clientes_recompradores"],
          "SELECT SUM(CAST(clase_real AS INT)) FROM {O}vw_clientes_etiqueta")
    check("PRODUCTOS", "productos con metricas", esp["productos_metricas"], "SELECT COUNT(*) FROM {O}vw_productos_metricas")
    check("METAS", "filas de metas", esp["metas_filas"], "SELECT COUNT(*) FROM {O}vw_cumplimiento_meta")
    check("METAS", "suma de metas", esp["metas_suma"], "SELECT SUM(meta_ingresos) FROM {O}vw_cumplimiento_meta", tol=0.05)
    # Control.rechazo_plata es una tabla de auditoria: conserva TODAS las cargas.
    # Sin el filtro por la ultima carga PLATA saldria la suma del historial (p. ej.
    # 698 tras cinco ejecuciones) en lugar de los 14 de esta carga. P2 y P4 ya
    # filtraban igual.
    check("CALIDAD", "rechazos totales de Plata", esp["rechazos_total"],
          "SELECT COUNT(*) FROM Control.rechazo_plata WHERE carga_id = "
          "(SELECT MAX(carga_id) FROM Control.carga WHERE proceso = 'PLATA')",
          sql_local=f"SELECT COUNT(*) FROM ctrl.rechazo_plata WHERE carga_id={ULT}")

    check("MINERIA", "corridas registradas (incluye miembro -1)", esp["oro_filas"]["dim_corrida_modelo"],
          "SELECT COUNT(*) FROM {O}dim_corrida_modelo")
    check("MINERIA", "filas de pronostico", esp["oro_filas"]["fact_pronostico"],
          "SELECT COUNT(*) FROM {O}fact_pronostico")
    check("MINERIA", "productos segmentados", esp["oro_filas"]["fact_segmento_producto"],
          "SELECT COUNT(*) FROM {O}fact_segmento_producto")
    check("MINERIA", "clientes con score", esp["oro_filas"]["fact_score_cliente"],
          "SELECT COUNT(*) FROM {O}fact_score_cliente")
    check("MINERIA", "modelos de pronostico comparados", 4,
          "SELECT COUNT(DISTINCT modelo) FROM {O}fact_pronostico")

    res = pd.DataFrame(filas)
    res.to_csv(SALIDA, index=False, encoding="utf-8")
    con.close()
    malos = res[res.estado != "OK"]
    print("\n" + "=" * 78)
    print(res.to_string(index=False))
    print("=" * 78)
    print(f"Verificaciones: {len(res)} · OK: {(res.estado == 'OK').sum()} · con diferencia: {len(malos)}")
    print("RESULTADO:", "PASS · el DW reproduce las cifras del informe" if len(malos) == 0 else "REVISAR")
    print(f"Detalle: {SALIDA.relative_to(RAIZ)}")
    return 0 if len(malos) == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
