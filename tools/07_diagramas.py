# -*- coding: utf-8 -*-
"""
INF432 · Proyecto final · Grupo 47
tools/07_diagramas.py · diagramas del informe (arquitectura, estrella, ETL, bus).
Salida: docs/figuras/*.png
"""
from __future__ import annotations

import sys
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import FancyBboxPatch, FancyArrowPatch

RAIZ = Path(__file__).resolve().parents[1]
FIG = RAIZ / "docs" / "figuras"
FIG.mkdir(parents=True, exist_ok=True)

AZUL, VERDE, AMBAR, MORADO, GRIS, ROJO = "#1d4ed8", "#059669", "#b45309", "#9333ea", "#475569", "#dc2626"
plt.rcParams.update({"font.size": 9, "figure.dpi": 120, "savefig.dpi": 170})


def caja(ax, x, y, w, h, texto, color, fs=9, fc=None):
    ax.add_patch(FancyBboxPatch((x, y), w, h, boxstyle="round,pad=0.012,rounding_size=0.02",
                                facecolor=fc or "white", edgecolor=color, lw=1.6))
    ax.text(x + w / 2, y + h / 2, texto, ha="center", va="center", fontsize=fs, color="#0f172a")


def flecha(ax, x1, y1, x2, y2, color=GRIS, estilo="-|>", lw=1.6):
    ax.add_patch(FancyArrowPatch((x1, y1), (x2, y2), arrowstyle=estilo, mutation_scale=14,
                                 color=color, lw=lw, shrinkA=2, shrinkB=2))


def arquitectura():
    fig, ax = plt.subplots(figsize=(13, 6.4)); ax.set_xlim(0, 13); ax.set_ylim(0, 6.4); ax.axis("off")
    ax.text(0.1, 6.05, "Arquitectura del sistema de soporte a la decisión · Grupo 47",
            fontsize=13, fontweight="bold")
    # fuentes
    caja(ax, 0.15, 4.35, 2.3, 0.72, "Fuente 1 · AdventureWorks OLTP\n18 archivos TSV · 25 MB", AZUL, 8.5)
    caja(ax, 0.15, 3.45, 2.3, 0.72, "Fuente 2 · Plan comercial\nXLSX + CSV · 134 filas", VERDE, 8.5)
    caja(ax, 0.15, 2.55, 2.3, 0.72, "Fuente 3 · Feriados EE. UU.\nCSV · 60 filas (2022-2026)", AMBAR, 8.5)
    ax.text(1.3, 2.25, "data/raw/ · SHA-256 en MANIFIESTO", ha="center", fontsize=7.5, color=GRIS)
    # bronce
    caja(ax, 3.0, 2.5, 2.2, 2.6, "", "#94a3b8", fc="#f1f5f9")
    ax.text(4.1, 4.85, "BRONCE", ha="center", fontsize=11, fontweight="bold", color=GRIS)
    ax.text(4.1, 4.3, "20 tablas\nNVARCHAR(500)\nsin transformar", ha="center", fontsize=8.5)
    ax.text(4.1, 3.35, "usp_cargar_bronce\nBULK INSERT\nKEEPIDENTITY", ha="center", fontsize=8, color=AZUL)
    ax.text(4.1, 2.75, "18 TSV + 2 fuentes", ha="center", fontsize=7.5, color=GRIS)
    # plata
    caja(ax, 5.7, 2.5, 2.2, 2.6, "", "#94a3b8", fc="#f1f5f9")
    ax.text(6.8, 4.85, "PLATA", ha="center", fontsize=11, fontweight="bold", color=GRIS)
    ax.text(6.8, 4.3, "20 tablas tipadas\n33 reglas de calidad\ndeduplicación", ha="center", fontsize=8.5)
    ax.text(6.8, 3.35, "usp_cargar_plata\nfull refresh\nDELETE hijo→padre", ha="center", fontsize=8, color=AZUL)
    ax.text(6.8, 2.75, "14 filas rechazadas", ha="center", fontsize=7.5, color=ROJO)
    # oro
    caja(ax, 8.4, 2.5, 2.3, 2.6, "", "#94a3b8", fc="#eff6ff")
    ax.text(9.55, 4.85, "ORO", ha="center", fontsize=11, fontweight="bold", color=AZUL)
    ax.text(9.55, 4.3, "13 dimensiones\n9 hechos · 6 vistas\nSCD1 + SCD2", ha="center", fontsize=8.5)
    ax.text(9.55, 3.35, "usp_cargar_dimensiones\nusp_cargar_hechos\nMERGE / IDENTITY", ha="center", fontsize=8, color=AZUL)
    ax.text(9.55, 2.75, "modelo estrella", ha="center", fontsize=7.5, color=GRIS)
    # consumidores
    caja(ax, 11.15, 4.05, 1.7, 1.05, "Python\n4 notebooks\nProphet · ARIMA\nk-means · árbol", MORADO, 8)
    caja(ax, 11.15, 2.6, 1.7, 1.05, "Power BI\n6 páginas\nsolo capa Oro", VERDE, 8)
    # control
    caja(ax, 3.0, 0.9, 7.7, 1.0, "", "#94a3b8", fc="#fff7ed")
    ax.text(6.85, 1.62, "ESQUEMA CONTROL", ha="center", fontsize=10, fontweight="bold", color=AMBAR)
    ax.text(6.85, 1.2, "carga · cifra_control · rechazo_plata · bitacora_etl · parametro", ha="center", fontsize=8.5)
    for x in (4.1, 6.8, 9.55):
        flecha(ax, x, 2.5, x, 1.95, AMBAR, "-|>", 1.2)
    flecha(ax, 2.45, 3.9, 3.0, 3.9); flecha(ax, 5.2, 3.9, 5.7, 3.9); flecha(ax, 7.9, 3.9, 8.4, 3.9)
    flecha(ax, 10.7, 4.55, 11.15, 4.55, MORADO); flecha(ax, 10.7, 3.1, 11.15, 3.1, VERDE)
    flecha(ax, 11.15, 4.25, 10.72, 3.6, MORADO, "-|>", 1.3)
    ax.text(11.0, 3.95, "escribe\nresultados", fontsize=7, color=MORADO, ha="center")
    ax.text(0.15, 0.35, "Reconstrucción completa: sql/ejecutar_todo.sql (SQLCMD) o python tools/02_cargar_dw.py · "
                        "verificación: tools/03_verificar_sqlserver.py", fontsize=8, color=GRIS)
    fig.savefig(FIG / "arquitectura.png", bbox_inches="tight", facecolor="white"); plt.close(fig)


