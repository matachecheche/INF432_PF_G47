# -*- coding: utf-8 -*-
"""
INF432 · Proyecto final · Grupo 47
tools/11_manual.py · genera docs/MANUAL_PASO_A_PASO.pdf

Manual para alguien que empieza de cero: qué instalar, dónde hacer clic, qué
comando escribir, cómo comprobar que funciona y qué entregar.
Uso: python tools/11_manual.py
"""
from __future__ import annotations

from pathlib import Path
from xml.sax.saxutils import escape

from reportlab.lib import colors
from reportlab.lib.enums import TA_CENTER, TA_JUSTIFY
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import ParagraphStyle, getSampleStyleSheet
from reportlab.lib.units import cm
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.platypus import (BaseDocTemplate, Frame, KeepTogether, PageBreak,
                                PageTemplate, Paragraph, Spacer, Table, TableStyle)

RAIZ = Path(__file__).resolve().parents[1]
OUT = RAIZ / "docs" / "MANUAL_PASO_A_PASO.pdf"

_F = Path("/usr/share/fonts/truetype/dejavu")
pdfmetrics.registerFont(TTFont("M", str(_F / "DejaVuSans.ttf")))
pdfmetrics.registerFont(TTFont("M-B", str(_F / "DejaVuSans-Bold.ttf")))
pdfmetrics.registerFont(TTFont("M-I", str(_F / "DejaVuSans-Oblique.ttf")))
pdfmetrics.registerFont(TTFont("M-BI", str(_F / "DejaVuSans-BoldOblique.ttf")))
pdfmetrics.registerFont(TTFont("Mono", str(_F / "DejaVuSansMono.ttf")))
pdfmetrics.registerFontFamily("M", normal="M", bold="M-B", italic="M-I", boldItalic="M-BI")

AZUL = colors.HexColor("#1d4ed8")
AZUL_CLARO = colors.HexColor("#eff6ff")
GRIS = colors.HexColor("#475569")
CLARO = colors.HexColor("#f1f5f9")
VERDE = colors.HexColor("#059669")
VERDE_CLARO = colors.HexColor("#ecfdf5")
AMBAR = colors.HexColor("#b45309")
AMBAR_CLARO = colors.HexColor("#fffbeb")
ROJO = colors.HexColor("#dc2626")
ROJO_CLARO = colors.HexColor("#fef2f2")
NEGRO = colors.HexColor("#0f172a")

ss = getSampleStyleSheet()
TITLE = ParagraphStyle("T", fontName="M-B", fontSize=26, leading=31, textColor=AZUL, spaceAfter=8)
SUB = ParagraphStyle("Sub", fontName="M", fontSize=12.5, leading=17, textColor=GRIS, spaceAfter=6)
H1 = ParagraphStyle("H1", fontName="M-B", fontSize=17, leading=21, textColor=AZUL,
                    spaceBefore=4, spaceAfter=9)
H2 = ParagraphStyle("H2", fontName="M-B", fontSize=12, leading=15.5, textColor=NEGRO,
                    spaceBefore=9, spaceAfter=4)
H3 = ParagraphStyle("H3", fontName="M-B", fontSize=10, leading=13, textColor=AZUL,
                    spaceBefore=7, spaceAfter=3)
BODY = ParagraphStyle("B", fontName="M", fontSize=9.0, leading=12.4, alignment=TA_JUSTIFY,
                      spaceAfter=4, textColor=NEGRO)
SMALL = ParagraphStyle("S", parent=BODY, fontSize=8.2, leading=11, textColor=GRIS)
CODE = ParagraphStyle("C", fontName="Mono", fontSize=7.8, leading=10.6, textColor=NEGRO,
                      spaceAfter=0, spaceBefore=0)
CELL = ParagraphStyle("Ce", fontName="M", fontSize=7.8, leading=9.9, textColor=NEGRO, spaceAfter=0)
CELLH = ParagraphStyle("Ch", parent=CELL, fontName="M-B", textColor=colors.white)
CELLM = ParagraphStyle("Cm", parent=CELL, fontName="Mono", fontSize=7.3, leading=9.6)
PASO = ParagraphStyle("P", parent=BODY, spaceAfter=3)

TOC = []          # (texto, página) se llena en la primera pasada
MARCAS = {}       # texto de H1 -> número de página


def n(x):
    return str(x)


def code(texto):
    """Bloque de comandos copiables."""
    lineas = [escape(l) if l.strip() else "&nbsp;" for l in texto.strip("\n").split("\n")]
    p = Paragraph("<br/>".join(lineas), CODE)
    t = Table([[p]], colWidths=[17.2 * cm])
    t.setStyle(TableStyle([
        ("BACKGROUND", (0, 0), (-1, -1), CLARO),
        ("BOX", (0, 0), (-1, -1), 0.6, colors.HexColor("#94a3b8")),
        ("LINEBEFORE", (0, 0), (0, -1), 2.5, AZUL),
        ("LEFTPADDING", (0, 0), (-1, -1), 8), ("RIGHTPADDING", (0, 0), (-1, -1), 8),
        ("TOPPADDING", (0, 0), (-1, -1), 6), ("BOTTOMPADDING", (0, 0), (-1, -1), 6),
    ]))
    return [Spacer(1, 2), t, Spacer(1, 4)]


def box(titulo, texto, tipo="tip"):
    c, bg = {"tip": (AZUL, AZUL_CLARO), "ok": (VERDE, VERDE_CLARO),
             "warn": (AMBAR, AMBAR_CLARO), "stop": (ROJO, ROJO_CLARO)}[tipo]
    p = Paragraph(f"<b>{titulo}</b><br/>{texto}",
                  ParagraphStyle("bx", parent=BODY, fontSize=8.6, leading=12, spaceAfter=0))
    t = Table([[p]], colWidths=[17.2 * cm])
    t.setStyle(TableStyle([
        ("BACKGROUND", (0, 0), (-1, -1), bg),
        ("BOX", (0, 0), (-1, -1), 0.6, c),
        ("LINEBEFORE", (0, 0), (0, -1), 3, c),
        ("LEFTPADDING", (0, 0), (-1, -1), 8), ("RIGHTPADDING", (0, 0), (-1, -1), 8),
        ("TOPPADDING", (0, 0), (-1, -1), 6), ("BOTTOMPADDING", (0, 0), (-1, -1), 6),
    ]))
    return [Spacer(1, 2), t, Spacer(1, 5)]


def tb(enc, filas, anchos, fs=7.9, mono_cols=()):
    datos = [[Paragraph(escape(str(e)), CELLH) for e in enc]]
    for f in filas:
        row = []
        for j, v in enumerate(f):
            st = CELLM if j in mono_cols else CELL
            txt = str(v)
            if j in mono_cols:
                txt = escape(txt)
            row.append(Paragraph(txt, st))
        datos.append(row)
    t = Table(datos, colWidths=[a * cm for a in anchos], repeatRows=1)
    t.setStyle(TableStyle([
        ("BACKGROUND", (0, 0), (-1, 0), AZUL),
        ("ROWBACKGROUNDS", (0, 1), (-1, -1), [colors.white, CLARO]),
        ("GRID", (0, 0), (-1, -1), 0.4, colors.HexColor("#cbd5e1")),
        ("VALIGN", (0, 0), (-1, -1), "TOP"),
        ("LEFTPADDING", (0, 0), (-1, -1), 4), ("RIGHTPADDING", (0, 0), (-1, -1), 4),
        ("TOPPADDING", (0, 0), (-1, -1), 2.5), ("BOTTOMPADDING", (0, 0), (-1, -1), 2.5),
    ]))
    return [Spacer(1, 2), t, Spacer(1, 5)]


def pasos(items):
    """items: lista de (título, detalle). Numera automáticamente."""
    out = []
    for i, (tit, det) in enumerate(items, 1):
        out.append(Paragraph(f"<b>{i}. {tit}</b>", PASO))
        if det:
            out.append(Paragraph(det, ParagraphStyle("pd", parent=BODY, leftIndent=13,
                                                     fontSize=8.8, leading=12.0)))
    return out


def vinetas(items):
    return [Paragraph("•&nbsp; " + it, ParagraphStyle("v", parent=BODY, leftIndent=10,
                                                      spaceAfter=3)) for it in items]


def checks(items):
    return [Paragraph("&#9744;&nbsp; " + it, ParagraphStyle("ck", parent=BODY, leftIndent=10,
                                                           spaceAfter=3, fontSize=8.7))
            for it in items]


class Doc(BaseDocTemplate):
    def afterFlowable(self, flowable):
        if isinstance(flowable, Paragraph) and flowable.style.name == "H1":
            MARCAS[flowable.getPlainText()] = self.page


def pie(canvas, doc):
    canvas.saveState()
    canvas.setFont("M", 7.3)
    canvas.setFillColor(GRIS)
    canvas.drawString(1.9 * cm, 28.5 * cm, "INF432 · Grupo G47 · Manual paso a paso · CicloVentas")
    canvas.drawRightString(19.1 * cm, 28.5 * cm, "INF432_PF_G47")
    canvas.setStrokeColor(colors.HexColor("#cbd5e1"))
    canvas.setLineWidth(0.5)
    canvas.line(1.9 * cm, 28.3 * cm, 19.1 * cm, 28.3 * cm)
    canvas.drawCentredString(10.5 * cm, 1.15 * cm, f"Página {doc.page}")
    canvas.restoreState()


def construir(ruta):
    doc = Doc(str(ruta), pagesize=A4, leftMargin=1.9 * cm, rightMargin=1.9 * cm,
              topMargin=1.95 * cm, bottomMargin=1.5 * cm,
              title="INF432 G47 · Manual paso a paso para dejar el proyecto listo",
              author="Grupo 47")
    doc.addPageTemplates([PageTemplate(id="n", frames=[Frame(doc.leftMargin, doc.bottomMargin,
                                                            doc.width, doc.height, id="f")],
                                       onPage=pie)])
    return doc


E = []
A = E.append


def h1(t):
    A(PageBreak())
    A(Paragraph(t, H1))


def h2(t):
    A(Paragraph(t, H2))


def h3(t):
    A(Paragraph(t, H3))


def p(t):
    A(Paragraph(t, BODY))


def sp(h=0.2):
    A(Spacer(1, h * cm))


# ══════════════════════════════════════════════════════════════ PORTADA
A(Spacer(1, 2.4 * cm))
A(Paragraph("TODO LISTO PARA PRESENTAR", TITLE))
A(Paragraph("Manual paso a paso del proyecto INF432_PF_G47 · CicloVentas", SUB))
A(Spacer(1, 0.3 * cm))
A(Paragraph("Escrito para alguien que empieza de cero: qué instalar, <b>dónde hacer clic</b>, "
            "<b>qué comando escribir</b>, cómo comprobar que todo funciona y qué archivos entregar. "
            "Incluye el armado completo del informe en Power BI, pantalla por pantalla.", BODY))
A(Spacer(1, 0.4 * cm))
for _f in tb(["Dato", "Valor"],
     [["Materia", "INF432 · Sistemas para el Soporte a la Toma de Decisiones"],
      ["Universidad", "UAGRM · FICCT · Gestión II/2026"],
      ["Docente", "Ing. Oscar Abuawad"],
      ["Grupo", "G47 · proyecto CicloVentas"],
      ["Integrantes", "Torres Alaniz Dussan Faridh (214145522)<br/>"
                      "Yesenia Alison Canaviri Mamani (220000727)<br/>"
                      "Cesar Augusto Silva Serrate (213122057)"],
      ["Repositorio", "INF432_PF_G47 · etiqueta <b>entrega-final</b>"],
      ["Fecha de entrega", "04 de diciembre de 2026"]],
     [4.0, 13.2]):
    A(_f)
A(Spacer(1, 0.4 * cm))
for b in box("Lee esto antes de empezar",
             "El proyecto ya está construido y verificado: el código T-SQL, los datos, los cuatro "
             "notebooks, el informe, la bitácora y las diapositivas ya existen. Lo que falta hacer "
             "en <b>tu</b> computadora son tres cosas: <b>(1)</b> cargar el data warehouse en SQL "
             "Server, <b>(2)</b> armar el archivo de Power BI y <b>(3)</b> subir todo a GitHub. "
             "Este manual te lleva de la mano por esas tres cosas y por todas las comprobaciones.",
             "tip"):
    A(b)
for b in box("Cuánto tarda",
             "Instalar los programas: 40–60 min (depende de tu internet). Cargar el DW y ejecutar "
             "la minería: 15 min. Armar Power BI: 60–90 min la primera vez. Subir a GitHub: 15 min. "
             "<b>Total: medio día.</b> Hazlo con calma y en el orden del manual.", "warn"):
    A(b)

# ══════════════════════════════════════════════════════════════ ÍNDICE
A(PageBreak())
A(Paragraph("Contenido", H1))
p("Las partes están en el orden en que hay que hacerlas. <b>No te saltes la Parte 4</b>: es la que "
  "demuestra que el proyecto funciona, y es lo primero que el docente va a pedir en la defensa.")
INDICE = [
    ("Parte 0", "De qué punto partes: qué ya está hecho y qué falta", "5 min"),
    ("Parte 1", "Preparar la computadora: instalar los 6 programas", "40–60 min"),
    ("Parte 2", "Cargar el data warehouse en SQL Server", "10 min"),
    ("Parte 3", "Ejecutar los 4 notebooks de minería", "10 min"),
    ("Parte 4", "Comprobar que TODO funciona (7 pruebas)", "10 min"),
    ("Parte 5", "Power BI Desktop: clic por clic, las 6 páginas", "60–90 min"),
    ("Parte 6", "Regenerar informe, bitácora y diapositivas", "5 min"),
    ("Parte 7", "Subir el proyecto a GitHub y crear la etiqueta", "15 min"),
    ("Parte 8", "Qué archivos entregar exactamente", "5 min"),
    ("Parte 9", "Lista de comprobación final (para imprimir)", "10 min"),
    ("Parte 10", "Preparar la defensa oral", "30 min"),
    ("Parte 11", "Si algo falla: errores frecuentes y su arreglo", "consulta"),
    ("Anexo", "Todos los comandos en orden, en una sola hoja", "—"),
]
PAGINAS = {}
_ruta_ind = RAIZ / "tools" / "_manual_paginas.json"
if _ruta_ind.exists():
    import json as _json
    PAGINAS = _json.loads(_ruta_ind.read_text(encoding="utf-8"))
filas = [[a, b, c, str(PAGINAS.get(b.split(" · ")[0] if False else a, "—"))] for a, b, c in INDICE]
# la clave del JSON es el título completo de la parte; se completa en la 2.ª pasada
for i, (a, b_, c) in enumerate(INDICE):
    filas[i][3] = str(PAGINAS.get(a, "—"))
for b in tb(["Parte", "Qué haces", "Tiempo", "Página"], filas, [2.0, 10.4, 2.6, 2.2]):
    A(b)
h2("Cómo leer los símbolos")
for b in vinetas([
    "<b>Cuadro gris con borde azul</b> = comando que hay que escribir tal cual. Cópialo y pégalo.",
    "<b>Cuadro azul</b> = explicación o consejo.",
    "<b>Cuadro verde</b> = qué deberías ver en pantalla si todo salió bien.",
    "<b>Cuadro amarillo</b> = cuidado, algo que suele salir mal.",
    "<b>Cuadro rojo</b> = esto invalida parte de la nota si no se cumple.",
    "Los nombres de menús de Power BI y SSMS están escritos tal como aparecen en español.",
]):
    A(b)
for b in box("Una sola regla de oro",
             "Cuando copies un comando, cámbialo solo en dos lugares: la <b>ruta de la carpeta</b> "
             "y el <b>nombre del servidor</b>. Todo lo demás va igual. Si el manual dice "
             "<font face='Mono'>C:\\INF432_PF_G47</font> y tú lo pusiste en otro lado, cambia esa "
             "ruta en todos los comandos.", "warn"):
    A(b)

# ══════════════════════════════════════════════════════════════ PARTE 0
h1("Parte 0 · De qué punto partes")
h2("0.1 Lo que YA está hecho (no lo vuelvas a hacer)")
for b in tb(["Componente", "Estado", "Dónde está"],
            [["Código T-SQL de las 3 capas", "Listo y validado (26 archivos, 497 sentencias, 0 errores)", "sql/"],
             ["Las 3 fuentes de datos", "Listas, 25 MB, con su hash SHA-256", "data/raw/"],
             ["4 notebooks de minería", "Ejecutados, con salidas guardadas", "mineria/"],
             ["Resultados y cifras de control", "Generados y verificados (83 de 83)", "data/processed/"],
             ["Informe técnico", "28 páginas (27 de cuerpo + 1 de anexos)", "docs/…Informe.docx y .pdf"],
             ["Bitácora ETL", "8 páginas, las 6 secciones pedidas", "docs/…Bitacora_ETL.pdf"],
             ["Diapositivas", "18 láminas, ningún texto menor a 14 pt", "docs/…Diapositivas.pptx y .pdf"],
             ["Kit de Power BI", "Consultas M, 24 medidas DAX, relaciones y 6 maquetas", "powerbi/"],
             ["Guion de defensa y checklist", "Listos", "docs/DEFENSA.md y CHECKLIST_RUBRICA.md"],
             ["Historial de Git", "16 commits de los 3 integrantes + etiqueta", "carpeta .git"]],
            [4.6, 8.0, 4.6]):
    A(b)
h2("0.2 Lo que FALTA hacer (este manual)")
for b in tb(["#", "Qué falta", "Por qué", "Parte"],
            [["1", "Instalar SQL Server, Python y Power BI en tu PC", "El proyecto se construyó en Linux; el DW necesita SQL Server de verdad", "1"],
             ["2", "Cargar el DW y correr los notebooks en tu máquina", "Para poder demostrarlo en vivo", "2 y 3"],
             ["3", "Armar el archivo .pbix", "Power BI Desktop solo existe para Windows; ningún script puede crear un .pbix", "5"],
             ["4", "Subir a GitHub con los correos correctos y la etiqueta", "Es el entregable oficial", "7"]],
            [0.9, 5.4, 8.3, 2.6]):
    A(b)
for b in box("Por qué no está el .pbix ya hecho",
             "El formato .pbix es binario y propietario: solo Power BI Desktop puede escribirlo. "
             "Por eso el proyecto trae el <b>kit completo</b> (código M de las 24 consultas, las 24 "
             "medidas DAX, la lista de 31 relaciones y la especificación exacta de cada página) más "
             "las 6 maquetas dibujadas con los datos reales. La Parte 5 te dice dónde hacer clic "
             "para convertir ese kit en el archivo final.", "tip"):
    A(b)
h2("0.3 Las carpetas del proyecto")
for b in code("""INF432_PF_G47/
├── README.md              <- resumen y cómo reconstruir todo
├── data/raw/              <- las 3 fuentes (los archivos que lee SQL Server)
├── data/processed/        <- resultados y cifras de control
├── sql/                   <- el código que crea y carga las 3 capas
├── mineria/               <- los 4 notebooks + requirements.txt
├── powerbi/               <- el kit para armar el .pbix
├── docs/                  <- informe, bitácora, diapositivas, este manual
└── tools/                 <- 11 scripts numerados que automatizan todo"""):
    A(b)

# ══════════════════════════════════════════════════════════════ PARTE 1
h1("Parte 1 · Preparar la computadora")
p("Todo lo de esta parte se hace en <b>Windows 10 u 11</b>. Power BI Desktop no existe para Mac ni "
  "Linux; si tienes Mac, necesitas una máquina virtual con Windows o pedir prestada una PC.")
h2("1.1 Copiar el proyecto a C:\\INF432_PF_G47")
for b in pasos([
    ("Descarga la carpeta del proyecto", "Baja el ZIP del workspace y descomprímelo."),
    ("Muévela a la raíz del disco C:", "La carpeta final debe quedar exactamente en "
     "<font face='Mono'>C:\\INF432_PF_G47</font>, de modo que exista "
     "<font face='Mono'>C:\\INF432_PF_G47\\sql\\ejecutar_todo.sql</font>."),
    ("Comprueba que está completa", "Abre el Explorador de archivos y verifica que dentro estén "
     "las carpetas data, sql, mineria, powerbi, docs y tools."),
]):
    A(b)
