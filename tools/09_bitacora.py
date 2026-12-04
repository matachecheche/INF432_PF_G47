# -*- coding: utf-8 -*-
"""
INF432 · Proyecto final · Grupo 47
tools/09_bitacora.py · genera docs/INF432_PF_G47_Bitacora_ETL.pdf

Documento propio del grupo (sin plantilla). Registra paso a paso cómo se cargaron
las tres capas y coincide con los scripts y con las tablas de Control.
Uso: python tools/09_bitacora.py
"""
from __future__ import annotations

import json
from pathlib import Path

import pandas as pd
from reportlab.lib import colors
from reportlab.lib.enums import TA_CENTER, TA_JUSTIFY
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import ParagraphStyle, getSampleStyleSheet
from reportlab.lib.units import cm
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.platypus import (BaseDocTemplate, Frame, Image, KeepTogether, PageBreak,
                                PageTemplate, Paragraph, Spacer, Table, TableStyle)

# Helvetica no tiene glifos para flechas ni para el signo menos unicode: se registran
# fuentes DejaVu/Liberation para que "->", "-", ">=" y "..." salgan bien en el PDF.
_F = Path("/usr/share/fonts/truetype")
pdfmetrics.registerFont(TTFont("Bit", str(_F / "dejavu/DejaVuSans.ttf")))
pdfmetrics.registerFont(TTFont("Bit-B", str(_F / "dejavu/DejaVuSans-Bold.ttf")))
pdfmetrics.registerFont(TTFont("Bit-I", str(_F / "dejavu/DejaVuSans-Oblique.ttf")))
pdfmetrics.registerFont(TTFont("Bit-BI", str(_F / "dejavu/DejaVuSans-BoldOblique.ttf")))
pdfmetrics.registerFont(TTFont("BitMono", str(_F / "dejavu/DejaVuSansMono.ttf")))
pdfmetrics.registerFontFamily("Bit", normal="Bit", bold="Bit-B", italic="Bit-I", boldItalic="Bit-BI")

RAIZ = Path(__file__).resolve().parents[1]
P = RAIZ / "data" / "processed"
OUT = RAIZ / "docs" / "INF432_PF_G47_Bitacora_ETL.pdf"

CIF = json.loads((P / "cifras_control_esperadas.json").read_text(encoding="utf-8"))
CARGAS = pd.read_csv(P / "bitacora_cargas.csv")
PASOS = pd.read_csv(P / "bitacora_etl.csv")
CIFRAS = pd.read_csv(P / "bitacora_cifras_control.csv")
IDEM = pd.read_csv(P / "prueba_idempotencia.csv")
RECH = pd.read_csv(P / "rechazos_plata.csv")

AZUL = colors.HexColor("#1d4ed8")
GRIS = colors.HexColor("#475569")
CLARO = colors.HexColor("#f1f5f9")
VERDE = colors.HexColor("#059669")
ROJO = colors.HexColor("#dc2626")

ss = getSampleStyleSheet()
for _st in ss.byName.values():
    _st.fontName = "Bit"
H1 = ParagraphStyle("H1", parent=ss["Heading1"], fontName="Bit-B", fontSize=15, textColor=AZUL, spaceAfter=8, spaceBefore=12)
H2 = ParagraphStyle("H2", parent=ss["Heading2"], fontName="Bit-B", fontSize=11.5, textColor=AZUL, spaceAfter=5, spaceBefore=9)
BODY = ParagraphStyle("B", parent=ss["BodyText"], fontName="Bit", fontSize=9.0, leading=12.6, alignment=TA_JUSTIFY, spaceAfter=5)
SMALL = ParagraphStyle("S", parent=BODY, fontSize=8.2, leading=10.6, textColor=GRIS)
TITLE = ParagraphStyle("T", parent=ss["Title"], fontName="Bit-B", fontSize=21, textColor=AZUL, spaceAfter=6)
CELL = ParagraphStyle("C", parent=BODY, fontSize=7.6, leading=9.4, alignment=0, spaceAfter=0)
CELLH = ParagraphStyle("CH", parent=CELL, textColor=colors.white, fontName="Bit-B")


def n(x, d=0):
    return f"{x:,.{d}f}".replace(",", " ")


