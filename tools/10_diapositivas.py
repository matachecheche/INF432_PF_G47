# -*- coding: utf-8 -*-
"""
INF432 · Proyecto final · Grupo 47
tools/10_diapositivas.py · genera docs/INF432_PF_G47_Diapositivas.pptx (18 láminas).

Sigue el orden de la plantilla oficial. Ningún texto de contenido baja de 14 pt.
Uso: python tools/10_diapositivas.py  → después soffice --convert-to pdf
"""
from __future__ import annotations

import json
from pathlib import Path

import pandas as pd
from pptx import Presentation
from pptx.dml.color import RGBColor
from pptx.enum.text import PP_ALIGN
from pptx.util import Cm, Emu, Pt

RAIZ = Path(__file__).resolve().parents[1]
P = RAIZ / "data" / "processed"
FIGM = RAIZ / "mineria" / "figuras"
FIGD = RAIZ / "docs" / "figuras"
PBI = RAIZ / "powerbi" / "paginas"
OUT = RAIZ / "docs" / "INF432_PF_G47_Diapositivas.pptx"

CIF = json.loads((P / "cifras_control_esperadas.json").read_text(encoding="utf-8"))
PRO = json.loads((P / "prophet_resultados.json").read_text(encoding="utf-8"))
ARB = json.loads((P / "arbol_resultados.json").read_text(encoding="utf-8"))
KME = json.loads((P / "kmeans_resultados.json").read_text(encoding="utf-8"))
CMP = json.loads((P / "comparacion_final.json").read_text(encoding="utf-8"))
COMP = pd.read_csv(P / "comparacion_pronosticos.csv")

AZUL = RGBColor(0x1D, 0x4E, 0xD8)
VERDE = RGBColor(0x05, 0x96, 0x69)
AMBAR = RGBColor(0xB4, 0x53, 0x09)
MORADO = RGBColor(0x93, 0x33, 0xEA)
GRIS = RGBColor(0x47, 0x55, 0x69)
NEGRO = RGBColor(0x0F, 0x17, 0x2A)
BLANCO = RGBColor(0xFF, 0xFF, 0xFF)
CLARO = RGBColor(0xF1, 0xF5, 0xF9)
ROJO = RGBColor(0xDC, 0x26, 0x26)

prs = Presentation()
prs.slide_width = Cm(33.867)
prs.slide_height = Cm(19.05)
W, H = 33.867, 19.05
BLANK = prs.slide_layouts[6]
MIN_PT = 14
contador = [0]


def n(x, d=0):
    return f"{x:,.{d}f}".replace(",", " ")


def nueva(titulo, subtitulo=None, kicker=None):
    s = prs.slides.add_slide(BLANK)
    fondo = s.shapes.add_shape(1, 0, 0, prs.slide_width, prs.slide_height)
    fondo.fill.solid(); fondo.fill.fore_color.rgb = BLANCO; fondo.line.fill.background()
    barra = s.shapes.add_shape(1, 0, 0, prs.slide_width, Cm(0.28))
    barra.fill.solid(); barra.fill.fore_color.rgb = AZUL; barra.line.fill.background()
    y = 0.85
    if kicker:
        t = caja(s, 1.3, y, 30, 0.8, kicker.upper(), 14, AZUL, bold=True)
        y += 0.85
    caja(s, 1.3, y, 31.2, 1.5, titulo, 22, NEGRO, bold=True)
    y += 1.55
    if subtitulo:
        caja(s, 1.3, y, 31.2, 1.0, subtitulo, 16, GRIS)
        y += 1.05
    contador[0] += 1
    pie(s, contador[0])
    return s, y + 0.35


def caja(s, x, y, w, h, texto, size=14, color=NEGRO, bold=False, align=PP_ALIGN.LEFT, fondo=None):
    tb = s.shapes.add_textbox(Cm(x), Cm(y), Cm(w), Cm(h))
    tf = tb.text_frame; tf.word_wrap = True
    tf.margin_left = tf.margin_right = Cm(0.1)
    tf.margin_top = tf.margin_bottom = 0
    lineas = texto.split("\n")
    for i, ln in enumerate(lineas):
        p = tf.paragraphs[0] if i == 0 else tf.add_paragraph()
        p.text = ln
        p.alignment = align
        p.space_after = Pt(3)
        for r in p.runs:
            r.font.size = Pt(max(size, MIN_PT)); r.font.color.rgb = color; r.font.bold = bold
            r.font.name = "Calibri"
    if fondo:
        tb.fill.solid(); tb.fill.fore_color.rgb = fondo
    return tb