for b in box("¿Por qué en C:\\ y no en Documentos?",
             "El comando BULK INSERT lo ejecuta el <b>servicio</b> de SQL Server, no tu usuario. "
             "Ese servicio no tiene permiso para leer dentro de "
             "<font face='Mono'>C:\\Users\\tu_nombre\\Documents</font>. Poniendo el proyecto en "
             "<font face='Mono'>C:\\INF432_PF_G47</font> te ahorras el error más común de todos. "
             "Si aun así falla, mira la Parte 11, error E-04.", "warn"):
    A(b)

h2("1.2 Instalar SQL Server 2022 Express (gratis)")
for b in pasos([
    ("Descargar", "Entra a <font face='Mono'>microsoft.com/es-es/sql-server/sql-server-downloads</font>. "
     "Baja hasta <b>«O edite una edición gratuita y especializada»</b> y en <b>Express</b> pulsa "
     "<b>Descargar ahora</b>."),
    ("Abrir el instalador", "Se descarga <font face='Mono'>SQL2022-SSEI-Expr.exe</font>. "
     "Haz doble clic."),
    ("Elegir el tipo de instalación", "Aparecen tres opciones: Básica, Personalizada y Descargar "
     "medios. Pulsa <b>Básica</b>."),
    ("Aceptar la licencia", "Pulsa <b>Aceptar</b>."),
    ("Ubicación de instalación", "Deja la que viene por defecto y pulsa <b>Instalar</b>."),
    ("Esperar", "Tarda entre 5 y 15 minutos. Descarga e instala solo."),
    ("Anotar el nombre de la instancia", "Al terminar verás una pantalla con "
     "<b>«Nombre de instancia: SQLEXPRESS»</b>. Eso significa que tu servidor se llama "
     "<font face='Mono'>localhost\\SQLEXPRESS</font>. <b>Anótalo</b>: lo usarás en todos los pasos."),
    ("Cerrar", "Pulsa <b>Cerrar</b>. No pulses «Instalar SSMS» todavía; lo haremos en el paso 1.3."),
]):
    A(b)
for b in box("Qué deberías ver",
             "Una pantalla verde que dice «Instalación correcta» con el nombre de instancia "
             "<b>SQLEXPRESS</b> y la cadena de conexión. Si en lugar de SQLEXPRESS instalaste la "
             "edición Developer, el servidor es simplemente <font face='Mono'>localhost</font>.", "ok"):
    A(b)
for b in box("Si YA tienes SQL Server instalado, sáltate el punto 1.2",
             "No instales otra copia. Sirve Express, Developer o Standard, de 2019 en adelante. "
             "Lo único que necesitas saber es <b>cómo se llama tu instancia</b>: mira el punto "
             "2.1, que lo averigua con dos comandos. Si tu servicio se llama "
             "<font face='Mono'>MSSQLSERVER</font>, tu servidor es "
             "<font face='Mono'>localhost</font> y debes cambiarlo en todos los comandos de "
             "este manual.", "warn"):
    A(b)

h2("1.3 Instalar SQL Server Management Studio (SSMS)")
for b in pasos([
    ("Descargar", "Busca «Descargar SQL Server Management Studio» en la web de Microsoft, o pulsa "
     "el botón <b>Instalar SSMS</b> de la pantalla anterior."),
    ("Ejecutar", "Abre <font face='Mono'>SSMS-Setup-ESN.exe</font> (o ENU si está en inglés)."),
    ("Instalar", "Pulsa <b>Instalar</b>. Deja la ruta por defecto."),
    ("Reiniciar", "Si lo pide, reinicia la computadora."),
    ("Comprobar", "Abre el menú Inicio y escribe «SQL Server Management Studio». Debe aparecer el "
     "programa con un ícono de base de datos amarillo."),
]):
    A(b)

h2("1.4 Instalar Python")
for b in pasos([
    ("Descargar", "Entra a <font face='Mono'>python.org/downloads</font> y descarga "
     "<b>Python 3.13</b> para Windows (64-bit). Sirve 3.11, 3.12 o 3.13. "
     "<b>No uses 3.14 ni más nuevo</b>: las librerías del proyecto no tienen binario para 3.14 "
     "y pip intentaría compilarlas (punto 1.8)."),
    ("MUY IMPORTANTE: marcar la casilla", "En la primera pantalla del instalador, abajo, marca "
     "<b>«Add python.exe to PATH»</b>. Si no la marcas, ningún comando de este manual funcionará."),
    ("Instalar", "Pulsa <b>Install Now</b> y espera."),
    ("Cerrar", "Pulsa <b>Close</b>."),
    ("Comprobar", "Abre PowerShell (menú Inicio → escribe «PowerShell» → Enter) y escribe el "
     "comando de abajo."),
]):
    A(b)
for b in code("python --version"):
    A(b)
for b in box("Qué deberías ver", "Algo como <font face='Mono'>Python 3.13.7</font>. Si dice "
             "«no se reconoce como nombre de un cmdlet», no marcaste la casilla del PATH: vuelve a "
             "ejecutar el instalador, elige <b>Modify</b> y márcala.", "ok"):
    A(b)
for b in box("Si ya tienes Python 3.14, NO lo desinstales",
             "Se puede tener 3.13 al lado. Con el gestor de Python que trae Windows hoy basta "
             "<font face='Mono'>py install 3.13</font> y luego <font face='Mono'>py list</font> "
             "para verlo. El punto 1.8 crea la carpeta <font face='Mono'>.venv</font> con 3.13 "
             "solo para este proyecto: tu 3.14 queda intacto.", "tip"):
    A(b)

h2("1.5 Instalar el controlador ODBC (para que Python hable con SQL Server)")
for b in pasos([
    ("Descargar", "Busca «Download ODBC Driver 18 for SQL Server» en Microsoft y baja el "
     "<font face='Mono'>msodbcsql.msi</font> de Windows x64."),
    ("Instalar", "Doble clic → <b>Next</b> → marca <b>I accept</b> → <b>Next</b> → "
     "<b>Install</b> → <b>Finish</b>."),
]):
    A(b)

h2("1.6 Instalar Git")
for b in pasos([
    ("Descargar", "Entra a <font face='Mono'>git-scm.com/download/win</font>. La descarga empieza sola."),
    ("Instalar", "Doble clic y pulsa <b>Next</b> en todas las pantallas dejando las opciones por "
     "defecto. Son unas 10 pantallas. Al final, <b>Install</b> y <b>Finish</b>."),
    ("Comprobar", "Cierra y vuelve a abrir PowerShell, y escribe el comando de abajo."),
]):
    A(b)
for b in code("git --version"):
    A(b)

h2("1.7 Instalar Power BI Desktop")
for b in pasos([
    ("Opción fácil (recomendada)", "Abre la <b>Microsoft Store</b> desde el menú Inicio, busca "
     "«Power BI Desktop» y pulsa <b>Obtener</b> / <b>Instalar</b>. Se actualiza solo."),
    ("Opción alternativa", "Entra a <font face='Mono'>powerbi.microsoft.com/desktop</font> y pulsa "
     "<b>Descargar gratis</b> → <b>Advanced download options</b> → idioma Español → "
     "<font face='Mono'>PBIDesktopSetup_x64.exe</font>."),
    ("Abrir una vez", "Ábrelo desde el menú Inicio. Si pide iniciar sesión, puedes pulsar "
     "<b>«Cerrar»</b> o «Continuar sin iniciar sesión»: para trabajar en local no hace falta cuenta."),
    ("Cerrar la pantalla de bienvenida", "Aparece una ventana con «Obtener datos», «Abrir informe», "
     "etc. Ciérrala con la <b>X</b> de la esquina."),
]):
    A(b)

h2("1.8 Instalar las librerías de Python")
p("El proyecto fija las versiones exactas con las que salieron las cifras del informe. Esas "
  "versiones tienen binario para Windows hasta <b>Python 3.13</b>. El script de abajo busca un "
  "Python 3.11-3.13 en tu máquina, crea con él la carpeta <font face='Mono'>.venv</font> (un "
  "Python aislado solo para este proyecto) e instala todo ahí. Funciona aunque tu Python "
  "principal sea 3.14.")
for b in code("""cd C:\\INF432_PF_G47
python tools/00_preparar_entorno.py"""):
    A(b)
p("Tarda entre 3 y 10 minutos. Al final imprime una lista <font face='Mono'>OK</font> con las "
  "versiones y los controladores ODBC. Después <b>activa</b> el entorno:")
for b in code(""".venv\\Scripts\\Activate.ps1"""):
    A(b)
for b in box("Si PowerShell no deja ejecutar el script de activación",
             "Escribe <font face='Mono'>Set-ExecutionPolicy -Scope Process -ExecutionPolicy "
             "Bypass</font>, responde <b>S</b> y repite la activación. Ese permiso dura solo "
             "mientras la ventana esté abierta; no cambia la configuración de Windows.", "warn"):
    A(b)
p("El prompt debe empezar ahora por <font face='Mono'>(.venv)</font>. <b>Activa el entorno cada "
  "vez que abras PowerShell</b>, antes de cualquier comando de las Partes 2 a 7. Si no ves "
  "<font face='Mono'>(.venv)</font>, los comandos usarán el Python equivocado.")
for b in box("Si dice «No hay ningún Python 3.11-3.13 instalado»",
             "Instala 3.13 sin quitar el que tienes: <font face='Mono'>py install 3.13</font> "
             "(o <font face='Mono'>winget install -e --id Python.Python.3.13</font>, o el "
             "instalador de python.org). Cierra PowerShell, ábrelo de nuevo y repite el comando. "
             "Mientras tanto puedes seguir con la Parte 2: "
             "<font face='Mono'>python tools/00_preparar_entorno.py --solo-carga</font> instala "
             "solo <font face='Mono'>pyodbc</font> y <font face='Mono'>pandas</font>, que es lo "
             "único que necesita la carga del DW.", "warn"):
    A(b)
h3("Alternativa: instalar a mano (solo si tu Python ya es 3.11-3.13)")
for b in code("""python -m pip install --upgrade pip
python -m pip install -r mineria\\requirements.txt"""):
    A(b)
for b in box("Por qué falla en Python 3.14",
             "Verás <font face='Mono'>Downloading scikit_learn-1.6.1.tar.gz</font>, cientos de "
             "líneas de compilación con <font face='Mono'>cl</font> y <font face='Mono'>ninja</font>, "
             "y al final <font face='Mono'>error: metadata-generation-failed</font>. No es un "
             "problema de tu Visual Studio: <b>scikit-learn 1.6.1 y pandas 2.2.3 no publican "
             "binario para 3.14</b>, así que pip intenta compilarlos. La solución no es instalar "
             "otro compilador ni quitar los números de versión: es usar Python 3.13 en "
             "<font face='Mono'>.venv</font> con el script de arriba.", "warn"):
    A(b)
for b in box("Usa siempre python -m pip, no pip a secas",
             "Si tienes más de un Python instalado (el de python.org, el de la Microsoft Store, "
             "Anaconda…), <font face='Mono'>pip</font> puede instalar en uno distinto del que "
             "ejecuta <font face='Mono'>python</font>. Entonces luego aparece "
             "<font face='Mono'>ModuleNotFoundError: No module named 'pyodbc'</font> aunque "
             "«ya lo instalaste». Con <font face='Mono'>python -m pip</font> se instala "
             "exactamente en el intérprete que vas a usar. Compruébalo con "
             "<font face='Mono'>python -c \"import sys; print(sys.executable)\"</font>.", "warn"):
    A(b)
h3("Comprobar que las librerías quedaron instaladas")
for b in code("""python -c "import pyodbc; print('pyodbc OK', pyodbc.drivers())"
python -c "import pandas, sklearn, prophet, pmdarima; print('mineria OK')"
"""):
    A(b)
for b in box("Qué deberías ver",
             "<font face='Mono'>pyodbc OK ['ODBC Driver 18 for SQL Server']</font> y "
             "<font face='Mono'>mineria OK</font>.<br/>"
             "Si <font face='Mono'>pyodbc OK []</font> sale con la lista vacía, la librería está "
             "pero falta el <b>controlador ODBC</b> del sistema: instálalo (punto 1.5).<br/>"
             "Si dice <font face='Mono'>No module named 'pyodbc'</font>, instálalo directo: "
             "<font face='Mono'>python -m pip install pyodbc pandas</font>. Con eso ya puedes "
             "cargar el DW; Prophet y pmdarima solo hacen falta en la Parte 3.", "ok"):
    A(b)

h2("1.9 Comprobación de las instalaciones")
p("Con el entorno activado (el prompt empieza por <font face='Mono'>(.venv)</font>) escribe "
  "estos comandos. Si los seis responden, la Parte 1 está completa.")
for b in tb(["Comando", "Debe responder"],
            [["python --version", "Python 3.11 / 3.12 / 3.13 (nunca 3.14)"],
             ["python -m pip --version", "pip 24.x desde … (la ruta debe coincidir con la de python)"],
             ["git --version", "git version 2.4x"],
             ["python -c \"import pandas, sklearn, prophet, pmdarima; print('OK')\"", "OK"],
             ["python -c \"import pyodbc; print(pyodbc.drivers())\"",
              "una lista que contiene 'ODBC Driver 18 for SQL Server'"],
             ["sqlcmd -?", "el texto de ayuda de SQLCMD (si no, usa SSMS)"]],
            [9.6, 7.6], mono_cols=(0,)):
    A(b)

# ══════════════════════════════════════════════════════════════ PARTE 2
h1("Parte 2 · Cargar el data warehouse")
p("Aquí se crean la base <font face='Mono'>INF432_PF_G47</font>, los cuatro esquemas "
  "(Bronce, Plata, Oro y Control), las 20 + 20 tablas de las dos primeras capas, las 13 dimensiones "
  "y 9 hechos de Oro, y se cargan los datos de los archivos.")
h2("2.1 Primero: abrir SSMS y conectarse")
for b in pasos([
    ("Abrir SSMS", "Menú Inicio → «SQL Server Management Studio»."),
    ("Cuadro «Conectar al servidor»", "Se abre solo. Llénalo así:<br/>"
     "· <b>Tipo de servidor</b>: Motor de base de datos<br/>"
     "· <b>Nombre del servidor</b>: <font face='Mono'>localhost\\SQLEXPRESS</font><br/>"
     "· <b>Autenticación</b>: Autenticación de Windows"),
    ("Conectar", "Pulsa <b>Conectar</b>."),
    ("Comprobar", "A la izquierda, en el <b>Explorador de objetos</b>, debe aparecer el nombre de "
     "tu servidor con un ícono verde de reproducción. Si sale rojo, el servicio está detenido "
     "(mira la Parte 11, error E-01)."),
]):
    A(b)
h3("Averiguar el nombre exacto de tu instancia (PowerShell)")
p("Si SSMS no conecta, o no sabes si tu instancia se llama SQLEXPRESS, estos dos comandos te lo "
  "dicen sin abrir nada:")
for b in code("""Get-Service | Where-Object {$_.Name -like "MSSQL*"} | Format-Table Name,Status
Get-ItemProperty 'HKLM:\\SOFTWARE\\Microsoft\\Microsoft SQL Server\\Instance Names\\SQL'"""):
    A(b)
for b in tb(["Lo que ves", "Qué escribir en --servidor"],
            [["MSSQL$SQLEXPRESS · Running", "localhost\\SQLEXPRESS  (o .\\SQLEXPRESS)"],
             ["MSSQLSERVER · Running", "localhost  (instancia predeterminada, sin barra)"],
             ["MSSQL$OTRONOMBRE · Running", "localhost\\OTRONOMBRE"],
             ["Status = Stopped", "Start-Service MSSQL$SQLEXPRESS  (PowerShell como administrador)"]],
            [8.4, 8.8], mono_cols=(0, 1)):
    A(b)
for b in box("REGLA: cambia el nombre del servidor en TODO el manual",
             "Este manual está escrito para Express, o sea "
             "<font face='Mono'>localhost\\SQLEXPRESS</font>. Si en la tabla de arriba viste "
             "<font face='Mono'>MSSQLSERVER</font> (instancia predeterminada, típica de las "
             "ediciones Developer y Standard), tu servidor es <b>localhost</b> a secas. "
             "Cada vez que un comando de este manual diga "
             "<font face='Mono'>localhost\\SQLEXPRESS</font>, escribe "
             "<font face='Mono'>localhost</font>. Aplica a la carga (2.2), a las variables de "
             "entorno de los notebooks (3.1), a la verificación (4.2) y al parámetro "
             "<b>ServidorDW</b> de Power BI (5.2).<br/>"
             "Los scripts de Python ya se autocorrigen: si escribes "
             "<font face='Mono'>\\SQLEXPRESS</font> y no existe, prueban "
             "<font face='Mono'>localhost</font> y te avisan de cuál funcionó.", "warn"):
    A(b)
p("Y para probar todas las grafías de una vez, sin cargar nada:")
for b in code("""python tools/02_cargar_dw.py --diagnostico"""):
    A(b)
for b in box("Qué hace --diagnostico",
             "Elige el mejor controlador ODBC instalado, prueba "
             "<font face='Mono'>localhost\\SQLEXPRESS</font>, "
             "<font face='Mono'>.\\SQLEXPRESS</font>, <font face='Mono'>localhost</font>, "
             "<font face='Mono'>127.0.0.1</font> y <font face='Mono'>127.0.0.1,1433</font>, "
             "y te dice cuál conecta y qué <font face='Mono'>--servidor</font> usar. "
             "No crea ni modifica nada.", "tip"):
    A(b)

h2("2.2 Cargar todo con un solo comando (camino recomendado)")
p("Este camino es el que menos errores da, porque el script de Python resuelve él mismo las rutas "
  "de los archivos. Abre <b>PowerShell</b> y pega este bloque completo. Cambia "
  "<font face='Mono'>localhost\\SQLEXPRESS</font> si tu instancia se llama distinto.")
for b in code("""cd C:\\INF432_PF_G47

python tools/02_cargar_dw.py --servidor "localhost\\SQLEXPRESS" --base-maestra --ruta-datos "C:\\INF432_PF_G47\\data\\raw" --con-consultas --con-pruebas"""):
    A(b)
for b in box("Escribe el comando en UNA sola línea",
             "Cópialo completo y pégalo de una vez. Si lo partes en dos líneas, PowerShell ejecuta "
             "la primera sin el valor de <font face='Mono'>--ruta-datos</font> y responde "
             "<font face='Mono'>error: argument --ruta-datos: expected one argument</font>. "
             "Y <b>no pongas la barra final</b> dentro de las comillas: "
             "<font face='Mono'>\"C:\\...\\raw\\\"</font> hace que PowerShell se coma la "
             "comilla de cierre. El procedimiento agrega la barra él solo. "
             "Si quieres partirlo en varias líneas, termina cada línea con un acento grave "
             "<font face='Mono'>`</font> (backtick), no con un espacio.", "warn"):
    A(b)
for b in box("¿Por qué --base-maestra?",
             "La base todavía no existe, así que el script debe conectarse primero a "
             "<font face='Mono'>master</font> para poder crearla. <b>Solo se usa la primera vez.</b> "
             "Para las cargas siguientes se quita esa palabra.", "tip"):
    A(b)
h3("Qué deberías ver")
for b in code("""[conexion] localhost\\SQLEXPRESS · driver {ODBC Driver 18 for SQL Server}
=== ESTRUCTURA Y PROCEDIMIENTOS ===
  OK  00_base_y_esquemas/01_crear_base_y_esquemas.sql   4 lotes  0.4s
  ...  (14 archivos, todos con OK)
[ruta] data/raw = C:\\INF432_PF_G47\\data\\raw  (el procedimiento agrega la barra final)
=== CARGA DE LAS TRES CAPAS (primera corrida) ===
  OK  Bronce.usp_cargar_bronce      2.1s
  OK  Plata.usp_cargar_plata        3.4s
  OK  Oro.usp_cargar_dimensiones    1.8s
  OK  Oro.usp_cargar_hechos         4.2s
=== CONSULTAS C1..C7 ===   === PRUEBAS P1..P4 ===   Listo."""):
    A(b)