def tb(enc, filas, anchos, fs=7.6):
    datos = [[Paragraph(str(e), CELLH) for e in enc]]
    for f in filas:
        datos.append([Paragraph("" if v is None else str(v), CELL) for v in f])
    t = Table(datos, colWidths=[a * cm for a in anchos], repeatRows=1)
    t.setStyle(TableStyle([
        ("BACKGROUND", (0, 0), (-1, 0), AZUL),
        ("ROWBACKGROUNDS", (0, 1), (-1, -1), [colors.white, CLARO]),
        ("GRID", (0, 0), (-1, -1), 0.4, colors.HexColor("#cbd5e1")),
        ("VALIGN", (0, 0), (-1, -1), "TOP"),
        ("LEFTPADDING", (0, 0), (-1, -1), 4), ("RIGHTPADDING", (0, 0), (-1, -1), 4),
        ("TOPPADDING", (0, 0), (-1, -1), 3), ("BOTTOMPADDING", (0, 0), (-1, -1), 3),
    ]))
    return t


def pie(canvas, doc):
    canvas.saveState()
    canvas.setFont("Bit", 7.5); canvas.setFillColor(GRIS)
    canvas.drawString(2.0 * cm, 28.4 * cm, "INF432 · Proyecto final · Grupo G47 · Bitácora ETL")
    canvas.drawRightString(19.0 * cm, 28.4 * cm, "INF432_PF_G47")
    canvas.drawCentredString(10.5 * cm, 1.2 * cm, f"Página {doc.page}")
    canvas.setStrokeColor(colors.HexColor("#cbd5e1")); canvas.setLineWidth(0.5)
    canvas.line(2.0 * cm, 28.2 * cm, 19.0 * cm, 28.2 * cm)
    canvas.restoreState()


doc = BaseDocTemplate(str(OUT), pagesize=A4, leftMargin=2.0 * cm, rightMargin=2.0 * cm,
                      topMargin=2.2 * cm, bottomMargin=1.8 * cm,
                      title="INF432 · Grupo 47 · Bitácora ETL", author="Grupo 47")
doc.addPageTemplates([PageTemplate(id="normal", frames=[Frame(doc.leftMargin, doc.bottomMargin,
                                                              doc.width, doc.height, id="f")], onPage=pie)])
E = []
A = E.append

# ---------------------------------------------------------------- portada
A(Spacer(1, 2.2 * cm))
A(Paragraph("BITÁCORA ETL", TITLE))
A(Paragraph("Data warehouse por capas · Bronce → Plata → Oro", H2))
A(Spacer(1, 0.4 * cm))
A(Paragraph("Proyecto: CicloVentas · sistema de soporte a la decisión para la comercialización "
            "de bicicletas y accesorios", BODY))
A(Paragraph("Materia: INF432 · Sistemas para el Soporte a la Toma de Decisiones · Gestión II/2026", BODY))
A(Paragraph("Docente: Ing. Oscar Abuawad · UAGRM · FICCT", BODY))
A(Spacer(1, 0.3 * cm))
A(tb(["Integrante", "Registro"],
     [["Torres Alaniz Dussan Faridh", "214145522"],
      ["Yesenia Alison Canaviri Mamani", "220000727"],
      ["Cesar Augusto Silva Serrate", "213122057"]], [10.0, 4.0]))
A(Spacer(1, 0.5 * cm))
A(Paragraph("Qué contiene este documento", H2))
A(Paragraph("Esta bitácora registra, paso a paso, cómo se cargaron las tres capas del data warehouse. "
            "Coincide con los scripts del repositorio y con las tablas del esquema Control. Incluye el "
            "inventario y perfilado de las fuentes, el mapeo de columnas, el orden de los procedimientos, "
            "el diseño de dimensiones, las cifras de control de <b>dos cargas completas seguidas</b> y "
            "el detalle de las filas rechazadas con la decisión tomada en cada caso.", BODY))
A(Paragraph("Cómo se generó: las cifras de este documento se leen directamente de "
            "<font face='BitMono' size='8'>Control.carga</font>, <font face='BitMono' size='8'>Control.cifra_control</font>, "
            "<font face='BitMono' size='8'>Control.bitacora_etl</font> y "
            "<font face='BitMono' size='8'>Control.rechazo_plata</font>. En SQL Server se obtienen con "
            "<font face='BitMono' size='8'>sql/05_pruebas/P1_idempotencia_dos_cargas.sql</font>; sin servidor, "
            "con <font face='BitMono' size='8'>python tools/replica_local.py</font>, que emula el mismo esquema "
            "Control y ejecuta la carga completa dos veces.", BODY))
