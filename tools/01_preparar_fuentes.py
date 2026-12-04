# -*- coding: utf-8 -*-
"""
INF432 · Proyecto final · Grupo 47
Paso 0 (opcional) — Preparación y verificación de las fuentes crudas.

Qué hace
--------
1. Verifica que estén los 18 archivos TSV de AdventureWorks OLTP en
   data/raw/adventureworks_oltp/. Si faltan, descarga el paquete oficial de
   Microsoft y los extrae (no modifica ni una coma de los archivos).
2. Genera data/raw/feriados_us/feriados_us.csv con los feriados federales de
   EE. UU. 2022-2026 (librería `holidays`, licencia MIT).
3. Genera data/raw/plan_comercial/Plan_Comercial_2024_2025.xlsx (fuente 2,
   escenario construido y documentado por el grupo) y su exportación literal
   a CSV, que es lo que ingiere la capa Bronce.
4. Escribe data/raw/MANIFIESTO_FUENTES.md con filas, columnas y hash SHA-256.

Uso
---
    python tools/01_preparar_fuentes.py            # desde la raíz del repo
    python tools/01_preparar_fuentes.py --forzar   # regenera la fuente 2

Determinismo: semilla 47. La fuente 2 se regenera byte a byte igual.
"""
from __future__ import annotations

import argparse
import hashlib
import io
import json
import os
import sys
import urllib.request
import zipfile
from pathlib import Path

import numpy as np
import pandas as pd

RAIZ = Path(__file__).resolve().parents[1]
RAW = RAIZ / "data" / "raw"
AW = RAW / "adventureworks_oltp"
SEMILLA = 47
URL_AW = ("https://github.com/Microsoft/sql-server-samples/releases/download/"
          "adventureworks/AdventureWorks-oltp-install-script.zip")

TABLAS_AW = {
    "SalesOrderHeader": "Sales.SalesOrderHeader",
    "SalesOrderDetail": "Sales.SalesOrderDetail",
    "Customer": "Sales.Customer",
    "SalesTerritory": "Sales.SalesTerritory",
    "SalesPerson": "Sales.SalesPerson",
    "SalesPersonQuotaHistory": "Sales.SalesPersonQuotaHistory",
    "SpecialOffer": "Sales.SpecialOffer",
    "SalesReason": "Sales.SalesReason",
    "SalesOrderHeaderSalesReason": "Sales.SalesOrderHeaderSalesReason",
    "Currency": "Sales.Currency",
    "CurrencyRate": "Sales.CurrencyRate",
    "Product": "Production.Product",
    "ProductSubcategory": "Production.ProductSubcategory",
    "ProductCategory": "Production.ProductCategory",
    "ProductInventory": "Production.ProductInventory",
    "Location": "Production.Location",
    "ShipMethod": "Purchasing.ShipMethod",
    "CountryRegion": "Person.CountryRegion",
}