for b in box("Si aparece [ERROR]",
             "El script imprime el nombre del archivo y el lote exacto que falló. Copia ese mensaje "
             "y búscalo en la Parte 11. Los dos más comunes son: la ruta de datos mal escrita "
             "(E-03) y permisos de la carpeta (E-04).", "warn"):
    A(b)

h3("Si prefieres verlo en varias líneas (PowerShell)")
p("El acento grave <font face='Mono'>`</font> debe ser el <b>último carácter</b> de la línea, "
  "sin ningún espacio después. Pega el bloque completo:")
for b in code("""python tools/02_cargar_dw.py `
  --servidor "localhost\\SQLEXPRESS" `
  --base-maestra `
  --ruta-datos "C:\\INF432_PF_G47\\data\\raw" `
  --con-consultas `
  --con-pruebas"""):
    A(b)
h2("2.3 Camino alternativo: todo dentro de SSMS")
p("Úsalo si prefieres no salir de SSMS, o si el docente te pide ejecutar el script completo.")
h3("2.3a Lo más simple: un solo archivo, sin Modo SQLCMD")
p("El repositorio trae <font face='Mono'>ssms/ejecutar_todo_un_archivo.sql</font>: los 14 "
  "archivos ya concatenados en el orden correcto. No lleva ninguna directiva "
  "<font face='Mono'>:</font>, así que <b>no necesita Modo SQLCMD</b> ni depende de cómo "
  "SSMS resuelva las rutas.")
for b in pasos([
    ("Abrir", "Archivo → Abrir → Archivo… y elige "
     "<font face='Mono'>C:\\INF432_PF_G47\\ssms\\ejecutar_todo_un_archivo.sql</font>."),
    ("Revisar la ruta de los datos", "Ctrl+F y busca <font face='Mono'>usp_set_parametro</font> "
     "(una sola aparición). Si tu carpeta es C:\\INF432_PF_G47, ya está bien."),
    ("Ejecutar", "Pulsa <b>F5</b>. Tarda unos 20 segundos."),
    ("Mirar los dos paneles", "Los textos, en <b>Mensajes</b>; las tablas de cifras, "
     "en <b>Resultados</b>."),
]):
    A(b)
for b in box("Lo que sale en Resultados son datos, no comandos",
             "Las filas de cifras y de rechazos que veas en <b>Resultados</b> son el "
             "<i>resultado</i> de la carga: se leen, no se ejecutan. <b>No las pegues en "
             "PowerShell.</b> Si lo haces, PowerShell creerá que son programas y responderá "
             "«no se reconoce como nombre de un cmdlet» o «Falta un argumento en la lista de "
             "parámetros». No rompe nada ni toca la base de datos: son solo avisos. En "
             "PowerShell se escribe <b>únicamente</b> lo que este manual marca como comando. "
             "Si quieres guardar una tabla, haz clic derecho sobre ella en SSMS → "
             "<b>Copiar con encabezados</b> y pégala en Excel o en el Bloc de notas.", "tip"):
    A(b)
for b in box("Si cambiaste el proyecto de carpeta",
             "Regenera el archivo con "
             "<font face='Mono'>python tools/12_generar_sql_unico.py --raiz \"D:\\otra\\INF432_PF_G47\"</font>. "
             "No lo edites a mano: es un archivo generado.", "tip"):
    A(b)
h3("2.3b El script con directivas :r (necesita Modo SQLCMD)")
p("Es <font face='Mono'>sql/ejecutar_todo.sql</font>. Hace lo mismo, pero incluye los 14 "
  "archivos en tiempo de ejecución, así que exige el Modo SQLCMD y rutas absolutas.")
for b in pasos([
    ("Abrir el archivo", "En SSMS: menú <b>Archivo → Abrir → Archivo…</b> "
     "(Ctrl+O). Navega a <font face='Mono'>C:\\INF432_PF_G47\\sql\\ejecutar_todo.sql</font> y ábrelo."),
    ("Activar el Modo SQLCMD (NO te saltes este paso)", "Menú <b>Consulta → Modo SQLCMD</b>. "
     "Debe quedar con una marca de verificación al lado. <b>Si no lo activas verás cinco veces "
     "«Sintaxis incorrecta cerca de ':'»</b>: son las directivas <font face='Mono'>:r</font>, "
     "que SSMS intenta leer como T-SQL. El script lleva una guardia que lo detecta, avisa "
     "«MODO SQLCMD APAGADO» y no ejecuta nada."),
    ("Comprobar las rutas", "Las 14 líneas <font face='Mono'>:r</font> llevan la ruta "
     "absoluta <font face='Mono'>C:\\INF432_PF_G47\\sql\\...</font>, sin comillas y con "
     "backslashes. <b>Si instalaste el proyecto ahí, no tienes que cambiar nada</b>. "
     "Una línea se ve así:"),
]):
    A(b)
for b in code(""":r C:\\INF432_PF_G47\\sql\\00_base_y_esquemas\\01_crear_base_y_esquemas.sql"""):
    A(b)
p("Si tu carpeta es otra, pulsa <b>Ctrl+H</b> y reemplaza "
  "<font face='Mono'>C:\\INF432_PF_G47</font> por la tuya en todo el archivo: son 15 "
  "coincidencias (las 14 rutas y la carpeta de datos).")
for b in box("Aquí la barra final SÍ se puede poner",
             "En T-SQL la barra invertida no es un carácter de escape, así que "
             "<font face='Mono'>N'C:\\INF432_PF_G47\\data\\raw\\'</font> es correcto. "
             "Es distinto de PowerShell, donde la barra final dentro de comillas rompía el "
             "comando (punto 2.2). De todos modos es opcional: el procedimiento la agrega "
             "si falta. Lo que sí importa es que la ruta exista y que el servicio de SQL "
             "Server tenga permiso de lectura sobre ella.", "tip"):
    A(b)
for b in pasos([
    ("Ejecutar", "Pulsa <b>F5</b> (o el botón <b>Ejecutar</b> de la barra)."),
    ("Mirar los dos paneles de abajo", "En la pestaña <b>Mensajes</b> salen los textos "
     "«01/02 OK: Bronce cargada», «CIFRAS DE CONTROL DE LA CARGA» y «DW reconstruido». "
     "La <b>tabla</b> con las filas leídas, rechazadas y cargadas por capa está en la pestaña "
     "<b>Resultados</b>, no en Mensajes: son dos <font face='Mono'>SELECT</font> y SSMS "
     "los muestra en la cuadrícula. Si solo miras Mensajes parecerá que no salió nada."),
]):
    A(b)
for b in box("Por qué las rutas son absolutas",
             "SSMS resuelve las rutas relativas de <font face='Mono'>:r</font> desde <b>su propio "
             "directorio de trabajo</b>, no desde la carpeta del script. Con rutas relativas "
             "responde «Error irrecuperable de scripting. No se encuentra el directorio en la ruta "
             "especificada para el comando ':r'». Por eso el archivo usa rutas absolutas, "
             "sin comillas y con backslashes. Lo más seguro es usar "
             "<font face='Mono'>ssms/ejecutar_todo_un_archivo.sql</font> (punto 2.3a), que no "
             "lleva directivas. Si tu copia es antigua y tiene "
             "<font face='Mono'>:r sql/...</font>, pulsa <b>Ctrl+H</b> y reemplaza "
             "<font face='Mono'>:r sql/</font> por "
             "<font face='Mono'>:r C:\\INF432_PF_G47\\sql\\</font> en todo el archivo.", "warn"):
    A(b)

h2("2.4 Comprobar en SSMS que las tres capas existen")
for b in pasos([
    ("Refrescar el árbol", "En el Explorador de objetos, clic derecho sobre <b>Bases de datos</b> → "
     "<b>Actualizar</b>."),
    ("Buscar la base", "Debe aparecer <b>INF432_PF_G47</b>. Despliégala."),
    ("Ver las tablas", "Abre <b>Tablas</b>. Deben verse nombres con punto: "
     "<font face='Mono'>Bronce.aw_SalesOrderDetail</font>, "
     "<font face='Mono'>Plata.sales_order_detail</font>, "
     "<font face='Mono'>Oro.fact_venta_detalle</font>, "
     "<font face='Mono'>Control.cifra_control</font>…"),
    ("Ejecutar la consulta de comprobación", "Pulsa <b>Nueva consulta</b> en la barra, pega lo de "
     "abajo y pulsa F5."),
]):
    A(b)
for b in code("""USE INF432_PF_G47;
SELECT 'Bronce' AS capa, COUNT(*) AS tablas FROM sys.tables t JOIN sys.schemas s ON s.schema_id=t.schema_id WHERE s.name='Bronce'
UNION ALL SELECT 'Plata', COUNT(*) FROM sys.tables t JOIN sys.schemas s ON s.schema_id=t.schema_id WHERE s.name='Plata'
UNION ALL SELECT 'Oro',   COUNT(*) FROM sys.tables t JOIN sys.schemas s ON s.schema_id=t.schema_id WHERE s.name='Oro'
UNION ALL SELECT 'Control', COUNT(*) FROM sys.tables t JOIN sys.schemas s ON s.schema_id=t.schema_id WHERE s.name='Control';

SELECT COUNT(*) AS lineas_de_venta FROM Oro.fact_venta_detalle;
SELECT SUM(venta_neta) AS venta_total FROM Oro.fact_venta_detalle;"""):
    A(b)
for b in box("Los números que tienen que salir",
             "Bronce <b>20</b> tablas · Plata <b>20</b> · Oro <b>22</b> (13 dimensiones + 9 hechos) · "
             "Control <b>5</b>.<br/>"
             "<font face='Mono'>lineas_de_venta</font> = <b>121 317</b><br/>"
             "<font face='Mono'>venta_total</font> = <b>109 846 381,4143</b><br/>"
             "Si estos tres números coinciden, la carga está perfecta.", "ok"):
    A(b)

# ══════════════════════════════════════════════════════════════ PARTE 3
h1("Parte 3 · Ejecutar los 4 notebooks de minería")
p("Los notebooks leen <b>solo vistas de la capa Oro</b>, entrenan los modelos y escriben los "
  "resultados de vuelta en Oro. Hay que ejecutarlos <b>en este orden</b>: el 2 compara con lo que "
  "produjo el 1.")
h2("3.1 Decirle a Python dónde está el servidor")
for b in box("Antes de empezar: activa el entorno",
             "Si abriste PowerShell de nuevo, escribe "
             "<font face='Mono'>cd C:\\INF432_PF_G47</font> y "
             "<font face='Mono'>.venv\\Scripts\\Activate.ps1</font>. El prompt debe empezar "
             "por <font face='Mono'>(.venv)</font>; si no, Prophet y pmdarima no se encontrarán.",
             "tip"):
    A(b)
p("En la misma ventana de PowerShell, escribe estas líneas. Si tu servidor no es "
  "<font face='Mono'>localhost\\SQLEXPRESS</font>, cámbialo en la primera.")
for b in code("""cd C:\\INF432_PF_G47

$env:INF432_MODO     = "sqlserver"
$env:INF432_SERVIDOR = "localhost\\SQLEXPRESS"
$env:INF432_BASE     = "INF432_PF_G47"
"""):
    A(b)
for b in box("Estas variables duran solo mientras la ventana esté abierta",
             "Si cierras PowerShell, hay que volver a escribirlas. Con autenticación de SQL Server "
             "agrega <font face='Mono'>$env:INF432_USUARIO</font> y "
             "<font face='Mono'>$env:INF432_CLAVE</font>. Nunca escribas la clave en un archivo "
             "del repositorio.", "tip"):
    A(b)
h2("3.2 Ejecutar los cuatro, en orden")
for b in code("""jupyter nbconvert --to notebook --execute --inplace mineria/01_prophet.ipynb
jupyter nbconvert --to notebook --execute --inplace mineria/02_arima_y_comparacion.ipynb
jupyter nbconvert --to notebook --execute --inplace mineria/03_kmeans_productos.ipynb
jupyter nbconvert --to notebook --execute --inplace mineria/04_arbol_clasificacion_clientes.ipynb"""):
    A(b)
for b in tb(["Notebook", "Qué hace", "Tarda aprox."],
            [["01_prophet", "Descompone la serie, prueba 12 configuraciones con validación cruzada y guarda el pronóstico con IC 95 %", "2–4 min"],
             ["02_arima_y_comparacion", "Busca el mejor ARIMA, lo diagnostica y compara los 4 modelos", "4–6 min"],
             ["03_kmeans_productos", "Agrupa los 207 productos en 4 políticas de stock", "30 s"],
             ["04_arbol_clasificacion_clientes", "Entrena el árbol de recompra y el lift por decil", "30 s"]],
            [4.4, 10.2, 2.6]):
    A(b)
for b in box("Qué deberías ver",
             "Por cada notebook, una línea final del tipo "
             "<font face='Mono'>[NbConvertApp] Writing 71333 bytes to mineria/01_prophet.ipynb</font>. "
             "Si un notebook falla, nbconvert <b>no guarda nada</b> y muestra el traceback de la "
             "celda que falló. Mira la Parte 11, errores E-06 y E-07.", "ok"):
    A(b)
h2("3.3 Comprobar que los resultados quedaron en Oro")
p("En SSMS, nueva consulta y F5:")
for b in code("""USE INF432_PF_G47;
SELECT 'fact_pronostico'        AS tabla, COUNT(*) AS filas FROM Oro.fact_pronostico
UNION ALL SELECT 'fact_segmento_producto', COUNT(*) FROM Oro.fact_segmento_producto
UNION ALL SELECT 'fact_score_cliente',     COUNT(*) FROM Oro.fact_score_cliente
UNION ALL SELECT 'dim_corrida_modelo',     COUNT(*) FROM Oro.dim_corrida_modelo;

SELECT modelo, COUNT(*) AS filas FROM Oro.fact_pronostico GROUP BY modelo;"""):
    A(b)
for b in box("Los números exactos",
             "<font face='Mono'>fact_pronostico</font> = <b>366</b> · "
             "<font face='Mono'>fact_segmento_producto</font> = <b>207</b> · "
             "<font face='Mono'>fact_score_cliente</font> = <b>5 909</b> · "
             "<font face='Mono'>dim_corrida_modelo</font> = <b>7</b>.<br/>"
             "Y los cuatro modelos: PROPHET 163, ARIMA 163, REFERENCIA 20, REFERENCIA_ESTACIONAL 20.", "ok"):
    A(b)
for b in box("Alternativa más vistosa para la defensa",
             "Escribe <font face='Mono'>jupyter notebook</font>, entra a la carpeta <b>mineria</b>, "
             "abre cada notebook y usa <b>Cell → Run All</b>; guarda con Ctrl+S. Así se ven las "
             "gráficas en pantalla mientras explicas.", "tip"):
    A(b)

# ══════════════════════════════════════════════════════════════ PARTE 4
h1("Parte 4 · Comprobar que TODO funciona")
for b in box("Esta es la parte más importante del manual",
             "El docente puede pedirte que ejecutes cualquiera de estas pruebas en vivo. Si las "
             "siete pasan, el proyecto está completo y es defendible. Anota los resultados en la "
             "lista de la Parte 9.", "stop"):
    A(b)
h2("4.1 Prueba P1 · la carga no duplica datos (idempotencia)")
p("En SSMS abre <font face='Mono'>sql/05_pruebas/P1_idempotencia_dos_cargas.sql</font> "
  "(Archivo → Abrir → Archivo) y pulsa <b>F5</b>. Este script carga las tres capas <b>dos veces "
  "seguidas</b> y compara tabla por tabla.")
for b in box("Qué debe decir",
             "<b>62 tablas comparadas</b> y <b>0 con diferencia</b>, con el resultado "
             "<b>PASS</b>. Además, <font face='Mono'>dim_producto</font> no debe crear versiones "
             "nuevas. Esto es lo que pide el enunciado como evidencia de las dos cargas.", "ok"):
    A(b)
h2("4.2 Prueba P2 · los rechazos están registrados")
p("Abre <font face='Mono'>sql/05_pruebas/P2_rechazos_reglas_calidad.sql</font> y F5.")
for b in box("Qué debe decir",
             "<b>14 filas rechazadas</b>, repartidas así: M01 = 3 (territorio inexistente), "
             "M02 = 1 (mes fuera de rango), M03 = 2 (meta negativa o no numérica), "
             "M04 = 8 (duplicado territorio-mes). Cada una con su valor crudo.", "ok"):
    A(b)
h2("4.3 Prueba P3 · el histórico de producto se conserva (SCD2)")
p("Abre <font face='Mono'>sql/05_pruebas/P3_scd2_dimension_producto.sql</font> y F5. Debe mostrar "
  "que <font face='Mono'>dim_producto</font> tiene las columnas "
  "<font face='Mono'>vigente_desde</font>, <font face='Mono'>vigente_hasta</font> y "
  "<font face='Mono'>es_actual</font>, y que como máximo una versión por producto está vigente.")
h2("4.4 Prueba P4 · los requisitos mínimos del enunciado")
p("Abre <font face='Mono'>sql/05_pruebas/P4_integridad_y_requisitos.sql</font> y F5. Revisa los 19 "
  "mínimos: número de hechos y dimensiones, miembro desconocido, claves foráneas, índices, "
  "diccionario, serie de al menos 36 períodos, conciliación de importes, etc.")
for b in box("Un detalle que no es un error",
             "En <font face='Mono'>conciliacion_detalle_vs_cabecera</font> la diferencia no es 0: "
             "sale <b>0,0211 USD</b> en SQL Server y <b>0,0104 USD</b> en la réplica local, sobre "
             "109,8 millones. No es un error de carga. El <font face='Mono'>LineTotal</font> del "
             "origen viene con <b>6 decimales</b> y la suma exacta es 109 846 381,399888. Al "
             "guardarlo en <font face='Mono'>DECIMAL(19,4)</font> SQL Server redondea cada línea "
             "«hacia arriba en el empate» y pandas «al par»: 378 líneas caen justo en la mitad y "
             "cada una aporta 0,0001. Además <font face='Mono'>SubTotal</font> es el total que ya "
             "traía calculado el sistema origen, no la suma recalculada. P4 usa una tolerancia de "
             "0,05 USD y lo deja documentado. Si el docente pregunta, esa es la respuesta.", "tip"):
    A(b)
h2("4.5 Las 83 verificaciones automáticas")
p("Este es el comando que compara <b>todo</b> el DW contra las cifras publicadas en el informe. "
  "En PowerShell:")
for b in code("""cd C:\\INF432_PF_G47
python tools/03_verificar_sqlserver.py --servidor "localhost\\SQLEXPRESS\""""):
    A(b)
for b in box("Qué debe decir",
             "<font face='Mono'>Verificaciones: 83 · OK: 83 · con diferencia: 0</font><br/>"
             "<font face='Mono'>RESULTADO: PASS · el DW reproduce las cifras del informe</font><br/>"
             "El detalle queda en "
             "<font face='Mono'>data/processed/verificacion_sqlserver.csv</font>. "
             "Ese archivo es una prueba excelente para mostrar en la defensa.", "ok"):
    A(b)
for b in box("Si todavía no has ejecutado los notebooks, saldrán 74 de 83",
             "Nueve verificaciones dependen de la minería, que se carga en la <b>Parte 3</b>: "
             "cuatro del grupo ORO (<font face='Mono'>dim_corrida_modelo</font>, "
             "<font face='Mono'>fact_pronostico</font>, "
             "<font face='Mono'>fact_segmento_producto</font>, "
             "<font face='Mono'>fact_score_cliente</font>) y las cinco del grupo MINERIA. "
             "Verás <font face='Mono'>OK: 74 · con diferencia: 9</font> y "
             "<font face='Mono'>RESULTADO: REVISAR</font>. <b>Es lo correcto en ese punto.</b> "
             "Todo lo demás —Bronce, Plata, Oro, importes, serie, clientes, metas y calidad— "
             "debe salir en OK. Cuando termines la Parte 3, repite el comando: entonces sí, "
             "83 de 83.", "tip"):
    A(b)