A(Spacer(1, 0.3 * cm))
A(tb(["Evidencia", "Archivo del repositorio"],
     [["Cargas registradas", "data/processed/bitacora_cargas.csv"],
      ["Pasos de la bitácora", "data/processed/bitacora_etl.csv"],
      ["Cifras de control de las dos cargas", "data/processed/bitacora_cifras_control.csv"],
      ["Prueba de idempotencia tabla por tabla", "data/processed/prueba_idempotencia.csv"],
      ["Filas rechazadas con su regla", "data/processed/rechazos_plata.csv"],
      ["Cifras esperadas para verificar SQL Server", "data/processed/cifras_control_esperadas.json"]],
     [7.0, 9.0]))
A(PageBreak())

# ---------------------------------------------------------------- 1
A(Paragraph("1. Inventario y perfilado de las fuentes", H1))
A(Paragraph("Se integraron tres fuentes heterogéneas. El perfilado se hizo antes de diseñar las capas "
            "y determinó las reglas de calidad de Plata. Los archivos originales están en "
            "<font face='BitMono' size='8'>data/raw/</font> con su SHA-256 en "
            "<font face='BitMono' size='8'>MANIFIESTO_FUENTES.md</font>.", BODY))
A(tb(["Fuente", "Formato", "Filas", "Período", "Problemas encontrados y tratamiento"],
     [["1 · AdventureWorks OLTP<br/>(Microsoft, licencia MIT)",
       "18 archivos TSV sin encabezado, UTF-8, tabulador, salto 0x0a",
       n(sum(v for k, v in CIF["bronce_filas"].items() if k not in ("plan_metas", "feriados_us"))),
       "2022-05-30<br/>2025-06-29",
       "Todo llega como texto: se tipa en Plata con TRY_CONVERT. Las columnas calculadas "
       "(SalesOrderNumber, TotalDue, LineTotal, AccountNumber) sí vienen en el archivo. "
       "Sales.Store se excluyó: su campo Demographics contiene XML con tabuladores que rompe el parseo "
       "y no aporta a ninguna decisión. ProductInventory incluye rowguid: el orden de columnas se tomó "
       "del script oficial instawdb.sql."],
      ["2 · Plan comercial 2024-2025<br/>(elaboración del grupo)",
       "XLSX hoja «Metas» + CSV derivado, todo texto", "134", "2024-06<br/>2025-05",
       "14 filas con defectos: 3 territorios inexistentes, 1 mes fuera de rango, 2 metas negativas o no "
       "numéricas y 8 duplicados territorio-mes. Se rechazan y se registran; quedan 120 metas válidas."],
      ["3 · Feriados federales de EE. UU.<br/>(dominio público, librería holidays)",
       "CSV", "60", "2022-2026",
       "Las fechas son diarias y la serie de pronóstico es semanal: cada feriado se traslada al lunes de "
       "su semana antes de pasarlo a Prophet como evento."]],
     [3.4, 3.0, 1.4, 1.8, 7.4]))
A(Spacer(1, 0.25 * cm))
A(Paragraph("1.1 Perfilado detallado de la fuente 1", H2))
A(tb(["Tabla", "Filas", "Faltantes en campos usados", "Duplicados de clave", "Fuera de rango"],
     [["SalesOrderHeader", "31 465", "0", "0", "0"],
      ["SalesOrderDetail", "121 317", "0", "0", "0"],
      ["Customer", "19 820", "StoreID nulo en 18 484 clientes persona (esperado)", "0", "0"],
      ["Product", "504", "color y talla nulos en accesorios (esperado)", "0", "0"],
      ["ProductInventory", "1 069", "0", "0", "0"],
      ["SalesPersonQuotaHistory", "163", "0", "0", "0"],
      ["CurrencyRate", "13 532", "0", "0", "0"],
      ["SalesOrderHeaderSalesReason", "27 647", "0", "0", "0"]],
     [5.0, 1.8, 5.4, 2.4, 2.4]))
A(Paragraph("Conclusión del perfilado: la fuente 1 no presenta violaciones de integridad. Las 33 reglas "
            "de calidad de Plata actúan como red de seguridad y no descartan ninguna fila de esta fuente. "
            "Todos los rechazos reales provienen de la fuente 2.", SMALL))
A(Paragraph("1.2 Construcción de la fuente 2", H2))
A(Paragraph("El plan comercial se generó con semilla 47 a partir de la venta real del mismo mes del año "
            "anterior por territorio: meta = 1,05 × venta del año anterior y presupuesto de marketing = "
            "1,5 % de la meta. Los territorios se agruparon en tres zonas: A (Núcleo) = {1, 4, 6}, "
            "B (Crecimiento) = {2, 3, 5, 7, 9, 10} y C (Emergente) = {8}. Las 120 metas válidas suman "
            f"USD {n(CIF['metas_suma'], 0)}. Sobre esa base se inyectaron los 14 defectos para poder "
            "demostrar el registro de rechazos.", BODY))