def tarjeta(s, x, y, w, h, valor, etiqueta, color=AZUL):
    b = s.shapes.add_shape(1, Cm(x), Cm(y), Cm(w), Cm(h))
    b.fill.solid(); b.fill.fore_color.rgb = CLARO
    b.line.color.rgb = RGBColor(0xE2, 0xE8, 0xF0); b.line.width = Pt(1)
    b.shadow.inherit = False
    caja(s, x + 0.35, y + 0.35, w - 0.7, 1.3, valor, 24, color, bold=True)
    caja(s, x + 0.35, y + 1.75, w - 0.7, h - 2.0, etiqueta, 14, GRIS)


def vinetas(s, x, y, w, items, size=15, color=NEGRO, sep=0.95):
    for i, it in enumerate(items):
        caja(s, x, y + i * sep, 0.5, 0.8, "•", size, AZUL, bold=True)
        caja(s, x + 0.55, y + i * sep, w - 0.55, sep, it, size, color)


def imagen(s, ruta, x, y, w=None, h=None):
    if not Path(ruta).exists():
        return
    kw = {}
    if w:
        kw["width"] = Cm(w)
    if h:
        kw["height"] = Cm(h)
    s.shapes.add_picture(str(ruta), Cm(x), Cm(y), **kw)


def tabla(s, x, y, w, enc, filas, anchos=None, fs=14, alto=0.85):
    nr, nc = len(filas) + 1, len(enc)
    t = s.shapes.add_table(nr, nc, Cm(x), Cm(y), Cm(w), Cm(alto * nr)).table
    if anchos:
        for i, a in enumerate(anchos):
            t.columns[i].width = Cm(a)
    for j, e in enumerate(enc):
        c = t.cell(0, j); c.text = str(e)
        c.fill.solid(); c.fill.fore_color.rgb = AZUL
        for p in c.text_frame.paragraphs:
            p.alignment = PP_ALIGN.LEFT
            for r in p.runs:
                r.font.size = Pt(max(fs, MIN_PT)); r.font.bold = True; r.font.color.rgb = BLANCO
    for i, f in enumerate(filas, start=1):
        for j, v in enumerate(f):
            c = t.cell(i, j); c.text = "" if v is None else str(v)
            c.fill.solid(); c.fill.fore_color.rgb = BLANCO if i % 2 else CLARO
            for p in c.text_frame.paragraphs:
                for r in p.runs:
                    r.font.size = Pt(max(fs, MIN_PT)); r.font.color.rgb = NEGRO
    return t


def pie(s, num):
    caja(s, 1.3, 18.0, 26, 0.7,
         "INF432 · Proyecto final · CicloVentas · Grupo G47", 14, GRIS)
    caja(s, 30.5, 18.0, 2.0, 0.7, str(num), 14, GRIS, align=PP_ALIGN.RIGHT)


def nota(s, texto):
    s.notes_slide.notes_text_frame.text = texto


# ============================================================ 1 portada
s = prs.slides.add_slide(BLANK)
f = s.shapes.add_shape(1, 0, 0, prs.slide_width, prs.slide_height)
f.fill.solid(); f.fill.fore_color.rgb = AZUL; f.line.fill.background()
caja(s, 2.0, 1.6, 30, 1.0, "UAGRM · FACULTAD DE INGENIERÍA EN CIENCIAS DE LA COMPUTACIÓN Y TELECOMUNICACIONES", 15, BLANCO, bold=True)
caja(s, 2.0, 2.7, 30, 0.9, "INF432 · Sistemas para el Soporte a la Toma de Decisiones", 17, BLANCO)
caja(s, 2.0, 4.6, 30, 1.0, "Proyecto final · Sistema de soporte a la decisión", 18, BLANCO)
caja(s, 2.0, 6.2, 30, 3.4, "CicloVentas", 54, BLANCO, bold=True)
caja(s, 2.0, 9.6, 30, 1.6, "Comercializadora mayorista de bicicletas y accesorios", 22, BLANCO)
caja(s, 2.0, 11.4, 30, 1.2, "DW por capas · Prophet + ARIMA + k-means + árbol de decisión · Power BI", 16, BLANCO)
caja(s, 2.0, 13.6, 30, 2.4,
     "Grupo G47\nTorres Alaniz Dussan Faridh · Yesenia Alison Canaviri Mamani · Cesar Augusto Silva Serrate", 16, BLANCO)
caja(s, 2.0, 16.4, 30, 0.9, "Docente: Ing. Oscar Abuawad · Gestión II/2026 · 04/12/2026", 15, BLANCO)
nota(s, "Buenas tardes. Somos el grupo 47. Presentamos CicloVentas, un sistema de soporte a la decisión "
        "para una comercializadora mayorista de bicicletas. Construimos un data warehouse en tres capas, "
        "cuatro modelos de minería y seis páginas de Power BI. La exposición dura 20 minutos.")

