# -*- coding: utf-8 -*-
"""
INF432 · Proyecto final · Grupo 47
tools/05_generar_powerbi.py · genera el kit de Power BI.

Qué produce
-----------
1. `powerbi/datos_paginas/*.csv`: el agregado EXACTO que muestra cada página,
   leído de la capa Oro. Sirve para comprobar que el .pbix muestra lo mismo.
2. `powerbi/paginas/pagina_N.png`: maqueta de referencia de cada página, dibujada
   con los datos reales de Oro.
3. `powerbi/INF432_PF_G47_Informes.pdf`: las 6 páginas juntas.

El archivo .pbix NO se puede generar fuera de Power BI Desktop (es un formato
binario propietario). Por eso el kit incluye el código M, las medidas DAX, el
mapa de relaciones y la especificación visual de cada página: construir el
.pbix siguiendo `powerbi/LEEME_PRIMERO.md` toma unos 30 minutos.

Uso:  python tools/05_generar_powerbi.py            (réplica local)
      INF432_MODO=sqlserver python tools/05_generar_powerbi.py
"""
from __future__ import annotations

import sys
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
import pandas as pd
from matplotlib.backends.backend_pdf import PdfPages

RAIZ = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(RAIZ / "mineria"))
from importlib import import_module

comun = import_module("00_comun")
DW, COLOR = comun.DW, comun.COLOR
PBI = RAIZ / "powerbi"
DAT = PBI / "datos_paginas"
PAG = PBI / "paginas"
for d in (DAT, PAG):
    d.mkdir(parents=True, exist_ok=True)

AZUL, VERDE, AMBAR, MORADO, GRIS = "#1d4ed8", "#059669", "#b45309", "#9333ea", "#64748b"
plt.rcParams.update({"figure.dpi": 110, "savefig.dpi": 150, "font.size": 9,
                     "axes.titlesize": 11, "axes.spines.top": False, "axes.spines.right": False,
                     "axes.grid": True, "grid.alpha": 0.25, "figure.autolayout": False})


def miles(v, _=None):
    return f"{v/1000:,.0f} k"


def pagina(titulo, subtitulo, decision):
    fig = plt.figure(figsize=(16, 9))
    fig.patch.set_facecolor("#f8fafc")
    fig.text(0.035, 0.955, titulo, fontsize=20, fontweight="bold", color="#0f172a")
    fig.text(0.035, 0.925, subtitulo, fontsize=11, color=GRIS)
    fig.text(0.035, 0.898, f"Decisión que apoya: {decision}", fontsize=10, color=AZUL, fontweight="bold")
    fig.text(0.035, 0.022, "INF432 · Proyecto final · Grupo 47 · fuente: capa Oro de INF432_PF_G47 · "
                           "maqueta de referencia con datos reales", fontsize=8, color=GRIS)
    return fig


def tarjeta(fig, x, y, w, h, valor, etiqueta, color=AZUL):
    ax = fig.add_axes([x, y, w, h]); ax.set_axis_off()
    ax.add_patch(plt.Rectangle((0, 0), 1, 1, facecolor="white", edgecolor="#e2e8f0", lw=1.2,
                               transform=ax.transAxes, zorder=0))
    ax.text(0.06, 0.60, valor, fontsize=21, fontweight="bold", color=color, transform=ax.transAxes)
    ax.text(0.06, 0.24, etiqueta, fontsize=9.5, color=GRIS, transform=ax.transAxes)
    return ax