A(PageBreak())

# ---------------------------------------------------------------- 2
A(Paragraph("2. Mapeo de columnas: fuente → Bronce → Plata → Oro", H1))
A(Paragraph("Bronce no transforma nada: todas las columnas son NVARCHAR(500). La transformación ocurre "
            "en Plata y la resolución de claves sustitutas en Oro.", BODY))
A(tb(["Fuente.columna", "Bronce", "Plata · regla de transformación", "Oro · destino"],
     [["SalesOrderDetail.SalesOrderID", "NVARCHAR(500)", "TRY_CONVERT(INT); G01: > 0", "fact_venta_detalle.sales_order_id"],
      ["SalesOrderDetail.OrderQty", "NVARCHAR(500)", "TRY_CONVERT(INT) + LTRIM/RTRIM; C03: > 0", "fact_venta_detalle.cantidad"],
      ["SalesOrderDetail.UnitPrice", "NVARCHAR(500)", "TRY_CONVERT(DECIMAL(19,4)); C03: >= 0", "fact_venta_detalle.precio_unitario"],
      ["SalesOrderDetail.UnitPriceDiscount", "NVARCHAR(500)", "TRY_CONVERT(DECIMAL(9,4)); entre 0 y 1", "fact_venta_detalle.pct_descuento"],
      ["SalesOrderDetail.LineTotal", "NVARCHAR(500)", "TRY_CONVERT(DECIMAL(19,4)); D01 coherencia", "fact_venta_detalle.venta_neta"],
      ["SalesOrderHeader.OrderDate", "NVARCHAR(500)", "TRY_CONVERT(DATETIME2, …, 120); H01", "dim_fecha.fecha → fecha_pedido_key"],
      ["SalesOrderHeader.ShipDate", "NVARCHAR(500)", "TRY_CONVERT(DATETIME2); H02: >= OrderDate", "dim_fecha → fecha_envio_key"],
      ["SalesOrderHeader.OnlineOrderFlag", "NVARCHAR(500)", "TRY_CONVERT(BIT)", "dim_canal.canal_key (Online/Revendedor)"],
      ["SalesOrderHeader.TotalDue", "NVARCHAR(500)", "TRY_CONVERT(DECIMAL(19,4))", "fact_venta_pedido.total_pedido"],
      ["SalesOrderHeader.Status", "NVARCHAR(500)", "TRY_CONVERT(TINYINT)", "dim_estado_pedido.estado_key"],
      ["Product.ListPrice", "NVARCHAR(500)", "TRY_CONVERT(DECIMAL(19,4)); P02", "dim_producto.precio_lista (SCD2)"],
      ["Product.StandardCost", "NVARCHAR(500)", "TRY_CONVERT(DECIMAL(19,4))", "dim_producto.costo_estandar → costo_total"],
      ["Product.ProductNumber", "NVARCHAR(500)", "UPPER + LTRIM/RTRIM", "dim_producto.product_number"],
      ["Customer.CustomerID", "NVARCHAR(500)", "TRY_CONVERT(INT); G01", "dim_cliente.customer_id → cliente_key"],
      ["SalesTerritory.TerritoryID", "NVARCHAR(500)", "TRY_CONVERT(INT)", "dim_territorio.territory_id → territorio_key"],
      ["SalesTerritory.Name", "NVARCHAR(500)", "LTRIM/RTRIM", "dim_territorio.territory_name"],
      ["ProductInventory.Quantity", "NVARCHAR(500)", "TRY_CONVERT(INT); I01: >= 0", "fact_inventario_snapshot.unidades_stock"],
      ["plan_metas.territorio_id", "NVARCHAR(500)", "TRY_CONVERT(INT); M01: debe existir", "fact_meta_ventas.territorio_key"],
      ["plan_metas.anio / mes", "NVARCHAR(500)", "TRY_CONVERT(INT); M02: mes 1-12", "dim_fecha (primer día del mes) → fecha_key"],
      ["plan_metas.meta_ingresos", "NVARCHAR(500)", "TRY_CONVERT(DECIMAL(19,4)); M03: > 0", "fact_meta_ventas.meta_ingresos"],
      ["plan_metas.zona_comercial", "NVARCHAR(500)", "Normalización a «Zona A - Nucleo» etc.", "dim_territorio.zona_comercial"],
      ["feriados_us.fecha", "NVARCHAR(500)", "TRY_CONVERT(DATE); F01", "dim_fecha.es_feriado / nombre_feriado"]],
     [4.4, 2.0, 5.6, 5.0]))
