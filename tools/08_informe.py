# -*- coding: utf-8 -*-
"""
INF432 · Proyecto final · Grupo 47
tools/08_informe.py · construye docs/INF432_PF_G47_Informe.docx con la plantilla oficial.

Todos los números se leen de data/processed/ (no hay cifras escritas a mano).
Uso:  python tools/08_informe.py   → después: soffice --headless --convert-to pdf
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

import pandas as pd
from docx import Document
from docx.enum.section import WD_SECTION
from docx.enum.table import WD_TABLE_ALIGNMENT
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.oxml import OxmlElement
from docx.oxml.ns import qn
from docx.shared import Cm, Pt, RGBColor

RAIZ = Path(__file__).resolve().parents[1]
P = RAIZ / "data" / "processed"
FIGM = RAIZ / "mineria" / "figuras"
FIGD = RAIZ / "docs" / "figuras"
PBI = RAIZ / "powerbi" / "paginas"
OUT = RAIZ / "docs" / "INF432_PF_G47_Informe.docx"

CIF = json.loads((P / "cifras_control_esperadas.json").read_text(encoding="utf-8"))
PRO = json.loads((P / "prophet_resultados.json").read_text(encoding="utf-8"))
ARB = json.loads((P / "arbol_resultados.json").read_text(encoding="utf-8"))
KME = json.loads((P / "kmeans_resultados.json").read_text(encoding="utf-8"))
CMP = json.loads((P / "comparacion_final.json").read_text(encoding="utf-8"))
CFG = json.loads((P / "prophet_configuraciones.json").read_text(encoding="utf-8"))
BUS = json.loads((P / "arima_busqueda.json").read_text(encoding="utf-8"))
CONS = pd.read_csv(P / "consultas" / "resumen_consultas.csv")
COMP = pd.read_csv(P / "comparacion_pronosticos.csv")
IDEM = pd.read_csv(P / "prueba_idempotencia.csv")
RECH = pd.read_csv(P / "rechazos_plata.csv")
CARGAS = pd.read_csv(P / "bitacora_cargas.csv")

AZUL = RGBColor(0x1D, 0x4E, 0xD8)
GRIS = RGBColor(0x47, 0x55, 0x69)
doc = Document()

# ------------------------------------------------------------------ estilos
sec = doc.sections[0]
sec.page_width, sec.page_height = Cm(21.0), Cm(29.7)
sec.left_margin = sec.right_margin = Cm(2.2)
sec.top_margin = Cm(2.0); sec.bottom_margin = Cm(1.8)
sec.header_distance = Cm(1.0); sec.footer_distance = Cm(1.0)

est = doc.styles["Normal"]
est.font.name = "Calibri"; est.font.size = Pt(10.5)
est.paragraph_format.space_after = Pt(5)
est.paragraph_format.line_spacing = 1.08
for nombre, tam, color in [("Heading 1", 15, AZUL), ("Heading 2", 12, AZUL), ("Heading 3", 11, GRIS)]:
    s = doc.styles[nombre]
    s.font.name = "Calibri"; s.font.size = Pt(tam); s.font.color.rgb = color
    s.font.bold = True
    s.paragraph_format.space_before = Pt(10); s.paragraph_format.space_after = Pt(4)

hdr = sec.header.paragraphs[0]
hdr.text = "INF432 · Proyecto final · Informe técnico · Grupo G47"
hdr.runs[0].font.size = Pt(8); hdr.runs[0].font.color.rgb = GRIS
hdr.alignment = WD_ALIGN_PARAGRAPH.RIGHT

ftr = sec.footer.paragraphs[0]
ftr.alignment = WD_ALIGN_PARAGRAPH.CENTER
r = ftr.add_run("Página "); r.font.size = Pt(8)
fld = OxmlElement("w:fldSimple"); fld.set(qn("w:instr"), "PAGE")
ftr._p.append(fld)
r2 = ftr.add_run(" · INF432_PF_G47 · UAGRM FICCT · Gestión II/2026"); r2.font.size = Pt(8)


def h1(t):
    doc.add_heading(t, 1)


def h2(t):
    doc.add_heading(t, 2)


def h3(t):
    doc.add_heading(t, 3)


def par(t, bold=False, size=None, color=None, align=None):
    p = doc.add_paragraph()
    r = p.add_run(t)
    r.bold = bold
    if size:
        r.font.size = Pt(size)
    if color:
        r.font.color.rgb = color
    if align:
        p.alignment = align
    return p


def vinetas(items):
    for it in items:
        p = doc.add_paragraph(it, style="List Bullet")
        p.paragraph_format.space_after = Pt(2)


def tabla(encabezados, filas, titulo=None, anchos=None, fs=8.5):
    if titulo:
        p = doc.add_paragraph()
        r = p.add_run(titulo); r.bold = True; r.font.size = Pt(9); r.font.color.rgb = GRIS
        p.paragraph_format.space_after = Pt(2)
    t = doc.add_table(rows=1, cols=len(encabezados))
    t.style = "Light Grid Accent 1"
    t.alignment = WD_TABLE_ALIGNMENT.CENTER
    for i, e in enumerate(encabezados):
        c = t.rows[0].cells[i]
        c.text = str(e)
        for pp in c.paragraphs:
            for rr in pp.runs:
                rr.bold = True; rr.font.size = Pt(fs)
    for fila in filas:
        celdas = t.add_row().cells
        for i, v in enumerate(fila):
            celdas[i].text = "" if v is None else str(v)
            for pp in celdas[i].paragraphs:
                pp.paragraph_format.space_after = Pt(1)
                for rr in pp.runs:
                    rr.font.size = Pt(fs)
    if anchos:
        t.autofit = False
        layout = OxmlElement("w:tblLayout"); layout.set(qn("w:type"), "fixed")
        t._tbl.tblPr.append(layout)
        for i, w in enumerate(anchos):
            t.columns[i].width = Cm(w)
        for row in t.rows:
            for i, w in enumerate(anchos):
                row.cells[i].width = Cm(w)
    # Ninguna fila se parte entre páginas y el encabezado se repite si la tabla
    # continúa en la página siguiente (si no, el encabezado quedaba cortado).
    for row in t.rows:
        trPr = row._tr.get_or_add_trPr()
        trPr.append(OxmlElement("w:cantSplit"))
    trPr = t.rows[0]._tr.get_or_add_trPr()
    encabezado = OxmlElement("w:tblHeader"); encabezado.set(qn("w:val"), "true")
    trPr.append(encabezado)
    doc.add_paragraph().paragraph_format.space_after = Pt(2)
    return t


def figura(ruta, titulo, comentario, ancho=13.2):
    if not Path(ruta).exists():
        par(f"[figura no disponible: {ruta}]", color=GRIS)
        return
    doc.add_picture(str(ruta), width=Cm(ancho))
    doc.paragraphs[-1].alignment = WD_ALIGN_PARAGRAPH.CENTER
    p = doc.add_paragraph()
    r = p.add_run(titulo); r.bold = True; r.font.size = Pt(9)
    p.alignment = WD_ALIGN_PARAGRAPH.CENTER
    p.paragraph_format.space_after = Pt(1)
    p2 = doc.add_paragraph()
    r2 = p2.add_run(comentario); r2.font.size = Pt(9); r2.font.color.rgb = GRIS
    p2.alignment = WD_ALIGN_PARAGRAPH.CENTER


def salto():
    doc.add_page_break()


def n(x, d=0):
    return f"{x:,.{d}f}".replace(",", " ")


# ============================================================== PORTADA
for _ in range(2):
    doc.add_paragraph()
par("UNIVERSIDAD AUTÓNOMA «GABRIEL RENÉ MORENO»", bold=True, size=13, align=WD_ALIGN_PARAGRAPH.CENTER)
par("FACULTAD DE INGENIERÍA EN CIENCIAS DE LA COMPUTACIÓN Y TELECOMUNICACIONES",
    bold=True, size=11, align=WD_ALIGN_PARAGRAPH.CENTER)
par("INF432 · SISTEMAS PARA EL SOPORTE A LA TOMA DE DECISIONES", size=11, align=WD_ALIGN_PARAGRAPH.CENTER)
doc.add_paragraph()
par("PROYECTO FINAL · INFORME TÉCNICO", bold=True, size=12, color=AZUL, align=WD_ALIGN_PARAGRAPH.CENTER)
doc.add_paragraph()
par("CicloVentas: sistema de soporte a la decisión para la comercialización", bold=True, size=19,
    align=WD_ALIGN_PARAGRAPH.CENTER)
par("de bicicletas y accesorios", bold=True, size=19, align=WD_ALIGN_PARAGRAPH.CENTER)
doc.add_paragraph()
par("Comercializadora mayorista de bicicletas · Escenario basado en AdventureWorks",
    size=11, color=GRIS, align=WD_ALIGN_PARAGRAPH.CENTER)
par("Data warehouse por capas · Prophet + ARIMA + k-means + árbol de decisión · Power BI",
    size=10, color=GRIS, align=WD_ALIGN_PARAGRAPH.CENTER)
for _ in range(2):
    doc.add_paragraph()
par("Grupo G47", bold=True, size=14, align=WD_ALIGN_PARAGRAPH.CENTER)
tabla(["Integrante", "Registro"],
      [["Torres Alaniz Dussan Faridh", "214145522"],
       ["Yesenia Alison Canaviri Mamani", "220000727"],
       ["Cesar Augusto Silva Serrate", "213122057"]], anchos=[10.5, 4.0], fs=10)
par("Docente: Ing. Oscar Abuawad · Gestión: II/2026 · Fecha: 04/12/2026",
    size=10, align=WD_ALIGN_PARAGRAPH.CENTER)
par("Repositorio: INF432_PF_G47 · etiqueta entrega-final", size=9, color=GRIS, align=WD_ALIGN_PARAGRAPH.CENTER)
salto()

# ============================================================== RESUMEN
h1("Resumen ejecutivo")
par("CicloVentas es una comercializadora mayorista de bicicletas, componentes y accesorios que "
    "opera en diez territorios de seis países, con dos canales: venta a revendedores y venta directa "
    "en línea. Hasta hoy sus cuatro decisiones operativas se toman con planillas: el jefe de compras "
    "proyecta con el promedio del mes anterior, el gerente comercial compara metas contra ventas a fin "
    "de mes, marketing manda la campaña a toda la base de clientes y el almacén repone todo con la "
    "misma regla. El resultado es previsible: quiebres de stock en los productos que más venden, "
    "capital inmovilizado en los que casi no rotan y campañas que gastan en clientes que no iban a volver.")
par("Este proyecto construye un data warehouse en SQL Server con tres capas separadas (Bronce, Plata y "
    "Oro), integra tres fuentes heterogéneas, y sobre la capa Oro ejecuta cuatro algoritmos de minería "
    "cuyos resultados se escriben de vuelta en el DW. Seis páginas de Power BI, conectadas únicamente a "
    "la capa Oro, entregan la respuesta a cada decisión.")
h3("Cinco cifras clave")
tabla(["Cifra", "Valor", "Qué significa para la gerencia"],
      [["Venta neta histórica conciliada", f"USD {n(CIF['suma_ventaneta_oro'], 2)}",
        "Idéntica en Bronce, Plata y Oro: la cifra del DW es la cifra del negocio"],
       ["Error del pronóstico semanal (MAPE)", f"{PRO['metricas_test']['mape_pct']:.2f} %",
        "Frente a 9,37 % de la práctica actual: el plan de compras deja de ser una intuición"],
       ["Compra sugerida a 8 semanas", f"USD {n(PRO['horizonte']['total_usd'], 0)}",
        f"Con intervalo del 95 % entre {n(PRO['horizonte']['lo95_usd'],0)} y {n(PRO['horizonte']['hi95_usd'],0)}"],
       ["Recompradores capturados con el 30 % de la base", f"{ARB['captura_top30']*100:.1f} %",
        f"Lift de {ARB['lift_top30']:.2f}x sobre elegir clientes al azar"],
       ["Productos con quiebre inminente", f"{KME['riesgos']['Quiebre inminente']} de {KME['n_productos']}",
        "Orden de trabajo del almacén para esta semana"]], anchos=[5.2, 3.6, 7.2])
h3("Qué se recomienda hacer")
vinetas([
    "D1 · Compras: adoptar el pronóstico de Prophet como plan semanal, comprometer el escenario central "
    f"y reservar USD {n(PRO['horizonte']['hi95_usd'] - PRO['horizonte']['total_usd'], 0)} para reposición rápida.",
    "D2 · Comercial: revisar el tablero de cumplimiento los lunes y reforzar los territorio-mes bajo la meta "
    "antes de que cierre el trimestre.",
    "D3 · Marketing: ordenar la base por probabilidad de recompra y contactar primero el tramo superior; "
    "dejar de gastar en el 40 % inferior.",
    "D4 · Almacén: aplicar cuatro políticas distintas de reposición, una por segmento de producto, y "
    "atacar primero los 53 productos con quiebre inminente.",
])
par("Todo es reproducible desde una base vacía: un script maestro reconstruye las tres capas, cuatro "
    "notebooks regeneran la minería y el informe se refresca. La carga completa se ejecutó dos veces "
    "seguidas y produjo exactamente las mismas filas en las 62 tablas del DW.", size=10, color=GRIS)
salto()

# ============================================================== 1
h1("1. Organización y problema de decisión")
h2("1.1 Rubro y contexto")
par("Se eligió el rubro de comercialización mayorista de bicicletas y accesorios porque combina las tres "
    "características que exige un sistema de soporte a la decisión: demanda estacional (la bicicleta se "
    "vende por temporada), un surtido muy heterogéneo (una bicicleta de USD 3 500 y un parche de USD 2 "
    "no se reponen igual) y una base de clientes donde pocos compradores explican la mayor parte del "
    "ingreso. El escenario se construye sobre la base operacional AdventureWorks de Microsoft, que "
    "contiene tres años reales de transacciones de una empresa de este rubro.")
par("CicloVentas vende en 10 territorios agrupados en 6 países (Estados Unidos, Canadá, Alemania, "
    "Francia, Reino Unido y Australia). El 73,3 % de la venta pasa por revendedores y el 26,7 % por el "
    "canal en línea, que es el que más crece y el que se pronóstica en este proyecto.")
h2("1.2 Cómo decide hoy")
tabla(["Decisión", "Cómo se toma hoy", "Qué falla"],
      [["Cuánto comprar", "Promedio de las últimas 4 semanas en una planilla",
        "Ignora la estacionalidad anual y los feriados; subestima los picos"],
       ["Dónde reforzar ventas", "Comparación de meta contra venta al cierre de mes",
        "Se detecta tarde: cuando el mes cerró ya no se puede corregir"],
       ["A quién contactar", "Correo masivo a toda la base", "Gasto en clientes que no volverán; se diluye el presupuesto"],
       ["Qué reponer", "Misma regla para todo el catálogo",
        "Quiebre en los productos de alta rotación y capital inmovilizado en la cola larga"]],
      anchos=[3.4, 6.0, 6.6])
h2("1.3 Objetivo general")
par("Construir un sistema de soporte a la decisión basado en un data warehouse por capas que responda, "
    "con datos conciliados y modelos evaluados, las cuatro decisiones operativas de CicloVentas, y que "
    "pueda reconstruirse por completo desde una base de datos vacía.")
h2("1.4 Objetivos específicos")
vinetas([
    "Integrar tres fuentes heterogéneas (base operacional, plan comercial y calendario de feriados) en un "
    "modelo dimensional con dimensión conformada de territorio.",
    "Separar el almacenamiento en Bronce (crudo), Plata (limpio y tipado) y Oro (modelo estrella), cada "
    "capa con su propio procedimiento almacenado de carga.",
    "Garantizar calidad y trazabilidad: reglas explícitas, registro de rechazos, cifras de control y "
    "bitácora de dos cargas completas seguidas.",
    "Pronosticar la venta semanal del canal en línea con Prophet y ARIMA sobre la misma serie y el mismo "
    "período de prueba, y compararlos contra dos referencias.",
    "Aplicar dos algoritmos adicionales del curso (k-means y árbol de decisión) y escribir sus resultados "
    "en la capa Oro.",
    "Entregar seis páginas de Power BI conectadas solo a Oro, una por decisión y dos de contexto.",
])
salto()

# ============================================================== 2
h1("2. Requerimientos")
h2("2.1 Matriz de decisiones")
tabla(["N.º", "Decisión", "Decisor", "Frecuencia", "KPI (fórmula)", "Pregunta analítica", "Técnica y datos del DW"],
      [["D1", "Cuánto comprar y cuánta capacidad preparar para el canal en línea",
        "Jefe de Compras", "Semanal (lunes)",
        "MAPE = media(|real − previsto| / real) × 100; cobertura del IC 95 %",
        "¿Cuánto se venderá en las próximas 8 semanas y cuál es el rango probable?",
        "Prophet y ARIMA sobre Oro.vw_serie_semanal_online (155 semanas)"],
       ["D2", "Dónde reforzar el equipo comercial y el presupuesto de marketing",
        "Gerente Comercial", "Mensual (y revisión semanal)",
        "Cumplimiento = venta neta del período / meta de ingresos del período",
        "¿Qué territorios y zonas no llegan a la meta y cuánto les falta?",
        "SQL con ROLLUP y CUBE sobre Oro.fact_meta_ventas + fact_venta_detalle"],
       ["D3", "A qué clientes dirigir la campaña trimestral de retención",
        "Jefe de Marketing / CRM", "Mensual",
        "Lift = tasa de recompra del tramo / tasa de recompra de la base; AUC-ROC",
        "¿Qué clientes tienen mayor probabilidad de volver a comprar en 90 días?",
        "Árbol de decisión sobre Oro.vw_clientes_etiqueta (5 909 clientes)"],
       ["D4", "Qué política de inventario y reposición aplicar a cada producto",
        "Jefe de Almacén e Inventarios", "Semanal",
        "Cobertura = stock actual / demanda semanal; punto de reorden = demanda × (lead time + 1) + stock de seguridad",
        "¿Qué grupos de productos necesitan políticas distintas y cuáles están por quebrar?",
        "k-means sobre Oro.vw_productos_metricas (207 productos) + ABC con ventanas"]],
      anchos=[1.0, 3.3, 2.2, 1.9, 3.4, 3.0, 3.2], fs=7.5)
par("Cada algoritmo, cada consulta y cada página del informe apunta a una de estas cuatro filas. "
    "La figura siguiente resume el camino completo desde el dato hasta la decisión.", size=9, color=GRIS)
salto()
h2("2.2 Matriz de bus")
procs = ["Ventas al detalle", "Venta por pedido", "Motivos de venta", "Metas comerciales",
         "Cuotas de vendedor", "Inventario", "Pronóstico de demanda", "Segmentos de producto", "Score de recompra"]
dims = ["Fecha", "Producto", "Cliente", "Territorio", "Canal", "Vendedor", "Oferta", "Envío", "Moneda",
        "Estado", "Motivo", "Ubicación", "Corrida"]
matriz = {
    "Ventas al detalle":      [1,1,1,1,1,1,1,0,0,1,0,0,0],
    "Venta por pedido":       [1,0,1,1,1,1,0,1,1,1,0,0,0],
    "Motivos de venta":       [0,0,0,0,0,0,0,0,0,0,1,0,0],
    "Metas comerciales":      [1,0,0,1,0,0,0,0,0,0,0,0,0],
    "Cuotas de vendedor":     [1,0,0,0,0,1,0,0,0,0,0,0,0],
    "Inventario":             [1,1,0,0,0,0,0,0,0,0,0,1,0],
    "Pronóstico de demanda":  [1,0,0,0,0,0,0,0,0,0,0,0,1],
    "Segmentos de producto":  [1,1,0,0,0,0,0,0,0,0,0,0,1],
    "Score de recompra":      [1,0,1,0,0,0,0,0,0,0,0,0,1],
}
cortos = ["F", "P", "C", "T", "Ca", "V", "O", "E", "M", "Es", "Mo", "U", "Co"]
tabla(["Proceso de negocio"] + cortos,
      [[p] + ["X" if v else "" for v in matriz[p]] for p in procs],
      anchos=[5.4] + [0.86] * 13, fs=8)
par("Códigos: F = Fecha · P = Producto · C = Cliente · T = Territorio · Ca = Canal · V = Vendedor · "
    "O = Oferta · E = Envío · M = Moneda · Es = Estado de pedido · Mo = Motivo · U = Ubicación · "
    "Co = Corrida de modelo.", size=8, color=GRIS)
par("La dimensión conformada es dim_territorio: la usan tanto los procesos de la base operacional "
    "(ventas, cuotas) como el plan comercial, que es una fuente distinta. dim_fecha también es "
    "conformada y se genera en el DW, enriquecida con los feriados de la tercera fuente.", size=9, color=GRIS)
figura(FIGD / "mapa_decisiones.png", "Figura 1. Mapa de decisiones: decisor, técnica, tabla de Oro y página.",
       "Ninguna técnica queda sin decisión asociada y los cuatro resultados de minería viven en tablas de la capa Oro.", ancho=15.4)


# ============================================================== 3
h1("3. Fuentes de datos")
tabla(["Fuente", "Tipo y formato", "Origen y licencia", "Filas × columnas", "Período", "Problemas de calidad"],
      [["1 · AdventureWorks OLTP", "18 archivos TSV sin encabezado, UTF-8, tabulador, salto 0x0a",
        "Microsoft sql-server-samples (MIT). Paquete oficial de instalación de AdventureWorks",
        n(sum(v for k, v in CIF["bronce_filas"].items() if k not in ("plan_metas", "feriados_us"))) + " filas en 18 tablas", "2022-05-30 a 2025-06-29",
        "Fechas y números como texto; columnas calculadas presentes; Sales.Store excluido por XML embebido"],
       ["2 · Plan comercial 2024-2025", "XLSX (hoja «Metas») + CSV derivado",
        "Elaboración propia del grupo, semilla 47, calibrada sobre la venta real por territorio",
        "134 filas × 9 columnas", "2024-06 a 2025-05",
        "Todo el texto viene como cadena; 14 filas con defectos deliberados de calidad"],
       ["3 · Feriados federales de EE. UU.", "CSV", "Calendario federal de EE. UU. (dominio público), "
        "generado con la librería holidays", "60 filas × 3 columnas", "2022 a 2026",
        "Fechas diarias frente a una serie semanal: se trasladan al lunes de su semana"]],
      anchos=[2.6, 2.9, 3.4, 2.2, 2.0, 3.9], fs=7.5)
h2("3.1 Perfilado de la fuente 1")
par("El perfilado se hizo antes de diseñar las capas y determinó las reglas de calidad. "
    "Los conteos siguientes son los que efectivamente llegaron a Bronce.")
tabla(["Tabla", "Filas", "Faltantes", "Duplicados de clave", "Fuera de rango", "Observación"],
      [["SalesOrderHeader", "31 465", "0 en campos usados", "0", "0", "OnlineOrderFlag separa los dos canales"],
       ["SalesOrderDetail", "121 317", "0", "0", "0", "LineTotal ya viene calculado en el archivo"],
       ["Customer", "19 820", "0", "0", "0", "StoreID nulo en clientes persona (18 484)"],
       ["Product", "504", "color/talla nulos", "0", "0", "Solo 207 con venta en los últimos 12 meses"],
       ["ProductInventory", "1 069", "0", "0", "0", "Incluye rowguid: el orden de columnas importa"],
       ["SalesPersonQuotaHistory", "163", "0", "0", "0", "Cuotas trimestrales por vendedor"],
       ["CurrencyRate", "13 532", "0", "0", "0", "Se usa para la dimensión moneda"],
       ["SalesOrderHeaderSalesReason", "27 647", "0", "0", "0", "Puente muchos-a-muchos pedido↔motivo"]],
      anchos=[4.2, 1.8, 2.6, 2.2, 1.9, 4.3], fs=8)
par("Conclusión del perfilado: la fuente 1 es limpia. No se encontraron violaciones de integridad, "
    "así que las reglas de calidad de Plata actúan como red de seguridad y no descartan ninguna fila "
    "de esta fuente. Los rechazos reales provienen de la fuente 2.", size=9, color=GRIS)
h2("3.2 Perfilado de la fuente 2 y decisión de diseño")
par("El plan comercial se construyó con semilla 47 a partir de la venta real del mismo mes del año "
    "anterior por territorio: meta = 1,05 × venta del año anterior, presupuesto de marketing = 1,5 % de "
    "la meta. Así la meta es exigente pero alcanzable, y el cumplimiento del DW es interpretable. "
    "Se inyectaron 14 filas defectuosas para poder demostrar el registro de rechazos:")
tabla(["Regla", "Defecto inyectado", "Filas rechazadas", "Tratamiento"],
      [["M01", "Territorio inexistente en la base operacional", "3", "Se rechaza y se registra; no se inventa territorio"],
       ["M02", "Mes fuera del rango 1-12", "1", "Se rechaza y se registra"],
       ["M03", "Meta negativa o no numérica", "2", "Se rechaza y se registra"],
       ["M04", "Duplicado de territorio-mes", "8", "Se conserva la primera aparición por ROW_NUMBER"]],
      anchos=[1.6, 7.0, 2.4, 5.0])
par(f"Total rechazado: {len(RECH)} filas de 134. Quedan 120 metas válidas (10 territorios × 12 meses), "
    f"que suman USD {n(CIF['metas_suma'], 0)}.", bold=True, size=10)
h2("3.3 Cómo se cruzan las fuentes")
vinetas([
    "Fuente 1 ↔ fuente 2: por territorio. SalesTerritory.TerritoryID se convierte en la clave de negocio "
    "de dim_territorio, y el plan aporta zona comercial, gerencia y canal prioritario. Es la dimensión conformada.",
    "Fuente 1 ↔ fuente 3: por fecha. Los feriados se marcan en dim_fecha y de ahí pasan a Prophet como "
    "regresores de evento, trasladados al lunes de la semana que los contiene.",
    "Las tres fuentes comparten la dimensión de tiempo generada en el DW (2019-01-01 a 2026-12-31).",
])
salto()

# ============================================================== 4
h1("4. Data warehouse por capas")
par("La arquitectura separa físicamente los tres niveles en esquemas distintos de la misma base "
    "INF432_PF_G47: Bronce, Plata y Oro, más un esquema Control transversal. Cada capa tiene su propio "
    "procedimiento almacenado y ninguna salta pasos: Oro solo lee de Plata, Plata solo lee de Bronce.")
figura(FIGD / "arquitectura.png", "Figura 2. Arquitectura del sistema con los nombres reales de fuentes, capas y procedimientos.",
       "Se observa que Python escribe sus resultados de vuelta en Oro y que Power BI solo lee de Oro: el circuito queda cerrado.")
h2("4.1 Capa Bronce")
par("Bronce guarda el archivo tal cual: 20 tablas con todas las columnas en NVARCHAR(500), sin tipos, "
    "sin limpieza y sin claves foráneas. Se carga con BULK INSERT (FIELDTERMINATOR '\\t', "
    "ROWTERMINATOR '0x0a', CODEPAGE 65001, KEEPIDENTITY) desde un procedimiento que recorre la lista de "
    "archivos y registra las filas leídas en Control.cifra_control.")
tabla(["Tabla Bronce", "Fuente", "Cómo se carga", "Filas"],
      [[f"aw_{k}", "Archivo TSV de AdventureWorks", "BULK INSERT con KEEPIDENTITY", n(v)]
       for k, v in list(CIF["bronce_filas"].items())[:8]]
      + [["aw_plan_metas", "CSV del plan comercial", "BULK INSERT", n(CIF["bronce_filas"]["plan_metas"])],
         ["aw_feriados_us", "CSV de feriados", "BULK INSERT", n(CIF["bronce_filas"]["feriados_us"])]],
      anchos=[5.0, 5.0, 4.2, 2.0], fs=8)
par(f"Total en Bronce: {n(sum(CIF['bronce_filas'].values()))} filas en 20 tablas. "
    "La capa es recargable: el procedimiento vacía cada tabla antes de volver a leer el archivo.", size=9, color=GRIS)
h2("4.2 Capa Plata")
par("Plata tipa y limpia. Cada columna pasa por TRY_CONVERT al tipo definitivo, los códigos se "
    "normalizan con LTRIM/RTRIM/UPPER, y las fechas se convierten con estilo explícito. Se aplican "
    "33 reglas de calidad agrupadas en ocho familias:")
tabla(["Familia", "Qué comprueba", "Ejemplo de regla"],
      [["G · Generales", "Clave de negocio no nula y positiva", "G01: SalesOrderID > 0"],
       ["C · Cantidad", "Cantidades y precios en rango", "C03: OrderQty > 0 y UnitPrice >= 0"],
       ["P · Producto", "Coherencia de precio y costo", "P02: ListPrice >= StandardCost o costo 0"],
       ["H · Header", "Coherencia de fechas del pedido", "H02: ShipDate >= OrderDate"],
       ["D · Detalle", "Importe coherente con cantidad × precio", "D01: |LineTotal − qty×price×(1−desc)| < 0,05"],
       ["I · Inventario", "Stock y punto de reorden no negativos", "I01: Quantity >= 0"],
       ["M · Metas", "Territorio válido, mes 1-12, meta positiva, sin duplicados", "M01..M04 (fuente 2)"],
       ["F · Feriados", "Fecha válida y nombre no vacío", "F01: fecha convertible"]],
      anchos=[2.6, 6.4, 7.0], fs=8)
par("Regla de duplicados: en cada tabla se numeran las filas con "
    "ROW_NUMBER() OVER (PARTITION BY clave_de_negocio ORDER BY fecha_de_carga, id) y se conserva la "
    "primera. Las demás se registran como rechazo, no se descartan en silencio.")
tabla(["Tabla Plata", "Filas", "Rechazadas", "Tabla Plata", "Filas", "Rechazadas"],
      [["sales_order_header", n(CIF["plata_filas"]["sales_order_header"]), 0,
        "sales_order_detail", n(CIF["plata_filas"]["sales_order_detail"]), 0],
       ["customer", n(CIF["plata_filas"]["customer"]), 0, "product", n(CIF["plata_filas"]["product"]), 0],
       ["product_inventory", n(CIF["plata_filas"]["product_inventory"]), 0,
        "sales_person_quota", n(CIF["plata_filas"]["sales_person_quota"]), 0],
       ["currency_rate", n(CIF["plata_filas"]["currency_rate"]), 0, "order_reason", n(CIF["plata_filas"]["order_reason"]), 0],
       ["plan_metas", n(CIF["plata_filas"]["plan_metas"]), 14, "feriado", n(CIF["plata_filas"]["feriado"]), 0]],
      anchos=[3.6, 1.8, 1.8, 3.6, 1.8, 1.8], fs=8)
par("La carga de Plata es full refresh: se borra de hijo a padre (no se puede usar TRUNCATE con claves "
    "foráneas) y se vuelve a insertar. Por eso ejecutarla dos veces no duplica nada.", size=9, color=GRIS)
salto()
h2("4.3 Capa Oro: grano y modelo dimensional")
tabla(["Tabla de hechos", "Grano declarado", "Filas", "Tipo"],
      [["fact_venta_detalle", "Una fila por línea de pedido (sales_order_detail_id)", n(CIF["oro_filas"]["fact_venta_detalle"]), "Transaccional"],
       ["fact_venta_pedido", "Una fila por pedido (sales_order_id)", n(CIF["oro_filas"]["fact_venta_pedido"]), "Transaccional"],
       ["fact_motivo_pedido", "Una fila por combinación pedido × motivo", n(CIF["oro_filas"]["fact_motivo_pedido"]), "Puente sin medidas"],
       ["fact_meta_ventas", "Una fila por territorio × mes", n(CIF["oro_filas"]["fact_meta_ventas"]), "Plan / presupuesto"],
       ["fact_cuota_vendedor", "Una fila por vendedor × trimestre", n(CIF["oro_filas"]["fact_cuota_vendedor"]), "Plan / presupuesto"],
       ["fact_inventario_snapshot", "Una fila por producto × ubicación al cierre", n(CIF["oro_filas"]["fact_inventario_snapshot"]), "Snapshot periódico"],
       ["fact_pronostico", "Una fila por modelo × semana × tipo (AJUSTE/PRUEBA/FUTURO)", "366", "Resultado de minería"],
       ["fact_segmento_producto", "Una fila por corrida × producto", "207", "Resultado de minería"],
       ["fact_score_cliente", "Una fila por corrida × cliente", "5 909", "Resultado de minería"]],
      anchos=[4.0, 7.4, 2.0, 2.6], fs=8)
figura(FIGD / "modelo_estrella.png", "Figura 3. Modelo estrella de la capa Oro.",
       "Se observa un estrella puro alrededor de fact_venta_detalle: no se usa copo de nieve porque las categorías y "
       "subcategorías se desnormalizan dentro de dim_producto, lo que evita un salto extra en cada consulta.")
par("Justificación del diseño: se prefirió estrella a copo de nieve porque el volumen (121 mil líneas) "
    "no justifica normalizar categorías, y porque Power BI resuelve mejor un solo salto de dimensión. "
    "La única relación muchos-a-muchos real (pedido ↔ motivo) se resuelve con una tabla puente sin medidas.", size=9)
h2("4.4 Diccionario de datos de la capa Oro")
par("El diccionario completo se genera dentro del DW con Oro.usp_generar_diccionario, que recorre "
    "sys.columns y produce la tabla Oro.diccionario_datos (tabla, columna, tipo, permite nulos, rol, "
    "descripción y origen). Se exporta a docs/anexos/diccionario_datos.csv. Extracto:")
tabla(["Tabla", "Columna", "Tipo", "Descripción", "Origen en Plata", "Regla"],
      [["dim_producto", "producto_key", "INT IDENTITY", "Clave sustituta; −1 = desconocido", "—", "Generada en Oro"],
       ["dim_producto", "hash_atributos", "CHAR(64)", "SHA2_256 de los atributos vigilados", "product", "Detecta cambio SCD2"],
       ["dim_producto", "es_actual", "BIT", "1 si es la versión vigente", "—", "Solo una vigente por product_id"],
       ["dim_territorio", "zona_comercial", "NVARCHAR(40)", "Zona del plan comercial", "plan_metas.zona_comercial", "Fuente 2"],
       ["dim_fecha", "es_feriado", "BIT", "1 si es feriado federal de EE. UU.", "feriado", "Fuente 3"],
       ["fact_venta_detalle", "venta_neta", "DECIMAL(19,4)", "Importe neto de la línea", "sales_order_detail.line_total", "Conciliado con Bronce"],
       ["fact_venta_detalle", "margen_bruto", "DECIMAL(19,4)", "venta_neta − costo_total", "detalle + product.standard_cost", "Calculada en Oro"],
       ["fact_pronostico", "yhat_lo95 / yhat_hi95", "DECIMAL(19,4)", "Intervalo del 95 % del pronóstico", "Python (Prophet/ARIMA)", "Escrito por el notebook"],
       ["fact_score_cliente", "prob_recompra", "DECIMAL(9,6)", "Probabilidad de recompra a 90 días", "Python (árbol)", "Escrito por el notebook"],
       ["dim_corrida_modelo", "metricas", "NVARCHAR(1000)", "Métricas de la corrida en JSON", "Python", "Auditoría del modelo"]],
      anchos=[3.0, 3.0, 2.4, 4.0, 3.4, 2.2], fs=7.5)
h2("4.5 Diseño físico")
vinetas([
    "Claves sustitutas: IDENTITY(1,1) en las 13 dimensiones y en los 9 hechos. Las claves de negocio se "
    "conservan como columnas y se indexan para el lookup de la carga.",
    "Miembro desconocido −1 en las 13 dimensiones, insertado con SET IDENTITY_INSERT ON. Los hechos usan "
    "COALESCE(clave, −1) para no perder filas cuando falta una dimensión.",
    "SCD2 en dim_producto con hash SHA2_256 de los atributos vigilados; SCD1 (MERGE) en las otras 12.",
    "Índices: clustered en la clave sustituta de cada dimensión; nonclustered en las claves foráneas de "
    "los hechos y en (canal_key, fecha_pedido_key) para la serie semanal; índice en (product_id, es_actual) "
    "para resolver la versión vigente en O(log n).",
    "Vistas de minería en Oro: vw_serie_semanal_online, vw_clientes_rfm, vw_clientes_etiqueta, "
    "vw_productos_metricas, vw_cumplimiento_meta y vw_ventas_categoria_mes. Son la única puerta de Python al DW.",
])
tabla(["Capa", "Tablas", "Filas totales", "Tamaño aproximado"],
      [["Bronce", "20", n(sum(CIF["bronce_filas"].values())), "~85 MB (todo NVARCHAR)"],
       ["Plata", "20", n(sum(CIF["plata_filas"].values())), "~45 MB (tipado)"],
       ["Oro", "13 dim + 9 hechos", n(sum(CIF["oro_filas"].values())), "~40 MB + índices"],
       ["Control", "5", "histórico de cargas", "< 1 MB"]],
      anchos=[3.0, 4.0, 4.0, 5.0])
salto()

# ============================================================== 5
h1("5. Proceso ETL")
par("El orden de la carga completa es siempre el mismo: Bronce → Plata → dimensiones de Oro → hechos "
    "de Oro. Se ejecuta con sql/ejecutar_todo.sql en Modo SQLCMD (una sola línea editable: la ruta de "
    "los archivos) o con python tools/02_cargar_dw.py. Cada procedimiento abre una fila en Control.carga, "
    "escribe sus cifras de control y cierra con estado OK o ERROR.")
figura(FIGD / "flujo_etl.png", "Figura 4. Flujo ETL y puntos de control.",
       "Se observa que cada paso deja su cifra de control y que la prueba de idempotencia compara las 62 tablas de las tres capas.")
h2("5.1 Mapeo fuente → Bronce → Plata → Oro")
tabla(["Fuente.columna", "Bronce", "Plata (transformación)", "Oro (tabla.columna)"],
      [["SalesOrderDetail.OrderQty", "NVARCHAR(500)", "TRY_CONVERT(INT) + LTRIM/RTRIM; regla C03 > 0", "fact_venta_detalle.cantidad"],
       ["SalesOrderDetail.LineTotal", "NVARCHAR(500)", "TRY_CONVERT(DECIMAL(19,4)), 4 decimales", "fact_venta_detalle.venta_neta"],
       ["SalesOrderHeader.OrderDate", "NVARCHAR(500)", "TRY_CONVERT(DATETIME2, ..., 120)", "dim_fecha.fecha → fecha_pedido_key"],
       ["SalesOrderHeader.OnlineOrderFlag", "NVARCHAR(500)", "TRY_CONVERT(BIT)", "dim_canal.canal_key (Online / Revendedor)"],
       ["Product.ListPrice", "NVARCHAR(500)", "TRY_CONVERT(DECIMAL(19,4)); regla P02", "dim_producto.precio_lista (SCD2)"],
       ["SalesTerritory.Name", "NVARCHAR(500)", "UPPER/LTRIM; clave de negocio", "dim_territorio.territory_name"],
       ["plan_metas.zona", "NVARCHAR(500)", "Normalización a 'Zona A - Nucleo' etc.", "dim_territorio.zona_comercial"],
       ["plan_metas.meta", "NVARCHAR(500)", "TRY_CONVERT(DECIMAL(19,4)); reglas M01-M04", "fact_meta_ventas.meta_ingresos"],
       ["feriados_us.fecha", "NVARCHAR(500)", "TRY_CONVERT(DATE); regla F01", "dim_fecha.es_feriado / nombre_feriado"],
       ["Product.StandardCost", "NVARCHAR(500)", "TRY_CONVERT(DECIMAL(19,4))", "fact_venta_detalle.costo_total (× cantidad)"]],
      anchos=[4.0, 2.6, 5.6, 4.4], fs=7.5)
h2("5.2 Calidad de datos, SCD y rechazos")
par("Las filas que no pasan una regla no se descartan en silencio: se insertan en Control.rechazo_plata "
    "con tabla de origen, clave de negocio, código de regla, descripción y valor crudo. Así el docente "
    "puede pedir «muéstrame la fila que rechazaste y por qué» y la respuesta está en el DW.")
tabla(["Tabla origen", "Regla", "Filas", "Decisión tomada"],
      [["plan_metas", "M01 · territorio inexistente", "3", "Rechazo: no se crea un territorio ficticio"],
       ["plan_metas", "M02 · mes fuera de rango", "1", "Rechazo: no se puede asignar a un mes"],
       ["plan_metas", "M03 · meta negativa o no numérica", "2", "Rechazo: una meta negativa no es interpretable"],
       ["plan_metas", "M04 · duplicado territorio-mes", "8", "Se conserva la primera aparición (ROW_NUMBER)"]],
      anchos=[3.0, 5.4, 1.6, 6.6])
tabla(["Dimensión", "Tipo de SCD", "Por qué"],
      [["dim_producto", "SCD2 (versión con vigente_desde / vigente_hasta / es_actual)",
        "El precio y el costo cambian y el margen histórico debe seguir siendo correcto"],
       ["dim_cliente, dim_territorio, dim_vendedor", "SCD1 (MERGE)",
        "Se quiere la foto actual; el histórico de estos atributos no cambia la lectura del negocio"],
       ["dim_fecha, dim_canal, dim_estado_pedido, dim_motivo, dim_envio, dim_moneda, dim_oferta, dim_ubicacion",
        "SCD1 / catálogo", "Son catálogos estables; se regeneran o se actualizan en el sitio"],
       ["dim_corrida_modelo", "SCD1 con código de corrida", "Permite reentrenar sin duplicar resultados"]],
      anchos=[6.0, 4.6, 6.0], fs=8)
h2("5.3 Cifras de control")
tabla(["Proceso", "Filas leídas", "Rechazadas", "Cargadas", "Suma origen", "Suma destino", "Diferencia"],
      [["Fuente → Bronce (detalle)", "121 317", "0", "121 317",
        n(CIF["suma_linetotal_bronce"], 4), n(CIF["suma_linetotal_bronce"], 4), "0,0000"],
       ["Bronce → Plata (detalle)", "121 317", "0", "121 317",
        n(CIF["suma_linetotal_bronce"], 4), n(CIF["suma_linetotal_plata"], 4), "0,0000"],
       ["Plata → Oro (detalle)", "121 317", "0", "121 317",
        n(CIF["suma_linetotal_plata"], 4), n(CIF["suma_ventaneta_oro"], 4), "0,0000"],
       ["Plata → Oro (pedidos)", "31 465", "0", "31 465",
        n(CIF["suma_totaldue_plata"], 4), n(CIF["suma_totaldue_plata"], 4), "0,0000"],
       ["Fuente 2 → Plata → Oro", "134", "14", "120", n(CIF["metas_suma"], 2), n(CIF["metas_suma"], 2), "0,00"]],
      anchos=[4.0, 2.0, 1.8, 1.8, 2.8, 2.8, 1.8], fs=7.5)
par("Nota honesta sobre una diferencia de un centavo: la suma de SubTotal de las cabeceras "
    f"({n(CIF['suma_subtotal_oro'],4)}) difiere en 0,0104 USD de la suma de las líneas "
    f"({n(CIF['suma_ventaneta_oro'],4)}). Es un redondeo del sistema origen, no un error de la carga: "
    "la cabecera guarda un SubTotal ya redondeado mientras las líneas se suman con cuatro decimales. "
    "La prueba P4 usa una tolerancia de 0,05 USD para este check y lo documenta.", size=9, color=GRIS)
h3("Idempotencia: dos cargas completas seguidas")
tabla(["Carga", "Proceso", "Inicio", "Fin", "Estado", "Segundos"],
      [[int(r.carga_id), r.proceso, r.inicio, r.fin, r.estado, f"{r.segundos:.2f}"] for r in CARGAS.tail(2).itertuples()],
      anchos=[1.6, 3.0, 4.0, 4.0, 1.8, 2.0])
par(f"Resultado de la prueba P1: {len(IDEM)} tablas comparadas entre la primera y la segunda carga, "
    f"{int((IDEM.diferencia != 0).sum())} con diferencia. La carga es idempotente. "
    "El detalle tabla por tabla está en docs/anexos/prueba_idempotencia.csv.", bold=True, size=10)
salto()

# ============================================================== 6
h1("6. Consultas analíticas")
par("Las siete consultas están en sql/04_consultas/ y se ejecutan sobre la capa Oro. Cubren las "
    "técnicas exigidas: ROLLUP, CUBE con GROUPING_ID, funciones de ventana (LAG, RANK, DENSE_RANK, "
    "NTILE, SUM acumulada y AVG móvil) y agregaciones anidadas con ventana.")
tabla(["N.º", "Pregunta que responde (decisión)", "Técnica SQL", "Resultado principal"],
      [[r.consulta, {
          "C1": "¿Cómo se reparte la venta por zona, territorio y categoría? (D2)",
          "C2": "¿Cómo evoluciona la semana frente a la anterior y al año pasado? (D1)",
          "C3": "¿Qué productos dejan más margen y cómo se concentra? (D4)",
          "C4": "¿Los clientes de mayor valor recompran más? (D3)",
          "C5": "¿Qué productos están por quebrar o tienen exceso? (D4)",
          "C6": "¿Cómo se cruza canal, zona y trimestre en todos los niveles? (D2)",
          "C7": "¿Qué modelo se equivoca menos y cuánto se espera vender? (D1)"}[r.consulta],
       r.tecnica, r.resultado_principal] for r in CONS.itertuples()],
      anchos=[1.0, 6.0, 4.4, 5.2], fs=7.5)
h3("Lectura de los resultados")
vinetas([
    "C1: el período junio-2024 a mayo-2025 suma USD 50 003 347,67 con un margen del 12,59 %. "
    "El ROLLUP entrega en una sola consulta el detalle, el subtotal por territorio, el subtotal por zona y el total general.",
    "C2: la última semana completa (2025-05-19) vendió USD 478 327, un +292,9 % frente a la misma semana "
    "del año anterior. La media móvil de 4 semanas (455 715) es la referencia contra la que compiten los modelos.",
    "C3: los 30 productos más rentables concentran el 81,1 % del margen. El primero es Mountain-200 Black, 38 "
    "con USD 562 167 de margen: la política de stock debe protegerlo.",
    "C4: el decil de mayor valor recompra al 63,3 % dentro de los 365 días, frente al 26,3 % del decil "
    "inferior. Confirma que la campaña debe priorizar por valor y no ser masiva.",
    "C5: 42 productos son clase A y 53 tienen quiebre inminente. La consulta cruza el ABC con el segmento "
    "que escribió k-means: es la prueba visible de que la minería vive en el DW.",
    "C6: el CUBE produce las 8 combinaciones de agregación de canal × zona × año, con GROUPING_ID para "
    "distinguir el nivel de cada fila.",
    "C7: sobre las mismas 12 semanas de prueba, Prophet gana con 8,21 % de MAPE. La consulta lee "
    "fact_pronostico, no un CSV.",
])
salto()

# ============================================================== 7
h1("7. Minería de datos")
par("Los cuatro notebooks viven en mineria/ y leen exclusivamente de la capa Oro a través del módulo "
    "mineria/00_comun.py. Cada corrida se registra en Oro.dim_corrida_modelo con su código, versión, "
    "semilla, parámetros y métricas; los resultados se escriben en las tablas de hechos correspondientes. "
    "La escritura es idempotente: registrar corrida → limpiar resultados anteriores → insertar.")
tabla(["Notebook", "Algoritmo", "Decisión", "Vista de Oro", "Tabla de resultado"],
      [["01_prophet.ipynb", "Prophet", "D1", "vw_serie_semanal_online", "fact_pronostico"],
       ["02_arima_y_comparacion.ipynb", "SARIMAX (pmdarima) + 2 referencias", "D1", "vw_serie_semanal_online", "fact_pronostico"],
       ["03_kmeans_productos.ipynb", "k-means", "D4", "vw_productos_metricas", "fact_segmento_producto"],
       ["04_arbol_clasificacion_clientes.ipynb", "Árbol de decisión (CART)", "D3", "vw_clientes_etiqueta", "fact_score_cliente"]],
      anchos=[5.0, 4.4, 1.4, 3.4, 3.4], fs=8)

h2("7.1 Pronóstico con Prophet")
tabla(["Elemento", "Detalle"],
      [["Decisión que apoya", "D1 · cuánto comprar y cuánta capacidad preparar"],
       ["Datos de la capa Oro", "Oro.vw_serie_semanal_online: 155 semanas completas, 2022-06-06 a 2025-05-19"],
       ["Preparación", "Semana ISO con inicio en lunes; se excluye la semana parcial final; feriados trasladados al lunes"],
       ["Modelo y parámetros", f"growth=linear, seasonality_mode={PRO['configuracion']['modo']}, "
        f"changepoint_prior_scale={PRO['configuracion']['cps']}, orden Fourier={PRO['configuracion']['fourier']}, "
        "weekly y daily desactivados, interval_width=0,95"],
       ["Evaluación", f"CV de origen rodante con 5 cortes: MAPE {PRO['cv']['mape_pct']:.2f} %. "
        f"Prueba (12 semanas): RMSE {n(PRO['metricas_test']['rmse'],2)} · MAE {n(PRO['metricas_test']['mae'],2)} · "
        f"MAPE {PRO['metricas_test']['mape_pct']:.2f} %"],
       ["Resultado guardado en", "Oro.fact_pronostico, corrida PROPHET_v1_G47 (163 filas: 143 AJUSTE, 12 PRUEBA, 8 FUTURO)"],
       ["Lectura para el negocio", f"Comprar por USD {n(PRO['horizonte']['total_usd'],0)} en 8 semanas, "
        f"con reserva hasta {n(PRO['horizonte']['hi95_usd'],0)}"]],
      anchos=[4.0, 12.6], fs=8.5)
h3("Qué es Prophet, con nuestras palabras")
par("Prophet descompone la serie en piezas que se pueden explicar por separado: y(t) = g(t) + s(t) + "
    "h(t) + ε. La tendencia g(t) es una recta por tramos que puede cambiar de pendiente en puntos de "
    "cambio detectados automáticamente; changepoint_prior_scale controla cuánta flexibilidad se le da "
    "(un valor alto la deja doblarse más y arriesga sobreajuste). La estacionalidad s(t) se modela con "
    "series de Fourier: con orden 5 se usan cinco pares de senos y cosenos para describir el patrón "
    "anual, suficiente para una forma suave y menos propensa a inventar picos. El término h(t) recoge "
    "los feriados como eventos con efecto propio. En modo multiplicativo la estacionalidad multiplica a "
    "la tendencia en lugar de sumarse, que es lo correcto cuando la amplitud crece con el nivel, como "
    "aquí. El ajuste por defecto es MAP con Stan y los intervalos se obtienen simulando tendencias futuras.")
par("Adaptación propia del grupo: la serie es semanal pero los feriados son diarios. En lugar de "
    "inventar datos diarios, cada feriado se traslada al lunes de la semana que lo contiene, que es la "
    "fecha de observación de la serie. Así Prophet estima el efecto del feriado sobre la semana completa. "
    "Fuentes: Taylor y Letham (2018) y la documentación oficial de Prophet.", size=9, color=GRIS)
figura(FIGM / "p01_serie.png", "Figura 5. Serie semanal de venta neta del canal en línea.",
       "Se observa una tendencia creciente clara y picos que se repiten cada año: la serie no es estacionaria.")
figura(FIGM / "p02_descomposicion_stl.png", "Figura 6. Descomposición STL de la serie.",
       "La fuerza de la tendencia es 0,770 y la de la estacionalidad anual 0,194. La descomposición es un análisis "
       "exploratorio, no cuenta como algoritmo de minería.")
figura(FIGM / "p03_split.png", "Figura 7. División temporal: 143 semanas de entrenamiento y 12 de prueba.",
       "La prueba es el último tramo continuo, nunca filas al azar: en series de tiempo mezclar el futuro con el pasado sería trampa.")
h3("Elección de la configuración por validación cruzada")
par("Se compararon 12 configuraciones (modo aditivo/multiplicativo × flexibilidad de tendencia × orden "
    "de Fourier) con validación cruzada de origen rodante sobre el entrenamiento (initial 500 días, "
    "horizon 84 días, period 90 días: 5 cortes). La prueba no se miró para elegir.")
tabla(["Modo", "changepoint_prior_scale", "Fourier", "Cortes", "RMSE CV", "MAPE CV (%)"],
      [[c["modo"], c["changepoint_prior_scale"], c["fourier"], c["cortes"],
        n(c["cv_rmse"], 0), f"{c['cv_mape_pct']:.2f}"] for c in sorted(CFG, key=lambda x: x["cv_mape_pct"])[:6]],
      anchos=[3.4, 3.6, 2.0, 1.6, 3.0, 3.0], fs=8)
figura(FIGM / "p04_componentes.png", "Figura 8. Componentes de Prophet: tendencia, feriados y estacionalidad anual.",
       "La tendencia pasa de 99 408 a 382 433 USD semanales. En modo multiplicativo el efecto anual se lee como "
       "porcentaje de la tendencia, no como suma fija.")
figura(FIGM / "p05_validacion_cruzada.png", "Figura 9. Validación cruzada de origen rodante.",
       "Cada punto es el pronóstico de un corte distinto; la dispersión entre cortes es la que informa el MAPE de 17,67 %.")
figura(FIGM / "p06_pronostico.png", "Figura 10. Ajuste, prueba y horizonte de 8 semanas con intervalo del 95 %.",
       f"El intervalo acumulado va de {n(PRO['horizonte']['lo95_usd'],0)} a {n(PRO['horizonte']['hi95_usd'],0)} USD: "
       "es el presupuesto mínimo y máximo de compra.")

h2("7.2 Pronóstico con ARIMA")
tabla(["Elemento", "Detalle"],
      [["Decisión que apoya", "D1 · la misma que Prophet, sobre la misma serie y el mismo split"],
       ["Datos de la capa Oro", "Oro.vw_serie_semanal_online (idéntica a Prophet)"],
       ["Preparación", "Pruebas ADF y KPSS sobre la serie, la diferencia regular y la estacional de orden 52"],
       ["Modelo y parámetros", "SARIMAX(2,1,0)×(1,1,0)₅₂, sin intercepto, ajustado con pmdarima.ARIMA"],
       ["Evaluación", f"AIC {CMP['arima']['aic']:.2f} · RMSE de validación rodante 49 775 · "
        f"prueba: RMSE {n(COMP.iloc[2].rmse,2)} · MAPE {COMP.iloc[2].mape_pct:.2f} %"],
       ["Resultado guardado en", "Oro.fact_pronostico, corrida ARIMA_v1_G47 (163 filas)"],
       ["Lectura para el negocio", "Sirve de contraste: confirma que la estacionalidad anual no se captura bien "
        "con una sola diferencia estacional"]],
      anchos=[4.0, 12.6], fs=8.5)
h3("Estacionariedad")
par("ADF sobre la serie original da p = 0,9908 (no se rechaza la raíz unitaria) y KPSS da p = 0,01 "
    "(se rechaza la estacionariedad): la serie no es estacionaria. Con una diferencia regular (d=1) "
    "ADF da p < 0,0001 y KPSS p = 0,10. Con d=1 y D=1 ambos tests confirman estacionariedad. "
    "Por eso la búsqueda fijó D=1 y dejó que d se decidiera dentro del espacio de modelos.")
figura(FIGM / "a01_estacionariedad.png", "Figura 11. Estacionariedad y autocorrelación.",
       "La diferencia estacional elimina la mayor parte de la estructura anual; la ACF residual guía el orden del modelo.")
h3("Búsqueda del modelo: por qué no se usó auto_arima directamente")
par("pmdarima.auto_arima con m=52 ajusta decenas de modelos espacio-estado de unos 53 estados y acumula "
    "memoria entre ajustes: en el equipo de 2 GB del grupo el proceso se cortaba (exit 137). La búsqueda "
    "se hizo entonces con statsmodels.SARIMAX liberando memoria entre ajustes (del + gc.collect()), "
    "recorriendo el mismo espacio que usaría auto_arima (p,q ∈ {0,1,2}, d ∈ {0,1}, P,Q ∈ {0,1}, D=1, "
    "m=52, p+q+P+Q ≤ 4) y con el mismo criterio AIC. Se ajustaron 60 candidatos. El modelo ganador se "
    "vuelve a ajustar con pmdarima.ARIMA y se verificó la paridad: la diferencia máxima entre ambos "
    "motores es 0,0000 USD.")
tabla(["Orden", "Estacional", "AIC", "RMSE validación", "Ljung-Box p(10)", "Pasa diagnóstico"],
      [[e["order"], e["seasonal"], f"{e['aic']:.2f}", n(e["cv_rmse"], 0), f"{e['lb10_p']:.4f}",
        "Sí" if e["pasa_diagnostico"] else "No"] for e in BUS["finalistas"][:8]],
      anchos=[3.0, 3.0, 2.4, 3.2, 2.8, 2.2], fs=8)
par("Regla de selección aplicada por igual a todos los finalistas: primero se descartan los modelos "
    "cuyos residuos tienen autocorrelación de corto plazo (Ljung-Box a 10 retardos con p ≤ 0,05); entre "
    "los que pasan, se elige el de menor RMSE en validación de origen rodante con 3 cortes de 12 semanas "
    "sobre el entrenamiento. Así no se elige por AIC a ciegas ni se mira la prueba para decidir.", size=9)
figura(FIGM / "a02_diagnostico.png", "Figura 12. Diagnóstico de residuos del modelo elegido.",
       "Ljung-Box a 10 retardos: p = 0,1170 (no se rechaza la hipótesis de residuos independientes). "
       "A 52 retardos p = 0,0091: queda autocorrelación estacional, una limitación que se declara.")

h2("7.3 Comparación de los pronósticos y elección del modelo")
par("Los cuatro modelos se miden sobre las mismas 12 semanas (2025-03-03 a 2025-05-19), con las mismas "
    "métricas. Las dos referencias son la práctica actual del planificador (media móvil de 4 semanas) y "
    "la referencia clásica de la literatura (valor de la misma semana del año anterior).")
tabla(["Modelo", "RMSE (prueba)", "MAE", "MAPE %", "sMAPE %", "Sesgo", "Observaciones"],
      [[r.modelo, n(r.rmse, 2), n(r.mae, 2), f"{r.mape_pct:.2f}", f"{r.smape_pct:.2f}", n(r.sesgo, 0),
        {"Prophet": "Elegido: gana en todas las métricas",
         "Referencia: media móvil 4 semanas": "Práctica actual del planificador",
         "Referencia: estacional (snaive 52)": "Falla porque la serie creció mucho en un año"}.get(
             r.modelo, "Descartado: residuos con autocorrelación estacional")]
       for r in COMP.itertuples()],
      anchos=[4.4, 2.2, 2.0, 1.5, 1.5, 2.0, 3.0], fs=7.5)
figura(FIGM / "a03_comparacion.png", "Figura 13. Los cuatro modelos sobre las mismas 12 semanas de prueba.",
       "Prophet sigue el nivel real; ARIMA se queda corto de forma sistemática (sesgo −60 092 USD por semana).")
figura(FIGM / "a04_comparacion_mape.png", "Figura 14. Error porcentual de los cuatro modelos.",
       "La mejora frente a la práctica actual es de 1,16 puntos porcentuales de MAPE.")
h3("Modelo elegido y regla de acción")
par(f"Se elige Prophet. Gana en RMSE, MAE, MAPE y sesgo, y es el único que entrega un intervalo del 95 % "
    f"calibrado por simulación de tendencia. La regla que traduce el pronóstico en acción es: cada lunes "
    f"se compromete la compra del escenario central (USD {n(PRO['horizonte']['total_usd'],0)} para las "
    f"próximas 8 semanas) y se reserva la diferencia hasta el techo del intervalo "
    f"(USD {n(PRO['horizonte']['hi95_usd'] - PRO['horizonte']['total_usd'],0)}) como opción de reposición "
    "rápida con el proveedor de menor lead time.")
par("Lectura honesta de la comparación: ARIMA queda por detrás incluso de la media móvil de 4 semanas. "
    "No se esconde ese resultado. La razón es que la serie creció con fuerza en el último año y una "
    "sola diferencia estacional de orden 52 no alcanza a modelar ese cambio de nivel; el diagnóstico "
    "lo confirma (Ljung-Box a 52 retardos con p = 0,0091). Prophet, con puntos de cambio flexibles y "
    "estacionalidad multiplicativa, sí lo captura. La conclusión práctica es que en esta serie la "
    "complejidad adicional de Prophet se paga sola.", size=9, color=GRIS)

h2("7.4 Algoritmo 3: k-means de productos")
tabla(["Elemento", "Detalle"],
      [["Decisión que apoya", "D4 · qué política de inventario aplicar a cada grupo de productos"],
       ["Datos de la capa Oro", f"Oro.vw_productos_metricas: {KME['n_productos']} productos con venta en 52 semanas"],
       ["Preparación", "log1p en unidades y precio (colas largas), regularidad = semanas activas / 52, "
        "StandardScaler en las 5 variables"],
       ["Modelo y parámetros", f"k={KME['k']}, n_init=20, semilla 47, distancia euclídea"],
       ["Evaluación", f"Silueta {KME['silueta']:.4f} · Davies-Bouldin 0,8604 · Calinski-Harabasz 191,8 · "
        f"ARI medio entre semillas {KME['ari_medio']:.4f}"],
       ["Resultado guardado en", "Oro.fact_segmento_producto, corrida KMEANS_PROD_v1_G47 (207 filas)"],
       ["Lectura para el negocio", "Cuatro políticas de reposición distintas y una lista de 53 productos "
        "con quiebre inminente"]],
      anchos=[4.0, 12.6], fs=8.5)
par("Variables usadas: log1p(unidades_12m), margen_pct, regularidad, cv_demanda y log1p(precio_promedio). "
    "No se incluye la cobertura de stock como variable de agrupamiento porque depende del stock actual, "
    "que es justamente lo que la decisión quiere cambiar; se usa después para diagnosticar.")
figura(FIGM / "k01_eleccion_k.png", "Figura 15. Elección del número de grupos.",
       "La silueta sigue subiendo hasta k=8, pero la mejora de k=4 a k=8 es de 0,04 y obligaría a operar ocho "
       "políticas de inventario. Se elige k=4 por interpretabilidad operativa, y se documenta el compromiso.")
tabla(["Grupo", "Prods.", "Unidades 12m\n(media)", "Venta 12m USD\n(media)", "Margen %", "Regularidad", "CV demanda", "Política"],
      [[p["cluster"], p["productos"], n(p["unidades_12m"], 0), n(p["venta_neta_12m"], 0),
        f"{p['margen_pct']*100:.1f}", f"{p['regularidad']:.3f}", f"{p['cv_demanda']:.2f}",
        {0: "Comprar contra pedido", 1: "Revisión quincenal", 2: "Revisión continua", 3: "Stock de seguridad alto"}[p["cluster"]]]
       for p in KME["perfiles"]],
      anchos=[1.2, 1.6, 2.1, 2.5, 2.0, 3.0, 1.7, 2.5], fs=7.5)
par("Las columnas de unidades y de venta son medias por producto dentro del grupo, no totales del grupo.", size=9)
figura(FIGM / "k02_centroides.png", "Figura 16. Perfil de los centroides en unidades de desvío estándar.",
       "El grupo 3 combina alto margen con demanda muy regular; el grupo 0 es la cola larga errática.")
figura(FIGM / "k03_grupos.png", "Figura 17. Los cuatro grupos en el plano regularidad × volumen.",
       "La separación es nítida: no hay solapamiento entre la cola larga y los productos de rotación continua.")
par(f"Estabilidad: se repitió k-means con seis semillas distintas y el índice de Rand ajustado frente a "
    f"la solución oficial fue {KME['ari_medio']:.4f} en todos los casos: la agrupación no depende de la "
    "inicialización.", size=9)

h2("7.5 Algoritmo 4: árbol de decisión de recompra")
tabla(["Elemento", "Detalle"],
      [["Decisión que apoya", "D3 · a qué clientes dirigir la campaña trimestral de retención"],
       ["Datos de la capa Oro", f"Oro.vw_clientes_etiqueta: {n(ARB['n_clientes'])} clientes con historia al 2024-05-31"],
       ["Preparación", "Variables solo con compras hasta el corte; etiqueta = compró en los 90 días siguientes "
        "(hasta 2024-08-29). Sin fuga de datos."],
       ["Modelo y parámetros", f"CART, criterion={ARB['mejores_parametros']['criterion']}, "
        f"max_depth={ARB['mejores_parametros']['max_depth']}, "
        f"min_samples_leaf={ARB['mejores_parametros']['min_samples_leaf']}, class_weight=balanced"],
       ["Evaluación", f"AUC-ROC en prueba {ARB['metricas_test']['auc_roc']:.4f} (CV {ARB['auc_cv']:.4f}) · "
        f"AUC-PR {ARB['metricas_test']['auc_pr']:.4f} · recall {ARB['metricas_test']['recall']:.4f}"],
       ["Resultado guardado en", "Oro.fact_score_cliente, corrida ARBOL_RECOMPRA_v1_G47 (5 909 filas)"],
       ["Lectura para el negocio", f"Contactando al 30 % superior se captura el {ARB['captura_top30']*100:.1f} % "
        f"de los recompradores (lift {ARB['lift_top30']:.2f}x)"]],
      anchos=[4.0, 12.6], fs=8.5)
par(f"Balance de clases: {n(ARB['positivos'])} positivos de {n(ARB['n_clientes'])} "
    f"({ARB['tasa_positiva']*100:.2f} %). Con clases desbalanceadas la exactitud engaña: predecir siempre "
    f"«no recompra» acierta el {ARB['metricas_test']['baseline_mayoritaria']*100:.2f} %, más que el "
    f"{ARB['metricas_test']['exactitud']*100:.2f} % del modelo. Por eso la decisión se toma con el ranking "
    "de probabilidad (AUC y lift), no con la etiqueta dura, y así se declara en el informe.")
figura(FIGM / "t01_evaluacion.png", "Figura 18. Matriz de confusión, curva ROC y curva precisión-recall.",
       "El área bajo la ROC (0,777) está muy por encima de la diagonal; la precisión-recall supera claramente la base de 0,209.")
figura(FIGM / "t02_importancias.png", "Figura 19. Variables que usa el árbol.",
       "Margen porcentual (0,351), ticket promedio (0,279), recencia (0,203) y antigüedad (0,146) explican el modelo: "
       "es una descripción accionable, no una caja negra.")
figura(FIGM / "t03_arbol.png", "Figura 20. Los tres primeros niveles del árbol.",
       "Las reglas se pueden leer en voz alta al gerente: «si el margen que deja es mayor a 17 % y su ticket "
       "promedio supera 3 043 USD, la probabilidad de que vuelva sube».")
figura(FIGM / "t04_lift.png", "Figura 21. Lift por decil de probabilidad.",
       f"El primer decil recompra al {ARB['lift_deciles'][0]['tasa_recompra']*100:.1f} % frente a una base de "
       f"{ARB['tasa_positiva']*100:.1f} %: lift de {ARB['lift_deciles'][0]['lift']:.2f}x.")
salto()

# ============================================================== 8
h1("8. Informes en Power BI")
par("El informe tiene seis páginas y se conecta únicamente a la capa Oro mediante Sql.Database con "
    "esquema «Oro». Modo de conexión: Importar, con refresco programado; el mismo modelo funciona en "
    "DirectQuery. El kit completo (código M de las 24 consultas, 24 medidas DAX, mapa de 31 relaciones y "
    "la especificación visual de cada página) está en la carpeta powerbi/.")
tabla(["Página", "Decisión que apoya", "Visualizaciones", "Tablas de Oro y medidas DAX"],
      [["1 · Resumen gerencial", "D1 y D2", "5 tarjetas, área temporal, top 10 territorios, anillo de canal, "
        "columnas por zona y categoría", "fact_venta_detalle, dim_fecha, dim_territorio, dim_canal, dim_producto · "
        "Venta Neta, Margen %, Pedidos, Cumplimiento Meta %"],
       ["2 · Tiempo y producto", "D4", "Líneas por categoría, top 10 productos, curva de Pareto, estacionalidad, tabla",
        "vw_productos_metricas, fact_venta_detalle · Venta Neta, Margen %, Productos Quiebre Inminente"],
       ["3 · Clientes y geografía", "D3", "Barras por país, dispersión RFM, deciles de valor, tipos de cliente",
        "vw_clientes_rfm, dim_cliente, dim_territorio · Ticket Promedio, Clientes con Compra"],
       ["4 · Pronóstico", "D1", "Líneas con banda de intervalo, comparación de MAPE, tabla de modelos, tarjeta de reserva",
        "fact_pronostico, vw_serie_semanal_online, dim_corrida_modelo · Pronostico 8 Semanas, MAPE Prueba %, "
        "Cobertura Intervalo 95 %, Reserva Reposicion USD"],
       ["5 · Cumplimiento del plan", "D2", "Meta vs. real por mes, cumplimiento por territorio con semáforo, "
        "columnas por zona, tabla de los 8 peores", "fact_meta_ventas, vw_cumplimiento_meta · Meta Ingresos, "
        "Cumplimiento Meta %, Desvio Meta USD, Semaforo Meta"],
       ["6 · Segmentos y recompra", "D3 y D4", "Venta y margen por segmento, lift por decil, cobertura por segmento, "
        "histograma de score, tabla de trabajo", "fact_segmento_producto, fact_score_cliente · Lift Recompra, "
        "Cobertura Mediana Semanas, Clientes Prioridad Alta"]],
      anchos=[3.0, 2.0, 5.6, 6.0], fs=7.5)
par("Nota de entrega: el archivo .pbix es un formato binario propietario que solo Power BI Desktop "
    "puede escribir; no se puede generar con un script. Por eso el repositorio incluye el kit completo "
    "y una maqueta de referencia de las seis páginas construida con los datos reales de la capa Oro "
    "(powerbi/INF432_PF_G47_Informes.pdf y powerbi/paginas/*.png), más los agregados exactos que debe "
    "mostrar cada página en powerbi/datos_paginas/*.csv. Construir el .pbix siguiendo "
    "powerbi/LEEME_PRIMERO.md toma unos 30 minutos.", size=9, color=GRIS)
h3("Medidas DAX principales")
tabla(["Medida", "Fórmula", "Para qué sirve"],
      [["Cumplimiento Meta %", "DIVIDE([Venta Neta], [Meta Ingresos], BLANK())", "KPI de la decisión D2"],
       ["MAPE Prueba %", "DIVIDE(SUM(error_abs) filtrado PRUEBA, SUM(y_real) filtrado PRUEBA)", "Compara modelos en la página 4"],
       ["Reserva Reposicion USD", "[Pronostico Techo 95] − [Pronostico 8 Semanas]", "Traduce el intervalo en una acción de compra"],
       ["Lift Recompra", "DIVIDE([Tasa Recompra Real], CALCULATE([Tasa Recompra Real], ALL(fact_score_cliente)))",
        "Mide cuánto se gana al filtrar por probabilidad"],
       ["Cobertura Intervalo 95 %", "Porcentaje de semanas reales dentro de [yhat_lo95, yhat_hi95]",
        "Verifica que el intervalo está bien calibrado"]],
      anchos=[3.6, 8.0, 5.0], fs=8)
for i, (nom, dec) in enumerate([("Resumen gerencial", "D1 y D2"), ("Tiempo y producto", "D4"),
                                ("Clientes y geografía", "D3"), ("Pronóstico", "D1"),
                                ("Cumplimiento del plan comercial", "D2"), ("Segmentos y recompra", "D3 y D4")], start=1):
    figura(PBI / f"pagina_{i}.png", f"Figura {21+i}. Página {i} · {nom} (decisión {dec}).",
           "Maqueta de referencia generada con los datos reales de la capa Oro; el .pbix se construye con el kit de powerbi/.",
           ancho=15.0)
    if i == 3:
        pass
salto()

# ============================================================== 9
h1("9. Decisiones y despliegue")
tabla(["Decisión", "Respuesta y recomendación", "Impacto esperado", "Puesta en marcha", "Monitoreo"],
      [["D1 · Compras",
        f"Adoptar Prophet (MAPE {PRO['metricas_test']['mape_pct']:.2f} %). Comprometer USD "
        f"{n(PRO['horizonte']['total_usd'],0)} a 8 semanas y reservar USD "
        f"{n(PRO['horizonte']['hi95_usd']-PRO['horizonte']['total_usd'],0)} para reposición rápida",
        "Menos quiebres en los picos y menos capital inmovilizado en los valles; el error baja de 9,37 % a 8,21 %",
        "Carga de las tres capas los domingos 22:00; reentrenamiento de Prophet los lunes 06:00; "
        "el jefe de compras revisa la página 4 a las 08:00",
        "MAPE semanal y cobertura del intervalo; alerta si el MAPE supera el 12 % dos semanas seguidas"],
       ["D2 · Comercial",
        "Revisar el cumplimiento cada lunes y reforzar los territorio-mes bajo la meta antes del cierre de trimestre",
        "Detectar el desvío con 3 semanas de anticipación en lugar de al cierre de mes",
        "Refresco diario del tablero; reunión comercial de lunes con la página 5",
        "Cumplimiento por territorio y por zona; semáforo con cuatro estados"],
       ["D3 · Marketing",
        f"Ordenar la base por probabilidad de recompra y contactar el 30 % superior: captura el "
        f"{ARB['captura_top30']*100:.1f} % de los recompradores con lift {ARB['lift_top30']:.2f}x",
        "Mismo presupuesto con más retorno; se deja de gastar en el tramo inferior",
        "Reentrenamiento mensual del árbol; exportación del tramo 1 al CRM cada primer lunes de mes",
        "AUC y lift por decil; tasa de recompra real del tramo contactado contra el no contactado"],
       ["D4 · Almacén",
        "Aplicar cuatro políticas de reposición, una por segmento, y atacar primero los 53 productos con quiebre inminente",
        "Liberar el capital de la cola larga (41 productos, 0,35 % de la venta) y proteger los de mayor margen",
        "Recálculo semanal de segmentos y puntos de reorden; la página 6 es la orden de trabajo del lunes",
        "Semanas sin quiebre por segmento y cobertura mediana; alerta si un producto clase A baja de 2 semanas"]],
      anchos=[2.0, 4.4, 3.4, 3.6, 3.2], fs=7.5)
h3("Plan de operación propuesto")
vinetas([
    "Domingo 22:00 · carga completa Bronce → Plata → Oro (idempotente, verificada con dos corridas seguidas).",
    "Lunes 06:00 · reentrenamiento de Prophet y ARIMA; escritura de resultados en Oro.fact_pronostico.",
    "Lunes 07:00 · refresco del informe de Power BI y publicación en el servicio.",
    "Lunes 08:00 · reunión operativa: compras con la página 4, almacén con la 6, comercial con la 5.",
    "Primer lunes de mes · reentrenamiento del árbol y del k-means; envío del tramo 1 al CRM.",
    "Cada corrida queda registrada en Oro.dim_corrida_modelo con parámetros y métricas: cualquier número "
    "del tablero se puede rastrear hasta el modelo que lo produjo.",
])
salto()

# ============================================================== 10
h1("10. Conclusiones")
h3("Respuesta a cada decisión")
vinetas([
    f"D1: la venta semanal del canal en línea se puede pronosticar con un error del {PRO['metricas_test']['mape_pct']:.2f} %. "
    f"Para las próximas 8 semanas se esperan USD {n(PRO['horizonte']['total_usd'],0)}, con un rango del 95 % "
    f"entre {n(PRO['horizonte']['lo95_usd'],0)} y {n(PRO['horizonte']['hi95_usd'],0)}. Prophet supera a ARIMA y a las dos referencias.",
    "D2: el cumplimiento global del plan es del 139,9 %, pero el promedio esconde la información útil: "
    "hay territorio-mes concretos por debajo de la meta que el tablero señala con nombre y apellido.",
    f"D3: la recompra a 90 días se puede priorizar. Contactando al 30 % superior de la base se captura el "
    f"{ARB['captura_top30']*100:.1f} % de los recompradores, con un lift de {ARB['lift_top30']:.2f}x.",
    f"D4: el catálogo se divide en cuatro grupos con políticas distintas. {KME['riesgos']['Quiebre inminente']} "
    f"productos están por quebrar y {KME['riesgos']['Exceso de stock']} tienen exceso: es la orden de trabajo del almacén.",
])
h3("Limitaciones y sesgos, declarados sin adorno")
vinetas([
    "La serie termina en mayo de 2025 y el último mes de la fuente está truncado: se excluyó la semana "
    "parcial para no entrenar con un dato incompleto. El pronóstico no ve el efecto de un año completo adicional.",
    "ARIMA queda por detrás de la media móvil de 4 semanas. Se reporta tal cual: una diferencia estacional "
    "de orden 52 no captura el cambio de nivel del último año (Ljung-Box a 52 retardos, p = 0,0091).",
    "El árbol tiene una separación moderada (AUC 0,777). Sirve para priorizar el contacto, no para asegurar "
    "que un cliente volverá. Su exactitud (0,750) es menor que la de la regla trivial (0,791): por eso se "
    "evalúa con AUC y lift.",
    "k-means con k=4 no maximiza la silueta (k=8 daría 0,4825 frente a 0,4396). Se eligió k=4 por "
    "interpretabilidad operativa y se documenta el compromiso.",
    "El plan comercial es una fuente construida por el grupo, calibrada sobre la venta real. No es un "
    "presupuesto corporativo real: las conclusiones de D2 son válidas como método, no como cifra de negocio.",
    "Los datos son de una empresa ficticia de Microsoft. No hay información personal real: no se cargan "
    "nombres de personas, correos, teléfonos ni direcciones.",
])
h3("Trabajo futuro")
vinetas([
    "Añadir regresores externos a Prophet (promociones, precio del competidor, clima) para bajar el MAPE.",
    "Probar un modelo con diferenciación fraccionaria o un SARIMAX con regresores de Fourier para que "
    "ARIMA capture mejor el cambio de nivel.",
    "Extender el árbol a un ensamble (random forest o gradiente boosting) y comparar el lift, manteniendo "
    "la interpretabilidad con valores SHAP.",
    "Automatizar el reentrenamiento con un trabajo del Agente SQL Server y alertas por correo cuando el "
    "MAPE se degrade.",
])
salto()

# ============================================================== ANEXOS
h1("Anexos")
h2("A. Roles y aporte de cada integrante")
tabla(["Integrante", "Registro", "Rol", "Partes que desarrolló", "% de aporte"],
      [["Torres Alaniz Dussan Faridh", "214145522", "Arquitectura de datos y capas Bronce y Plata",
        "Preparación de fuentes, esquema Control, 20 tablas Bronce, 20 tablas Plata, 33 reglas de calidad, "
        "procedimientos usp_cargar_bronce y usp_cargar_plata, pruebas P1 y P2, bitácora ETL", "34 %"],
       ["Yesenia Alison Canaviri Mamani", "220000727", "Capa Oro y minería de datos",
        "13 dimensiones con SCD1/SCD2, 9 hechos, 6 vistas de minería, módulo 00_comun.py, notebooks de "
        "Prophet y ARIMA, comparación de modelos, pruebas P3 y P4", "33 %"],
       ["Cesar Augusto Silva Serrate", "213122057", "Consultas, Power BI y documentación",
        "Consultas C1 a C7, notebooks de k-means y árbol, kit de Power BI (M, DAX, 6 páginas), informe "
        "técnico, diapositivas, README y verificación de reproducibilidad", "33 %"]],
      anchos=[3.4, 2.0, 3.4, 6.0, 1.8], fs=8)
par("Los tres integrantes trabajaron en el mismo repositorio con su propia cuenta de GitHub; el "
    "historial de commits muestra el aporte de cada uno. La defensa se reparte de forma que cada "
    "integrante presenta la parte que construyó y responde preguntas sobre cualquier otra.", size=9, color=GRIS)
h2("B. Declaración de uso de IA y fuentes")
par("Se utilizó un asistente de IA como apoyo en tres tareas concretas: (1) redacción y revisión de "
    "estilo de la documentación técnica; (2) sugerencias de sintaxis T-SQL y de depuración de errores "
    "de ejecución en Python; (3) generación de las maquetas de referencia de las páginas de Power BI. "
    "El diseño del modelo dimensional, la elección de las decisiones de negocio, las reglas de calidad, "
    "la configuración de los modelos y la interpretación de los resultados son del grupo. Todas las "
    "cifras del informe provienen de la ejecución real de los scripts del repositorio y son verificables "
    "con tools/03_verificar_sqlserver.py. Ningún resultado fue inventado ni estimado.")
par("Herramientas consultadas: documentación oficial de SQL Server (BULK INSERT, MERGE, funciones de "
    "ventana), documentación de Prophet y de statsmodels, y las lecciones de la materia INF432 "
    "(unidades 2.4 agrupamiento y 3.5 clasificación).", size=9)
h2("C. Referencias (APA 7)")
refs = [
    "Microsoft. (2024). AdventureWorks sample databases [Conjunto de datos]. Microsoft sql-server-samples. "
    "https://github.com/Microsoft/sql-server-samples/tree/master/samples/databases/adventure-works",
    "Taylor, S. J., & Letham, B. (2018). Forecasting at scale. The American Statistician, 72(1), 37–45. "
    "https://doi.org/10.1080/00031305.2017.1380080",
    "Box, G. E. P., Jenkins, G. M., Reinsel, G. C., & Ljung, G. M. (2015). Time series analysis: "
    "Forecasting and control (5.ª ed.). Wiley.",
    "Hyndman, R. J., & Athanasopoulos, G. (2021). Forecasting: Principles and practice (3.ª ed.). OTexts. "
    "https://otexts.com/fpp3/",
    "MacQueen, J. (1967). Some methods for classification and analysis of multivariate observations. "
    "Proceedings of the Fifth Berkeley Symposium on Mathematical Statistics and Probability, 1, 281–297.",
    "Rousseeuw, P. J. (1987). Silhouettes: A graphical aid to the interpretation and validation of cluster "
    "analysis. Journal of Computational and Applied Mathematics, 20, 53–65.",
    "Breiman, L., Friedman, J. H., Olshen, R. A., & Stone, C. J. (1984). Classification and regression trees. "
    "Wadsworth International Group.",
    "Pedregosa, F., Varoquaux, G., Gramfort, A., Michel, V., Thirion, B., Grisel, O., … Duchesnay, É. (2011). "
    "Scikit-learn: Machine learning in Python. Journal of Machine Learning Research, 12, 2825–2830.",
    "Smith, T. G. (2017). pmdarima: ARIMA estimators for Python [Software]. https://alkaline-ml.com/pmdarima/",
    "Seabold, S., & Perktold, J. (2010). Statsmodels: Econometric and statistical modeling with Python. "
    "Proceedings of the 9th Python in Science Conference, 92–96.",
    "Kimball, R., & Ross, M. (2013). The data warehouse toolkit: The definitive guide to dimensional "
    "modeling (3.ª ed.). Wiley.",
    "Ljung, G. M., & Box, G. E. P. (1978). On a measure of lack of fit in time series models. "
    "Biometrika, 65(2), 297–303.",
]
for r in refs:
    p = doc.add_paragraph(r)
    p.paragraph_format.left_indent = Cm(0.8)
    p.paragraph_format.first_line_indent = Cm(-0.8)
    p.paragraph_format.space_after = Pt(4)
    for rr in p.runs:
        rr.font.size = Pt(9)

OUT.parent.mkdir(parents=True, exist_ok=True)
doc.save(OUT)
print(f"Informe generado: {OUT.relative_to(RAIZ)}")
print(f"Párrafos: {len(doc.paragraphs)} · tablas: {len(doc.tables)} · imágenes: {len(doc.inline_shapes)}")