def estrella():
    fig, ax = plt.subplots(figsize=(13, 8.5)); ax.set_xlim(0, 13); ax.set_ylim(0, 8.5); ax.axis("off")
    ax.text(0.15, 8.15, "Modelo estrella de la capa Oro · 9 hechos y 13 dimensiones", fontsize=13, fontweight="bold")
    ax.text(0.15, 7.82, "Grano del hecho principal: una fila por línea de pedido (sales_order_detail_id)", fontsize=9, color=GRIS)
    cx, cy, cw, ch = 5.0, 4.15, 3.0, 1.45
    caja(ax, cx, cy, cw, ch, "fact_venta_detalle\n121 317 filas\nventa_neta · margen_bruto\ncantidad · importe_descuento", AZUL, 9, "#eff6ff")
    arriba = [(0.3, "dim_fecha\n2 923 · feriados"), (3.5, "dim_producto\n505 · SCD2"),
              (6.7, "dim_cliente\n19 821 · SCD1"), (9.9, "dim_territorio\n11 · conformada")]
    for x, t in arriba:
        caja(ax, x, 6.5, 2.8, 0.85, t, VERDE, 8.5)
        flecha(ax, x + 1.4, 6.5, cx + cw / 2, cy + ch, "#94a3b8", "-|>", 1.0)
    laterales = [(0.3, 5.05, "dim_canal\n3"), (0.3, 3.65, "dim_vendedor\n18"),
                 (10.1, 5.05, "dim_oferta\n17"), (10.1, 3.65, "dim_estado_pedido\n7")]
    for x, y, t in laterales:
        caja(ax, x, y, 2.6, 0.8, t, VERDE, 8.5)
        flecha(ax, x + (2.6 if x < 5 else 0), y + 0.4, cx if x < 5 else cx + cw, cy + ch / 2, "#94a3b8", "-|>", 1.0)
    abajo = [(3.5, "dim_envio\n6"), (6.7, "dim_moneda\n106")]
    for x, t in abajo:
        caja(ax, x, 2.55, 2.8, 0.8, t, VERDE, 8.5)
        flecha(ax, x + 1.4, 3.35, cx + cw / 2, cy, "#94a3b8", "-|>", 1.0)
    caja(ax, 0.3, 1.35, 5.6, 1.0, "", MORADO, fc="#faf5ff")
    ax.text(3.1, 2.1, "dim_corrida_modelo · 7 corridas (catálogo de modelos)", ha="center", fontsize=9, color=MORADO, fontweight="bold")
    ax.text(3.1, 1.65, "fact_pronostico 366 · fact_segmento_producto 207 · fact_score_cliente 5 909",
            ha="center", fontsize=8.2, color=MORADO)
    caja(ax, 6.3, 1.35, 6.4, 1.0, "", AMBAR, fc="#fffbeb")
    ax.text(9.5, 2.1, "Otros hechos y dimensiones del mismo modelo", ha="center", fontsize=9, color=AMBAR, fontweight="bold")
    ax.text(9.5, 1.72, "fact_venta_pedido 31 465 · fact_motivo_pedido 27 647\n"
                       "fact_meta_ventas 120 · fact_cuota_vendedor 163\n"
                       "fact_inventario_snapshot 1 069 · dim_ubicacion 15 · dim_motivo 11",
            ha="center", va="center", fontsize=7.6, color="#0f172a", linespacing=1.5)
    ax.text(0.15, 0.75, "Todas las dimensiones tienen miembro desconocido −1. Claves sustitutas IDENTITY en todos los hechos.\n"
                        "dim_territorio es la dimensión conformada: une la base operacional (fuente 1) con el plan comercial (fuente 2).",
            fontsize=8.5, color=GRIS)
    fig.savefig(FIG / "modelo_estrella.png", bbox_inches="tight", facecolor="white"); plt.close(fig)