# ============================================================ 2 equipo
s, y = nueva("Nuestro equipo", "¿Quiénes somos y qué hizo cada uno?", kicker="Grupo G47")
datos = [("1", "Torres Alaniz Dussan Faridh", "Registro 214145522",
          "Arquitectura de datos · capas Bronce y Plata",
          "Preparación de las 3 fuentes, esquema Control, 20 tablas Bronce, 20 tablas Plata, 33 reglas de calidad y bitácora ETL."),
         ("2", "Yesenia Alison Canaviri Mamani", "Registro 220000727",
          "Capa Oro · minería de datos",
          "13 dimensiones con SCD1 y SCD2, 9 hechos, 6 vistas de minería, notebooks de Prophet y ARIMA y la comparación de modelos."),
         ("3", "Cesar Augusto Silva Serrate", "Registro 213122057",
          "Consultas · Power BI · documentación",
          "Consultas C1 a C7, notebooks de k-means y árbol de decisión, kit de Power BI, informe técnico y diapositivas.")]
for i, (num, nom, reg, rol, det) in enumerate(datos):
    x = 1.3 + i * 10.6
    b = s.shapes.add_shape(1, Cm(x), Cm(y), Cm(10.1), Cm(9.6))
    b.fill.solid(); b.fill.fore_color.rgb = CLARO; b.line.color.rgb = RGBColor(0xE2, 0xE8, 0xF0)
    caja(s, x + 0.5, y + 0.4, 2.0, 1.4, num, 34, AZUL, bold=True)
    caja(s, x + 0.5, y + 2.0, 9.1, 1.6, nom, 17, NEGRO, bold=True)
    caja(s, x + 0.5, y + 3.5, 9.1, 0.8, reg, 14, GRIS)
    caja(s, x + 0.5, y + 4.4, 9.1, 1.4, rol, 15, AZUL, bold=True)
    caja(s, x + 0.5, y + 5.9, 9.1, 3.4, det, 14, NEGRO)
nota(s, "Cada uno presenta la parte que construyó, pero cualquiera puede responder sobre cualquier parte. "
        "Los tres trabajamos en el mismo repositorio con nuestra propia cuenta: el historial de commits lo muestra.")

# ============================================================ 3 organización
s, y = nueva("CicloVentas: cómo decide hoy y qué le falta",
             "Mayorista de bicicletas, componentes y accesorios · 10 territorios · 6 países", kicker="La organización")
tarjeta(s, 1.3, y, 7.4, 3.2, "USD 109,8 M", "Venta neta histórica conciliada en las tres capas")
tarjeta(s, 9.1, y, 7.4, 3.2, "31 465", "Pedidos en 3 años de operación", VERDE)
tarjeta(s, 16.9, y, 7.4, 3.2, "26,7 %", "Participación del canal en línea, el que más crece", AMBAR)
tarjeta(s, 24.7, y, 7.4, 3.2, "4 decisiones", "Se toman hoy con planillas, sin modelo", MORADO)
y2 = y + 3.8
tabla(s, 1.3, y2, 31.2, ["Cómo decide hoy", "Qué problema tiene", "Qué gana si decide con datos"],
      [["Compras: promedio de las últimas 4 semanas", "Ignora la estacionalidad y los feriados",
        "Pronóstico con intervalo: error de 8,21 % en lugar de 9,37 %"],
       ["Comercial: compara la meta al cierre de mes", "Detecta el desvío cuando ya no puede corregir",
        "Semáforo por territorio con 3 semanas de anticipación"],
       ["Marketing: correo masivo a toda la base", "Gasta en clientes que no iban a volver",
        "Con el 30 % de la base captura el 64,3 % de los recompradores"],
       ["Almacén: la misma regla para todo el catálogo", "Quiebre en los que más venden y exceso en la cola larga",
        "Cuatro políticas distintas y 53 alertas de quiebre"]],
      anchos=[10.4, 10.4, 10.4], fs=14, alto=1.5)
nota(s, "El problema no es la falta de datos: la empresa tiene tres años de transacciones. El problema es "
        "que decide con promedios. Nuestro sistema convierte esos datos en cuatro respuestas concretas.")

# ============================================================ 4 requerimientos
s, y = nueva("Cuatro decisiones que el sistema apoya",
             "Cada algoritmo, cada consulta y cada página apunta a una de estas filas", kicker="Requerimientos")
tabla(s, 1.3, y, 31.2, ["Decisión", "Decisor y frecuencia", "KPI (fórmula)", "Técnica"],
      [["D1 · Cuánto comprar y cuánta capacidad preparar", "Jefe de Compras · semanal",
        "MAPE = media(|real − previsto| / real) × 100", "Prophet + ARIMA vs. 2 referencias"],
       ["D2 · Dónde reforzar ventas y marketing", "Gerente Comercial · mensual",
        "Cumplimiento = venta neta / meta de ingresos", "SQL ROLLUP y CUBE sobre metas"],
       ["D3 · A quién contactar en la campaña", "Jefe de Marketing · mensual",
        "Lift = tasa del tramo / tasa de la base", "Árbol de decisión · recompra 90 días"],
       ["D4 · Qué política de stock aplicar", "Jefe de Almacén · semanal",
        "Cobertura = stock / demanda semanal", "k-means k=4 + ABC y punto de reorden"]],
      anchos=[9.6, 6.6, 8.0, 7.0], fs=14, alto=1.9)