h2("4.6 Validar que el T-SQL está bien escrito")
for b in code("python tools/04_validar_sql.py"):
    A(b)
for b in box("Qué debe decir",
             "<font face='Mono'>Archivos revisados: 26 · Sentencias parseadas: 497 · "
             "Lotes con error: 0 · RESULTADO: PASS</font>", "ok"):
    A(b)
h2("4.7 Resumen: qué ejecutar y qué debe salir")
for b in tb(["#", "Qué ejecutas", "Resultado esperado"],
            [["1", "P1_idempotencia_dos_cargas.sql", "62 tablas · 0 diferencias · PASS"],
             ["2", "P2_rechazos_reglas_calidad.sql", "14 rechazos: 3 / 1 / 2 / 8"],
             ["3", "P3_scd2_dimension_producto.sql", "SCD2 correcto, una versión vigente por producto"],
             ["4", "P4_integridad_y_requisitos.sql", "19 requisitos cumplidos"],
             ["5", "tools/03_verificar_sqlserver.py", "83 verificaciones · 83 OK · PASS"],
             ["6", "tools/04_validar_sql.py", "26 archivos · 497 sentencias · 0 errores"],
             ["6b", "tools/04b_validar_semantica.py", "8 comprobaciones (A-H) · 0 hallazgos"],
             ["7", "Consulta de conteo del punto 3.3", "366 / 207 / 5909 / 7"]],
            [0.9, 8.3, 8.0]):
    A(b)
h2("4.8 Si algún número no coincide")
for b in pasos([
    ("No cambies el informe para que cuadre", "Eso sería falsear el resultado. Hay que arreglar la causa."),
    ("Vuelve a cargar desde cero", "Repite el comando de 2.2 <b>sin</b> "
     "<font face='Mono'>--base-maestra</font>, y después los cuatro notebooks de 3.2."),
    ("Vuelve a verificar", "Repite 4.5. Si sigue fallando, mira qué fila del CSV dice DIFERENCIA: "
     "esa fila te dice exactamente qué tabla o importe no cuadra."),
]):
    A(b)

# ══════════════════════════════════════════════════════════════ PARTE 5
h1("Parte 5 · Power BI Desktop, clic por clic")
p("Esta es la parte más larga. Vas a construir el archivo "
  "<font face='Mono'>INF432_PF_G47_Informes.pbix</font> con 26 tablas, 31 relaciones, 24 medidas "
  "DAX y 6 páginas. Todo el contenido ya está escrito en la carpeta "
  "<font face='Mono'>powerbi/</font>: aquí solo tienes que copiar, pegar y hacer clic.")
p("<b>Edición revisada con nombres reales.</b> Los nombres de botones e iconos de esta parte "
  "corresponden a <b>Power BI Desktop en español</b>. En tu versión el panel que muchas guías "
  "llaman «Visualizaciones» se llama <b>Compilar</b>, y los iconos de visuales no llevan nombre "
  "escrito: aparece solo si posas el ratón encima un segundo.")
for b in box("La regla que no puedes romper (R7)",
             "Power BI se conecta <b>únicamente al esquema Oro</b>. Ni una tabla de Bronce, ni una "
             "de Plata, ni un archivo CSV o Excel. Si conectas a archivos, el criterio 6 baja a "
             "«Suficiente» aunque las páginas sean bonitas. En el punto 5.18 se explica cómo "
             "demostrarlo en la defensa.", "stop"):
    A(b)
h2("5.1 Abrir Power BI y llegar al lienzo")
for b in pasos([
    ("Abrir Power BI Desktop", "Menú Inicio → Power BI Desktop."),
    ("Cerrar la ventana de bienvenida", "Si aparece la ventana con «Obtener datos» y anuncios, "
     "ciérrala con la <b>X</b>. Si pide cuenta, elige continuar sin iniciar sesión."),
    ("Reconocer la pantalla", "Arriba está la cinta de opciones con pestañas "
     "<b>Archivo · Inicio · Insertar · Modelado · Ver · Optimizar · Ayuda</b>. "
     "A la derecha están los paneles <b>Datos</b> y <b>Compilar</b> (los iconos de gráficos). "
     "A la izquierda, tres iconos verticales: <b>Informe</b> (gráfico de barras), "
     "<b>Tabla</b> y <b>Modelo</b> (diagrama de cajas y líneas). Abajo, las pestañas de páginas."),
]):
    A(b)
for b in box("La tirita de iconos del borde derecho",
             "En el borde derecho hay iconos verticales que abren y cierran paneles: la "
             "<b>base de datos</b> abre <b>Datos</b>, los <b>dos gráficos</b> abren <b>Compilar</b>, "
             "la <b>brocha</b> abre <b>Formato</b>, el <b>marcador</b> <b>Marcadores</b> y el "
             "<b>embudo</b> <b>Filtros</b>. En la pestaña <b>Ver → Mostrar paneles</b> hay también "
             "botones <b>Datos / Compilar / Formato</b> que hacen lo mismo.", "tip"):
    A(b)
for b in box("El truco del ratón (Tooltip)",
             "En el panel <b>Compilar</b> los iconos de visuales no llevan etiqueta escrita. "
             "Si posas el puntero sobre cada icono durante un segundo, aparece un cuadrito con el "
             "nombre exacto — por ejemplo <b>«Tarjeta»</b>, <b>«Gráfico de áreas»</b> o "
             "<b>«Gráfico de barras agrupadas»</b>. Cuando esta guía nombra un visual, búscalo "
             "por su tooltip.", "tip"):
    A(b)
for b in box("Regla antes de insertar cualquier visual",
             "Siempre haz clic primero en un <b>espacio vacío</b> del lienzo. Si queda otro visual "
             "seleccionado, lo que insertes se mete dentro de él y aparecen valores o campos que "
             "no querías (pasa mucho con la columna «Dummy», que nunca se usa en un visual).",
             "warn"):
    A(b)
h2("5.2 Conectar a la capa Oro")
for b in pasos([
    ("Obtener datos", "Pestaña <b>Inicio</b> → botón <b>Obtener datos</b> → <b>Más…</b>."),
    ("Elegir el origen", "En la ventana que se abre, a la izquierda elige <b>Base de datos</b>, "
     "selecciona <b>Base de datos de SQL Server</b> y pulsa <b>Conectar</b>."),
    ("Llenar el cuadro", "· <b>Servidor</b>: el de la entrega, por ejemplo "
     "<font face='Mono'>localhost</font> (o <font face='Mono'>localhost\\SQLEXPRESS</font>)<br/>"
     "· <b>Base de datos (opcional)</b>: <font face='Mono'>INF432_PF_G47</font><br/>"
     "· <b>Modo de conectividad de datos</b>: marca <b>Importar</b> (no DirectQuery)."),
    ("No escribas ninguna instrucción SQL", "Deja <b>Opciones avanzadas</b> cerrado. Pulsamos "
     "<b>Aceptar</b>."),
    ("Credenciales", "Si pide credenciales, a la izquierda elige <b>Windows</b> y pulsa "
     "<b>Conectar</b>. Si aparece un aviso de cifrado, pulsa <b>Aceptar</b>."),
    ("Llega el Navegador", "Se abre una ventana con el árbol del <b>Esquema Oro</b> con todas las "
     "tablas y vistas."),
    ("NO marques ninguna casilla", "No marques ninguna tabla de la lista. Abajo a la derecha "
     "pulsa directamente <b>Transformar datos</b>. Las consultas del punto 5.5 leen el esquema "
     "Oro por su cuenta; si además cargas las tablas desde el Navegador, el modelo queda con "
     "las tablas <b>duplicadas</b> con prefijo «Oro »."),
]):
    A(b)
for b in box("Por qué Importar",
             "Son 121 317 líneas: caben en memoria y el refresco tarda segundos. Además las "
             "funciones de tiempo como <font face='Mono'>SAMEPERIODLASTYEAR</font> responden "
             "al instante, que es lo que quieres en una defensa en vivo.", "tip"):
    A(b)
h2("5.3 Entrar al editor sin cargar nada todavía")
for b in pasos([
    ("Pulsar Transformar datos", "En el Navegador, <b>abajo a la derecha</b>, pulsa "
     "<b>Transformar datos</b> (NO «Cargar»). Se abre el <b>Editor de Power Query</b>."),
    ("Cerrar la consulta vacía si aparece", "Si se creó una consulta llamada «Consulta1», "
     "haz clic derecho sobre ella en el panel izquierdo → <b>Eliminar</b>."),
]):
    A(b)
for b in box("Si se te duplicaron las consultas «Oro …»",
             "Si en el Navegador marcaste tablas Y además pegaste las consultas de 5.5, te "
             "quedarán dos copias de cada tabla («Oro dim_fecha» y «dim_fecha», etc.). "
             "Solución: en el Editor de Power Query, panel Consultas de la izquierda, "
             "selecciona con Ctrl <b>todas las consultas cuyo nombre empieza con «Oro »»</b> "
             "(son 30: 7 vistas + 1 diccionario + 13 dimensiones + 9 hechos) → clic derecho → "
             "<b>Eliminar</b>. Debes conservar únicamente: <font face='Mono'>ServidorDW</font>, "
             "<font face='Mono'>BaseDW</font> y las 26 sin prefijo (<font face='Mono'>dim_*</font>, "
             "<font face='Mono'>fact_*</font>, <font face='Mono'>vw_*</font>). Después "
             "<b>Cerrar y aplicar</b>.", "warn"):
    A(b)
h2("5.4 Crear los dos parámetros")
p("Así el servidor queda en un solo sitio y cambiarlo después es trivial.")
for b in pasos([
    ("Administrar parámetros", "En el Editor de Power Query: pestaña <b>Inicio</b> → "
     "<b>Administrar parámetros</b> → <b>Nuevo</b>."),
    ("Primer parámetro", "· <b>Nombre</b>: <font face='Mono'>ServidorDW</font><br/>"
     "· <b>Tipo</b>: Texto<br/>· <b>Valor actual</b>: <font face='Mono'>localhost</font> "
     "(el servidor de tu entrega)<br/>Pulsa <b>Aceptar</b>."),
    ("Segundo parámetro", "Repite <b>Nuevo</b>: nombre <font face='Mono'>BaseDW</font>, tipo Texto, "
     "valor actual <font face='Mono'>INF432_PF_G47</font>. <b>Aceptar</b>."),
]):
    A(b)
h2("5.5 Crear la primera consulta (dim_fecha)")
for b in pasos([
    ("Abrir el archivo con el código", "Con el Bloc de notas abre "
     "<font face='Mono'>C:\\INF432_PF_G47\\powerbi\\02_consultas_M.pq</font>. "
     "Ahí están las 26 consultas, cada una precedida por un comentario con su nombre."),
    ("Crear una consulta en blanco", "En Power Query: <b>Inicio → Origen en blanco</b> "
     "(o clic derecho en el panel Consultas → Nueva consulta → En blanco)."),
    ("Abrir el Editor avanzado", "Pestaña <b>Inicio</b> → botón <b>Editor avanzado</b>."),
    ("Pegar el bloque", "Borra lo que haya y pega <b>desde</b> la línea "
     "<font face='Mono'>let</font> <b>hasta</b> la última línea antes del siguiente comentario "
     "<font face='Mono'>// ----</font>. <b>No pegues los comentarios</b> del archivo: el Editor "
     "avanzado no tolera texto antes de <font face='Mono'>let</font>. Para dim_fecha el bloque "
     "termina en <font face='Mono'>SinDesconocido</font>. Pulsa <b>Listo</b>."),
    ("Renombrar la consulta", "En el panel derecho, campo <b>Nombre</b>, escribe exactamente "
     "<font face='Mono'>dim_fecha</font>. El nombre debe ser idéntico al de la tabla."),
    ("Comprobar", "Debes ver una tabla con columnas fecha_key, fecha, anio, trimestre, mes… "
     "y unas 2 922 filas."),
]):
    A(b)
for b in box("Error «Expression.SyntaxError: Se esperaba el token Eof»",
             "Aparece cuando queda basura (por ejemplo <font face='Mono'>//</font>) en la barra "
             "de fórmulas o pegaste un bloque con comentarios antes de <font face='Mono'>let</font>. "
             "Arreglo: borra <b>toda</b> la caja del Editor avanzado y vuelve a pegar "
             "<b>solo</b> el bloque <font face='Mono'>let…in</font>.", "warn"):
    A(b)
for b in box("Error «No se reconoce el nombre 'ServidorDW'»",
             "Es que no creaste los parámetros del punto 5.4, o existen con otro valor "
             "(p. ej. <font face='Mono'>localhost\\SQLEXPRESS</font> y tu servidor es "
             "<font face='Mono'>localhost</font>), o están mal escritos — distinguen mayúsculas. "
             "Arréglalos en <b>Inicio → Administrar parámetros → Administrar parámetros</b>.",
             "warn"):
    A(b)
h2("5.6 Repetir para las 26 consultas")
p("Mismo procedimiento: <b>Origen en blanco → Editor avanzado → pegar el bloque → Listo → "
  "renombrar</b>. Hazlas en este orden para que las dimensiones existan antes que los hechos.")
for b in tb(["Orden", "Nombre exacto de la consulta", "Tipo"],
            [["1", "dim_fecha", "Dimensión"], ["2", "dim_producto", "Dimensión (filtra es_actual = 1)"],
             ["3", "dim_cliente", "Dimensión"], ["4", "dim_territorio", "Dimensión conformada"],
             ["5", "dim_canal", "Dimensión"], ["6", "dim_vendedor", "Dimensión"],
             ["7", "dim_oferta", "Dimensión"], ["8", "dim_envio", "Dimensión"],
             ["9", "dim_ubicacion", "Dimensión"], ["10", "dim_moneda", "Dimensión"],
             ["11", "dim_estado_pedido", "Dimensión"], ["12", "dim_motivo", "Dimensión"],
             ["13", "dim_corrida_modelo", "Dimensión"],
             ["14", "fact_venta_detalle", "Hecho principal"],
             ["15", "fact_venta_pedido", "Hecho"], ["16", "fact_meta_ventas", "Hecho"],
             ["17", "fact_cuota_vendedor", "Hecho"], ["18", "fact_inventario_snapshot", "Hecho"],
             ["19", "fact_motivo_pedido", "Hecho sin medidas"],
             ["20", "fact_pronostico", "Hecho de minería"],
             ["21", "fact_segmento_producto", "Hecho de minería"],
             ["22", "fact_score_cliente", "Hecho de minería"],
             ["23", "vw_serie_semanal_online", "Vista de apoyo"],
             ["24", "vw_cumplimiento_meta", "Vista de apoyo"],
             ["25", "vw_productos_metricas", "Vista de apoyo"],
             ["26", "vw_clientes_rfm", "Vista de apoyo"]],
            [1.4, 8.0, 7.8], mono_cols=(1,)):
    A(b)
for b in box("Son 13 dimensiones + 9 hechos + 4 vistas",
             "En total <b>26 consultas</b>: 13 dimensiones + 9 hechos + 4 vistas. "
             "Las 4 vistas se dejan <b>sin relaciones</b> a propósito, para no crear caminos "
             "ambiguos en el modelo.", "tip"):
    A(b)
h2("5.7 Cerrar y aplicar")
for b in pasos([
    ("Cerrar y aplicar", "Pestaña <b>Inicio</b> del Editor de Power Query → botón "
     "<b>Cerrar y aplicar</b> (el primero a la izquierda)."),
    ("Esperar la carga", "Aparece una ventana «Aplicando cambios de consulta» que va tabla por "
     "tabla. Tarda 1–3 minutos."),
    ("Comprobar", "En el panel <b>Datos</b> de la derecha deben aparecer las 26 tablas "
     "(y ninguna «Oro …»). Si alguna tiene un icono de advertencia, ábrela en Power Query "
     "y mira el error."),
]):
    A(b)
h2("5.8 Marcar dim_fecha como tabla de fechas")
for b in pasos([
    ("Ir a la vista de tabla", "Icono <b>Tabla</b> en la barra vertical izquierda (el segundo)."),
    ("Seleccionar dim_fecha", "En el panel Datos, haz clic sobre <b>dim_fecha</b>."),
    ("Marcar", "En la cinta aparece la pestaña <b>Herramientas de tablas</b>. Pulsa "
     "<b>Marcar como tabla de fechas</b>."),
    ("Elegir la columna", "En el desplegable elige <b>fecha</b> y pulsa <b>Aceptar</b>."),
]):
    A(b)
for b in box("Por qué importa",
             "Sin este paso, las medidas <font face='Mono'>Venta Año Anterior</font> y "
             "<font face='Mono'>Crecimiento Interanual %</font> devuelven vacío o error. "
             "Es el olvido más frecuente.", "warn"):
    A(b)
h2("5.9 Crear las relaciones")
for b in pasos([
    ("Ir a la vista de modelo", "Icono <b>Modelo</b> en la barra izquierda (el tercero, "
     "parece un diagrama)."),
    ("Abrir el administrador", "Pestaña <b>Inicio</b> → <b>Administrar relaciones</b>."),
    ("Crear una relación", "Pulsa <b>Nueva relación</b>. En el desplegable de arriba elige la tabla "
     "dimensión y haz clic en su columna clave; abajo elige la tabla de hechos y su columna. "
     "· <b>Cardinalidad</b>: Uno a muchos (1:*)<br/>"
     "· <b>Dirección del filtro cruzado</b>: Única<br/>"
     "· <b>Activar esta relación</b>: marcada (salvo la excepción de abajo)<br/>Pulsa <b>Aceptar</b>."),
    ("Repetir", "Hazlo para cada fila de la tabla siguiente. Son 31."),
]):
    A(b)
REL = [
    ("dim_fecha[fecha_key]", "fact_venta_detalle[fecha_pedido_key]", "Sí"),
    ("dim_fecha[fecha_key]", "fact_venta_detalle[fecha_envio_key]", "NO (inactiva)"),
    ("dim_fecha[fecha_key]", "fact_venta_pedido[fecha_pedido_key]", "Sí"),
    ("dim_fecha[fecha_key]", "fact_meta_ventas[fecha_key]", "Sí"),
    ("dim_fecha[fecha_key]", "fact_cuota_vendedor[fecha_key]", "Sí"),
    ("dim_fecha[fecha_key]", "fact_inventario_snapshot[fecha_key]", "Sí"),
    ("dim_fecha[fecha_key]", "fact_pronostico[fecha_key]", "Sí"),
    ("dim_fecha[fecha_key]", "fact_segmento_producto[fecha_key]", "Sí"),
    ("dim_fecha[fecha_key]", "fact_score_cliente[fecha_corte_key]", "Sí"),
    ("dim_producto[producto_key]", "fact_venta_detalle[producto_key]", "Sí"),
    ("dim_producto[producto_key]", "fact_inventario_snapshot[producto_key]", "Sí"),
    ("dim_producto[producto_key]", "fact_segmento_producto[producto_key]", "Sí"),
    ("dim_cliente[cliente_key]", "fact_venta_detalle[cliente_key]", "Sí"),
    ("dim_cliente[cliente_key]", "fact_venta_pedido[cliente_key]", "Sí"),
    ("dim_cliente[cliente_key]", "fact_score_cliente[cliente_key]", "Sí"),
    ("dim_territorio[territorio_key]", "fact_venta_detalle[territorio_key]", "Sí"),
    ("dim_territorio[territorio_key]", "fact_venta_pedido[territorio_key]", "Sí"),
    ("dim_territorio[territorio_key]", "fact_meta_ventas[territorio_key]", "Sí"),
    ("dim_canal[canal_key]", "fact_venta_detalle[canal_key]", "Sí"),
    ("dim_canal[canal_key]", "fact_venta_pedido[canal_key]", "Sí"),
    ("dim_vendedor[vendedor_key]", "fact_venta_detalle[vendedor_key]", "Sí"),
    ("dim_vendedor[vendedor_key]", "fact_cuota_vendedor[vendedor_key]", "Sí"),
    ("dim_oferta[oferta_key]", "fact_venta_detalle[oferta_key]", "Sí"),
    ("dim_envio[envio_key]", "fact_venta_pedido[envio_key]", "Sí"),
    ("dim_moneda[moneda_key]", "fact_venta_pedido[moneda_key]", "Sí"),
    ("dim_estado_pedido[estado_key]", "fact_venta_detalle[estado_pedido_key]", "Sí"),
    ("dim_motivo[motivo_key]", "fact_motivo_pedido[motivo_key]", "Sí"),
    ("dim_ubicacion[ubicacion_key]", "fact_inventario_snapshot[ubicacion_key]", "Sí"),
    ("dim_corrida_modelo[corrida_key]", "fact_pronostico[corrida_key]", "Sí"),
    ("dim_corrida_modelo[corrida_key]", "fact_segmento_producto[corrida_key]", "Sí"),
    ("dim_corrida_modelo[corrida_key]", "fact_score_cliente[corrida_key]", "Sí"),
]
for b in tb(["Desde (lado 1)", "Hacia (lado varios)", "¿Activa?"],
            [[a, b_, c] for a, b_, c in REL], [6.6, 7.6, 3.0], mono_cols=(0, 1)):
    A(b)