def main() -> int:
    dw = DW()
    q = dw.leer

    detalle = q("""SELECT f.anio, f.mes, f.anio_mes, f.mes_inicio, c.canal_corto, t.territory_name, t.zona_comercial,
                          p.categoria, SUM(v.venta_neta) AS venta_neta, SUM(v.margen_bruto) AS margen_bruto,
                          SUM(v.cantidad) AS unidades, COUNT(DISTINCT v.sales_order_id) AS pedidos,
                          COUNT(DISTINCT v.cliente_key) AS clientes
                   FROM {O}fact_venta_detalle v
                   JOIN {O}dim_fecha f ON f.fecha_key = v.fecha_pedido_key
                   JOIN {O}dim_canal c ON c.canal_key = v.canal_key
                   JOIN {O}dim_territorio t ON t.territorio_key = v.territorio_key
                   JOIN {O}dim_producto p ON p.producto_key = v.producto_key
                   GROUP BY f.anio, f.mes, f.anio_mes, f.mes_inicio, c.canal_corto, t.territory_name,
                            t.zona_comercial, p.categoria""")
    detalle.to_csv(DAT / "p1_ventas_mes_canal_territorio.csv", index=False)

    # ---------------------------------------------------------------- página 1
    venta = detalle.venta_neta.sum(); margen = detalle.margen_bruto.sum()
    pedidos = int(q("SELECT COUNT(*) FROM {O}fact_venta_pedido").iloc[0, 0])
    clientes = int(q("SELECT COUNT(DISTINCT cliente_key) FROM {O}fact_venta_detalle").iloc[0, 0])
    meta = q("SELECT SUM(meta_ingresos) m, SUM(venta_real) r FROM {O}vw_cumplimiento_meta").iloc[0]
    cumpl = meta.r / meta.m
    fig = pagina("1 · Resumen gerencial", "Cómo va el negocio y qué decide la gerencia esta semana",
                 "D1 (compras), D2 (cumplimiento de metas)")
    tarjeta(fig, 0.035, 0.76, 0.175, 0.115, f"USD {venta/1e6:,.2f} M", "Venta neta acumulada")
    tarjeta(fig, 0.225, 0.76, 0.175, 0.115, f"{margen/venta*100:,.2f} %", "Margen bruto sobre venta", VERDE)
    tarjeta(fig, 0.415, 0.76, 0.175, 0.115, f"{pedidos:,}", "Pedidos", AMBAR)
    tarjeta(fig, 0.605, 0.76, 0.175, 0.115, f"{clientes:,}", "Clientes con compra", MORADO)
    tarjeta(fig, 0.795, 0.76, 0.175, 0.115, f"{cumpl*100:,.1f} %", "Cumplimiento del plan comercial", AZUL)

    mes = detalle.groupby("mes_inicio")[["venta_neta", "margen_bruto"]].sum().reset_index()
    mes["mes_inicio"] = pd.to_datetime(mes.mes_inicio)
    ax = fig.add_axes([0.05, 0.40, 0.55, 0.30])
    ax.plot(mes.mes_inicio, mes.venta_neta, color=AZUL, lw=2)
    ax.fill_between(mes.mes_inicio, mes.venta_neta, color=AZUL, alpha=0.12)
    ax.set_title("Venta neta por mes (todos los canales)"); ax.yaxis.set_major_formatter(miles)
    ax.tick_params(axis="x", rotation=30)

    terr = detalle.groupby("territory_name").venta_neta.sum().sort_values(ascending=True).tail(10)
    ax = fig.add_axes([0.68, 0.40, 0.29, 0.30])
    ax.barh(terr.index, terr.values, color=VERDE)
    ax.set_title("Top 10 territorios por venta"); ax.xaxis.set_major_formatter(miles)

    can = detalle.groupby("canal_corto").venta_neta.sum()
    ax = fig.add_axes([0.05, 0.09, 0.24, 0.24])
    ax.pie(can.values, labels=[f"{i}\n{v/1e6:,.1f} M" for i, v in can.items()],
           colors=[AZUL, AMBAR, GRIS][:len(can)], autopct="%1.1f%%", textprops={"fontsize": 9})
    ax.set_title("Participación por canal"); ax.grid(False)

    zon = detalle.groupby("zona_comercial")[["venta_neta", "margen_bruto"]].sum()
    ax = fig.add_axes([0.36, 0.09, 0.28, 0.24])
    ax.bar(zon.index.str.replace("Zona ", "").str.replace(" - ", "\n"), zon.venta_neta, color=AZUL, label="Venta")
    ax.bar(zon.index.str.replace("Zona ", "").str.replace(" - ", "\n"), zon.margen_bruto, color=VERDE, label="Margen")
    ax.set_title("Venta y margen por zona comercial"); ax.yaxis.set_major_formatter(miles); ax.legend(fontsize=8)

    cat = detalle.groupby("categoria").venta_neta.sum().sort_values(ascending=False)
    ax = fig.add_axes([0.70, 0.09, 0.27, 0.24])
    ax.bar(cat.index, cat.values, color=MORADO)
    ax.set_title("Venta por categoría"); ax.yaxis.set_major_formatter(miles)
    ax.tick_params(axis="x", rotation=20)
    fig.savefig(PAG / "pagina_1.png", facecolor=fig.get_facecolor()); plt.close(fig)

    # ---------------------------------------------------------------- página 2
    prod = dw.vista("vw_productos_metricas").sort_values("venta_neta_12m", ascending=False)
    prod.to_csv(DAT / "p2_productos.csv", index=False)
    fig = pagina("2 · Tiempo y producto", "Qué se vende, cuándo y qué productos sostienen el ingreso",
                 "D4 (política de inventario y surtido)")
    tarjeta(fig, 0.035, 0.76, 0.175, 0.115, f"{len(prod)}", "Productos con venta en 12 meses")
    top20 = prod.head(int(len(prod) * 0.2)).venta_neta_12m.sum() / prod.venta_neta_12m.sum()
    tarjeta(fig, 0.225, 0.76, 0.175, 0.115, f"{top20*100:,.1f} %", "Venta que aporta el 20 % superior", VERDE)
    tarjeta(fig, 0.415, 0.76, 0.175, 0.115, f"{prod.margen_pct.mean()*100:,.1f} %", "Margen porcentual medio", AMBAR)
    tarjeta(fig, 0.605, 0.76, 0.175, 0.115, f"{(prod.cobertura_semanas < 2).sum()}", "Productos con quiebre inminente", "#dc2626")
    tarjeta(fig, 0.795, 0.76, 0.175, 0.115, f"{(prod.cobertura_semanas > 26).sum()}", "Productos con exceso de stock", MORADO)

    ax = fig.add_axes([0.05, 0.40, 0.55, 0.30])
    piv = detalle.pivot_table(index="mes_inicio", columns="categoria", values="venta_neta", aggfunc="sum").fillna(0)
    piv.index = pd.to_datetime(piv.index)
    for col, color in zip(piv.columns, [AZUL, VERDE, AMBAR, MORADO]):
        ax.plot(piv.index, piv[col], lw=1.8, label=col, color=color)
    ax.set_title("Venta mensual por categoría"); ax.yaxis.set_major_formatter(miles)
    ax.legend(fontsize=8, ncol=2); ax.tick_params(axis="x", rotation=30)

    ax = fig.add_axes([0.68, 0.40, 0.29, 0.30])
    t10 = prod.head(10).iloc[::-1]
    ax.barh([f"{n[:26]}" for n in t10.product_name], t10.venta_neta_12m, color=AZUL)
    ax.set_title("Top 10 productos (12 meses)"); ax.xaxis.set_major_formatter(miles)
    ax.tick_params(axis="y", labelsize=7)

    ax = fig.add_axes([0.05, 0.09, 0.40, 0.24])
    acum = prod.venta_neta_12m.cumsum() / prod.venta_neta_12m.sum()
    ax.plot(np.arange(1, len(prod) + 1) / len(prod) * 100, acum * 100, color=AZUL, lw=2)
    ax.axhline(80, color="#dc2626", ls="--", lw=1); ax.axvline(20, color=GRIS, ls=":", lw=1)
    ax.set_xlabel("% de productos (ordenados por venta)"); ax.set_ylabel("% de venta acumulada")
    ax.set_title("Curva de Pareto del surtido"); ax.legend(["Acumulado", "80 %"], fontsize=8)

    ax = fig.add_axes([0.53, 0.09, 0.44, 0.24])
    est = detalle.groupby("mes").venta_neta.sum()
    ax.bar(est.index, est.values, color=VERDE)
    ax.set_xticks(range(1, 13)); ax.set_xlabel("Mes del año"); ax.yaxis.set_major_formatter(miles)
    ax.set_title("Estacionalidad: venta acumulada por mes del año")
    fig.savefig(PAG / "pagina_2.png", facecolor=fig.get_facecolor()); plt.close(fig)

    # ---------------------------------------------------------------- página 3
    cli = dw.vista("vw_clientes_rfm")
    cli.to_csv(DAT / "p3_clientes_rfm.csv", index=False)
    fig = pagina("3 · Clientes y geografía", "Quién compra, dónde y con qué valor", "D3 (campaña de retención)")
    tarjeta(fig, 0.035, 0.76, 0.175, 0.115, f"{len(cli):,}", "Clientes con historia al corte")
    tarjeta(fig, 0.225, 0.76, 0.175, 0.115, f"USD {cli.monto.mean():,.0f}", "Valor medio por cliente", VERDE)
    tarjeta(fig, 0.415, 0.76, 0.175, 0.115, f"{cli.recencia_dias.median():,.0f} d", "Recencia mediana", AMBAR)
    tarjeta(fig, 0.605, 0.76, 0.175, 0.115, f"{(cli.frecuencia > 1).mean()*100:,.1f} %", "Clientes recurrentes", MORADO)
    tarjeta(fig, 0.795, 0.76, 0.175, 0.115, f"{cli.pais.nunique()}", "Países atendidos", AZUL)

    ax = fig.add_axes([0.05, 0.40, 0.42, 0.30])
    pa = cli.groupby("pais").monto.sum().sort_values(ascending=True)
    ax.barh(pa.index, pa.values, color=AZUL); ax.set_title("Valor acumulado por país")
    ax.xaxis.set_major_formatter(miles)

    ax = fig.add_axes([0.55, 0.40, 0.42, 0.30])
    sc = ax.scatter(cli.recencia_dias, cli.monto.clip(upper=60000), s=6, alpha=0.25, color=VERDE)
    ax.set_xlabel("Recencia (días desde la última compra)"); ax.set_ylabel("Valor del cliente (USD)")
    ax.set_title("Mapa RFM: recencia × valor"); ax.yaxis.set_major_formatter(miles)

    ax = fig.add_axes([0.05, 0.09, 0.42, 0.24])
    dec = pd.qcut(cli.monto.rank(method="first"), 10, labels=False) + 1
    dv = cli.groupby(dec).monto.sum()
    ax.bar(dv.index, dv.values, color=MORADO)
    ax.set_xlabel("Decil de valor (10 = mayor)"); ax.yaxis.set_major_formatter(miles)
    ax.set_title("Concentración del valor por decil de cliente")

    ax = fig.add_axes([0.55, 0.09, 0.42, 0.24])
    tp = cli.groupby("tipo_cliente").size()
    ax.bar(tp.index, tp.values, color=AMBAR); ax.set_title("Clientes por tipo")
    ax.tick_params(axis="x", rotation=15)
    fig.savefig(PAG / "pagina_3.png", facecolor=fig.get_facecolor()); plt.close(fig)

    # ---------------------------------------------------------------- página 4
    serie = dw.vista("vw_serie_semanal_online").sort_values("semana_inicio")
    pron = q("SELECT * FROM {O}fact_pronostico")
    pron.to_csv(DAT / "p4_pronosticos.csv", index=False)
    comp = pd.read_csv(RAIZ / "data" / "processed" / "comparacion_pronosticos.csv")
    fig = pagina("4 · Pronóstico de la demanda Online", "Cuánto se espera vender y con qué incertidumbre",
                 "D1 (cuánto comprar y cuánta capacidad preparar)")
    pr = pron[(pron.modelo == "PROPHET") & (pron.tipo == "FUTURO")]
    tarjeta(fig, 0.035, 0.76, 0.175, 0.115, f"{len(serie)}", "Semanas de la serie")
    tarjeta(fig, 0.225, 0.76, 0.175, 0.115, f"{comp.iloc[0].mape_pct:,.2f} %", "MAPE del modelo elegido (prueba)", VERDE)
    tarjeta(fig, 0.415, 0.76, 0.175, 0.115, f"USD {pr.yhat.sum()/1e6:,.2f} M", "Venta esperada a 8 semanas", AZUL)
    tarjeta(fig, 0.605, 0.76, 0.175, 0.115, f"USD {pr.yhat_lo95.sum()/1e6:,.2f} M", "Piso del intervalo 95 %", AMBAR)
    tarjeta(fig, 0.795, 0.76, 0.175, 0.115, f"USD {pr.yhat_hi95.sum()/1e6:,.2f} M", "Techo del intervalo 95 %", MORADO)

    ax = fig.add_axes([0.05, 0.38, 0.92, 0.32])
    s = serie.copy(); s["ds"] = pd.to_datetime(s.semana_inicio)
    ax.plot(s.ds, s.venta_neta, color="#94a3b8", lw=1.2, label="Real histórico")
    for modelo, color in [("PROPHET", AZUL), ("ARIMA", AMBAR), ("REFERENCIA", VERDE)]:
        d = pron[(pron.modelo == modelo) & (pron.tipo.isin(["PRUEBA", "FUTURO"]))].copy()
        d["ds"] = pd.to_datetime(d.semana_inicio); d = d.sort_values("ds")
        ax.plot(d.ds, d.yhat, color=color, lw=2, label=modelo.title())
        if modelo == "PROPHET":
            ax.fill_between(d.ds, d.yhat_lo95, d.yhat_hi95, color=color, alpha=0.18, label="Intervalo 95 %")
    ax.axvline(pd.to_datetime(serie.semana_inicio.iloc[-12]), color="#dc2626", ls=":", lw=1)
    ax.set_title("Pronóstico: prueba (12 semanas) y horizonte de decisión (8 semanas)")
    ax.yaxis.set_major_formatter(miles); ax.legend(fontsize=8, ncol=5)

    ax = fig.add_axes([0.05, 0.09, 0.44, 0.22])
    ax.barh(comp.modelo, comp.mape_pct, color=[AZUL, VERDE, AMBAR, MORADO][:len(comp)])
    ax.invert_yaxis(); ax.set_xlabel("MAPE en prueba (%)"); ax.set_title("Comparación de los cuatro modelos")
    ax.tick_params(axis="y", labelsize=7)

    ax = fig.add_axes([0.55, 0.10, 0.42, 0.20]); ax.axis("off")
    filas = [[r.modelo[:34], f"{r.rmse:,.0f}", f"{r.mape_pct:,.2f}"] for r in comp.itertuples()]
    tb = ax.table(cellText=filas, colLabels=["Modelo", "RMSE (USD)", "MAPE %"],
                  cellLoc="left", loc="center", colWidths=[0.56, 0.24, 0.20])
    tb.auto_set_font_size(False); tb.set_fontsize(8.5); tb.scale(1, 1.5)
    ax.set_title("Tabla de comparación (misma prueba para todos)")
    fig.savefig(PAG / "pagina_4.png", facecolor=fig.get_facecolor()); plt.close(fig)

    # ---------------------------------------------------------------- página 5
    cm = dw.vista("vw_cumplimiento_meta")
    cm.to_csv(DAT / "p5_cumplimiento.csv", index=False)
    fig = pagina("5 · Cumplimiento del plan comercial", "Meta contra venta real por territorio y zona",
                 "D2 (dónde reforzar el equipo comercial y el marketing)")
    tarjeta(fig, 0.035, 0.76, 0.175, 0.115, f"USD {cm.meta_ingresos.sum()/1e6:,.2f} M", "Meta del período")
    tarjeta(fig, 0.225, 0.76, 0.175, 0.115, f"USD {cm.venta_real.sum()/1e6:,.2f} M", "Venta real del período", VERDE)
    tarjeta(fig, 0.415, 0.76, 0.175, 0.115, f"{cm.venta_real.sum()/cm.meta_ingresos.sum()*100:,.1f} %", "Cumplimiento global", AZUL)
    bajo = cm[cm.cumplimiento < 1]
    tarjeta(fig, 0.605, 0.76, 0.175, 0.115, f"{len(bajo)}", "Territorio-mes bajo la meta", "#dc2626")
    tarjeta(fig, 0.795, 0.76, 0.175, 0.115, f"USD {cm.presupuesto_marketing.sum():,.0f}", "Presupuesto de marketing", MORADO)

    ax = fig.add_axes([0.05, 0.40, 0.55, 0.30])
    mm = cm.groupby("anio_mes")[["meta_ingresos", "venta_real"]].sum()
    ax.plot(mm.index, mm.meta_ingresos, "o--", color=GRIS, label="Meta")
    ax.plot(mm.index, mm.venta_real, "o-", color=AZUL, label="Venta real")
    ax.set_title("Meta y venta real por mes"); ax.yaxis.set_major_formatter(miles)
    ax.legend(fontsize=8); ax.tick_params(axis="x", rotation=45, labelsize=8)

    ax = fig.add_axes([0.68, 0.40, 0.29, 0.30])
    tt = cm.groupby("territory_name").apply(lambda d: d.venta_real.sum() / d.meta_ingresos.sum(), include_groups=False)
    tt = tt.sort_values()
    ax.barh(tt.index, tt.values * 100, color=[("#dc2626" if v < 1 else VERDE) for v in tt.values])
    ax.axvline(100, color="k", ls="--", lw=1); ax.set_xlabel("Cumplimiento (%)")
    ax.set_title("Cumplimiento por territorio"); ax.tick_params(axis="y", labelsize=8)

    ax = fig.add_axes([0.05, 0.09, 0.44, 0.24])
    zz = cm.groupby("zona_comercial")[["meta_ingresos", "venta_real"]].sum()
    x = np.arange(len(zz)); w = 0.38
    ax.bar(x - w / 2, zz.meta_ingresos, w, color=GRIS, label="Meta")
    ax.bar(x + w / 2, zz.venta_real, w, color=AZUL, label="Real")
    ax.set_xticks(x); ax.set_xticklabels([i.replace("Zona ", "").replace(" - ", "\n") for i in zz.index], fontsize=8)
    ax.yaxis.set_major_formatter(miles); ax.set_title("Meta y real por zona"); ax.legend(fontsize=8)

    ax = fig.add_axes([0.55, 0.09, 0.42, 0.24]); ax.axis("off")
    peores = cm.nsmallest(8, "cumplimiento")[["territory_name", "anio_mes", "meta_ingresos", "venta_real", "cumplimiento"]]
    filas = [[r.territory_name[:16], r.anio_mes, f"{r.meta_ingresos:,.0f}", f"{r.venta_real:,.0f}", f"{r.cumplimiento*100:,.0f} %"]
             for r in peores.itertuples()]
    tb = ax.table(cellText=filas, colLabels=["Territorio", "Mes", "Meta", "Real", "Cumpl."],
                  cellLoc="left", loc="center", colWidths=[0.30, 0.17, 0.20, 0.20, 0.13])
    tb.auto_set_font_size(False); tb.set_fontsize(8); tb.scale(1, 1.4)
    ax.set_title("Los 8 territorio-mes más alejados de la meta")
    fig.savefig(PAG / "pagina_5.png", facecolor=fig.get_facecolor()); plt.close(fig)

    # ---------------------------------------------------------------- página 6
    seg = q("SELECT * FROM {O}fact_segmento_producto")
    sco = q("SELECT * FROM {O}fact_score_cliente")
    seg.to_csv(DAT / "p6_segmentos.csv", index=False)
    sco.to_csv(DAT / "p6_scores.csv", index=False)
    lift = pd.read_csv(RAIZ / "data" / "processed" / "arbol_lift_deciles.csv")
    fig = pagina("6 · Resultados de minería: segmentos y recompra", "Los otros dos algoritmos, ya dentro del DW",
                 "D4 (política por segmento) y D3 (a quién contactar)")
    tarjeta(fig, 0.035, 0.76, 0.175, 0.115, f"{seg.cluster_id.nunique()}", "Segmentos de producto (k-means)")
    tarjeta(fig, 0.225, 0.76, 0.175, 0.115, f"{len(seg)}", "Productos segmentados", VERDE)
    tarjeta(fig, 0.415, 0.76, 0.175, 0.115, f"{len(sco):,}", "Clientes con probabilidad de recompra", AMBAR)
    tarjeta(fig, 0.605, 0.76, 0.175, 0.115, f"{lift.iloc[0].lift:,.2f}x", "Lift del primer decil", MORADO)
    tarjeta(fig, 0.795, 0.76, 0.175, 0.115, f"{lift.captura_acumulada.iloc[2]*100:,.1f} %", "Recompradores en el top 30 %", AZUL)

    ax = fig.add_axes([0.05, 0.40, 0.44, 0.30])
    ps = seg.groupby("etiqueta_segmento").agg(v=("venta_neta_12m", "sum"), m=("margen_pct", "mean"))
    ax.bar([i.split(" · ")[0] for i in ps.index], ps.v, color=AZUL)
    ax.set_ylabel("Venta 12 meses (USD)"); ax.yaxis.set_major_formatter(miles)
    ax2 = ax.twinx(); ax2.plot([i.split(" · ")[0] for i in ps.index], ps.m * 100, "o-", color="#dc2626")
    ax2.set_ylabel("Margen %", color="#dc2626"); ax2.grid(False)
    ax.set_title("Venta y margen por segmento de producto")

    ax = fig.add_axes([0.55, 0.40, 0.42, 0.30])
    ax.bar(lift.decil, lift.tasa_recompra * 100, color=VERDE)
    ax.axhline(sco.clase_real.mean() * 100, color="#dc2626", ls="--", label="Base")
    ax.set_xlabel("Decil de probabilidad (1 = más probable)"); ax.set_ylabel("Tasa de recompra (%)")
    ax.set_title("Lift por decil: a quién contactar primero"); ax.legend(fontsize=8)

    ax = fig.add_axes([0.05, 0.09, 0.44, 0.24])
    cs = seg.groupby("etiqueta_segmento").cobertura_semanas.median()
    ax.barh([i[:34] for i in cs.index], cs.values, color=AMBAR)
    ax.set_xlabel("Cobertura mediana (semanas)"); ax.set_title("Cobertura de stock por segmento")
    ax.tick_params(axis="y", labelsize=8)

    ax = fig.add_axes([0.55, 0.09, 0.42, 0.24])
    ax.hist(sco.prob_recompra, bins=30, color=MORADO)
    ax.set_xlabel("Probabilidad de recompra a 90 días"); ax.set_ylabel("Clientes")
    ax.set_title("Distribución del score de recompra")
    fig.savefig(PAG / "pagina_6.png", facecolor=fig.get_facecolor()); plt.close(fig)

    # ---------------------------------------------------------------- PDF único
    pdf = PBI / "INF432_PF_G47_Informes.pdf"
    with PdfPages(pdf) as pp:
        for i in range(1, 7):
            img = plt.imread(PAG / f"pagina_{i}.png")
            f = plt.figure(figsize=(16, 9)); ax = f.add_axes([0, 0, 1, 1]); ax.imshow(img); ax.axis("off")
            pp.savefig(f); plt.close(f)
        d = pp.infodict()
        d["Title"] = "INF432 · Proyecto final · Grupo 47 · Informes (6 páginas)"
        d["Author"] = "Torres Alaniz Dussan Faridh; Yesenia Alison Canaviri Mamani; Cesar Augusto Silva Serrate"
        d["Subject"] = "Maqueta de referencia de las 6 páginas del informe de Power BI, con datos reales de la capa Oro"
    print(f"[pdf] {pdf.relative_to(RAIZ)}")
    print(f"[png] 6 páginas en {PAG.relative_to(RAIZ)}")
    print(f"[csv] agregados en {DAT.relative_to(RAIZ)}")
    dw.cerrar()
    return 0


if __name__ == "__main__":
    sys.exit(main())