caja(s, 1.3, y + 9.9, 31.2, 1.4,
     "Las cuatro decisiones tienen decisor, frecuencia, KPI con fórmula y técnica asignada: ninguna queda sin dueño.",
     16, AZUL, bold=True)
nota(s, "Esta matriz es el contrato del proyecto. Todo lo que viene después se puede rastrear hasta una de "
        "estas cuatro filas. Si algo no apoya una decisión, no está en el proyecto.")

# ============================================================ 5 solución
s, y = nueva("Data warehouse en tres capas: Bronce, Plata y Oro",
             "Cada capa tiene su propio procedimiento almacenado y ninguna salta pasos", kicker="La solución")
imagen(s, FIGD / "arquitectura.png", 3.9, y, w=26.0)
nota(s, "Bronce guarda el archivo tal cual. Plata tipa y limpia con 33 reglas. Oro es el modelo estrella. "
        "Python lee solo vistas de Oro y escribe sus resultados de vuelta en Oro. Power BI lee solo Oro. "
        "El esquema Control registra cada carga.")

# ============================================================ 6 datos
s, y = nueva("Tres fuentes integradas, una sola versión de la verdad",
             "Base operacional + plan comercial + calendario de feriados", kicker="Los datos")
tarjeta(s, 1.3, y, 7.4, 3.2, "3", "Fuentes heterogéneas integradas")
tarjeta(s, 9.1, y, 7.4, 3.2, "121 317", "Filas en el hecho principal de ventas", VERDE)
tarjeta(s, 16.9, y, 7.4, 3.2, "155", "Semanas completas en la serie de pronóstico", AMBAR)
tarjeta(s, 24.7, y, 7.4, 3.2, "14", "Filas rechazadas y registradas con su regla", ROJO)
y2 = y + 3.8
tabla(s, 1.3, y2, 31.2, ["Fuente", "Formato y licencia", "Filas", "Problema de calidad y tratamiento"],
      [["AdventureWorks OLTP", "18 TSV · Microsoft, licencia MIT", n(sum(v for k, v in CIF["bronce_filas"].items() if k not in ("plan_metas","feriados_us"))),
        "Todo llega como texto; Sales.Store excluido por XML embebido"],
       ["Plan comercial 2024-2025", "XLSX + CSV · elaboración del grupo", "134",
        "14 filas defectuosas: se rechazan y se registran, quedan 120"],
       ["Feriados de EE. UU.", "CSV · dominio público", "60",
        "Fechas diarias frente a serie semanal: se trasladan al lunes"]],
      anchos=[6.6, 8.4, 3.0, 13.2], fs=14, alto=1.6)
caja(s, 1.3, y2 + 6.8, 31.2, 1.0,
     "dim_territorio es la dimensión conformada: une la base operacional con el plan comercial.", 15, AZUL, bold=True)
nota(s, "La fuente 1 está limpia: el perfilado no encontró violaciones. Los rechazos vienen de la fuente 2, "
        "donde inyectamos defectos deliberados para poder demostrar el registro de rechazos.")

# ============================================================ 7 capa oro
s, y = nueva("Modelo estrella: una fila por línea de pedido",
             "13 dimensiones · 9 hechos · 6 vistas de minería", kicker="Capa Oro")
imagen(s, FIGD / "modelo_estrella.png", 1.3, y - 0.2, w=18.6)
x = 23.4
caja(s, x, y, 9.1, 0.8, "Grano", 16, AZUL, bold=True)
caja(s, x, y + 0.85, 9.1, 1.6, "Una fila por línea de pedido (sales_order_detail_id)", 14, NEGRO)
caja(s, x, y + 2.7, 9.1, 0.8, "Decisiones de diseño", 16, AZUL, bold=True)
vinetas(s, x, y + 3.6, 9.1, ["Claves sustitutas IDENTITY", "Miembro desconocido −1 en las 13",
                             "SCD2 en producto, SCD1 en el resto", "Estrella puro, sin copo de nieve",
                             "Índices en claves foráneas"], 14, sep=1.0)
nota(s, "Elegimos estrella y no copo de nieve porque con 121 mil líneas no justifica normalizar categorías y "
        "Power BI resuelve mejor un solo salto. SCD2 solo en producto: si sobrescribiéramos el costo, el "
        "margen histórico cambiaría retroactivamente.")

# ============================================================ 8 ETL
s, y = nueva("Cómo llegan los datos y cómo sabemos que están bien",
             "La carga completa se ejecutó dos veces seguidas sin duplicar nada", kicker="Proceso ETL por capas")