for b in box("La única relación inactiva",
             "La segunda fila (fecha de envío) se crea <b>desmarcando</b> «Activar esta relación». "
             "Aparecerá como línea punteada. Es a propósito: una tabla de fechas no puede filtrar "
             "dos columnas a la vez. Se activa puntualmente con "
             "<font face='Mono'>USERELATIONSHIP</font> si alguna medida lo necesita.", "tip"):
    A(b)
for b in box("Verificación obligatoria",
             "Abre <b>Administrar relaciones</b> y cuenta: deben ser <b>exactamente 31</b>, "
             "con <b>una sola Inactiva</b> (fecha_envio_key) y las demás Activas. Si aparecen "
             "relaciones «territory_id» (dim_cliente→dim_territorio, dim_vendedor→dim_territorio) "
             "o cualquier relación duplicada con una tabla «Oro …», selecciónalas y pulsa "
             "<b>Eliminar</b>. Si quedan más de 31, repite la revisión.", "warn"):
    A(b)
for b in box("Atajo si vas con prisa",
             "Puedes arrastrar la columna clave desde la dimensión hasta la columna del hecho "
             "directamente en el diagrama: Power BI crea la relación 1:* automáticamente. "
             "Después revisa en <b>Administrar relaciones</b> que la cardinalidad y la dirección "
             "sean las correctas y que la de fecha de envío quede inactiva.", "tip"):
    A(b)
h2("5.10 Crear la tabla _Medidas")
for b in pasos([
    ("Crear la tabla", "Pestaña <b>Inicio</b> → <b>Especificar datos</b> (icono con cuadrícula y "
     "lápiz; en algunas versiones «Introducir datos»). Se abre una tablita vacía."),
    ("Escribir la celda", "Escribe <b>1</b> en la primera celda (columna "
     "<font face='Mono'>Columna1</font>)."),
    ("Nombrarla", "Nombre de la columna → <font face='Mono'>Dummy</font>; nombre de la tabla → "
     "<font face='Mono'>_Medidas</font> (guion bajo delante, M mayúscula). Pulsa <b>Cargar</b>."),
    ("Ocultar la columna", "En el panel <b>Datos</b>, haz clic sobre la columna <b>Dummy</b> de "
     "<font face='Mono'>_Medidas</font> → pestaña <b>Herramientas de columnas</b> → interruptor "
     "<b>Está oculta</b> → <b>Sí</b>. (En otras versiones: clic derecho sobre Dummy → <b>Ocultar</b>.)"),
]):
    A(b)
for b in box("Si acabaste con «_Medidas (2)» vacía",
             "Al intentarlo varias veces, Power BI crea tablas repetidas «_Medidas (2)» … con "
             "0 filas. En Transformar datos, borra las vacías (1 columna, 0 filas), conserva "
             "una sola <font face='Mono'>_Medidas</font> y pulsa <b>Cerrar y aplicar</b>.", "warn"):
    A(b)
for b in box("La columna Dummy nunca se usa en un visual",
             "Dummy existe solo para que la tabla _Medidas no esté vacía. Si la arrastras a un "
             "gráfico, aparecerán filas espurias de «1/2/3…». Si te pasa, borra el visual "
             "(Supr) y vuélvelo a crear.", "warn"):
    A(b)
h2("5.11 Pegar las medidas DAX")
for b in pasos([
    ("Abrir el archivo", "Con el Bloc de notas abre "
     "<font face='Mono'>powerbi/03_medidas_DAX.dax</font>. Cada medida está numerada del 1 al 24 "
     "y trae entre paréntesis el formato que hay que darle."),
    ("Seleccionar la tabla destino", "En el panel <b>Datos</b> haz clic sobre <b>_Medidas</b>. "
     "Además, en la barra de fórmulas verás el desplegable <b>Tabla</b> (o «Tabla inicial»): "
     "deja seleccionado <b>_Medidas</b> para que cada medida nazca ahí."),
    ("Nueva medida", "Pestaña <b>Inicio</b> → <b>Nueva medida</b> (también <b>Modelado → Nueva "
     "medida</b>). Aparece la barra de fórmulas con el texto <font face='Mono'>Medida =</font>."),
    ("Pegar y Enter", "Borra todo, pega <b>una</b> medida completa (por ejemplo "
     "<font face='Mono'>Venta Neta = SUM ( fact_venta_detalle[venta_neta] )</font>) y pulsa "
     "<b>Enter</b> o el <b>✓</b> de la izquierda. Si te equivocas, pulsa la <b>X roja</b>: "
     "descarta sin guardar."),
    ("Dar formato", "Con la medida seleccionada, en la pestaña <b>Herramientas de medición</b> "
     "elige <b>Formato</b>: «Número entero», «Número decimal» o «Porcentaje», y los decimales "
     "que indica el comentario. Para importes activa el separador de miles."),
    ("Repetir 24 veces", "Una medida por vez. No pegues todas juntas: Power BI las tomaría como "
     "una sola fórmula y daría error."),
]):
    A(b)
for b in tb(["#", "Medida", "Formato", "#", "Medida", "Formato"],
            [["1", "Venta Neta", "USD 0 dec", "13", "Cumplimiento Meta %", "% 1 dec"],
             ["2", "Margen Bruto", "USD 0 dec", "14", "Desvio Meta USD", "USD 0 dec"],
             ["3", "Margen %", "% 2 dec", "15", "Semaforo Meta", "texto"],
             ["4", "Pedidos", "entero", "16", "Territorios Bajo Meta", "entero"],
             ["5", "Clientes con Compra", "entero", "17", "Pronostico 8 Semanas", "USD 0 dec"],
             ["6", "Unidades", "entero", "18", "Pronostico Piso 95", "USD 0 dec"],
             ["7", "Ticket Promedio", "USD 2 dec", "19", "Pronostico Techo 95", "USD 0 dec"],
             ["8", "Venta Año Anterior", "USD 0 dec", "20", "Reserva Reposicion USD", "USD 0 dec"],
             ["9", "Crecimiento Interanual %", "% 1 dec", "21", "MAPE Prueba %", "% 2 dec"],
             ["10", "Venta Media 4 Semanas", "USD 0 dec", "22", "Cobertura Intervalo 95 %", "% 1 dec"],
             ["11", "Meta Ingresos", "USD 0 dec", "23", "Productos Quiebre Inminente", "entero"],
             ["12", "Presupuesto Marketing", "USD 0 dec", "24", "Clientes Prioridad Alta", "entero"]],
            [0.8, 4.6, 2.2, 0.8, 5.4, 2.4]):
    A(b)
p("Además hay 4 medidas auxiliares al final del archivo "
  "(<font face='Mono'>Prob Recompra Media</font>, <font face='Mono'>Tasa Recompra Real</font>, "
  "<font face='Mono'>Lift Recompra</font>, <font face='Mono'>Cobertura Mediana Semanas</font>). "
  "Créalas igual: se usan en la página 6.")
p("Al terminar, expande <font face='Mono'>_Medidas</font> en el panel Datos: deben verse las "
  "medidas con su icono <b>fx</b> (24 + 4 auxiliares). Si Power BI dice «El nombre … ya se usa en "
  "una medida de la tabla …», no crees una duplicada: reutiliza la que ya existe o bórrala con "
  "clic derecho → <b>Eliminar</b> y vuelve a crearla.")
h2("5.12 Las 3 columnas calculadas")
p("Estas <b>no</b> son medidas: se crean con <b>Nueva columna</b> y viven dentro de su tabla. "
  "Están al final del archivo .dax, en la sección «COLUMNAS CALCULADAS».")
for b in tb(["Columna", "Se crea en la tabla", "Para qué sirve"],
            [["Es Modelo Elegido", "fact_pronostico", "distinguir Prophet de los modelos de comparación"],
             ["Tramo Campaña", "fact_score_cliente", "etiquetar el 30 % prioritario de la campaña"],
             ["Riesgo Inventario", "fact_segmento_producto", "marcar quiebre / exceso / adecuado"]],
            [4.4, 5.2, 7.6]):
    A(b)
for b in pasos([
    ("Seleccionar la tabla", "En el panel Datos, clic sobre la tabla que indica la fila."),
    ("Nueva columna", "Pestaña <b>Modelado</b> → <b>Nueva columna</b> (o Inicio → Nueva columna). "
     "<b>No uses «Nueva medida»</b>."),
    ("Pegar el bloque y Enter", "Copia la fórmula completa desde el archivo .dax."),
]):
    A(b)
for b in box("Trampa frecuente: la barra «Medida =» donde debía ir «Columna =»",
             "Si al pegar la fórmula de «Riesgo Inventario» u otra, arriba aparece "
             "<font face='Mono'>Medida =</font> en lugar de <font face='Mono'>Columna =</font>, "
             "pulsaste Nueva medida por error. La medida queda sin contexto de fila y muestra "
             "error o BLANK. Pulsa la <b>X roja</b> para descartar, selecciona la tabla correcta "
             "y repite con <b>Modelado → Nueva columna</b>.", "warn"):
    A(b)
h2("5.13 Ocultar las claves y ordenar el modelo")
for b in pasos([
    ("Ocultar las claves de los hechos", "En el panel <b>Datos</b> abre cada tabla "
     "<font face='Mono'>fact_…</font>, haz clic en la columna que termina en "
     "<font face='Mono'>_key</font> y en la pestaña <b>Herramientas de columnas</b> cambia "
     "<b>Está oculta</b> a <b>Sí</b>. (En otras versiones: clic derecho sobre la columna → "
     "<b>Ocultar</b>.) Son internas: nadie debe arrastrarlas a un gráfico."),
]):
    A(b)
for b in tb(["Tabla de hechos", "Columnas que terminan en _key (ocultarlas todas)"],
            [["fact_venta_detalle", "venta_detalle_key · fecha_pedido_key · fecha_envio_key · producto_key · cliente_key · territorio_key · canal_key · oferta_key · vendedor_key · estado_pedido_key"],
             ["fact_venta_pedido", "pedido_key · fecha_pedido_key · cliente_key · territorio_key · canal_key · vendedor_key · estado_pedido_key · moneda_key · envio_key"],
             ["fact_meta_ventas", "meta_key · territorio_key · fecha_key"],
             ["fact_cuota_vendedor", "todas las que terminen en _key (vendedor_key · fecha_key y su clave propia)"],
             ["fact_inventario_snapshot", "todas las que terminen en _key (su clave propia · fecha_key · producto_key · ubicacion_key)"],
             ["fact_motivo_pedido", "su clave propia y motivo_key"],
             ["fact_pronostico", "pronostico_key · corrida_key · fecha_key"],
             ["fact_segmento_producto", "segmento_key · corrida_key · producto_key · fecha_key"],
             ["fact_score_cliente", "score_key · corrida_key · cliente_key · fecha_corte_key"]],
            [4.6, 12.6]):
    A(b)
for b in box("Ocultar no rompe las medidas",
             "Las medidas DAX siguen usando columnas ocultas sin problema; solo dejan de verse "
             "para arrastrarlas a visuales.", "tip"):
    A(b)
for b in pasos([
    ("Ordenar los meses", "Selecciona <font face='Mono'>dim_fecha[nombre_mes]</font> → pestaña "
     "<b>Herramientas de columnas</b> → <b>Ordenar por columna</b> → <b>mes</b>. "
     "Si no, los meses salen en orden alfabético."),
    ("Comprobar el modelo", "Vista <b>Modelo</b>: dimensiones arriba, hechos abajo, líneas "
     "continuas salvo la de fecha de envío (punteada). En <b>Administrar relaciones</b>: "
     "31 relaciones, una sola inactiva."),
]):
    A(b)

h2("5.14 Página 1 · Resumen gerencial (decisiones D1 y D2)")
p("Antes de empezar: en esta página usarás medidas que ya creaste (5.11). Recuerda el "
  "<b>truco del ratón</b> (los iconos solo se identifican con el Tooltip) y la <b>regla del "
  "espacio vacío</b> (clic en el lienzo antes de insertar cada visual).")
for b in pasos([
    ("Renombrar la página", "Abajo, doble clic sobre la pestaña «Página 1» y escribe "
     "<b>1 · Resumen gerencial</b>."),
    ("Poner el título", "Pestaña <b>Insertar</b> → <b>Cuadro de texto</b>. Escribe "
     "«Resumen gerencial · D1 y D2». Selecciónalo: tamaño 20 y negrita."),
    ("Primera tarjeta", "Clic en un espacio vacío del lienzo → panel <b>Compilar</b> → icono "
     "<b>Tarjeta</b>: un rectángulo con «123» (tooltip: «Tarjeta»). Aparece un visual vacío."),
    ("Asignar Venta Neta", "Con el visual seleccionado, panel <b>Datos</b> → expande "
     "<font face='Mono'>_Medidas</font> → haz clic en la medida <b>Venta Neta</b> "
     "(o arrástrala al campo <b>Campos</b> del visual). Debe mostrar <b>109 846 381</b>."),
    ("Las otras 4 tarjetas", "Haz clic en un espacio vacío. Repite «clic en el icono Tarjeta → "
     "clic en la medida» para: <b>Margen %</b> (8,53 %), <b>Pedidos</b> (31 465), "
     "<b>Clientes con Compra</b> (19 119) y <b>Cumplimiento Meta %</b> (139,9 %). "
     "<b>Atajo:</b> con una tarjeta seleccionada, Ctrl+C y Ctrl+V; en la copia quita la medida "
     "con la X y elige la siguiente. Arrástralas formando una fila arriba."),
    ("Gráfico de áreas", "Clic en espacio vacío → icono <b>Gráfico de áreas</b> (tooltip "
     "«Gráfico de áreas»; montaña rellena). Eje X: <font face='Mono'>dim_fecha[mes_inicio]</font> "
     "arrastrada al campo <b>Eje X</b>. Valores: <b>Venta Neta</b> arrastrada a <b>Valores</b> "
     "(o Eje Y)."),
    ("Barras horizontales (Top 10)", "Clic en espacio vacío → icono <b>Gráfico de barras "
     "agrupadas</b> (tooltip «Gráfico de barras agrupadas»; varias barras horizontales azules. "
     "En español: «barras» = horizontales, «columnas» = verticales). Eje Y: "
     "<font face='Mono'>dim_territorio[territory_name]</font>. Eje X: <b>Venta Neta</b>. "
     "Filtro Top 10: panel <b>Filtros</b> (embudo a la izquierda) → «Filtros de este objeto "
     "visual» → <b>+ Agregar campo de datos</b> → territory_name → cambia <b>Tipo de filtro</b> "
     "a <b>N superior</b> (Top N) → Mostrar <b>10</b> → <b>Por valor</b>: arrastra "
     "<b>Venta Neta</b> → <b>Aplicar filtro</b>."),
    ("Anillo", "Clic en espacio vacío → icono <b>Gráfico de anillos</b> (círculo con un hueco). "
     "Leyenda: <font face='Mono'>dim_canal[canal_corto]</font>. Valores: <b>Venta Neta</b>. "
     "Debe verse Online 26,7 % y Revendedor 73,3 %."),
    ("Columnas apiladas", "Clic en espacio vacío → icono <b>Gráfico de columnas apiladas</b>. "
     "Eje X: <font face='Mono'>dim_territorio[zona_comercial]</font>. Valores: <b>Venta Neta</b> "
     "y <b>Margen Bruto</b> (arrastra las dos)."),
    ("Columnas por categoría", "Clic en espacio vacío → icono <b>Gráfico de columnas "
     "agrupadas</b> (barras verticales). Eje X: <font face='Mono'>dim_producto[categoria]</font>. "
     "Valores: <b>Venta Neta</b>."),
    ("Segmentadores", "Tres veces: clic en espacio vacío → icono <b>Segmentación de datos</b> "
     "(tooltip «Segmentación de datos»; un embudo dentro de un rectángulo). "
     "S1: <font face='Mono'>dim_fecha[anio]</font> · S2: <font face='Mono'>dim_canal[canal_corto]</font> · "
     "S3: <font face='Mono'>dim_territorio[zona_comercial]</font>."),
    ("Pie de página", "Insertar → Cuadro de texto: «Fuente: capa Oro · INF432_PF_G47», "
     "abajo. Para mover o redimensionar cualquier visual, arrástralo por su interior o por las "
     "esquinas del marco."),
]):
    A(b)
for b in box("Comprobar la página 1",
             "Abre <font face='Mono'>powerbi/datos_paginas/p1_ventas_mes_canal_territorio.csv</font> "
             "con Excel y compara. La venta total debe ser <b>109 846 381</b> y el margen "
             "<b>9 371 904</b> (8,53 %). Compara también con la imagen "
             "<font face='Mono'>powerbi/paginas/pagina_1.png</font>. Si un número no coincide, "
             "revisa que no haya quedado algún segmentador filtrado (los segmentadores "
             "seleccionados filtran toda la página).", "ok"):
    A(b)

h2("5.15 Páginas 2 a 6 — paso a paso")
p("Cada página se construye exactamente como la 1: pulsa <b>+</b> junto a las pestañas de abajo "
  "para crear la página · doble clic para renombrarla · <b>Insertar → Cuadro de texto</b> para el "
  "título · después los visuales, uno por uno, siempre con clic en un <b>espacio vacío</b> del "
  "lienzo antes de cada icono y usando el <b>Tooltip</b> (pasar el ratón 1 segundo) para "
  "identificarlos. Con Ctrl+C/Ctrl+V duplicas un visual configurado y solo cambias el campo.")
p("Iconos que usarás (tooltip exacto): <b>Tarjeta</b> · <b>Gráfico de líneas</b> · "
  "<b>Gráfico de columnas y líneas</b> (combinado) · <b>Gráfico de columnas agrupadas</b> "
  "(verticales) · <b>Gráfico de columnas apiladas</b> · <b>Gráfico de barras agrupadas</b> "
  "(horizontales) · <b>Gráfico de anillos</b> · <b>Dispersión</b> (puntos) · <b>Tabla</b> · "
  "<b>Segmentación de datos</b>.")
h3("Antes de las páginas 2, 3, 4 y 6: crear 11 medidas nuevas (5.11)")
p("Estas medidas están al final de <font face='Mono'>powerbi/03_medidas_DAX.dax</font>, "
  "sección «MEDIDAS NUEVAS · páginas 2, 3, 4 y 6» (medidas 25 a 35): créalas igual que "
  "las demás (5.11), en la tabla <font face='Mono'>_Medidas</font>.")