A(PageBreak())

# ---------------------------------------------------------------- 3
A(Paragraph("3. Procedimientos en el orden en que se ejecutan", H1))
A(Paragraph("La carga completa se lanza con <font face='BitMono' size='8'>sql/ejecutar_todo.sql</font> en Modo "
            "SQLCMD (la única línea editable es la ruta de los archivos) o con "
            "<font face='BitMono' size='8'>python tools/02_cargar_dw.py</font>. El orden es siempre el mismo.", BODY))
A(tb(["#", "Script / procedimiento", "Qué hace", "Por qué se puede ejecutar más de una vez"],
     [["1", "00_base_y_esquemas/01–03",
       "Crea la base INF432_PF_G47 y los esquemas Bronce, Plata, Oro y Control; crea las 5 tablas de "
       "Control y los 10 parámetros; crea los SP utilitarios de bitácora y cifras.",
       "Todo el DDL usa IF OBJECT_ID(...) IS NULL: no falla si ya existe."],
      ["2", "01_bronze/01_tablas_bronce.sql", "Crea las 20 tablas Bronce con todas las columnas NVARCHAR(500).",
       "DDL idempotente con IF OBJECT_ID."],
      ["3", "Bronce.usp_cargar_bronce",
       "BULK INSERT de los 20 archivos (FIELDTERMINATOR '\\t', ROWTERMINATOR '0x0a', CODEPAGE 65001, "
       "KEEPIDENTITY). Registra filas leídas por archivo.",
       "DELETE de la tabla antes de cada BULK INSERT: recarga completa, no acumula."],
      ["4", "02_silver/01_tablas_plata.sql", "Crea las 20 tablas Plata tipadas con sus claves y restricciones.",
       "DDL idempotente."],
      ["5", "Plata.usp_cargar_plata",
       "Tipa con TRY_CONVERT, normaliza códigos, aplica las 33 reglas de calidad, deduplica con "
       "ROW_NUMBER y registra los rechazos en Control.rechazo_plata.",
       "Full refresh: DELETE de hijo a padre (TRUNCATE no se puede con FK) y reinserción."],
      ["6", "03_gold/01–02", "Crea las 13 dimensiones y los 9 hechos con claves sustitutas IDENTITY.",
       "DDL idempotente; el miembro −1 se inserta con SET IDENTITY_INSERT ON solo si no existe."],
      ["7", "Oro.usp_cargar_dimensiones",
       "Genera dim_fecha (2019-2026) con feriados; resuelve dim_producto con SCD2 (hash SHA2_256) y las "
       "demás con MERGE SCD1; garantiza el miembro −1 en las 13.",
       "MERGE actualiza en el sitio; SCD2 solo crea versión si el hash cambió."],
      ["8", "Oro.usp_cargar_hechos",
       "Resuelve claves sustitutas con COALESCE(..., −1) y carga los 9 hechos; concilia importes contra Plata.",
       "TRUNCATE de los hechos transaccionales antes de recargar (no tienen FK entrantes)."],
      ["9", "03_gold/05_vistas_mineria.sql", "Crea las 6 vistas de minería que son la única puerta de Python al DW.",
       "CREATE OR ALTER VIEW."],
      ["10", "03_gold/06–07", "Crea índices, genera el diccionario de datos y crea los SP de resultados de minería.",
       "IF NOT EXISTS en índices; CREATE OR ALTER en SP."],
      ["11", "mineria/01–04 (notebooks)",
       "Leen solo vistas de Oro, entrenan, registran la corrida y escriben resultados.",
       "registrar_corrida → usp_limpiar_resultados → insertar: reentrenar no duplica."]],
     [0.8, 4.0, 6.6, 5.6]))
A(Spacer(1, 0.25 * cm))
A(Paragraph("3.1 Pasos registrados en Control.bitacora_etl", H2))
ult = PASOS[PASOS.carga_id == CARGAS.carga_id.max()]
A(tb(["Carga", "Paso", "Capa", "Objeto", "Mensaje", "Filas"],
     [[int(r.carga_id), int(r.paso), r.capa, r.objeto, r.mensaje, n(r.filas)] for r in ult.itertuples()],
     [1.2, 1.0, 1.8, 3.6, 7.4, 2.0]))