tabla(s, 1.3, y, 31.2, ["Fuentes → Bronce", "Bronce → Plata", "Plata → Oro: dimensiones", "Plata → Oro: hechos"],
      [["BULK INSERT de 20 archivos, todo NVARCHAR(500), sin transformar",
        "TRY_CONVERT + 33 reglas de calidad; dedup con ROW_NUMBER; rechazos a Control",
        "dim_fecha generada con feriados; SCD2 con hash SHA2_256; MERGE SCD1; miembro −1",
        "Lookup de claves sustitutas con COALESCE(..., −1); conciliación de importes"]],
      anchos=[7.8, 7.8, 7.8, 7.8], fs=14, alto=2.4)
y2 = y + 5.3
tarjeta(s, 1.3, y2, 7.4, 3.2, n(sum(CIF["bronce_filas"].values())), "Filas cargadas en Bronce")
tarjeta(s, 9.1, y2, 7.4, 3.2, "14", "Filas rechazadas en Plata, todas registradas", ROJO)
tarjeta(s, 16.9, y2, 7.4, 3.2, "121 317", "Filas de hechos en Oro", VERDE)
tarjeta(s, 24.7, y2, 7.4, 3.2, "0,0000", "Diferencia de montos Plata − Oro", AZUL)
caja(s, 1.3, y2 + 3.7, 31.2, 1.0,
     "Prueba P1: 62 tablas comparadas entre las dos cargas · 0 diferencias · la carga es idempotente.",
     16, VERDE, bold=True)
nota(s, "Esta es la lámina que responde a la pregunta «¿cómo sé que no perdiste ni duplicaste datos?». "
        "La diferencia de importes entre capas es cero y las dos cargas produjeron las mismas filas en las 62 tablas.")

# ============================================================ 9 consultas
s, y = nueva("Siete consultas: el margen está muy concentrado",
             "ROLLUP, CUBE y funciones de ventana sobre la capa Oro", kicker="Consultas analíticas")
imagen(s, FIGM / "k03_grupos.png", 19.0, y, w=13.5)
tabla(s, 1.3, y, 17.0, ["N.º", "Técnica", "Hallazgo"],
      [["C1", "ROLLUP", "USD 50,0 M · margen 12,59 %"],
       ["C2", "LAG 1/52 · MM4", "+292,9 % interanual"],
       ["C3", "RANK · NTILE", "30 productos = 81,1 % del margen"],
       ["C4", "Cohortes · deciles", "Decil 1: 63,3 % vs. 26,3 %"],
       ["C5", "ABC + k-means", "42 clase A · 53 en quiebre"],
       ["C6", "CUBE · GROUPING_ID", "8 combinaciones canal × zona"],
       ["C7", "Ventanas de error", "Prophet gana: 8,21 % MAPE"]],
      anchos=[1.6, 5.6, 9.8], fs=14, alto=1.05)
caja(s, 1.3, y + 9.2, 31.2, 1.4,
     "DECISIÓN QUE APOYA · D4: proteger primero los 30 productos que dejan el 81 % del margen y "
     "atacar los 53 que están por quebrar.", 15, AZUL, bold=True)
nota(s, "C5 es la consulta que demuestra que la minería vive en el DW: cruza el ABC calculado con ventanas "
        "con el segmento que escribió k-means en la capa Oro. No es un CSV pegado.")

# ============================================================ 10 Prophet
s, y = nueva("Prophet: tendencia creciente y estacionalidad que se repite",
             "Serie semanal del canal en línea · 155 semanas", kicker="Minería 1 · Prophet")
imagen(s, FIGM / "p04_componentes.png", 17.4, y - 0.3, h=12.4)
caja(s, 1.3, y, 15.4, 0.8, "Configuración", 16, AZUL, bold=True)
vinetas(s, 1.3, y + 0.9, 15.4,
        ["Modo multiplicativo: la amplitud crece con el nivel",
         "changepoint_prior_scale = 0,5 · Fourier de orden 5",
         "60 feriados trasladados al lunes de su semana",
         "Elegido por validación cruzada, no mirando la prueba"], 14, sep=1.0)
caja(s, 1.3, y + 5.2, 15.4, 0.8, "Validación cruzada", 16, AZUL, bold=True)
caja(s, 1.3, y + 6.1, 15.4, 1.4, f"5 cortes de origen rodante · MAPE medio {PRO['cv']['mape_pct']:.2f} %", 15, NEGRO)
caja(s, 1.3, y + 7.6, 15.4, 0.8, "Lectura", 16, AZUL, bold=True)
caja(s, 1.3, y + 8.5, 15.4, 2.6,
     "La tendencia pasa de 99 408 a 382 433 USD semanales. El plan de compras no puede usar el promedio "
     "del año pasado: el nivel casi se cuadruplicó.", 14, NEGRO)