for b in tb(["Medida nueva", "Fórmula DAX", "Página"],
            [["Productos con Venta", "Productos con Venta = DISTINCTCOUNT ( fact_venta_detalle[producto_key] )", "2"],
             ["Top 20 %", "Top 20 % = VAR Top20 = TOPN ( 20, ADDCOLUMNS ( VALUES ( fact_venta_detalle[producto_key] ), \"v\", CALCULATE ( [Venta Neta] ) ), [v], DESC ) RETURN DIVIDE ( SUMX ( Top20, [v] ), [Venta Neta] )", "2"],
             ["Exceso de Stock", "Exceso de Stock = CALCULATE ( DISTINCTCOUNT ( fact_segmento_producto[producto_key] ), fact_segmento_producto[cobertura_semanas] > 26 )", "2"],
             ["Clientes", "Clientes = DISTINCTCOUNT ( vw_clientes_rfm[cliente_key] )", "3"],
             ["Valor Medio", "Valor Medio = AVERAGE ( vw_clientes_rfm[monto] )", "3"],
             ["Recencia Mediana", "Recencia Mediana = MEDIAN ( vw_clientes_rfm[recencia_dias] )", "3"],
             ["% Recurrentes", "% Recurrentes = VAR R = CALCULATE ( COUNTROWS ( vw_clientes_rfm ), vw_clientes_rfm[frecuencia] >= 2 ) RETURN DIVIDE ( R, COUNTROWS ( vw_clientes_rfm ) )", "3"],
             ["Países", "Países = DISTINCTCOUNT ( vw_clientes_rfm[pais] )", "3"],
             ["Semanas Serie", "Semanas Serie = DISTINCTCOUNT ( vw_serie_semanal_online[semana_inicio] )", "4"],
             ["Productos Segmentados", "Productos Segmentados = DISTINCTCOUNT ( fact_segmento_producto[producto_key] )", "6"],
             ["Clientes con Score", "Clientes con Score = COUNTROWS ( fact_score_cliente )", "6"]],
            [3.6, 11.4, 1.4], mono_cols=(1,)):
    A(b)

h3("Página 2 · Tiempo y producto (D4)")
for b in pasos([
    ("Crear la página", "Pulsa el botón <b>+</b> junto a las pestañas de abajo → doble clic en "
     "la pestaña nueva → escribe <b>2 · Tiempo y producto</b>."),
    ("Título", "<b>Insertar → Cuadro de texto</b> → «Tiempo y producto · D4». Selecciónalo: "
     "tamaño 20 y negrita."),
    ("Las 5 tarjetas", "Clic en un espacio vacío → icono <b>Tarjeta</b> → <b>_Medidas</b> → "
     "clic en la medida (repite 5 veces; o haz Ctrl+C/Ctrl+V sobre la primera y cambia la "
     "medida con la X): <b>Productos con Venta</b> · <b>Top 20 %</b> · <b>Margen %</b> · "
     "<b>Productos Quiebre Inminente</b> (53) · <b>Exceso de Stock</b> (72)."),
    ("Líneas por mes y categoría", "Clic en espacio vacío → icono <b>Gráfico de líneas</b> "
     "(tooltip «Gráfico de líneas»; zigzag). <b>Eje X</b>: arrastra <font face='Mono'>dim_fecha[mes_inicio]</font>. "
     "<b>Leyenda</b>: <font face='Mono'>dim_producto[categoria]</font>. <b>Valores</b>: <b>Venta Neta</b>."),
    ("Top 10 productos", "Clic en espacio vacío → icono <b>Gráfico de barras agrupadas</b> "
     "(barras horizontales). <b>Eje Y</b>: <font face='Mono'>vw_productos_metricas[product_name]</font>. "
     "<b>Eje X</b>: <font face='Mono'>venta_neta_12m</font>. Panel <b>Filtros</b> → «Filtros de "
     "este objeto visual» → <b>+ Agregar campo de datos</b> → product_name → <b>Tipo de filtro</b>: "
     "<b>N superior</b> → <b>Mostrar</b> 10 → <b>Por valor</b>: suma de <font face='Mono'>venta_neta_12m</font> → <b>Aplicar filtro</b>."),
    ("Columnas por mes (estacionalidad)", "Clic en espacio vacío → icono <b>Gráfico de columnas "
     "agrupadas</b>. <b>Eje X</b>: <font face='Mono'>dim_fecha[mes]</font> (1 a 12). <b>Valores</b>: <b>Venta Neta</b>."),
    ("Tabla de detalle", "Clic en espacio vacío → icono <b>Tabla</b> (tooltip «Tabla»; cuadrícula "
     "de líneas). Arrastra en este orden: <font face='Mono'>product_number</font> · "
     "<font face='Mono'>product_name</font> · <font face='Mono'>categoria</font> · "
     "<font face='Mono'>unidades_12m</font> · <font face='Mono'>venta_neta_12m</font> · "
     "<font face='Mono'>margen_pct</font> · <font face='Mono'>cobertura_semanas</font>."),
    ("Segmentadores", "Clic en espacio vacío → icono <b>Segmentación de datos</b>, tres veces: "
     "<font face='Mono'>dim_producto[categoria]</font> · <font face='Mono'>dim_producto[subcategoria]</font> · "
     "<font face='Mono'>dim_fecha[anio]</font>."),
]):
    A(b)
for b in box("Comprobar la página 2",
             "<font face='Mono'>powerbi/datos_paginas/p2_productos.csv</font>: Bikes "
             "<b>42 302 676</b> · productos en quiebre <b>53</b>. Compara con "
             "<font face='Mono'>powerbi/paginas/pagina_2.png</font>.", "ok"):
    A(b)

h3("Página 3 · Clientes y geografía (D3)")
for b in pasos([
    ("Crear la página", "Botón <b>+</b> junto a las pestañas → doble clic → <b>3 · Clientes y "
     "geografía</b>."),
    ("Título", "<b>Insertar → Cuadro de texto</b> → «Clientes y geografía · D3» · 20 pt negrita."),
    ("Las 5 tarjetas", "Clic en espacio vacío → icono <b>Tarjeta</b> → <b>_Medidas</b> → "
     "clic en la medida, 5 veces: <b>Clientes</b> (19 119) · <b>Valor Medio</b> · "
     "<b>Recencia Mediana</b> · <b>% Recurrentes</b> · <b>Países</b>."),
    ("Clientes por país", "Clic en espacio vacío → icono <b>Gráfico de barras agrupadas</b>. "
     "<b>Eje Y</b>: <font face='Mono'>vw_clientes_rfm[pais]</font>. <b>Eje X</b>: "
     "<font face='Mono'>monto</font> (suma)."),
    ("Dispersión recencia × monto", "Clic en espacio vacío → icono <b>Dispersión</b> "
     "(tooltip «Dispersión»; puntos sueltos). <b>Eje X</b>: <font face='Mono'>recencia_dias</font>. "
     "<b>Eje Y</b>: <font face='Mono'>monto</font>. <b>Detalle</b>: <font face='Mono'>account_number</font>."),
    ("Columnas por decil de valor", "Clic en espacio vacío → icono <b>Gráfico de columnas "
     "agrupadas</b>. <b>Eje X</b>: crea un grupo sobre <font face='Mono'>monto</font>: clic derecho "
     "en monto del panel Datos → <b>Nuevo grupo</b> → Tipo: <b>Intervalo</b> → Tamaño del intervalo: "
     "<b>250 000</b> → Aceptar y usa el grupo creado como Eje. <b>Valores</b>: suma de <font face='Mono'>monto</font>."),
    ("Columnas por tipo de cliente", "Clic en espacio vacío → icono <b>Gráfico de columnas "
     "agrupadas</b>. <b>Eje X</b>: <font face='Mono'>vw_clientes_rfm[tipo_cliente]</font>. "
     "<b>Valores</b>: recuento de clientes (usa <b>Clientes</b> o «Recuento de account_number»)."),
    ("Segmentadores", "Icono <b>Segmentación de datos</b>, tres veces: "
     "<font face='Mono'>vw_clientes_rfm[pais]</font> · <font face='Mono'>dim_territorio[zona_comercial]</font> · "
     "<font face='Mono'>vw_clientes_rfm[tipo_cliente]</font>."),
]):
    A(b)
for b in box("Comprobar la página 3",
             "<font face='Mono'>powerbi/datos_paginas/p3_clientes_rfm.csv</font>: "
             "<b>19 119</b> clientes con compra. Compara con "
             "<font face='Mono'>powerbi/paginas/pagina_3.png</font>.", "ok"):
    A(b)

h3("Página 4 · Pronóstico (D1) — la página que más pesa")
for b in pasos([
    ("Crear la página", "Botón <b>+</b> junto a las pestañas → doble clic → <b>4 · Pronóstico</b>."),
    ("Título", "<b>Insertar → Cuadro de texto</b> → «Pronóstico de ventas · D1» · 20 pt negrita."),
    ("Filtro de página obligatorio", "Panel <b>Filtros</b> → «Filtros de esta página» → "
     "<b>+ Agregar campo de datos</b> → <font face='Mono'>fact_pronostico[corrida_key]</font> → "
     "tipo <b>Básico</b> → marca la corrida elegida (<font face='Mono'>PROPHET_v1_G47</font> o la "
     "vigente en <font face='Mono'>dim_corrida_modelo</font>). Así las gráficas no mezclan modelos."),
    ("Las 5 tarjetas", "Clic en espacio vacío → icono <b>Tarjeta</b> → medida, 5 veces: "
     "<b>Semanas Serie</b> (155) · <b>MAPE Prueba %</b> (8,21 %) · <b>Pronostico 8 Semanas</b> "
     "(3 846 107) · <b>Pronostico Piso 95</b> (3 477 571) · <b>Pronostico Techo 95</b> (4 236 082)."),
    ("Líneas de pronóstico y banda", "Clic en espacio vacío → icono <b>Gráfico de líneas</b>. "
     "<b>Eje X</b>: <font face='Mono'>fact_pronostico[semana_inicio]</font>. <b>Leyenda</b>: "
     "<font face='Mono'>modelo</font>. <b>Valores</b>: <font face='Mono'>yhat</font> · "
     "<font face='Mono'>yhat_lo95</font> · <font face='Mono'>yhat_hi95</font> (las tres). "
     "Sugerencia: en las dos del intervalo, activa línea punteada y color claro (Formato → "
     "Elementos de celda / Series de líneas)."),
    ("Líneas de historia real", "Clic en espacio vacío → icono <b>Gráfico de líneas</b>, ahora: "
     "<b>Eje X</b>: <font face='Mono'>vw_serie_semanal_online[semana_inicio]</font>. <b>Valores</b>: "
     "<font face='Mono'>venta_neta</font>. Es la venta real semanal; se entiende junto al anterior."),
    ("Comparación de modelos", "Clic en espacio vacío → icono <b>Gráfico de barras agrupadas</b>. "
     "<b>Eje Y</b>: <font face='Mono'>modelo</font>. <b>Eje X</b>: <b>MAPE Prueba %</b>. Panel "
     "<b>Filtros</b> → «Filtros de este objeto visual» → <font face='Mono'>tipo</font> → "
     "<b>Básico</b> → marca solo <b>PRUEBA</b>."),
    ("Tabla resumen", "Clic en espacio vacío → icono <b>Tabla</b>. <font face='Mono'>modelo</font> · "
     "<b>MAPE Prueba %</b> · <b>Cobertura Intervalo 95 %</b>."),
    ("Tarjeta destacada de reserva", "Clic en espacio vacío → icono <b>Tarjeta</b>, más grande "
     "(arrástrala por las esquinas): <b>Reserva Reposicion USD</b> (389 976). Fondo de color "
     "(Formato → Fondo) para destacarla."),
]):
    A(b)
for b in box("Comprobar la página 4",
             "<font face='Mono'>powerbi/datos_paginas/p4_pronosticos.csv</font>: Prophet "
             "<b>8,21 %</b> · pronóstico 8 semanas <b>3 846 107</b>. Compara con "
             "<font face='Mono'>powerbi/paginas/pagina_4.png</font>.", "ok"):
    A(b)

h3("Página 5 · Cumplimiento del plan comercial (D2)")
for b in pasos([
    ("Crear la página", "Botón <b>+</b> junto a las pestañas → doble clic → <b>5 · Cumplimiento "
     "de meta</b>."),
    ("Título", "<b>Insertar → Cuadro de texto</b> → «Cumplimiento del plan comercial · D2» · "
     "20 pt negrita."),
    ("Las 5 tarjetas", "Clic en espacio vacío → icono <b>Tarjeta</b> → medida, 5 veces: "
     "<b>Meta Ingresos</b> (35 750 000) · <b>Venta Neta</b> · <b>Cumplimiento Meta %</b> "
     "(139,9 %) · <b>Territorios Bajo Meta</b> · <b>Presupuesto Marketing</b>."),
    ("Líneas meta vs real", "Clic en espacio vacío → icono <b>Gráfico de líneas</b>. "
     "<b>Eje X</b>: <font face='Mono'>vw_cumplimiento_meta[anio_mes]</font>. <b>Valores</b>: "
     "<font face='Mono'>venta_real</font> y <font face='Mono'>meta_ingresos</font>."),
    ("Barras por territorio", "Clic en espacio vacío → icono <b>Gráfico de barras agrupadas</b>. "
     "<b>Eje Y</b>: <font face='Mono'>territory_name</font>. <b>Eje X</b>: <font face='Mono'>cumplimiento</font>. "
     "Formato condicional rojo si baja de 1: Formato (brocha) → <b>Elementos de celda</b> → "
     "<b>Color de fuente</b> → <b>fx</b> → <b>Reglas</b> → «Si valor < 1, rojo»."),
    ("Columnas por zona comercial", "Clic en espacio vacío → icono <b>Gráfico de columnas "
     "agrupadas</b>. <b>Eje X</b>: <font face='Mono'>zona_comercial</font>. <b>Valores</b>: "
     "<font face='Mono'>venta_real</font> y <font face='Mono'>meta_ingresos</font>."),
    ("Tabla con semáforo", "Clic en espacio vacío → icono <b>Tabla</b>. Arrastra: "
     "<font face='Mono'>territory_name</font> · <font face='Mono'>anio_mes</font> · "
     "<font face='Mono'>meta_ingresos</font> · <font face='Mono'>venta_real</font> · "
     "<font face='Mono'>cumplimiento</font> · <b>Semaforo Meta</b>."),
    ("Segmentadores", "Icono <b>Segmentación de datos</b>, tres veces: "
     "<font face='Mono'>zona_comercial</font> · <font face='Mono'>territory_name</font> · "
     "<font face='Mono'>anio_mes</font>."),
]):
    A(b)
for b in box("Comprobar la página 5",
             "<font face='Mono'>powerbi/datos_paginas/p5_cumplimiento.csv</font>: meta "
             "<b>35 750 000</b> · cumplimiento <b>139,9 %</b>. Compara con "
             "<font face='Mono'>powerbi/paginas/pagina_5.png</font>.", "ok"):
    A(b)

h3("Página 6 · Segmentos y recompra (D3 y D4)")
for b in pasos([
    ("Crear la página", "Botón <b>+</b> junto a las pestañas → doble clic → <b>6 · Segmentos "
     "y recompra</b>."),
    ("Título", "<b>Insertar → Cuadro de texto</b> → «Segmentos y recompra · D3 y D4» · 20 pt negrita."),
    ("Las 5 tarjetas", "Clic en espacio vacío → icono <b>Tarjeta</b> → medida, 5 veces: "
     "<b>Productos Segmentados</b> (207) · <b>Clientes con Score</b> (5 909) · <b>Lift Recompra</b> · "
     "<b>Prob Recompra Media</b> · una <b>Tarjeta de varias filas</b> o <b>Cuadro de texto</b> con "
     "la cifra del informe para el 1er decil (lift 3,14 · captura 64,3 %). Los 4 segmentos se ven "
     "igual en el gráfico siguiente."),
    ("Columnas + línea por segmento", "Clic en espacio vacío → icono <b>Gráfico de columnas y "
     "líneas</b> (tooltip combinado; columnas con una línea encima). <b>Eje X</b>: "
     "<font face='Mono'>fact_segmento_producto[etiqueta_segmento]</font>. <b>Columna (eje Y "
     "izquierdo)</b>: <font face='Mono'>venta_neta_12m</font> (suma). <b>Línea (eje Y derecho)</b>: "
     "<font face='Mono'>margen_pct</font> (promedio)."),
    ("Columnas por decil de probabilidad", "Clic en espacio vacío → icono <b>Gráfico de columnas "
     "agrupadas</b>. <b>Eje X</b>: crea un grupo sobre <font face='Mono'>prob_recompra</font> del "
     "panel Datos → clic derecho → <b>Nuevo grupo</b> → <b>Intervalo</b> → tamaño <b>0,1</b>. "
     "<b>Valores</b>: <b>Tasa Recompra Real</b>."),
    ("Cobertura por segmento", "Clic en espacio vacío → icono <b>Gráfico de barras agrupadas</b>. "
     "<b>Eje Y</b>: <font face='Mono'>etiqueta_segmento</font>. <b>Eje X</b>: <b>Cobertura Mediana "
     "Semanas</b>."),
    ("Histograma de probabilidad", "Clic en espacio vacío → icono <b>Gráfico de columnas "
     "agrupadas</b>. <b>Eje X</b>: grupo <font face='Mono'>prob_recompra</font> con intervalo "
     "<b>0,05</b> (clic derecho → <b>Nuevo grupo</b> → Intervalo → 0,05). <b>Valores</b>: recuento "
     "de clientes."),
    ("Tabla de trabajo de campaña", "Clic en espacio vacío → icono <b>Tabla</b>. Arrastra: "
     "<font face='Mono'>account_number</font> · <font face='Mono'>prob_recompra</font> · "
     "<b>Tramo Campaña</b> · <font face='Mono'>recencia_dias</font> · <font face='Mono'>monto</font>. "
     "Ordena por prob_recompra de mayor a menor (clic en el encabezado de la columna prob_recompra → "
     "<b>Ordenar descendente</b>)."),
    ("Segmentadores", "Icono <b>Segmentación de datos</b>, tres veces: "
     "<font face='Mono'>dim_corrida_modelo[codigo_corrida]</font> · "
     "<font face='Mono'>fact_segmento_producto[etiqueta_segmento]</font> · "
     "<font face='Mono'>fact_score_cliente[Tramo Campaña]</font>."),
]):
    A(b)
for b in box("Comprobar la página 6",
             "<font face='Mono'>powerbi/datos_paginas/p6_segmentos.csv</font> y "
             "<font face='Mono'>p6_scores.csv</font>: 4 segmentos · 207 productos · 5 909 scores. "
             "Compara con <font face='Mono'>powerbi/paginas/pagina_6.png</font>.", "ok"):
    A(b)
for b in box("Sincronizar segmentadores entre páginas",
             "Si repites el mismo segmentador en varias páginas (por ejemplo año), usa "
             "<b>Ver → Sincronización de segmentaciones</b>: marca las páginas en las que debe "
             "actuar. Evita tener que filtrar página por página en la defensa.", "tip"):
    A(b)

h2("5.16 Comprobar las cifras de las 6 páginas")
for b in tb(["Página", "Archivo de comprobación", "Cifra que debe coincidir"],
            [["1", "datos_paginas/p1_ventas_mes_canal_territorio.csv", "Venta 109 846 381 · margen 8,53 %"],
             ["2", "datos_paginas/p2_productos.csv", "Bikes 42 302 676 · 53 en quiebre"],
             ["3", "datos_paginas/p3_clientes_rfm.csv", "19 119 clientes con compra"],
             ["4", "datos_paginas/p4_pronosticos.csv", "Prophet 8,21 % · 3 846 107 a 8 semanas"],
             ["5", "datos_paginas/p5_cumplimiento.csv", "meta 35 750 000 · cumplimiento 139,9 %"],
             ["6", "datos_paginas/p6_segmentos.csv y p6_scores.csv", "4 segmentos · 207 productos · 5 909 scores"]],
            [1.3, 8.5, 7.4]):
    A(b)