# Orden de columnas tal como aparece en el CREATE TABLE de instawdb.sql
# (incluye las columnas calculadas, que el exportador de Microsoft sí escribe).
COLUMNAS = {
    "SalesOrderHeader": ["SalesOrderID", "RevisionNumber", "OrderDate", "DueDate", "ShipDate", "Status",
                         "OnlineOrderFlag", "SalesOrderNumber", "PurchaseOrderNumber", "AccountNumber",
                         "CustomerID", "SalesPersonID", "TerritoryID", "BillToAddressID", "ShipToAddressID",
                         "ShipMethodID", "CreditCardID", "CreditCardApprovalCode", "CurrencyRateID",
                         "SubTotal", "TaxAmt", "Freight", "TotalDue", "Comment", "rowguid", "ModifiedDate"],
    "SalesOrderDetail": ["SalesOrderID", "SalesOrderDetailID", "CarrierTrackingNumber", "OrderQty", "ProductID",
                         "SpecialOfferID", "UnitPrice", "UnitPriceDiscount", "LineTotal", "rowguid", "ModifiedDate"],
    "Customer": ["CustomerID", "PersonID", "StoreID", "TerritoryID", "AccountNumber", "rowguid", "ModifiedDate"],
    "SalesTerritory": ["TerritoryID", "Name", "CountryRegionCode", "Group", "SalesYTD", "SalesLastYear",
                       "CostYTD", "CostLastYear", "rowguid", "ModifiedDate"],
    "SalesPerson": ["BusinessEntityID", "TerritoryID", "SalesQuota", "Bonus", "CommissionPct", "SalesYTD",
                    "SalesLastYear", "rowguid", "ModifiedDate"],
    "SalesPersonQuotaHistory": ["BusinessEntityID", "QuotaDate", "SalesQuota", "rowguid", "ModifiedDate"],
    "SpecialOffer": ["SpecialOfferID", "Description", "DiscountPct", "Type", "Category", "StartDate", "EndDate",
                     "MinQty", "MaxQty", "rowguid", "ModifiedDate"],
    "SalesReason": ["SalesReasonID", "Name", "ReasonType", "ModifiedDate"],
    "SalesOrderHeaderSalesReason": ["SalesOrderID", "SalesReasonID", "ModifiedDate"],
    "Currency": ["CurrencyCode", "Name", "ModifiedDate"],
    "CurrencyRate": ["CurrencyRateID", "CurrencyRateDate", "FromCurrencyCode", "ToCurrencyCode", "AverageRate",
                     "EndOfDayRate", "ModifiedDate"],
    "Product": ["ProductID", "Name", "ProductNumber", "MakeFlag", "FinishedGoodsFlag", "Color", "SafetyStockLevel",
                "ReorderPoint", "StandardCost", "ListPrice", "Size", "SizeUnitMeasureCode", "WeightUnitMeasureCode",
                "Weight", "DaysToManufacture", "ProductLine", "Class", "Style", "ProductSubcategoryID",
                "ProductModelID", "SellStartDate", "SellEndDate", "DiscontinuedDate", "rowguid", "ModifiedDate"],
    "ProductSubcategory": ["ProductSubcategoryID", "ProductCategoryID", "Name", "rowguid", "ModifiedDate"],
    "ProductCategory": ["ProductCategoryID", "Name", "rowguid", "ModifiedDate"],
    "ProductInventory": ["ProductID", "LocationID", "Shelf", "Bin", "Quantity", "rowguid", "ModifiedDate"],
    "Location": ["LocationID", "Name", "CostRate", "Availability", "ModifiedDate"],
    "ShipMethod": ["ShipMethodID", "Name", "ShipBase", "ShipRate", "rowguid", "ModifiedDate"],
    "CountryRegion": ["CountryRegionCode", "Name", "ModifiedDate"],
}


def leer_aw(nombre: str) -> pd.DataFrame:
    return pd.read_csv(AW / f"{nombre}.csv", sep="\t", header=None, names=COLUMNAS[nombre],
                       dtype=str, keep_default_na=False, encoding="utf-8")


def asegurar_aw() -> None:
    AW.mkdir(parents=True, exist_ok=True)
    faltan = [t for t in TABLAS_AW if not (AW / f"{t}.csv").exists()]
    if not faltan:
        print(f"[1/4] AdventureWorks OLTP: {len(TABLAS_AW)} archivos presentes.")
        return
    print(f"[1/4] Faltan {len(faltan)} archivos. Descargando paquete oficial de Microsoft…")
    destino = RAIZ / "data" / "_descarga_aw.zip"
    with urllib.request.urlopen(URL_AW, timeout=300) as r, open(destino, "wb") as f:
        f.write(r.read())
    with zipfile.ZipFile(destino) as z:
        for t in faltan:
            with z.open(f"{t}.csv") as src, open(AW / f"{t}.csv", "wb") as out:
                out.write(src.read())
    destino.unlink(missing_ok=True)
    print("      Descarga completa.")


def generar_feriados() -> Path:
    import holidays
    destino = RAW / "feriados_us" / "feriados_us.csv"
    destino.parent.mkdir(parents=True, exist_ok=True)
    fer = holidays.US(years=range(2022, 2027))
    filas = [(d.isoformat(), n, "Federal") for d, n in sorted(fer.items())]
    pd.DataFrame(filas, columns=["fecha", "nombre_feriado", "tipo"]).to_csv(destino, index=False, encoding="utf-8")
    print(f"[2/4] Feriados federales EE. UU.: {len(filas)} filas -> {destino.relative_to(RAIZ)}")
    return destino


MESES_ES = {1: "ene", 2: "feb", 3: "mar", 4: "abr", 5: "may", 6: "jun",
            7: "jul", 8: "ago", 9: "sep", 10: "oct", 11: "nov", 12: "dic"}


