# -*- coding: utf-8 -*-
"""
INF432 · Proyecto final · Grupo 47
tools/06_consultas_local.py · ejecuta el EQUIVALENTE de C1..C7 sobre la réplica.

Para qué sirve
--------------
Las consultas oficiales son T-SQL (`sql/04_consultas/`) y usan ROLLUP, CUBE y
GROUPING_ID, que SQLite no implementa. Este script reproduce su misma lógica
(ROLLUP y CUBE como UNION ALL de los niveles de agregación; las funciones de
ventana sí existen en SQLite) para poder mostrar los resultados en el informe
y verificarlos sin SQL Server.

Los resultados se guardan en `data/processed/consultas/C*.csv`.

Uso:  python tools/06_consultas_local.py
"""
from __future__ import annotations

import sys
from pathlib import Path

import pandas as pd

RAIZ = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(RAIZ / "mineria"))
from importlib import import_module

comun = import_module("00_comun")
DW = comun.DW
OUT = RAIZ / "data" / "processed" / "consultas"
OUT.mkdir(parents=True, exist_ok=True)
DESDE, HASTA = "2024-06-01", "2025-05-31"


def main() -> int:
    dw = DW()
    q = dw.leer
    resumen = []

    # ------------------------------------------------------------------ C1
    base = f"""
        SELECT t.zona_comercial, t.territory_name, p.categoria,
               SUM(v.venta_neta) AS venta_neta, SUM(v.margen_bruto) AS margen_bruto
        FROM {{O}}fact_venta_detalle v
        JOIN {{O}}dim_territorio t ON t.territorio_key = v.territorio_key
        JOIN {{O}}dim_producto   p ON p.producto_key   = v.producto_key
        JOIN {{O}}dim_fecha      f ON f.fecha_key      = v.fecha_pedido_key
        WHERE f.fecha BETWEEN '{DESDE}' AND '{HASTA}'
        GROUP BY """
    niveles = []
    for grupo, etiqueta in [("t.zona_comercial, t.territory_name, p.categoria", 0),
                            ("t.zona_comercial, t.territory_name", 1),
                            ("t.zona_comercial", 3),
                            ("", 7)]:
        sql = base + (grupo if grupo else "1=1")
        d = q(sql)
        if 0 == etiqueta:
            d["nivel"] = 0
        elif etiqueta == 1:
            d["categoria"] = ">> Subtotal territorio"; d["nivel"] = 1
        elif etiqueta == 3:
            d["territory_name"] = ">> Subtotal zona"; d["categoria"] = ">> Subtotal zona"; d["nivel"] = 3
        else:
            d["zona_comercial"] = ">> TOTAL GENERAL"; d["territory_name"] = ">> TOTAL GENERAL"
            d["categoria"] = ">> TOTAL GENERAL"; d["nivel"] = 7
        niveles.append(d)
    c1 = pd.concat(niveles, ignore_index=True)
    total = c1.loc[c1.nivel == 7, "venta_neta"].iloc[0]
    c1["margen_pct"] = c1.margen_bruto / c1.venta_neta
    c1["pct_sobre_total"] = c1.venta_neta / total
    c1 = c1.sort_values(["nivel", "venta_neta"], ascending=[True, False])
    c1.to_csv(OUT / "C1_rollup.csv", index=False)
    resumen.append(("C1", "ROLLUP zona/territorio/categoría", len(c1),
                    f"Total del período: {total:,.2f} USD; margen {c1.loc[c1.nivel==7,'margen_pct'].iloc[0]*100:.2f} %"))

    # ------------------------------------------------------------------ C2
    c2 = q("""
        SELECT semana_inicio, venta_neta, pedidos,
               LAG(venta_neta, 1)  OVER (ORDER BY semana_inicio) AS venta_semana_anterior,
               LAG(venta_neta, 52) OVER (ORDER BY semana_inicio) AS venta_misma_semana_anio_anterior,
               AVG(venta_neta) OVER (ORDER BY semana_inicio ROWS BETWEEN 3 PRECEDING AND CURRENT ROW) AS media_movil_4,
               SUM(venta_neta) OVER (PARTITION BY substr(semana_inicio,1,4) ORDER BY semana_inicio
                                     ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS acumulado_anio,
               RANK() OVER (ORDER BY venta_neta DESC) AS ranking_semanal
        FROM {O}vw_serie_semanal_online ORDER BY semana_inicio""")
    c2["var_wow_pct"] = c2.venta_neta / c2.venta_semana_anterior - 1
    c2["var_yoy_pct"] = c2.venta_neta / c2.venta_misma_semana_anio_anterior - 1
    c2.to_csv(OUT / "C2_ventana_semanal.csv", index=False)
    ult = c2.iloc[-1]
    resumen.append(("C2", "LAG 1/52 + media móvil 4 + acumulado", len(c2),
                    f"Última semana {ult.semana_inicio}: {ult.venta_neta:,.0f} USD · "
                    f"YoY {ult.var_yoy_pct*100:+.1f} % · media móvil 4 {ult.media_movil_4:,.0f}"))

    # ------------------------------------------------------------------ C3
    c3 = q(f"""
        WITH agg AS (
            SELECT p.producto_key, p.product_number, p.product_name, p.categoria,
                   SUM(v.venta_neta) AS venta_neta, SUM(v.margen_bruto) AS margen_bruto,
                   SUM(v.cantidad) AS unidades
            FROM {{O}}fact_venta_detalle v
            JOIN {{O}}dim_producto p ON p.producto_key = v.producto_key
            JOIN {{O}}dim_fecha    f ON f.fecha_key = v.fecha_pedido_key
            WHERE f.fecha BETWEEN '{DESDE}' AND '{HASTA}'
            GROUP BY p.producto_key, p.product_number, p.product_name, p.categoria)
        SELECT product_number, product_name, categoria, unidades, venta_neta, margen_bruto,
               margen_bruto / venta_neta AS margen_pct,
               RANK()       OVER (ORDER BY margen_bruto DESC) AS ranking_margen,
               DENSE_RANK() OVER (ORDER BY categoria)         AS ranking_denso,
               NTILE(4)     OVER (ORDER BY margen_bruto DESC) AS cuartil_rentables,
               SUM(margen_bruto) OVER (ORDER BY margen_bruto DESC ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS margen_acumulado,
               SUM(margen_bruto) OVER (ORDER BY margen_bruto DESC ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW)
                 / SUM(margen_bruto) OVER () AS pct_acumulado
        FROM agg ORDER BY margen_bruto DESC LIMIT 30""")
    c3.to_csv(OUT / "C3_rank_productos.csv", index=False)
    resumen.append(("C3", "RANK / DENSE_RANK / NTILE / Pareto", len(c3),
                    f"Top 30 concentra {c3.pct_acumulado.iloc[-1]*100:.1f} % del margen; "
                    f"nº1 {c3.product_name.iloc[0]} ({c3.margen_bruto.iloc[0]:,.0f} USD)"))

    # ------------------------------------------------------------------ C4
    c4 = q("""
        WITH pedidos AS (
            SELECT v.cliente_key, f.fecha, v.total_pedido
            FROM {O}fact_venta_pedido v JOIN {O}dim_fecha f ON f.fecha_key = v.fecha_pedido_key
            WHERE v.cliente_key > 0),
        primera AS (
            SELECT cliente_key, MIN(fecha) AS primera_fecha, COUNT(*) AS total_pedidos,
                   SUM(total_pedido) AS monto FROM pedidos GROUP BY cliente_key),
        recompra AS (
            SELECT p.cliente_key, p.primera_fecha, p.total_pedidos, p.monto,
                   MAX(CASE WHEN julianday(x.fecha) - julianday(p.primera_fecha) BETWEEN 1 AND 365
                            THEN 1 ELSE 0 END) AS recompro_365
            FROM primera p JOIN pedidos x ON x.cliente_key = p.cliente_key
            GROUP BY p.cliente_key, p.primera_fecha, p.total_pedidos, p.monto),
        base AS (
            SELECT r.*, NTILE(10) OVER (ORDER BY monto DESC) AS decil_valor
            FROM recompra r WHERE primera_fecha <= '2024-05-31')
        SELECT decil_valor, COUNT(*) AS clientes, SUM(recompro_365) AS recompradores,
               CAST(SUM(recompro_365) AS REAL)/COUNT(*) AS tasa_recompra_pct,
               AVG(monto) AS monto_promedio, AVG(total_pedidos) AS pedidos_promedio,
               CAST(SUM(SUM(recompro_365)) OVER (ORDER BY decil_valor ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS REAL)
                 / SUM(COUNT(*)) OVER (ORDER BY decil_valor ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS tasa_acumulada_pct,
               SUM(COUNT(*)) OVER (ORDER BY decil_valor ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS clientes_acumulados
        FROM base GROUP BY decil_valor ORDER BY decil_valor""")
    c4.to_csv(OUT / "C4_cohortes_deciles.csv", index=False)
    resumen.append(("C4", "Cohortes + NTILE + ventana acumulada", len(c4),
                    f"Decil 1 recompra {c4.tasa_recompra_pct.iloc[0]*100:.1f} % vs decil 10 "
                    f"{c4.tasa_recompra_pct.iloc[-1]*100:.1f} %"))

    # ------------------------------------------------------------------ C5
    c5 = q("""
        WITH abc AS (
            SELECT m.*, SUM(venta_neta_12m) OVER (ORDER BY venta_neta_12m DESC
                     ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS venta_acumulada,
                   SUM(venta_neta_12m) OVER () AS venta_total
            FROM {O}vw_productos_metricas m)
        SELECT a.product_number, a.product_name, a.categoria, a.unidades_12m, a.venta_neta_12m,
               CASE WHEN a.venta_acumulada/a.venta_total <= 0.80 THEN 'A'
                    WHEN a.venta_acumulada/a.venta_total <= 0.95 THEN 'B' ELSE 'C' END AS clase_abc,
               a.semanas_activas, a.cv_demanda, a.demanda_semanal, a.stock_actual, a.cobertura_semanas,
               s.etiqueta_segmento, s.punto_reorden_sugerido,
               CASE WHEN a.cobertura_semanas IS NULL THEN 'Sin demanda'
                    WHEN a.cobertura_semanas < 2  THEN 'URGENTE: reponer esta semana'
                    WHEN a.cobertura_semanas < 6  THEN 'Reponer en el proximo ciclo'
                    WHEN a.cobertura_semanas > 26 THEN 'Exceso de stock'
                    ELSE 'Cobertura adecuada' END AS accion_sugerida
        FROM abc a
        LEFT JOIN {O}fact_segmento_producto s ON s.producto_key = a.producto_key
        ORDER BY a.venta_neta_12m DESC""")
    c5.to_csv(OUT / "C5_inventario_abc.csv", index=False)
    resumen.append(("C5", "ABC con ventana + unión con k-means", len(c5),
                    f"{(c5.clase_abc=='A').sum()} productos clase A; "
                    f"{(c5.accion_sugerida.str.startswith('URGENTE')).sum()} con quiebre inminente"))

    # ------------------------------------------------------------------ C6
    partes = []
    combos = [("c.canal_corto", "t.zona_comercial", "f.anio"), ("c.canal_corto", "t.zona_comercial"),
              ("c.canal_corto", "f.anio"), ("t.zona_comercial", "f.anio"),
              ("c.canal_corto",), ("t.zona_comercial",), ("f.anio",), ()]
    for k, cols in enumerate(combos):
        grupo = ", ".join(cols) if cols else "1=1"
        sel = ", ".join(cols) if cols else ""
        sql = f"""SELECT {sel + ',' if sel else ''} DATEPART_PLACEHOLDER
                    SUM(v.venta_neta) AS venta_neta, SUM(v.margen_bruto) AS margen_bruto,
                    SUM(v.cantidad) AS unidades
                 FROM {{O}}fact_venta_detalle v
                 JOIN {{O}}dim_canal c ON c.canal_key = v.canal_key
                 JOIN {{O}}dim_territorio t ON t.territorio_key = v.territorio_key
                 JOIN {{O}}dim_fecha f ON f.fecha_key = v.fecha_pedido_key
                 WHERE f.fecha BETWEEN '{DESDE}' AND '{HASTA}'
                 GROUP BY {grupo}, ((f.mes - 1) / 3 + 1)""".replace(
            "DATEPART_PLACEHOLDER", "((f.mes - 1) / 3 + 1) AS trimestre,")
        d = q(sql)
        for nombre, col in [("canal_corto", "canal"), ("zona_comercial", "zona_comercial"), ("anio", "anio")]:
            if nombre not in d.columns:
                d[nombre] = "TODOS"
        tiene = lambda x: any(x in c for c in cols)
        d["grouping_id"] = (0 if tiene("canal_corto") else 4) + (0 if tiene("zona_comercial") else 2) + (0 if tiene("anio") else 1)
        partes.append(d)
    c6 = pd.concat(partes, ignore_index=True)
    c6["periodo"] = c6.apply(lambda r: "TODOS" if r.anio == "TODOS" else f"{int(r.anio)}-T{int(r.trimestre)}", axis=1)
    c6["margen_pct"] = c6.margen_bruto / c6.venta_neta
    c6 = c6.rename(columns={"canal_corto": "canal"})
    c6 = c6[["canal", "zona_comercial", "periodo", "grouping_id", "venta_neta", "margen_bruto", "unidades", "margen_pct"]]
    c6 = c6.sort_values(["grouping_id", "canal", "zona_comercial", "periodo"])
    c6.to_csv(OUT / "C6_cube.csv", index=False)
    resumen.append(("C6", "CUBE + GROUPING_ID", len(c6),
                    f"{c6.grouping_id.nunique()} combinaciones de agregación"))

    # ------------------------------------------------------------------ C7
    c7 = q("""
        SELECT modelo, COUNT(*) AS semanas,
               SQRT(AVG((yhat - y_real)*(yhat - y_real))) AS rmse,
               AVG(ABS(yhat - y_real)/y_real)*100 AS mape_pct,
               AVG(CASE WHEN y_real BETWEEN yhat_lo95 AND yhat_hi95 THEN 1.0 ELSE 0.0 END) AS cobertura_ic95
        FROM {O}fact_pronostico WHERE tipo='PRUEBA' GROUP BY modelo ORDER BY rmse""")
    c7.to_csv(OUT / "C7_comparacion.csv", index=False)
    c7b = q("""
        SELECT modelo, COUNT(*) AS semanas, SUM(yhat) AS total_usd,
               SUM(yhat_lo95) AS piso_usd, SUM(yhat_hi95) AS techo_usd
        FROM {O}fact_pronostico WHERE tipo='FUTURO' GROUP BY modelo ORDER BY total_usd DESC""")
    c7b.to_csv(OUT / "C7_horizonte.csv", index=False)
    resumen.append(("C7", "Ventanas de error sobre los resultados de minería", len(c7),
                    f"Mejor modelo: {c7.modelo.iloc[0]} · MAPE {c7.mape_pct.iloc[0]:.2f} %"))

    res = pd.DataFrame(resumen, columns=["consulta", "tecnica", "filas", "resultado_principal"])
    res.to_csv(OUT / "resumen_consultas.csv", index=False)
    print(res.to_string(index=False))
    print(f"\nResultados en {OUT.relative_to(RAIZ)}")
    dw.cerrar()
    return 0


if __name__ == "__main__":
    sys.exit(main())