nota(s, "Prophet separa tendencia, estacionalidad y feriados. La adaptación propia del grupo es trasladar "
        "los feriados diarios al lunes de su semana, porque la serie es semanal. La configuración se eligió "
        "con validación cruzada sobre el entrenamiento.")

# ============================================================ 11 ARIMA
s, y = nueva("ARIMA: el modelo y su diagnóstico",
             "Misma serie y misma división que Prophet: 143 de entrenamiento y 12 de prueba",
             kicker="Minería 2 · ARIMA")
imagen(s, FIGM / "a02_diagnostico.png", 16.6, y + 0.4, w=16.0)
caja(s, 1.3, y, 14.6, 0.8, "Modelo", 16, AZUL, bold=True)
caja(s, 1.3, y + 0.9, 14.6, 1.4, "SARIMAX(2,1,0) × (1,1,0)₅₂", 20, NEGRO, bold=True)
caja(s, 1.3, y + 2.5, 14.6, 0.8, "Cómo se eligió", 16, AZUL, bold=True)
vinetas(s, 1.3, y + 3.4, 14.6,
        ["60 candidatos ajustados, criterio AIC",
         "Se descartan los que fallan Ljung-Box a 10 retardos",
         "Entre los válidos, menor RMSE en validación rodante",
         "Paridad verificada con pmdarima: diferencia 0,0000"], 14, sep=1.0)
caja(s, 1.3, y + 7.7, 14.6, 0.8, "Diagnóstico honesto", 16, ROJO, bold=True)
caja(s, 1.3, y + 8.6, 14.6, 2.4,
     "Ljung-Box p(10) = 0,1170: residuos sin autocorrelación de corto plazo. Pero p(52) = 0,0091: "
     "queda estructura estacional sin capturar.", 14, NEGRO)
nota(s, "auto_arima con m=52 agotaba la memoria en nuestro equipo. Hicimos la búsqueda equivalente con "
        "statsmodels liberando memoria entre ajustes y verificamos que pmdarima reproduce exactamente el "
        "mismo modelo. Declaramos la limitación del retardo 52.")

# ============================================================ 12 comparación
s, y = nueva("Prophet gana: 8,21 % de error frente a 9,37 % actual",
             "Los cuatro modelos se miden sobre las mismas 12 semanas", kicker="Pronóstico · comparación")
tarjeta(s, 1.3, y, 7.4, 3.0, f"{COMP.iloc[0].mape_pct:.2f} %", "MAPE de Prophet", AZUL)
tarjeta(s, 9.1, y, 7.4, 3.0, f"{COMP.iloc[2].mape_pct:.2f} %", "MAPE de ARIMA", AMBAR)
tarjeta(s, 16.9, y, 7.4, 3.0, f"{COMP.iloc[1].mape_pct:.2f} %", "MAPE de la media móvil 4 (práctica actual)", VERDE)
tarjeta(s, 24.7, y, 7.4, 3.0, f"{COMP.iloc[3].mape_pct:.2f} %", "MAPE del estacional snaive 52", MORADO)
imagen(s, FIGM / "a03_comparacion.png", 1.3, y + 3.4, w=19.5)
caja(s, 21.6, y + 3.6, 10.9, 5.6,
     f"Compra sugerida a 8 semanas:\nUSD {n(PRO['horizonte']['total_usd'],0)}\n\n"
     f"Intervalo 95 %:\n{n(PRO['horizonte']['lo95_usd'],0)} – {n(PRO['horizonte']['hi95_usd'],0)}", 15, NEGRO)
caja(s, 1.3, y + 11.7, 31.2, 1.4,
     "DECISIÓN QUE APOYA · D1: comprometer el escenario central y reservar "
     f"USD {n(PRO['horizonte']['hi95_usd']-PRO['horizonte']['total_usd'],0)} para reposición rápida.",
     15, AZUL, bold=True)
nota(s, "ARIMA queda incluso por detrás de la media móvil. No lo escondemos: la serie creció mucho el último "
        "año y una diferencia estacional de orden 52 no captura ese cambio de nivel. Prophet sí, con puntos "
        "de cambio flexibles. La regla de acción convierte el intervalo en un presupuesto.")

# ============================================================ 13 k-means
s, y = nueva("Cuatro grupos de productos, cuatro políticas de stock",
             "k-means sobre 207 productos con venta en las últimas 52 semanas", kicker="Minería 3 · k-means")