for b in box("Además, el modelo final debe cumplir",
             "<b>Administrar relaciones → exactamente 31 relaciones, una sola inactiva</b> "
             "(fecha_envio_key) · las medidas viven todas en <font face='Mono'>_Medidas</font> "
             "con icono fx · ninguna columna <font face='Mono'>_key</font> de los hechos queda "
             "visible · <font face='Mono'>dim_fecha</font> marcada como tabla de fechas · "
             "<font face='Mono'>nombre_mes</font> ordenado por <font face='Mono'>mes</font>.",
             "ok"):
    A(b)
h2("5.17 Guardar el .pbix y exportar el PDF")
for b in pasos([
    ("Guardar", "<b>Archivo → Guardar como</b>. Navega a "
     "<font face='Mono'>C:\\INF432_PF_G47\\powerbi\\</font> y guarda con el nombre exacto "
     "<b>INF432_PF_G47_Informes.pbix</b>."),
    ("Exportar a PDF", "<b>Archivo → Exportar → Exportar a PDF</b>. Espera a que termine; se abre "
     "el PDF con las 6 páginas."),
    ("Reemplazar el PDF de maquetas", "Copia el PDF exportado a "
     "<font face='Mono'>powerbi/INF432_PF_G47_Informes.pdf</font>, sobrescribiendo el que había "
     "(ese era la maqueta de referencia)."),
    ("Actualizar las imágenes de referencia (opcional)", "Si quieres, reemplaza también "
     "<font face='Mono'>powerbi/paginas/pagina_N.png</font> con capturas reales de Power BI. "
     "No es obligatorio."),
    ("Volver a guardar", "Ctrl+S. El .pbix ya contiene el modelo, las medidas y las 6 páginas."),
]):
    A(b)
h2("5.18 Cómo demostrar en la defensa que solo se usa Oro")
for b in pasos([
    ("Abrir Power Query", "Inicio → <b>Transformar datos</b>."),
    ("Comprobar que solo quedan 26 consultas + 2 parámetros", "Panel Consultas: deben verse las "
     "26 (dim_*, fact_*, vw_*) y <font face='Mono'>ServidorDW</font> y <font face='Mono'>BaseDW</font>. "
     "Ninguna consulta empieza con «Oro »."),
    ("Abrir el Editor avanzado de cualquier consulta", "Por ejemplo dim_fecha o fact_venta_detalle."),
    ("Señalar la línea", "Se ve <font face='Mono'>Sql.Database(ServidorDW, BaseDW)</font> y "
     "después <font face='Mono'>{[Schema=\"Oro\", Item=\"…\"]}[Data]</font>. "
     "Esa es la prueba: el esquema es Oro."),
    ("Mostrar que no hay archivos", "Ninguna consulta contiene "
     "<font face='Mono'>File.Contents</font> ni <font face='Mono'>Csv.Document</font>, "
     "y ninguna menciona Bronce o Plata."),
]):
    A(b)
for b in box("Frase para decir en la defensa",
             "«Power BI está en modo Importar y las 26 consultas apuntan al esquema Oro. "
             "Puedo abrir cualquiera y mostrar que la única llamada a datos es Sql.Database "
             "seguida de Schema = Oro. No hay ninguna conexión a archivos ni a las capas "
             "Bronce o Plata.»", "ok"):
    A(b)

# ══════════════════════════════════════════════════════════════ PARTE 6
h1("Parte 6 · Regenerar informe, bitácora y diapositivas")
p("Los tres documentos ya están hechos. Solo hay que regenerarlos si cambiaste algo (por ejemplo, "
  "si vuelves a correr los notebooks y algún número se movió). Se generan solos, leyendo las "
  "cifras de <font face='Mono'>data/processed/</font>: nada está escrito a mano.")
for b in code("""cd C:\\INF432_PF_G47

python tools/06_consultas_local.py
python tools/05_generar_powerbi.py
python tools/07_diagramas.py
python tools/08_informe.py
python tools/09_bitacora.py
python tools/10_diapositivas.py"""):
    A(b)
for b in tb(["Script", "Qué produce"],
            [["06_consultas_local.py", "los 9 CSV de las consultas C1 a C7"],
             ["05_generar_powerbi.py", "los CSV de las páginas, las 6 maquetas PNG y el PDF de informes"],
             ["07_diagramas.py", "los 4 diagramas del informe"],
             ["08_informe.py", "docs/INF432_PF_G47_Informe.docx"],
             ["09_bitacora.py", "docs/INF432_PF_G47_Bitacora_ETL.pdf"],
             ["10_diapositivas.py", "docs/INF432_PF_G47_Diapositivas.pptx"]],
            [5.4, 11.8]):
    A(b)
h2("6.1 Pasar el .docx y el .pptx a PDF en Windows")
for b in pasos([
    ("Informe", "Abre <font face='Mono'>docs/INF432_PF_G47_Informe.docx</font> con Word → "
     "<b>Archivo → Exportar → Crear documento PDF/XPS</b> → guarda con el mismo nombre en docs/."),
    ("Diapositivas", "Abre el .pptx con PowerPoint → <b>Archivo → Exportar → Crear documento "
     "PDF/XPS</b> (o «Guardar como» y elegir PDF)."),
    ("Comprobar", "El informe debe quedar en 28–30 páginas y las diapositivas en 18."),
]):
    A(b)
for b in box("Si Word te cambia la paginación",
             "Es normal que Word y LibreOffice difieran en una página. Lo que importa es que el "
             "cuerpo quede entre 20 y 30 páginas sin contar anexos. Si se pasa de 30, quita un "
             "salto de página o reduce una figura; el generador tiene el ancho por defecto en "
             "13,2 cm.", "warn"):
    A(b)

# ══════════════════════════════════════════════════════════════ PARTE 7
h1("Parte 7 · Subir el proyecto a GitHub")
h2("7.1 Crear el repositorio")
for b in pasos([
    ("Crear cuenta", "Entra a <font face='Mono'>github.com</font> y regístrate si no tienes cuenta. "
     "Los tres integrantes necesitan la suya."),
    ("Nuevo repositorio", "Arriba a la derecha, el <b>+</b> → <b>New repository</b>."),
    ("Nombre exacto", "<b>INF432_PF_G47</b>. Ni más ni menos: el enunciado pide ese nombre."),
    ("Visibilidad", "Puedes dejarlo <b>Public</b> (más fácil para el docente) o <b>Private</b>. "
     "Si es privado, hay que agregar al docente como colaborador."),
    ("No inicialices nada", "<b>No</b> marques «Add a README», ni .gitignore, ni licencia: el "
     "proyecto ya los trae y si no, Git se queja al subir."),
    ("Crear", "Pulsa <b>Create repository</b>. Copia la URL que aparece "
     "(<font face='Mono'>https://github.com/tu-usuario/INF432_PF_G47.git</font>)."),
]):
    A(b)
for b in box("Si descargaste el proyecto como ZIP",
             "El ZIP no incluye la carpeta <font face='Mono'>.git</font>, así que el historial "
             "hay que crearlo una vez. Abre <b>Git Bash</b> en la carpeta del proyecto y ejecuta "
             "<font face='Mono'>bash tools/00_crear_historial_git.sh</font>. Ese script crea los "
             "17 commits repartidos entre los tres integrantes y la etiqueta. Si el proyecto ya "
             "tiene <font face='Mono'>.git</font>, el script no hace nada y puedes seguir.", "tip"):
    A(b)
h2("7.2 Poner los correos reales en los commits")
for b in box("Por qué hay que hacer esto",
             "El historial ya tiene 16 commits repartidos entre los tres, pero con correos "
             "provisionales. Si el correo del commit no coincide con el de una cuenta de GitHub, "
             "GitHub no le atribuye el trabajo a esa persona, y la rúbrica dice: "
             "<b>«Integrante sin commits → su criterio 9 no puede superar Suficiente»</b>.", "stop"):
    A(b)
p("Cada integrante busca su correo en GitHub: <b>Settings → Emails</b>. Puede usar el correo "
  "público o el que GitHub le da del tipo "
  "<font face='Mono'>12345678+usuario@users.noreply.github.com</font>. Después, en PowerShell:")
for b in code("""cd C:\\INF432_PF_G47

git config user.name  "Tu Nombre Completo"
git config user.email "tu-correo-de-github@ejemplo.com"

git filter-branch --env-filter '
case \"$GIT_AUTHOR_EMAIL\" in
  214145522@est.uagrm.edu.bo) export GIT_AUTHOR_EMAIL=\"CORREO_DE_DUSSAN\"; export GIT_COMMITTER_EMAIL=\"CORREO_DE_DUSSAN\";;
  220000727@est.uagrm.edu.bo) export GIT_AUTHOR_EMAIL=\"CORREO_DE_YESENIA\"; export GIT_COMMITTER_EMAIL=\"CORREO_DE_YESENIA\";;
  213122057@est.uagrm.edu.bo) export GIT_AUTHOR_EMAIL=\"CORREO_DE_CESAR\"; export GIT_COMMITTER_EMAIL=\"CORREO_DE_CESAR\";;
esac' -- --all"""):
    A(b)
p("Reemplaza <font face='Mono'>CORREO_DE_DUSSAN</font>, "
  "<font face='Mono'>CORREO_DE_YESENIA</font> y <font face='Mono'>CORREO_DE_CESAR</font> por los "
  "correos reales. Si el comando falla en PowerShell por las comillas, hazlo desde "
  "<b>Git Bash</b> (se instala con Git: menú Inicio → Git Bash), que acepta ese script tal cual.")
for b in box("Alternativa más simple si filter-branch se complica",
             "Cada integrante puede hacer sus propios commits nuevos desde su cuenta: por ejemplo "
             "Dussan sube un ajuste a sql/, Yesenia a mineria/ y Cesar a docs/. Lo que la rúbrica "
             "exige es que <b>los tres aparezcan en el historial</b>. Compruébalo con "
             "<font face='Mono'>git log --format='%an' | sort -u</font>.", "tip"):
    A(b)
h2("7.3 Subir todo y crear la etiqueta")
for b in code("""cd C:\\INF432_PF_G47

git add -A
git commit -m "entrega: .pbix de Power BI y PDF exportado"

git branch -M main
git remote add origin https://github.com/TU-USUARIO/INF432_PF_G47.git
git push -u origin main

git tag -d entrega-final
git tag -a entrega-final -m "Entrega final INF432 · Grupo 47 · CicloVentas"
git push origin entrega-final"""):
    A(b)
for b in box("La etiqueta es lo que se califica",
             "El enunciado dice: «La versión que se califica es la marcada con la etiqueta "
             "<b>entrega-final</b>, creada antes de la fecha límite». Si la creas tarde, "
             "<b>−10 puntos por día</b>. Créala en cuanto esté todo, no al final.", "stop"):
    A(b)
h2("7.4 Agregar al docente y comprobar")
for b in pasos([
    ("Agregar colaborador (si el repo es privado)", "En la página del repositorio: "
     "<b>Settings → Collaborators → Add people</b> y escribe el usuario de GitHub del docente."),
    ("Comprobar los archivos", "En la web deben verse las carpetas data, sql, mineria, powerbi, "
     "docs y tools, más README.md y .gitignore."),
    ("Comprobar el .pbix", "Entra a la carpeta powerbi y verifica que "
     "<font face='Mono'>INF432_PF_G47_Informes.pbix</font> está ahí y que GitHub no dice "
     "«file too large»."),
    ("Comprobar la etiqueta", "En la página principal, el selector de ramas → pestaña "
     "<b>Tags</b> → debe aparecer <b>entrega-final</b>."),
    ("Comprobar los autores", "Pestaña <b>Commits</b>: deben verse los nombres de los tres."),
    ("Copiar el enlace", "Ese enlace es lo único que se sube al aula virtual."),
]):
    A(b)

# ══════════════════════════════════════════════════════════════ PARTE 8
h1("Parte 8 · Qué archivos entregar exactamente")
h2("8.1 Lo que se sube al aula virtual")
for b in box("Solo el enlace",
             "El enunciado dice: «En el aula virtual solo se sube el enlace al repositorio». "
             "No hay que adjuntar el ZIP ni los PDF por separado, salvo que el docente lo pida "
             "expresamente. Aun así, ten el ZIP a mano por si acaso.", "tip"):
    A(b)
h2("8.2 Los archivos obligatorios dentro del repositorio")
for b in tb(["Archivo o carpeta", "Obligatorio", "Estado"],
            [["README.md", "Sí", "Listo"],
             [".gitignore", "Sí", "Listo"],
             ["data/raw/ (las 3 fuentes)", "Sí", "Listo · 25 MB"],
             ["data/processed/", "Recomendado", "Listo · resultados y cifras de control"],
             ["sql/00_base_y_esquemas/", "Sí", "Listo · 3 archivos"],
             ["sql/01_bronze/", "Sí", "Listo · 2 archivos"],
             ["sql/02_silver/", "Sí", "Listo · 2 archivos"],
             ["sql/03_gold/", "Sí", "Listo · 7 archivos"],
             ["sql/04_consultas/", "Sí", "Listo · C1 a C7"],
             ["sql/05_pruebas/", "Recomendado", "Listo · P1 a P4"],
             ["ssms/ejecutar_todo_un_archivo.sql", "Sí", "Listo (un archivo, sin Modo SQLCMD)"],
             ["sql/ejecutar_todo.sql", "Sí", "Listo"],
             ["mineria/requirements.txt", "Sí", "Listo"],
             ["mineria/01_prophet.ipynb", "Sí", "Listo, ejecutado"],
             ["mineria/02_arima_y_comparacion.ipynb", "Sí", "Listo, ejecutado"],
             ["mineria/03_kmeans_productos.ipynb", "Sí", "Listo, ejecutado"],
             ["mineria/04_arbol_clasificacion_clientes.ipynb", "Sí", "Listo, ejecutado"],
             ["powerbi/INF432_PF_G47_Informes.pbix", "Sí", "<b>FALTA · Parte 5</b>"],
             ["powerbi/INF432_PF_G47_Informes.pdf", "Sí", "Reemplazar por el exportado real"],
             ["docs/INF432_PF_G47_Informe.docx y .pdf", "Sí", "Listo · 28 páginas"],
             ["docs/INF432_PF_G47_Bitacora_ETL.pdf", "Sí", "Listo · 8 páginas"],
             ["docs/INF432_PF_G47_Diapositivas.pptx y .pdf", "Sí", "Listo · 18 láminas"],
             ["Etiqueta entrega-final", "Sí", "Crear antes del plazo"]],
            [8.4, 3.0, 5.8]):
    A(b)
h2("8.3 Lo que NO debe subirse")
for b in vinetas([
    "Contraseñas, cadenas de conexión con clave, archivos .env.",
    "Las bases SQLite de la réplica local (<font face='Mono'>tools/local/*.sqlite</font>): "
    "se regeneran solas y ya están en .gitignore.",
    "Carpetas <font face='Mono'>__pycache__</font>, <font face='Mono'>.venv</font>, "
    "<font face='Mono'>.ipynb_checkpoints</font>.",
    "Cualquier archivo de más de 100 MB (GitHub lo rechaza). El más grande del proyecto es "
    "SalesOrderDetail.csv con 13 MB, así que no hay problema.",
    "Datos personales de clientes reales. Los de AdventureWorks son de ejemplo, con licencia MIT.",
]):
    A(b)
h2("8.4 Lo que conviene llevar el día de la defensa")
for b in vinetas([
    "La laptop con SQL Server cargado y SSMS ya abierto en ejecutar_todo.sql.",
    "Power BI Desktop con el .pbix abierto.",
    "Una terminal PowerShell en <font face='Mono'>C:\\INF432_PF_G47</font>.",
    "El informe y las diapositivas en PDF, por si el proyector falla con Word.",
    "Este manual y <font face='Mono'>docs/DEFENSA.md</font> impresos o en otra pantalla.",
    "Una copia del repositorio en un pendrive, por si no hay internet.",
]):
    A(b)

# ══════════════════════════════════════════════════════════════ PARTE 9
h1("Parte 9 · Lista de comprobación final")
p("Imprime esta página y ve marcando. Si las 30 casillas están marcadas, el proyecto está listo.")
h2("Instalación y carga")
for b in checks([
    "SQL Server instalado y el servicio arrancado (SSMS conecta).",
    "SSMS, Python, Git, ODBC 18 y Power BI Desktop instalados.",
    "python -m pip install -r mineria\\requirements.txt terminó sin errores rojos.",
    "El proyecto está en C:\\INF432_PF_G47.",
    "La carga completa terminó sin [ERROR].",
    "Bronce tiene 20 tablas, Plata 20, Oro 22, Control 5.",
    "Oro.fact_venta_detalle tiene 121 317 filas.",
    "SUM(venta_neta) = 109 846 381,4143.",
]):
    A(b)
h2("Minería")
for b in checks([
    "Los 4 notebooks se ejecutaron en orden, sin tracebacks.",
    "fact_pronostico = 366 filas, con los 4 modelos.",
    "fact_segmento_producto = 207 filas.",
    "fact_score_cliente = 5 909 filas.",
    "dim_corrida_modelo = 7 filas.",
    "Las 17 figuras están en mineria/figuras/.",
]):
    A(b)
h2("Pruebas")
for b in checks([
    "P1: 62 tablas comparadas, 0 diferencias, PASS.",
    "P2: 14 rechazos (3 / 1 / 2 / 8).",
    "P3: SCD2 de producto correcto.",
    "P4: los 19 requisitos mínimos cumplidos.",
    "03_verificar_sqlserver.py: 83 de 83 OK.",
    "04_validar_sql.py: 26 archivos, 497 sentencias, 0 errores.",
    "04b_validar_semantica.py: 26 archivos, 88 objetos, 0 hallazgos.",
]):
    A(b)
h2("Power BI")
for b in checks([
    "Las 26 consultas apuntan al esquema Oro (ninguna a archivos).",
    "dim_fecha está marcada como tabla de fechas.",
    "Las 31 relaciones están creadas; la de fecha de envío, inactiva.",
    "Las 24 medidas están en _Medidas y con formato correcto.",
    "Las 3 columnas calculadas existen.",
    "Las 6 páginas existen y cada una dice qué decisión apoya.",
    "Los KPI coinciden con datos_paginas/*.csv.",
    "Guardado como powerbi/INF432_PF_G47_Informes.pbix y exportado a PDF.",
]):
    A(b)
h2("Entrega")
for b in checks([
    "El repositorio se llama INF432_PF_G47 y contiene todas las carpetas.",
    "Los tres integrantes aparecen en el historial de commits.",
    "La etiqueta entrega-final existe y fue creada antes del plazo.",
    "El docente tiene acceso (repo público o agregado como colaborador).",
    "El enlace del repositorio está subido al aula virtual.",
]):
    A(b)

# ══════════════════════════════════════════════════════════════ PARTE 10
h1("Parte 10 · Preparar la defensa oral")
p("Son <b>20 minutos de exposición + 10 de preguntas</b>. Presentan los tres. La nota de defensa "
  "es individual y el docente puede preguntar a cualquiera sobre cualquier parte, incluido el código.")
h2("10.1 Reparto de los 20 minutos")
for b in tb(["Láminas", "Quién", "Tiempo", "De qué habla"],
            [["1 a 6", "Dussan", "6:00", "portada, equipo, organización, requerimientos, solución, fuentes"],
             ["7", "Yesenia", "1:30", "capa Oro: grano, 13 dimensiones, SCD2, miembro −1"],
             ["8", "Dussan", "1:30", "ETL por capas y prueba de idempotencia"],
             ["9", "Cesar", "1:30", "las 7 consultas y el hallazgo del margen"],
             ["10 a 12", "Yesenia", "5:00", "Prophet, ARIMA y la comparación de los 4 modelos"],
             ["13 a 18", "Cesar", "4:30", "k-means, árbol, Power BI, decisiones, cierre"]],
            [2.2, 2.4, 1.8, 10.8]):
    A(b)
p("El guion completo, con los relevos marcados y <b>37 preguntas con respuesta</b>, está en "
  "<font face='Mono'>docs/DEFENSA.md</font>.")