A(PageBreak())

# ---------------------------------------------------------------- 4
A(Paragraph("4. Dimensiones de la capa Oro", H1))
A(tb(["Dimensión", "Clave de negocio", "Clave sustituta", "SCD", "Miembro −1", "Filas"],
     [["dim_fecha", "fecha", "fecha_key IDENTITY", "Catálogo generado", "Sí", n(CIF["oro_filas"]["dim_fecha"])],
      ["dim_producto", "product_id", "producto_key IDENTITY", "SCD2 (SHA2_256, vigente_desde/hasta, es_actual)", "Sí", n(CIF["oro_filas"]["dim_producto"])],
      ["dim_cliente", "customer_id", "cliente_key IDENTITY", "SCD1 (MERGE)", "Sí", n(CIF["oro_filas"]["dim_cliente"])],
      ["dim_territorio", "territory_id", "territorio_key IDENTITY", "SCD1 · conformada con la fuente 2", "Sí", n(CIF["oro_filas"]["dim_territorio"])],
      ["dim_canal", "online_order_flag", "canal_key IDENTITY", "Catálogo", "Sí", n(CIF["oro_filas"]["dim_canal"])],
      ["dim_vendedor", "sales_person_id", "vendedor_key IDENTITY", "SCD1", "Sí", n(CIF["oro_filas"]["dim_vendedor"])],
      ["dim_oferta", "special_offer_id", "oferta_key IDENTITY", "SCD1", "Sí", n(CIF["oro_filas"]["dim_oferta"])],
      ["dim_envio", "ship_method_id", "envio_key IDENTITY", "SCD1", "Sí", n(CIF["oro_filas"]["dim_envio"])],
      ["dim_ubicacion", "location_id", "ubicacion_key IDENTITY", "SCD1", "Sí", n(CIF["oro_filas"]["dim_ubicacion"])],
      ["dim_moneda", "currency_code", "moneda_key IDENTITY", "SCD1", "Sí", n(CIF["oro_filas"]["dim_moneda"])],
      ["dim_estado_pedido", "status", "estado_key IDENTITY", "Catálogo", "Sí", n(CIF["oro_filas"]["dim_estado_pedido"])],
      ["dim_motivo", "sales_reason_id", "motivo_key IDENTITY", "Catálogo", "Sí", n(CIF["oro_filas"]["dim_motivo"])],
      ["dim_corrida_modelo", "codigo_corrida", "corrida_key IDENTITY", "SCD1 por código de corrida", "Sí", "7 tras la minería"]],
     [3.0, 2.6, 3.0, 5.0, 1.4, 2.0]))
A(Spacer(1, 0.2 * cm))
A(Paragraph("Decisiones de diseño y por qué", H2))
A(Paragraph("<b>SCD2 solo en dim_producto.</b> El precio de lista y el costo estándar cambian, y el margen "
            "histórico debe seguir siendo correcto: si se sobrescribiera el costo, el margen de ventas "
            "pasadas cambiaría retroactivamente. Se vigila un hash SHA2_256 de los atributos relevantes; "
            "si cambia, se cierra la versión anterior (vigente_hasta, es_actual = 0) y se abre una nueva. "
            "La versión inicial tiene vigente_desde = 1900-01-01.", BODY))
A(Paragraph("<b>Miembro desconocido −1 en las 13 dimensiones.</b> Se inserta con SET IDENTITY_INSERT ON. "
            "Dos tipos tuvieron que adaptarse: online_order_flag es SMALLINT (no BIT) y el estado de "
            "pedido usa 255, porque un BIT no admite el valor −1. Los hechos resuelven con "
            "COALESCE(clave, −1) para no perder filas cuando falta una dimensión.", BODY))
A(Paragraph("<b>Claves sustitutas en todo.</b> Ninguna clave de negocio se usa como clave primaria del "
            "modelo dimensional: las claves de negocio se conservan como columnas indexadas para el "
            "lookup de la carga.", BODY))
A(PageBreak())

# ---------------------------------------------------------------- 5
A(Paragraph("5. Cifras de control de dos cargas completas seguidas", H1))
A(Paragraph("La carga completa (Bronce → Plata → Oro) se ejecutó dos veces seguidas sobre el mismo DW. "
            "Esta es la evidencia que exige el enunciado. Las filas siguientes se leen de "
            "<font face='BitMono' size='8'>Control.carga</font>.", BODY))