tarjeta(s, 1.3, y, 7.4, 3.0, f"{KME['silueta']:.4f}", "Silueta con k = 4")
tarjeta(s, 9.1, y, 7.4, 3.0, "1,0000", "Rand ajustado entre 6 semillas: agrupación estable", VERDE)
tarjeta(s, 16.9, y, 7.4, 3.0, "53", "Productos con quiebre inminente", ROJO)
tarjeta(s, 24.7, y, 7.4, 3.0, "72", "Productos con exceso de stock", AMBAR)
imagen(s, FIGM / "k02_centroides.png", 1.3, y + 3.4, w=16.4)
tabla(s, 18.4, y + 3.5, 14.1, ["Grupo", "Productos", "Política"],
      [["A · Alto margen, regular", "36", "Stock de seguridad alto"],
       ["B · Alto valor, continuo", "66", "Revisión continua"],
       ["C · Intermitente", "64", "Revisión quincenal"],
       ["D · Cola larga", "41", "Comprar contra pedido"]],
      anchos=[6.5, 2.6, 5.0], fs=14, alto=1.2)
caja(s, 1.3, y + 10.6, 31.2, 1.4,
     "DECISIÓN QUE APOYA · D4: la cola larga son 41 productos con el 0,35 % de la venta; liberar ese "
     "capital y proteger los de mayor margen.", 15, AZUL, bold=True)
nota(s, "Elegimos k=4 aunque la silueta sigue subiendo hasta k=8: la mejora es de 0,04 y obligaría a operar "
        "ocho políticas de inventario. Documentamos el compromiso entre métrica e interpretabilidad.")

# ============================================================ 14 árbol
s, y = nueva("A quién contactar primero: el 30 % superior captura el 64 %",
             "Árbol de decisión · recompra en los 90 días siguientes al corte", kicker="Minería 4 · árbol de decisión")
tarjeta(s, 1.3, y, 7.4, 3.0, f"{ARB['metricas_test']['auc_roc']:.3f}", "AUC-ROC en prueba")
tarjeta(s, 9.1, y, 7.4, 3.0, f"{ARB['lift_top30']:.2f}x", "Lift del top 30 %", VERDE)
tarjeta(s, 16.9, y, 7.4, 3.0, f"{ARB['captura_top30']*100:.1f} %", "Recompradores capturados", AMBAR)
tarjeta(s, 24.7, y, 7.4, 3.0, "5 909", "Clientes con score guardado en Oro", MORADO)
imagen(s, FIGM / "t04_lift.png", 1.3, y + 3.4, w=16.4)
caja(s, 18.4, y + 3.5, 14.1, 0.8, "Sin fuga de datos", 16, AZUL, bold=True)
caja(s, 18.4, y + 4.4, 14.1, 2.6,
     "Variables solo con compras hasta el 2024-05-31. Etiqueta: compró entre el 2024-06-01 y el 2024-08-29.", 14, NEGRO)
caja(s, 18.4, y + 7.2, 14.1, 0.8, "Qué variables pesan", 16, AZUL, bold=True)
caja(s, 18.4, y + 8.1, 14.1, 2.4,
     "Margen que deja el cliente (35 %), ticket promedio (28 %), recencia (20 %) y antigüedad (15 %).", 14, NEGRO)
caja(s, 1.3, y + 10.6, 31.2, 1.4,
     "DECISIÓN QUE APOYA · D3: ordenar la base por probabilidad y contactar el tramo superior; "
     "la exactitud no sirve con clases desbalanceadas, se usa AUC y lift.", 15, AZUL, bold=True)
nota(s, "La clase positiva es el 20,85 %. Predecir siempre «no recompra» acierta el 79,13 %, más que el "
        "modelo. Por eso no reportamos exactitud como métrica principal: la decisión se toma con el ranking. "
        "El diseño temporal evita la fuga de datos.")

# ============================================================ 15 Power BI
s, y = nueva("Seis páginas conectadas solo a la capa Oro",
             "Cada página responde una decisión · 24 medidas DAX · 31 relaciones", kicker="Informes en Power BI")
imagen(s, PBI / "pagina_4.png", 1.3, y, w=21.0)
caja(s, 23.0, y, 9.5, 0.8, "Las seis páginas", 16, AZUL, bold=True)
vinetas(s, 23.0, y + 0.9, 9.5,
        ["1 · Resumen gerencial (D1, D2)", "2 · Tiempo y producto (D4)", "3 · Clientes y geografía (D3)",
         "4 · Pronóstico (D1)", "5 · Cumplimiento del plan (D2)", "6 · Segmentos y recompra (D3, D4)"], 14, sep=0.95)
caja(s, 23.0, y + 6.9, 9.5, 0.8, "Medidas DAX clave", 16, AZUL, bold=True)
caja(s, 23.0, y + 7.8, 9.5, 3.4,
     "Cumplimiento Meta % = DIVIDE([Venta Neta], [Meta Ingresos])\n\n"
     "Reserva Reposicion USD = [Techo 95] − [Pronóstico 8 semanas]", 14, NEGRO)
nota(s, "Todas las consultas M empiezan con Sql.Database y esquema Oro: no hay ninguna lectura de Bronce, "
        "Plata ni de archivos. La página 4 lee fact_pronostico: si reentrenamos y refrescamos, el número cambia solo.")