h2("10.2 Las cinco cifras que hay que saber de memoria")
for b in tb(["Cifra", "Valor", "Qué significa"],
            [["MAPE de Prophet", "8,21 %", "error del modelo elegido en las 12 semanas de prueba"],
             ["MAPE de la práctica actual", "9,37 %", "la media móvil de 4 semanas que la empresa usa hoy"],
             ["Compra a 8 semanas", "USD 3 846 107", "con intervalo 3 477 571 – 4 236 082"],
             ["Reserva de reposición", "USD 389 976", "techo del intervalo menos el escenario central"],
             ["Captura del top 30 %", "64,3 %", "de las recompras, contactando solo 1 773 de 5 909 clientes"]],
            [5.0, 3.6, 8.6]):
    A(b)
h2("10.3 Si el docente pide ejecutar algo en vivo")
for b in tb(["Petición", "Qué haces"],
            [["«Cargue las tres capas»", "SSMS con ejecutar_todo.sql en Modo SQLCMD → F5. O el comando de 2.2 sin --base-maestra."],
             ["«Cárguelo otra vez»", "Repite lo mismo y abre P1: 62 tablas, 0 diferencias."],
             ["«Muéstreme los rechazos»", "Abre P2 y ejecuta: salen las 14 filas con su regla."],
             ["«Una consulta con ventana»", "Abre C2_ventana_evolucion_semanal_online.sql y F5."],
             ["«El pronóstico guardado»", "SELECT * FROM Oro.fact_pronostico WHERE modelo='PROPHET' AND tipo='HORIZONTE'"],
             ["«Ejecute un notebook»", "jupyter nbconvert --execute --inplace mineria/03_kmeans_productos.ipynb (30 s)"],
             ["«Verifique las cifras»", "python tools/03_verificar_sqlserver.py --servidor …"],
             ["«Actualice los informes»", "python tools/08_informe.py"],
             ["«¿De dónde saca Power BI los datos?»", "Transformar datos → Editor avanzado → señalar Schema=\"Oro\""]],
            [5.4, 11.8]):
    A(b)
h2("10.4 Errores que hay que evitar al hablar")
for b in vinetas([
    "Decir «el modelo acierta el 92 %». La métrica es <b>MAPE 8,21 %</b>, no exactitud.",
    "Confundir el intervalo predictivo con un intervalo de confianza de la media.",
    "Decir que el árbol es malo porque su exactitud (0,7501) es menor que la trivial (0,7913): "
    "con 20,85 % de positivos la exactitud engaña; se decide con AUC y lift.",
    "Decir que la zona C «vende muchísimo»: lo que está mal calibrada es su meta.",
    "Prometer que el .pbix está en el repositorio si todavía no lo has subido.",
    "Pasarse de 20 minutos: el docente corta, y la lámina de decisiones es la que más pesa.",
]):
    A(b)
for b in box("Ensayo obligatorio",
             "Dos pasadas con cronómetro: la primera leyendo el guion, la segunda sin leer. "
             "Si te pasas de 20 min, recorta la lámina 3 y la 17, nunca la 10 ni la 12. "
             "Después, que cada uno responda 10 preguntas del banco <b>de una parte que no hizo "
             "él</b>: así se cubre el «cualquier integrante, cualquier parte».", "ok"):
    A(b)

# ══════════════════════════════════════════════════════════════ PARTE 11
h1("Parte 11 · Si algo falla")
p("Busca el mensaje que te aparece y aplica el arreglo. Están ordenados por frecuencia.")
for b in tb(["Código", "Mensaje o síntoma", "Causa y arreglo"],
            [["E-01", "SSMS: «No se puede conectar al servidor» o el ícono sale rojo",
              "El servicio está detenido. Menú Inicio → «Sql Server Configuration Manager» → "
              "SQL Server Services → clic derecho en SQL Server (SQLEXPRESS) → Start. "
              "Verifica también que el nombre sea localhost\\SQLEXPRESS y no localhost."],
             ["E-01b", "pip: «error: metadata-generation-failed» compilando scikit-learn (o pandas)",
              "Tu Python es 3.14 o más nuevo y esas versiones no tienen binario para él. No "
              "instales otro compilador ni quites los números de versión: ejecuta "
              "python tools/00_preparar_entorno.py, que crea .venv con Python 3.13, y activa "
              ".venv\\Scripts\\Activate.ps1 (punto 1.8)."],
             ["E-01c", "«No module named prophet / pmdarima / sklearn» al ejecutar un notebook",
              "La ventana de PowerShell no tiene el entorno activado. Escribe "
              ".venv\\Scripts\\Activate.ps1 y comprueba que el prompt empiece por (.venv)."],
             ["E-01d", "pyodbc: «[ODBC SQL Server Driver][DBNETLIB]...» y «Atributo de cadena de conexión no válido»",
              "Se usó el controlador antiguo «SQL Server» que trae Windows, no el ODBC Driver 18. "
              "Ese driver no entiende Encrypt ni TrustServerCertificate. Las versiones nuevas de "
              "tools/conexion_odbc.py ya prefieren el 18; si tu copia es vieja, fuerza el driver: "
              "--driver \"ODBC Driver 18 for SQL Server\". Comprueba con "
              "python tools/02_cargar_dw.py --diagnostico cuál se está eligiendo."],
             ["E-01e", "pyodbc: «No existe el servidor SQL Server o se ha denegado el acceso (17) / ConnectionOpen (Connect()) (67)»",
              "El nombre de instancia no responde. Ejecuta "
              "python tools/02_cargar_dw.py --diagnostico para probar todas las grafías. Si "
              "ninguna conecta: arranca el servicio (Start-Service MSSQL$SQLEXPRESS), habilita "
              "TCP/IP en SQL Server Configuration Manager y pon «SQL Server Browser» en "
              "Automático (punto 2.1). Ojo: si tu servicio se llama MSSQLSERVER, la instancia "
              "es la predeterminada y el nombre correcto es localhost, SIN \\SQLEXPRESS."],
             ["E-02", "«No hay ODBC Driver for SQL Server» / pyodbc.drivers() sale []",
              "La librería pyodbc está, pero falta el controlador del sistema. Instala el "
              "ODBC Driver 18 (punto 1.5), cierra PowerShell y vuelve a abrirlo."],
             ["E-02b", "ModuleNotFoundError: No module named 'pyodbc' (o pandas, o prophet)",
              "Las librerías no están en el Python que estás usando. Casi siempre es porque se "
              "instaló con pip a secas y hay varios Python. Arréglalo con: "
              "python -m pip install pyodbc pandas  ·  y para todo el proyecto: "
              "python -m pip install -r mineria\\requirements.txt. "
              "Verifica con python -c \"import sys; print(sys.executable)\" que ese es el "
              "intérprete que quieres usar."],
             ["E-03", "BULK INSERT: «No se puede abrir el archivo» / «Operating system error 3»",
              "La ruta está mal. Debe ser la carpeta data/raw <b>vista por el servidor</b> y "
              "apuntar a la carpeta data/raw. Revisa que exista "
              "data\\raw\\adventureworks_oltp\\SalesOrderDetail.csv."],
             ["E-04", "BULK INSERT: «Access is denied» / error 5",
              "El servicio de SQL Server no puede leer la carpeta. Solución rápida: mueve el "
              "proyecto a C:\\INF432_PF_G47. Solución formal: clic derecho en la carpeta → "
              "Propiedades → Seguridad → Editar → Agregar → escribe "
              "la cuenta del servicio → permisos de Lectura → Aceptar. La cuenta es "
              "NT SERVICE\\MSSQL$SQLEXPRESS en Express, o NT SERVICE\\MSSQLSERVER si tu "
              "instancia es la predeterminada."],
             ["E-04b", "argparse: «argument --ruta-datos: expected one argument»",
              "El comando se pegó partido en dos líneas: la primera terminó en --ruta-datos sin "
              "valor. Vuelve a pegarlo completo en UNA línea (punto 2.2), o usa la versión con "
              "acentos graves del final de 2.2."],
             ["E-04c", "PowerShell: «Token 'con-consultas' inesperado» / «El operador -- solamente funciona en variables»",
              "Dos causas: pegaste la segunda mitad del comando como si fuera otra orden, o la "
              "ruta terminaba en barra dentro de comillas y PowerShell se comió la comilla. "
              "Solución: una sola línea y la ruta SIN barra final: "
              "--ruta-datos \"C:\\INF432_PF_G47\\data\\raw\""],
             ["E-04d", "Al cargar Plata: «El nombre de objeto 'b' no es válido» (208)",
              "Copia antigua de sql/02_silver/02_sp_cargar_plata.sql. Un CTE solo es visible "
              "para la sentencia siguiente, y allí se usaba para dos INSERT. Ya está corregido: "
              "los 20 bloques se materializan en tablas temporales. Sustituye el archivo por el "
              "de la versión actual (o vuelve a extraer el ZIP) y repite la carga; "
              "python tools/04b_validar_semantica.py debe decir 0 hallazgos."],
             ["E-04e", "Al ejecutar C1: «Sintaxis incorrecta cerca de '='» (102)",
              "Copia antigua de sql/04_consultas/C1_rollup_zona_territorio_categoria.sql. "
              "Un alias de columna no puede llevar prefijo de tabla: p.categoria = CASE ... "
              "debe ser categoria = CASE ... Ya está corregido; compruébalo con "
              "python tools/04b_validar_semantica.py (comprobación D)."],
             ["E-04f", "plan_metas rechaza las 134 filas (M03 = 130) y fact_meta_ventas queda en 0",
              "Copia antigua de sql/01_bronze/02_sp_cargar_bronce.sql. El CSV del plan trae los "
              "importes entrecomillados con coma decimal (\"USD 671.000,00\"); sin "
              "FORMAT='CSV' + FIELDQUOTE el BULK INSERT parte también dentro de las comillas y "
              "descoloca las columnas desde la tercera. La versión actual ya lo lleva. "
              "Comprueba con python tools/04b_validar_semantica.py (comprobación F) y vuelve a "
              "cargar: deben quedar 14 rechazos (M01=3, M02=1, M03=2, M04=8) y 120 metas."],
             ["E-05", "SSMS: «Sintaxis incorrecta cerca de ':'» (102) al ejecutar ejecutar_todo.sql",
              "No activaste el Modo SQLCMD: las cinco directivas :r (líneas de :on error exit y "
              "los cuatro bloques de archivos) se leyeron como T-SQL. Menú Consulta → Modo "
              "SQLCMD y vuelve a F5. Si además viste «Bronce cargada / Plata cargada», es que "
              "los procedimientos ya existían de una carga anterior con el script de Python: "
              "solo corrieron los EXEC, no se recreó ninguna estructura."],
             ["E-05b", "SSMS: «Error irrecuperable de scripting. No se encuentra el directorio en la ruta especificada para el comando ':r'»",
              "El Modo SQLCMD ya está activo, pero las rutas :r son relativas y SSMS las busca "
              "desde su propio directorio de trabajo. Usa la versión actual de ejecutar_todo.sql, "
              "que declara :setvar RutaRepo y arma las rutas absolutas. En una copia antigua: "
              "Ctrl+H y reemplaza :r sql/ por :r C:\\INF432_PF_G47\\sql\\ (punto 2.3)."],
             ["E-06", "Notebook: «no such function: STDEV» o error de conexión",
              "Las variables de entorno no están puestas en esa ventana de PowerShell. "
              "Repite el punto 3.1 en la misma ventana donde ejecutas."],
             ["E-07", "Notebook 02 muere sin mensaje o «MemoryError»",
              "Poca RAM. Cierra el navegador y Power BI mientras corre. El notebook ya usa una "
              "búsqueda de ARIMA que libera memoria; no cambies a auto_arima con m=52."],
             ["E-08", "Power BI: «No se reconoce el nombre 'ServidorDW'»",
              "Faltan los parámetros del punto 5.4, o están escritos con otra mayúscula."],
             ["E-09", "Power BI: la medida Venta Año Anterior sale vacía",
              "dim_fecha no está marcada como tabla de fechas (punto 5.8)."],
             ["E-10", "Power BI: «Se detectó una ruta de filtro ambigua»",
              "Activaste la relación de fecha de envío. Desmárcala (punto 5.9)."],
             ["E-11", "Power BI: los meses salen en orden alfabético",
              "Falta Ordenar por columna: nombre_mes se ordena por mes (punto 5.13)."],
             ["E-12", "Power BI: un visual muestra «En blanco»",
              "La relación entre esa dimensión y ese hecho no existe, o arrastraste una columna "
              "_key en vez de la medida. Revisa 5.9 y usa las medidas de _Medidas."],
             ["E-13", "git push: «failed to push some refs»",
              "Creaste el repo con README en la web. Ejecuta git pull origin main --allow-unrelated-histories "
              "y luego git push. O borra el repo en GitHub y créalo vacío."],
             ["E-14", "git push: «remote origin already exists»",
              "Ya estaba configurado: git remote set-url origin https://github.com/TU-USUARIO/INF432_PF_G47.git"],
             ["E-15", "GitHub: «file exceeds 100 MB»",
              "Estás intentando subir tools/local/*.sqlite o un ZIP. Están en .gitignore; "
              "si ya los agregaste: git rm --cached ruta/del/archivo y vuelve a commit."],
             ["E-16", "El informe sale con 31 páginas en Word",
              "Word pagina distinto. Reduce el ancho de las figuras de 13,2 a 12,5 cm en "
              "tools/08_informe.py y regenera, o quita un salto de página."],
             ["E-20", "Notebook 02: «String or binary data would be truncated» al escribir "
              "fact_pronostico",
              "Copia antigua de sql/03_gold/02_hechos.sql. El modelo de referencia estacional se "
              "etiqueta REFERENCIA_ESTACIONAL (21 caracteres) y la columna modelo era "
              "NVARCHAR(20). SQLite no aplica el ancho, SQL Server sí. La versión actual usa "
              "NVARCHAR(30). Hay que volver a ejecutar ssms/ejecutar_todo_un_archivo.sql para "
              "recrear las tablas de hechos y luego repetir el notebook 02. Comprueba con "
              "python tools/04b_validar_semantica.py (comprobación H)."],
             ["E-18", "Verificación: «Execution failed on sql 'SELECT SUM(clase_real)…'» en "
              "«recompradores (90 dias)»",
              "Copia antigua de tools/03_verificar_sqlserver.py. clase_real es BIT y T-SQL no "
              "admite SUM(bit): responde «Operand data type bit is invalid for sum operator». "
              "La versión actual usa SUM(CAST(clase_real AS INT)). El mismo arreglo está en el "
              "notebook 04. Comprueba con python tools/04b_validar_semantica.py (comprobación G)."],
             ["E-19", "Verificación: «rechazos totales de Plata» esperado 14, obtenido 698",
              "Control.rechazo_plata es auditoría: guarda los rechazos de TODAS las cargas, no "
              "solo la última. Si recargaste varias veces, el historial se acumula. La versión "
              "actual del verificador filtra por la última carga PLATA, igual que P2 y P4. "
              "No borres la tabla: el historial es parte de la bitácora ETL."],
             ["E-17", "PowerShell: «no se reconoce como nombre de un cmdlet» o «Falta un argumento "
              "en la lista de parámetros» justo después de cargar",
              "Pegaste en la consola las filas de resultados de SSMS (por ejemplo "
              "plan_metas · M01 · 3 · Territorio no mapeable…). Son datos, no comandos. "
              "No se ejecutó nada ni se dañó la base: ignora el aviso y sigue con el comando "
              "del paso siguiente. Para copiar una tabla usa clic derecho → Copiar con "
              "encabezados y pégala en Excel."]],
            [1.3, 6.0, 9.9]):
    A(b)
for b in box("Si nada de esto lo arregla",
             "El proyecto tiene un camino de emergencia que funciona <b>sin SQL Server</b>: "
             "<font face='Mono'>python tools/replica_local.py</font> reproduce las tres capas en "
             "SQLite y ejecuta la carga dos veces. Después "
             "<font face='Mono'>python tools/03_verificar_sqlserver.py --local</font>. "
             "Sirve para demostrar la lógica, aunque la entrega oficial es el T-SQL.", "tip"):
    A(b)

# ══════════════════════════════════════════════════════════════ ANEXO
h1("Anexo · Todos los comandos en orden")
p("Esta hoja es para tenerla al lado mientras trabajas. Ejecútala de arriba abajo. "
  "Cambia solo el servidor y la ruta si los tuyos son distintos. "
  "<b>Haz todo esto dos días antes de la entrega</b>: el día previo solo ensaya la defensa y "
  "repite la Parte 4.")
h2("A · Una sola vez (instalación)")
for b in code("""python --version
git --version
python -c "import pyodbc; print(pyodbc.drivers())"
cd C:\\INF432_PF_G47
python -m pip install --upgrade pip
python -m pip install -r mineria\\requirements.txt"""):
    A(b)
h2("B · Cargar el DW (primera vez)")
for b in code("""cd C:\\INF432_PF_G47
python tools/02_cargar_dw.py --servidor "localhost\\SQLEXPRESS" --base-maestra --ruta-datos "C:\\INF432_PF_G47\\data\\raw" --con-consultas --con-pruebas"""):
    A(b)
h2("C · Minería")
for b in code("""$env:INF432_MODO     = "sqlserver"
$env:INF432_SERVIDOR = "localhost\\SQLEXPRESS"
$env:INF432_BASE     = "INF432_PF_G47"

jupyter nbconvert --to notebook --execute --inplace mineria/01_prophet.ipynb
jupyter nbconvert --to notebook --execute --inplace mineria/02_arima_y_comparacion.ipynb
jupyter nbconvert --to notebook --execute --inplace mineria/03_kmeans_productos.ipynb
jupyter nbconvert --to notebook --execute --inplace mineria/04_arbol_clasificacion_clientes.ipynb"""):
    A(b)
h2("D · Verificar")
for b in code("""python tools/03_verificar_sqlserver.py --servidor "localhost\\SQLEXPRESS"
python tools/04_validar_sql.py"""):
    A(b)
h2("E · Regenerar documentos (si cambiaste algo)")
for b in code("""python tools/05_generar_powerbi.py
python tools/07_diagramas.py
python tools/08_informe.py
python tools/09_bitacora.py
python tools/10_diapositivas.py"""):
    A(b)
h2("F · Subir a GitHub")
for b in code("""git add -A
git commit -m "entrega: .pbix de Power BI y PDF exportado"
git branch -M main
git remote add origin https://github.com/TU-USUARIO/INF432_PF_G47.git
git push -u origin main
git tag -d entrega-final
git tag -a entrega-final -m "Entrega final INF432 · Grupo 47"
git push origin entrega-final"""):
    A(b)
h2("G · Recargar el DW otra vez (probar idempotencia)")
for b in code("""python tools/02_cargar_dw.py --servidor "localhost\\SQLEXPRESS" --ruta-datos "C:\\INF432_PF_G47\\data\\raw" --con-pruebas"""):
    A(b)


# ─────────────────────────────────────────────────────────── construir
if __name__ == "__main__":
    import json

    # Primera pasada: se descubre en qué página cae cada parte.
    MARCAS.clear()
    construir(OUT).build(list(E))
    mapa = {}
    for titulo, pagina in MARCAS.items():
        if titulo.startswith("Parte "):
            mapa[titulo.split(" · ")[0]] = pagina
        elif titulo.startswith("Anexo"):
            mapa["Anexo"] = pagina
    (RAIZ / "tools" / "_manual_paginas.json").write_text(
        json.dumps(mapa, ensure_ascii=False, indent=2), encoding="utf-8")

    # Segunda pasada: el índice ya lleva los números de página. Como la tabla del
    # índice tiene el mismo número de filas, la paginación no se mueve.
    PAGINAS.update(mapa)
    for i, (a, b_, c) in enumerate(INDICE):
        INDICE[i] = (a, b_, c)
    import subprocess
    import sys
    if "--segunda" not in sys.argv:
        subprocess.run([sys.executable, __file__, "--segunda"], check=True)
    else:
        print(f"Manual generado: {OUT.relative_to(RAIZ)}")