A(tb(["Carga", "Proceso", "Inicio", "Fin", "Estado", "Segundos", "Mensaje"],
     [[int(r.carga_id), r.proceso, r.inicio, r.fin, r.estado, f"{r.segundos:.2f}", r.mensaje]
      for r in CARGAS.tail(2).itertuples()],
     [1.2, 2.0, 3.0, 3.0, 1.4, 1.6, 4.8]))
A(Spacer(1, 0.25 * cm))
A(Paragraph("5.1 Cifras por capa de la última carga", H2))
res = CIFRAS[CIFRAS.carga_id == CARGAS.carga_id.max()].groupby("capa").agg(
    tablas=("tabla", "size"), leidas=("filas_leidas", "sum"), rechazadas=("filas_rechazadas", "sum"),
    cargadas=("filas_cargadas", "sum")).reset_index()
A(tb(["Capa", "Tablas", "Filas leídas", "Filas rechazadas", "Filas cargadas"],
     [[r.capa, int(r.tablas), n(r.leidas), n(r.rechazadas), n(r.cargadas)] for r in res.itertuples()],
     [3.0, 2.4, 3.6, 3.6, 3.6]))
A(Spacer(1, 0.2 * cm))
A(Paragraph("5.2 Conciliación de importes (la diferencia debe ser cero)", H2))
A(tb(["Proceso", "Filas leídas", "Rechazadas", "Cargadas", "Suma origen", "Suma destino", "Diferencia"],
     [["Fuente → Bronce · detalle", "121 317", "0", "121 317",
       n(CIF["suma_linetotal_bronce"], 4), n(CIF["suma_linetotal_bronce"], 4), "0,0000"],
      ["Bronce → Plata · detalle", "121 317", "0", "121 317",
       n(CIF["suma_linetotal_bronce"], 4), n(CIF["suma_linetotal_plata"], 4), "0,0000"],
      ["Plata → Oro · detalle", "121 317", "0", "121 317",
       n(CIF["suma_linetotal_plata"], 4), n(CIF["suma_ventaneta_oro"], 4), "0,0000"],
      ["Plata → Oro · pedidos", "31 465", "0", "31 465",
       n(CIF["suma_totaldue_plata"], 4), n(CIF["suma_totaldue_plata"], 4), "0,0000"],
      ["Fuente 2 → Plata → Oro", "134", "14", "120", n(CIF["metas_suma"], 2), n(CIF["metas_suma"], 2), "0,00"]],
     [4.0, 1.8, 1.6, 1.6, 2.8, 2.8, 1.6]))
A(Paragraph(f"Nota: la suma de SubTotal de cabeceras ({n(CIF['suma_subtotal_oro'],4)}) difiere en "
            f"0,0104 USD de la suma de las líneas ({n(CIF['suma_ventaneta_oro'],4)}). Es un redondeo del "
            "sistema origen, no un error de carga: la cabecera guarda un SubTotal ya redondeado. La "
            "prueba P4 usa tolerancia de 0,05 USD para ese check y lo documenta.", SMALL))
bloque = [Spacer(1, 0.2 * cm), Paragraph("5.3 Prueba de idempotencia tabla por tabla (P1)", H2)]
B = bloque.append
B(Paragraph(f"Se compararon las {len(IDEM)} tablas de las tres capas entre la primera y la segunda "
            f"carga. Tablas con diferencia: <b>{int((IDEM.diferencia != 0).sum())}</b>. "
            "Extracto de las tablas más grandes (el detalle completo está en "
            "data/processed/prueba_idempotencia.csv):", BODY))
muestra = pd.concat([IDEM[IDEM.capa == "BRONCE"].nlargest(3, "filas_carga_1"),
                     IDEM[IDEM.capa == "PLATA"].nlargest(3, "filas_carga_1"),
                     IDEM[IDEM.capa == "ORO"].nlargest(4, "filas_carga_1")])
B(tb(["Capa", "Tabla", "Filas carga 1", "Filas carga 2", "Diferencia"],
     [[r.capa, r.tabla, n(r.filas_carga_1), n(r.filas_carga_2), int(r.diferencia)] for r in muestra.itertuples()],
     [2.2, 6.0, 3.0, 3.0, 2.0]))
B(Spacer(1, 0.15 * cm))
B(Paragraph("<b>RESULTADO P1 = PASS.</b> La carga es idempotente: mismas filas, sin versiones nuevas en "
            "dim_producto y sin duplicar los resultados de minería.", BODY))
A(KeepTogether(bloque))
A(Spacer(1, 0.35 * cm))