# ============================================================ 16 decisiones
s, y = nueva("Qué recomendamos hacer", "Respuesta, impacto, puesta en marcha y monitoreo", kicker="Decisiones")
tabla(s, 1.3, y, 31.2, ["Decisión", "Recomendación", "Impacto esperado", "Monitoreo"],
      [["D1 · Compras", f"Comprometer USD {n(PRO['horizonte']['total_usd'],0)} a 8 semanas y reservar "
        f"USD {n(PRO['horizonte']['hi95_usd']-PRO['horizonte']['total_usd'],0)}",
        "El error baja de 9,37 % a 8,21 %; menos quiebres en los picos",
        "Carga domingo 22:00 · reentrena lunes 06:00 · alerta si MAPE > 12 %"],
       ["D2 · Comercial", "Revisar el semáforo cada lunes y reforzar los territorio-mes bajo la meta",
        "Detectar el desvío 3 semanas antes del cierre", "Refresco diario · reunión de lunes con la página 5"],
       ["D3 · Marketing", "Contactar el 30 % superior por probabilidad de recompra",
        f"Captura el {ARB['captura_top30']*100:.1f} % de los recompradores con lift {ARB['lift_top30']:.2f}x",
        "Reentrena mensual · tramo 1 al CRM el primer lunes"],
       ["D4 · Almacén", "Cuatro políticas por segmento; atacar los 53 productos con quiebre inminente",
        "Liberar capital de la cola larga y proteger el margen",
        "Recálculo semanal · alerta si un clase A baja de 2 semanas"]],
      anchos=[4.0, 10.0, 8.6, 8.6], fs=14, alto=2.2)
nota(s, "Cada decisión tiene responsable, frecuencia y una métrica de vigilancia. El sistema no termina en "
        "el modelo: termina en una reunión de lunes con una acción concreta.")

# ============================================================ 17 cierre
s, y = nueva("Conclusiones y próximos pasos", None, kicker="Cierre")
cols = [("Lo que logramos", VERDE,
         ["DW en 3 capas reproducible desde una base vacía",
          "121 317 líneas conciliadas con diferencia 0,0000",
          "4 algoritmos evaluados y escritos en la capa Oro",
          "6 páginas de Power BI, una por decisión"]),
        ("Limitaciones", AMBAR,
         ["ARIMA queda detrás de la media móvil: se reporta tal cual",
          "El árbol prioriza, no asegura: AUC 0,777",
          "k=4 no maximiza la silueta: se eligió por operación",
          "El plan comercial es una fuente construida por el grupo"]),
        ("Próximos pasos", AZUL,
         ["Regresores externos en Prophet (promociones, clima)",
          "Ensamble para la recompra, con valores SHAP",
          "Reentrenamiento automático con el Agente SQL Server",
          "Alertas por correo cuando el MAPE se degrade"])]
for i, (tit, col, items) in enumerate(cols):
    x = 1.3 + i * 10.6
    b = s.shapes.add_shape(1, Cm(x), Cm(y), Cm(10.1), Cm(11.0))
    b.fill.solid(); b.fill.fore_color.rgb = CLARO; b.line.color.rgb = RGBColor(0xE2, 0xE8, 0xF0)
    caja(s, x + 0.5, y + 0.5, 9.1, 1.0, tit, 19, col, bold=True)
    vinetas(s, x + 0.5, y + 1.9, 9.1, items, 14, sep=2.0)
nota(s, "Cerramos con honestidad: reportamos también lo que no funcionó. ARIMA no superó a la referencia y "
        "lo explicamos con el diagnóstico. El valor del proyecto está en que cada decisión tiene una "
        "respuesta verificable.")

# ============================================================ 18 gracias
s = prs.slides.add_slide(BLANK)
f = s.shapes.add_shape(1, 0, 0, prs.slide_width, prs.slide_height)
f.fill.solid(); f.fill.fore_color.rgb = AZUL; f.line.fill.background()
caja(s, 2.0, 6.0, 30, 2.6, "Gracias. ¿Preguntas?", 46, BLANCO, bold=True)
caja(s, 2.0, 9.4, 30, 1.4, "Grupo G47 · CicloVentas · sistema de soporte a la decisión", 20, BLANCO)
caja(s, 2.0, 11.4, 30, 2.4,
     "Repositorio INF432_PF_G47 · etiqueta entrega-final\n"
     "Todo es reproducible: sql/ejecutar_todo.sql → mineria/01–04 → Power BI", 16, BLANCO)
nota(s, "Podemos ejecutar en vivo la carga completa, cualquier consulta, cualquier notebook o refrescar el "
        "informe. El repositorio está etiquetado como entrega-final.")

prs.save(OUT)
print(f"Diapositivas generadas: {OUT.relative_to(RAIZ)} · {len(prs.slides.__iter__.__self__._sldIdLst)} láminas")