def etl():
    fig, ax = plt.subplots(figsize=(13, 4.6)); ax.set_xlim(0, 13); ax.set_ylim(0, 4.6); ax.axis("off")
    ax.text(0.1, 4.25, "Flujo ETL y puntos de control · idempotencia garantizada", fontsize=13, fontweight="bold")
    pasos = [
        (0.2, "1 · Bronce", "BULK INSERT de 20 archivos\nNVARCHAR(500), sin transformar\nDELETE previo → recarga completa", AZUL),
        (3.4, "2 · Plata", "TRY_CONVERT + LTRIM/UPPER\n33 reglas G/C/P/H/D/I/M/F\nROW_NUMBER dedup · rechazos a Control", VERDE),
        (6.6, "3 · Oro dimensiones", "dim_fecha generada + feriados\nSCD2 producto (SHA2_256)\nSCD1 resto (MERGE) · miembro −1", AMBAR),
        (9.8, "4 · Oro hechos", "Lookup de claves sustitutas\nCOALESCE(..., −1)\nconciliación de importes", MORADO),
    ]
    for x, t, d, c in pasos:
        caja(ax, x, 1.55, 2.9, 1.9, "", c, fc="#f8fafc")
        ax.text(x + 1.45, 3.15, t, ha="center", fontsize=10, fontweight="bold", color=c)
        ax.text(x + 1.45, 2.3, d, ha="center", fontsize=8.2)
        if x < 9:
            flecha(ax, x + 2.9, 2.5, x + 3.4, 2.5)
    caja(ax, 0.2, 0.35, 12.5, 0.85, "", "#94a3b8", fc="#fff7ed")
    ax.text(6.45, 0.95, "Control.cifra_control en cada paso: filas leídas · rechazadas · cargadas · suma origen · suma destino · diferencia",
            ha="center", fontsize=8.6, color=AMBAR)
    ax.text(6.45, 0.6, "Dos cargas completas seguidas → 62 tablas comparadas → 0 diferencias (prueba P1)", ha="center", fontsize=8.6)
    fig.savefig(FIG / "flujo_etl.png", bbox_inches="tight", facecolor="white"); plt.close(fig)


def decisiones():
    fig, ax = plt.subplots(figsize=(13, 4.2)); ax.set_xlim(0, 13); ax.set_ylim(0, 4.2); ax.axis("off")
    ax.text(0.1, 3.85, "De la capa Oro a la decisión: qué algoritmo alimenta qué página", fontsize=13, fontweight="bold")
    filas = [
        ("D1 · Cuánto comprar", "Jefe de Compras · semanal", "Prophet + ARIMA\nvs. 2 referencias", "fact_pronostico", "Página 4", AZUL),
        ("D2 · Dónde reforzar ventas", "Gerente Comercial · mensual", "SQL C1/C6\nmeta vs. real", "fact_meta_ventas", "Página 5", VERDE),
        ("D3 · A quién contactar", "Jefe de Marketing · mensual", "Árbol de decisión\nrecompra 90 días", "fact_score_cliente", "Página 6", AMBAR),
        ("D4 · Qué política de stock", "Jefe de Almacén · semanal", "k-means k=4\n+ ABC y cobertura", "fact_segmento_producto", "Página 6", MORADO),
    ]
    for i, (d, dec, alg, tabla, pag, c) in enumerate(filas):
        y = 2.85 - i * 0.72
        caja(ax, 0.2, y, 2.9, 0.6, d, c, 9, "#f8fafc")
        caja(ax, 3.3, y, 2.5, 0.6, dec, GRIS, 8.5)
        caja(ax, 6.0, y, 2.4, 0.6, alg, c, 8.5)
        caja(ax, 8.6, y, 2.6, 0.6, tabla, c, 8.5)
        caja(ax, 11.4, y, 1.4, 0.6, pag, GRIS, 8.5)
        flecha(ax, 3.1, y + 0.3, 3.3, y + 0.3, "#94a3b8", "-|>", 1)
        flecha(ax, 5.8, y + 0.3, 6.0, y + 0.3, "#94a3b8", "-|>", 1)
        flecha(ax, 8.4, y + 0.3, 8.6, y + 0.3, "#94a3b8", "-|>", 1)
        flecha(ax, 11.2, y + 0.3, 11.4, y + 0.3, "#94a3b8", "-|>", 1)
    fig.savefig(FIG / "mapa_decisiones.png", bbox_inches="tight", facecolor="white"); plt.close(fig)


if __name__ == "__main__":
    arquitectura(); estrella(); etl(); decisiones()
    print("Diagramas generados en docs/figuras/: arquitectura, modelo_estrella, flujo_etl, mapa_decisiones")