def fmt_moneda(x: float) -> str:
    """Formato latino: 1.234.567,00 (texto, como lo escribe el área comercial)."""
    s = f"{x:,.2f}"                      # 1,234,567.00
    return s.replace(",", "@").replace(".", ",").replace("@", ".")


def generar_plan_comercial(forzar: bool = False) -> tuple[Path, Path, dict]:
    carpeta = RAW / "plan_comercial"
    carpeta.mkdir(parents=True, exist_ok=True)
    xlsx = carpeta / "Plan_Comercial_2024_2025.xlsx"
    csv = carpeta / "plan_comercial_metas.csv"
    if xlsx.exists() and csv.exists() and not forzar:
        print("[3/4] Plan comercial: ya existe (use --forzar para regenerar).")
        meta = json.loads((carpeta / "construccion_plan.json").read_text(encoding="utf-8"))
        return xlsx, csv, meta

    rng = np.random.default_rng(SEMILLA)

    # --- Base real: venta neta por territorio y mes (AdventureWorks OLTP) ---
    h = leer_aw("SalesOrderHeader")
    d = leer_aw("SalesOrderDetail")
    h["fecha"] = pd.to_datetime(h.OrderDate)
    d["importe"] = d.LineTotal.astype(float)
    v = d.merge(h[["SalesOrderID", "fecha", "TerritoryID"]], on="SalesOrderID", validate="many_to_one")
    v["mes"] = v.fecha.dt.to_period("M")
    terr = leer_aw("SalesTerritory")[["TerritoryID", "Name", "CountryRegionCode", "Group"]]
    real = (v.groupby(["TerritoryID", "mes"], as_index=False).importe.sum()
              .merge(terr, on="TerritoryID"))
    real["anio"] = real.mes.dt.year
    real["n_mes"] = real.mes.dt.month

    # Periodo del plan: 2024-06 .. 2025-05 (12 meses). Meta = 105 % del mismo mes del año anterior.
    periodos = pd.period_range("2024-06", "2025-05", freq="M")
    base = real.pivot_table(index="TerritoryID", columns="mes", values="importe", aggfunc="sum").fillna(0.0)
    anual = real.groupby("TerritoryID").importe.sum().sort_values(ascending=False)

    # Zonas comerciales del plan (agrupación propia del área comercial, distinta de [Group]).
    zona = {}
    for tid, total in anual.items():
        zona[tid] = "Zona A - Nucleo" if total >= 15_000_000 else ("Zona B - Crecimiento" if total >= 5_000_000
                                                                 else "Zona C - Emergente")
    canal = {"Zona A - Nucleo": "Mixto", "Zona B - Crecimiento": "Revendedor", "Zona C - Emergente": "Online"}
    gerencia = {"Zona A - Nucleo": "Gerencia Zona A", "Zona B - Crecimiento": "Gerencia Zona B",
                "Zona C - Emergente": "Gerencia Zona C"}

    filas = []
    for tid in sorted(terr.TerritoryID.astype(int)):
        nombre = terr.loc[terr.TerritoryID.astype(int) == tid, "Name"].iloc[0]
        for per in periodos:
            anterior = per - 12
            ref = float(base.loc[str(tid), anterior]) if anterior in base.columns else 0.0
            meta = round(ref * 1.05, -3)
            if meta <= 0:                       # territorios sin historia en ese mes
                meta = round(float(base.loc[str(tid)].mean()) * 1.05, -3)
            ppto = round(meta * 0.015, -2)
            filas.append(dict(Territorio=nombre, Mes=f"{MESES_ES[per.month]}-{per.year}",
                              Meta_Ingresos_USD=fmt_moneda(meta), Presupuesto_Marketing_USD=fmt_moneda(ppto),
                              Zona_Comercial=zona[str(tid)], Gerencia_Zona=gerencia[zona[str(tid)]],
                              Canal_Prioritario=canal[zona[str(tid)]],
                              Fecha_Revision="15/05/2024", Observacion="Plan aprobado por gerencia comercial"))
    plan = pd.DataFrame(filas)
    n_validas = len(plan)

    # --- Ensuciamiento deliberado y documentado (la fuente 2 es un Excel "de oficina") ---
    sucias = []
    variantes = {
        "Northwest": [" northwest ", "NORTHWEST", "Northwest"],
        "Northeast": ["Northeast", "northeast", " Northeast"],
        "Central": ["CENTRAL", "Central ", "central"],
        "Southwest": ["Southwest", "southwest ", "SOUTHWEST"],
        "Southeast": ["Southeast ", "southeast", "Southeast"],
        "Canada": ["Canada", "CANADA", " canada"],
        "France": ["France", "france ", "FRANCE"],
        "Germany": ["Germany", "germany", "Germany "],
        "United Kingdom": ["United  Kingdom", "UNITED KINGDOM", "United Kingdom"],
        "Australia": ["Australia ", "australia", "Australia"],
    }
    for i, row in plan.iterrows():
        r = row.to_dict()
        r["Territorio"] = variantes[r["Territorio"]][int(rng.integers(0, 3))]
        formato = int(rng.integers(0, 4))
        mes_txt, anio = r["Mes"].split("-")
        n_mes = [k for k, v in MESES_ES.items() if v == mes_txt][0]
        r["Mes"] = [f"{mes_txt}-{anio}", f"{anio}/{n_mes:02d}", f"{n_mes:02d}-{anio}",
                    f"{mes_txt.upper()} {anio}"][formato]
        if i % 17 == 0:
            r["Meta_Ingresos_USD"] = "USD " + r["Meta_Ingresos_USD"]
        if i % 23 == 0:
            r["Fecha_Revision"] = "2024-05-15"
        sucias.append(r)
    plan_sucio = pd.DataFrame(sucias)

    # 8 duplicados: 5 copias exactas + 3 revisiones posteriores de la misma clave.
    duplicados = plan_sucio.iloc[[3, 27, 58, 79, 101]].copy()
    revisiones = plan_sucio.iloc[[10, 44, 90]].copy()
    for j, (idx, r) in enumerate(revisiones.iterrows()):
        valor = float(r.Meta_Ingresos_USD.replace(".", "").replace(",", ".")) * 1.03
        r.Meta_Ingresos_USD = fmt_moneda(round(valor, -3))
        r.Presupuesto_Marketing_USD = fmt_moneda(round(valor * 0.015, -2))
        r.Fecha_Revision = "2024-05-28"
        r.Observacion = "Revision de meta aprobada el 28/05/2024"
    # 6 filas inválidas (claves o importes que la capa Plata debe rechazar).
    invalidas = pd.DataFrame([
        dict(Territorio="North East", Mes="jul-2024", Meta_Ingresos_USD="1.000.000,00",
             Presupuesto_Marketing_USD="15.000,00", Zona_Comercial="Zona B - Crecimiento",
             Gerencia_Zona="Gerencia Zona B", Canal_Prioritario="Revendedor", Fecha_Revision="15/05/2024",
             Observacion="Nombre de territorio mal escrito"),
        dict(Territorio="USA", Mes="ago-2024", Meta_Ingresos_USD="2.000.000,00",
             Presupuesto_Marketing_USD="30.000,00", Zona_Comercial="Zona A - Nucleo",
             Gerencia_Zona="Gerencia Zona A", Canal_Prioritario="Mixto", Fecha_Revision="15/05/2024",
             Observacion="Pais en lugar de territorio"),
        dict(Territorio="", Mes="sep-2024", Meta_Ingresos_USD="500.000,00",
             Presupuesto_Marketing_USD="7.500,00", Zona_Comercial="Zona C - Emergente",
             Gerencia_Zona="Gerencia Zona C", Canal_Prioritario="Online", Fecha_Revision="15/05/2024",
             Observacion="Territorio vacio"),
        dict(Territorio="Canada", Mes="2024-13", Meta_Ingresos_USD="900.000,00",
             Presupuesto_Marketing_USD="13.500,00", Zona_Comercial="Zona B - Crecimiento",
             Gerencia_Zona="Gerencia Zona B", Canal_Prioritario="Revendedor", Fecha_Revision="15/05/2024",
             Observacion="Mes inexistente"),
        dict(Territorio="France", Mes="oct-2024", Meta_Ingresos_USD="",
             Presupuesto_Marketing_USD="9.000,00", Zona_Comercial="Zona B - Crecimiento",
             Gerencia_Zona="Gerencia Zona B", Canal_Prioritario="Revendedor", Fecha_Revision="15/05/2024",
             Observacion="Meta sin importe"),
        dict(Territorio="Germany", Mes="nov-2024", Meta_Ingresos_USD="-5.000,00",
             Presupuesto_Marketing_USD="-75,00", Zona_Comercial="Zona C - Emergente",
             Gerencia_Zona="Gerencia Zona C", Canal_Prioritario="Online", Fecha_Revision="15/05/2024",
             Observacion="Importe negativo"),
    ])
    final = pd.concat([plan_sucio, duplicados, revisiones, invalidas], ignore_index=True)

    with pd.ExcelWriter(xlsx, engine="openpyxl") as w:
        final.to_excel(w, sheet_name="Metas", index=False)
        hoja = w.sheets["Metas"]
        for fila in hoja.iter_rows():
            for c in fila:
                c.number_format = "@"          # todo texto: el Excel no "arregla" nada
        anchos = [18, 12, 22, 26, 22, 20, 18, 16, 44]
        for i, a in enumerate(anchos, start=1):
            hoja.column_dimensions[hoja.cell(row=1, column=i).column_letter].width = a
    # Exportación literal (lo que ve Bronce). Sin limpiar, sin convertir tipos.
    final.to_csv(csv, index=False, encoding="utf-8", lineterminator="\n")

    meta = {
        "semilla": SEMILLA, "periodo": "2024-06 a 2025-05", "territorios": 10,
        "regla_meta": "meta = 1,05 x venta neta del mismo mes del anio anterior, redondeada a miles de USD",
        "regla_presupuesto": "presupuesto marketing = 1,5 % de la meta, redondeado a centenas",
        "zonas": {str(k): v for k, v in zona.items()},
        "filas_validas_unicas": n_validas, "duplicados_exactos": 5, "revisiones": 3, "invalidas": 6,
        "filas_totales": int(len(final)),
        "venta_real_anual_por_territorio": {str(k): round(float(v), 2) for k, v in anual.items()},
    }
    (carpeta / "construccion_plan.json").write_text(json.dumps(meta, indent=2, ensure_ascii=False), encoding="utf-8")
    print(f"[3/4] Plan comercial: {len(final)} filas ({n_validas} claves validas) -> {xlsx.name} + {csv.name}")
    return xlsx, csv, meta