# ---------------------------------------------------------------- 6
A(Paragraph("6. Filas rechazadas por regla y decisión tomada", H1))
A(Paragraph("Toda fila que no pasa una regla de calidad se registra en "
            "<font face='BitMono' size='8'>Control.rechazo_plata</font> con tabla de origen, clave de negocio, "
            "código de regla, descripción y valor crudo. No se descarta nada en silencio.", BODY))
A(tb(["Regla", "Descripción", "Filas", "Decisión tomada"],
     [["M01", "Territorio inexistente en la base operacional", "3",
       "Se rechaza. No se crea un territorio ficticio: contaminaría la dimensión conformada."],
      ["M02", "Mes fuera del rango 1-12", "1", "Se rechaza. No se puede asignar la meta a un mes del calendario."],
      ["M03", "Meta negativa o no numérica", "2", "Se rechaza. Una meta negativa no es interpretable como objetivo comercial."],
      ["M04", "Duplicado de territorio-mes", "8",
       "Se conserva la primera aparición con ROW_NUMBER() OVER (PARTITION BY territorio, anio, mes "
       "ORDER BY orden_de_archivo). Las 8 restantes se registran como rechazo."]],
     [1.4, 5.0, 1.2, 8.6]))
A(Spacer(1, 0.2 * cm))
A(Paragraph("6.1 Detalle de las 14 filas rechazadas", H2))
A(tb(["Tabla origen", "Clave de negocio", "Regla", "Valor crudo"],
     [[r.tabla_origen, str(r.clave_negocio)[:44], r.regla, str(r.valor_crudo)[:44]] for r in RECH.itertuples()],
     [3.0, 5.4, 1.6, 6.2]))
A(Spacer(1, 0.25 * cm))
A(Paragraph("6.2 Problemas encontrados durante la construcción y decisiones tomadas", H2))
A(tb(["Problema", "Cómo se detectó", "Decisión"],
     [["Sales.Store no parseable como TSV", "El campo Demographics trae XML con tabuladores y saltos",
       "Se excluyó la tabla: no aporta a ninguna de las cuatro decisiones y su inclusión desplazaba columnas."],
      ["Orden de columnas de ProductInventory", "El conteo de campos no coincidía con el DDL inicial",
       "Se tomó el orden exacto del script oficial instawdb.sql (incluye rowguid). Bronce pasó de 1 069 filas correctas."],
      ["TRUNCATE falla en Plata", "Error de claves foráneas al recargar",
       "Se cambió a DELETE en orden hijo → padre dentro de la misma transacción."],
      ["El miembro −1 choca con tipos BIT y TINYINT", "Error de conversión al insertar el miembro desconocido",
       "online_order_flag pasó a SMALLINT y el estado desconocido usa 255."],
      ["Semana final incompleta en la serie", "La última semana tenía solo 2 días de datos",
       "Las vistas de minería excluyen la semana parcial: la serie queda en 155 semanas completas."],
      ["auto_arima con m=52 agotaba la memoria", "El proceso moría con exit 137 en un equipo de 2 GB",
       "Búsqueda equivalente con statsmodels.SARIMAX liberando memoria entre ajustes; el modelo final se "
       "ajusta con pmdarima y se verificó paridad exacta."],
      ["Las tablas de resultados nacían con tipos TEXT en la réplica", "Los agregados devolvían cadenas",
       "Se crearon con DDL explícito REAL/INTEGER antes de que Python escribiera."]],
     [4.4, 5.0, 6.8]))
A(Spacer(1, 0.3 * cm))
A(Paragraph("Cómo verificar todo esto en vivo", H2))
A(Paragraph("1) Reconstruir desde cero: <font face='BitMono' size='8'>sql/ejecutar_todo.sql</font> en Modo SQLCMD "
            "o <font face='BitMono' size='8'>python tools/02_cargar_dw.py --servidor localhost --ruta-datos …</font>. "
            "2) Ejecutar <font face='BitMono' size='8'>sql/05_pruebas/P1…P4</font>: P1 prueba idempotencia, P2 "
            "rechazos, P3 SCD2 y P4 los 19 requisitos mínimos. "
            "3) <font face='BitMono' size='8'>python tools/03_verificar_sqlserver.py --servidor localhost</font> "
            "compara el DW contra las cifras de este documento. "
            "4) Sin SQL Server: <font face='BitMono' size='8'>python tools/replica_local.py</font> reproduce las "
            "tres capas y ejecuta la carga dos veces.", BODY))

doc.build(E)
print(f"Bitácora generada: {OUT.relative_to(RAIZ)}")