def manifiesto() -> None:
    lineas = ["# Manifiesto de fuentes crudas — INF432_PF_G47", "",
              "Generado por `tools/01_preparar_fuentes.py`. Ningún archivo de `data/raw/` se limpia ni se edita:",
              "la limpieza ocurre únicamente en la capa Plata.", "",
              "| Archivo | Fuente | Filas | Columnas | SHA-256 (12) |", "|---|---|---:|---:|---|"]
    for p in sorted(RAW.rglob("*")):
        if not p.is_file() or p.suffix.lower() not in {".csv", ".xlsx"}:
            continue
        datos = p.read_bytes()
        h = hashlib.sha256(datos).hexdigest()[:12]
        if p.suffix.lower() == ".csv":
            sep = "\t" if p.parent.name == "adventureworks_oltp" else ","
            txt = datos.decode("utf-8")
            filas = txt.count("\n") - (0 if p.parent.name == "adventureworks_oltp" else 1)
            ncols = txt.split("\n", 1)[0].count(sep) + 1
        else:
            df = pd.read_excel(p, dtype=str)
            filas, ncols = len(df), df.shape[1]
        fuente = ("F1 · AdventureWorks OLTP (Microsoft, MIT)" if p.parent.name == "adventureworks_oltp"
                  else "F2 · Plan comercial (escenario Grupo 47)" if p.parent.name == "plan_comercial"
                  else "F3 · Feriados EE. UU. (python-holidays, MIT)")
        lineas.append(f"| `{p.relative_to(RAW)}` | {fuente} | {filas} | {ncols} | `{h}` |")
    (RAW / "MANIFIESTO_FUENTES.md").write_text("\n".join(lineas) + "\n", encoding="utf-8")
    print(f"[4/4] Manifiesto escrito en data/raw/MANIFIESTO_FUENTES.md")


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--forzar", action="store_true")
    a = ap.parse_args()
    asegurar_aw()
    generar_feriados()
    generar_plan_comercial(a.forzar)
    manifiesto()
    print("\nListo. Fuentes listas para la carga de Bronce.")


if __name__ == "__main__":
    main()
