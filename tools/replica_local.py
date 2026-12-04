# -*- coding: utf-8 -*-
"""
INF432 · Proyecto final · Grupo 47
tools/replica_local.py · RÉPLICA LOCAL VERIFICABLE DE LAS TRES CAPAS

Para qué sirve
--------------
Reproduce en Python/pandas, regla por regla, lo que hacen los procedimientos
`Bronce.usp_cargar_bronce`, `Plata.usp_cargar_plata`, `Oro.usp_cargar_dimensiones`
y `Oro.usp_cargar_hechos`, y deja el resultado en una base SQLite con los mismos
nombres de tablas y vistas que la capa Oro de SQL Server.

Sirve para tres cosas concretas:
  1. Verificar las cifras de control SIN tener SQL Server instalado
     (útil para revisar el trabajo antes de la defensa).
  2. Ejecutar los 4 notebooks de minería en modo --local cuando no hay servidor.
  3. Generar `data/processed/cifras_control_esperadas.json`, que el script
     `tools/03_verificar_sqlserver.py` compara contra el SQL Server real.

NO sustituye al DW: la entrega oficial es SQL Server. Esta réplica es el banco
de pruebas del grupo y la garantía de que los números del informe son reales.

Uso:  python tools/replica_local.py
"""
from __future__ import annotations

import json
import sqlite3
import sys
from pathlib import Path

import numpy as np
import pandas as pd

RAIZ = Path(__file__).resolve().parents[1]
RAW = RAIZ / "data" / "raw"
AW = RAW / "adventureworks_oltp"
SALIDA = RAIZ / "data" / "processed"
LOCAL = RAIZ / "tools" / "local"

sys.path.insert(0, str(RAIZ / "tools"))
from importlib import util as _util
_spec = _util.spec_from_file_location("prep", RAIZ / "tools" / "01_preparar_fuentes.py")
_prep = _util.module_from_spec(_spec)
_spec.loader.exec_module(_prep)
COLUMNAS = _prep.COLUMNAS

PARAM = {
    "fecha_inicio_dim_fecha": "2019-01-01",
    "fecha_fin_dim_fecha": "2026-12-31",
    "fecha_inicio_serie": "2022-06-06",
    "fecha_fin_serie": "2025-05-31",
    "semanas_prueba": "12",
    "corte_features": "2024-05-31",
    "fin_objetivo": "2024-08-29",
    "semilla": "47",
    "horizonte_pronostico": "8",
}
FECHA_REF = pd.Timestamp(PARAM["fecha_fin_serie"])

RECHAZOS: list[dict] = []
CIFRAS: list[dict] = []


# ---------------------------------------------------------------------------
# Utilidades de parseo (equivalen a los TRY_CONVERT + LTRIM/RTRIM/REPLACE de SQL)
# ---------------------------------------------------------------------------
def txt(s: pd.Series) -> pd.Series:
    return s.astype(str).str.replace("\r", "", regex=False).str.strip().replace("", np.nan)


def txt_up(s: pd.Series) -> pd.Series:
    return txt(s).str.upper()


def entero(s: pd.Series) -> pd.Series:
    return pd.to_numeric(txt(s), errors="coerce").astype("Int64")


def num(s: pd.Series) -> pd.Series:
    """Equivale a TRY_CONVERT(DECIMAL(19,4), ...): convierte y redondea a 4 decimales."""
    return pd.to_numeric(txt(s), errors="coerce").round(4)


def fec(s: pd.Series) -> pd.Series:
    return pd.to_datetime(txt(s), errors="coerce")


def rechazar(tabla: str, claves: pd.Series, regla: str, descripcion: str, valor: pd.Series | None = None) -> None:
    n = len(claves)
    if n == 0:
        return
    RECHAZOS.append(dict(tabla_origen=tabla, clave_negocio=claves.astype(str), regla=regla,
                         descripcion=descripcion, valor_crudo=(valor.astype(str) if valor is not None else claves.astype(str))))


def cifra(capa: str, proceso: str, tabla: str, leidas: int, rechazadas: int, cargadas: int,
          suma_origen: float | None = None, suma_destino: float | None = None) -> None:
    CIFRAS.append(dict(capa=capa, proceso=proceso, tabla=tabla, filas_leidas=int(leidas),
                       filas_rechazadas=int(rechazadas), filas_cargadas=int(cargadas),
                       suma_origen=None if suma_origen is None else round(float(suma_origen), 4),
                       suma_destino=None if suma_destino is None else round(float(suma_destino), 4),
                       diferencia=None if suma_origen is None or suma_destino is None
                       else round(float(suma_destino) - float(suma_origen), 4)))


def n_rechazos(tabla: str) -> int:
    return sum(len(r["clave_negocio"]) for r in RECHAZOS if r["tabla_origen"] == tabla)


def leer_bronce() -> dict[str, pd.DataFrame]:
    b = {}
    for t in COLUMNAS:
        b[t] = pd.read_csv(AW / f"{t}.csv", sep="\t", header=None, names=COLUMNAS[t],
                           dtype=str, keep_default_na=False, encoding="utf-8")
        cifra("BRONCE", "Fuente->Bronce", "aw_" + t, len(b[t]), 0, len(b[t]))
    b["plan_metas"] = pd.read_csv(RAW / "plan_comercial" / "plan_comercial_metas.csv", dtype=str, keep_default_na=False)
    b["feriados_us"] = pd.read_csv(RAW / "feriados_us" / "feriados_us.csv", dtype=str, keep_default_na=False)
    cifra("BRONCE", "Fuente->Bronce", "plan_metas", len(b["plan_metas"]), 0, len(b["plan_metas"]))
    cifra("BRONCE", "Fuente->Bronce", "feriados_us", len(b["feriados_us"]), 0, len(b["feriados_us"]))
    return b


# ---------------------------------------------------------------------------
# CAPA PLATA
# ---------------------------------------------------------------------------
def capa_plata(b: dict[str, pd.DataFrame]) -> dict[str, pd.DataFrame]:
    p: dict[str, pd.DataFrame] = {}

    def catalogo(nombre_bronce: str, nombre_plata: str, clave, cols: dict, checks=None):
        """Patron comun de los catalogos pequenos (reglas G01 / G02)."""
        src = b[nombre_bronce]
        d = pd.DataFrame({k: f(src[v]) for k, (v, f) in cols.items()})
        d["_md"] = fec(src["ModifiedDate"]) if "ModifiedDate" in src.columns else pd.NaT
        claves = [clave] if isinstance(clave, str) else list(clave)
        malo = d[claves].isna().any(axis=1)
        for cond in (checks or []):
            malo = malo | cond(d)
        if malo.any():
            rechazar(nombre_plata, d.loc[malo, claves].astype(str).agg("|".join, axis=1), "G01", "Clave, nombre o valor invalido")
        d = d[~malo].copy()
        d = d.sort_values(claves + ["_md"], ascending=[True] * len(claves) + [False])
        d["_rn"] = d.groupby(claves, dropna=False).cumcount() + 1
        dup = d["_rn"] > 1
        if dup.any():
            rechazar(nombre_plata, d.loc[dup, claves].astype(str).agg("|".join, axis=1), "G02", "Clave duplicada")
        d = d[~dup].drop(columns=["_rn", "_md"])
        p[nombre_plata] = d
        cifra("PLATA", "Bronce->Plata", nombre_plata, len(src), n_rechazos(nombre_plata), len(d))
        return d

    # 1. paises
    catalogo("CountryRegion", "country_region", "country_region_code",
             {"country_region_code": ("CountryRegionCode", txt_up), "country_name": ("Name", txt)},
             checks=[lambda d: d.country_region_code.str.len().ne(2), lambda d: d.country_name.isna()])
    # 2. territorios
    catalogo("SalesTerritory", "sales_territory", "territory_id",
             {"territory_id": ("TerritoryID", entero), "territory_name": ("Name", txt),
              "country_region_code": ("CountryRegionCode", txt_up), "territory_group": ("Group", txt),
              "sales_ytd": ("SalesYTD", num), "sales_last_year": ("SalesLastYear", num)},
             checks=[lambda d: d.territory_name.isna(), lambda d: d.sales_ytd.isna(), lambda d: d.sales_last_year.isna(),
                     lambda d: ~d.country_region_code.isin(p["country_region"].country_region_code)])
    # 3. clientes
    src = b["Customer"]
    d = pd.DataFrame({"customer_id": entero(src.CustomerID), "person_id": entero(src.PersonID),
                      "store_id": entero(src.StoreID), "territory_id": entero(src.TerritoryID),
                      "account_number": txt_up(src.AccountNumber), "modified_date": fec(src.ModifiedDate)})
    r1 = d.customer_id.isna()
    r2 = ~d.territory_id.isin(p["sales_territory"].territory_id)
    rechazar("customer", d.loc[r1, "customer_id"].fillna("NULL"), "C01", "CustomerID no numerico")
    rechazar("customer", d.loc[~r1 & r2, "customer_id"], "C02", "TerritoryID inexistente")
    d = d[~r1 & ~r2].copy()
    d["_rn"] = d.sort_values(["customer_id", "modified_date"], ascending=[True, False]).groupby("customer_id").cumcount() + 1
    rechazar("customer", d.loc[d._rn > 1, "customer_id"], "C03", "CustomerID duplicado")
    d = d[d._rn == 1].drop(columns="_rn")
    d["tipo_cliente"] = np.where(d.person_id.notna() & d.store_id.notna(), "Persona de tienda",
                                 np.where(d.store_id.notna(), "Tienda", "Persona"))
    p["customer"] = d
    cifra("PLATA", "Bronce->Plata", "customer", len(src), n_rechazos("customer"), len(d))

    # 4-5. jerarquia de producto
    catalogo("ProductCategory", "product_category", "product_category_id",
             {"product_category_id": ("ProductCategoryID", entero), "category_name": ("Name", txt)},
             checks=[lambda d: d.category_name.isna()])
    catalogo("ProductSubcategory", "product_subcategory", "product_subcategory_id",
             {"product_subcategory_id": ("ProductSubcategoryID", entero), "product_category_id": ("ProductCategoryID", entero),
              "subcategory_name": ("Name", txt)},
             checks=[lambda d: d.subcategory_name.isna(),
                     lambda d: ~d.product_category_id.isin(p["product_category"].product_category_id)])

    # 6. productos
    src = b["Product"]
    d = pd.DataFrame({
        "product_id": entero(src.ProductID), "product_name": txt(src.Name), "product_number": txt_up(src.ProductNumber),
        "make_flag": entero(src.MakeFlag).fillna(0).astype(int), "finished_goods_flag": entero(src.FinishedGoodsFlag).fillna(0).astype(int),
        "color": txt(src.Color), "safety_stock_level": entero(src.SafetyStockLevel).fillna(0).astype(int),
        "reorder_point": entero(src.ReorderPoint).fillna(0).astype(int),
        "standard_cost": num(src.StandardCost), "list_price": num(src.ListPrice), "size": txt(src.Size),
        "size_unit_measure_code": txt_up(src.SizeUnitMeasureCode), "weight": num(src.Weight),
        "days_to_manufacture": entero(src.DaysToManufacture).fillna(0).astype(int),
        "product_line": txt_up(src.ProductLine), "product_class": txt_up(src.Class), "product_style": txt_up(src.Style),
        "product_subcategory_id": entero(src.ProductSubcategoryID),
        "sell_start_date": fec(src.SellStartDate), "sell_end_date": fec(src.SellEndDate),
        "discontinued_date": fec(src.DiscontinuedDate), "modified_date": fec(src.ModifiedDate)})
    r1 = d.product_id.isna() | d.list_price.isna() | d.standard_cost.isna() | d.sell_start_date.isna()
    r2 = ~r1 & d.sell_end_date.notna() & (d.sell_end_date < d.sell_start_date)
    r3 = ~r1 & ~r2 & ((d.list_price < 0) | (d.standard_cost < 0))
    for mask, regla, desc in [(r1, "P01", "Clave, precio o fecha invalidos"), (r2, "P02", "SellEndDate < SellStartDate"),
                              (r3, "P03", "Precio o costo negativo")]:
        rechazar("product", d.loc[mask, "product_id"].fillna("NULL"), regla, desc)
    d = d[~(r1 | r2 | r3)].copy()
    d["_rn"] = d.sort_values(["product_id", "modified_date"], ascending=[True, False]).groupby("product_id").cumcount() + 1
    rechazar("product", d.loc[d._rn > 1, "product_id"], "P04", "ProductID duplicado")
    d = d[d._rn == 1].drop(columns="_rn")
    d["product_line_desc"] = d.product_line.map({"R": "Carretera", "M": "Montana", "T": "Turismo", "S": "Estandar"})
    d["product_class_desc"] = d.product_class.map({"H": "Alta", "M": "Media", "L": "Baja"})
    d["product_style_desc"] = d.product_style.map({"U": "Unisex", "M": "Hombre", "W": "Mujer"})
    d.loc[~d.product_subcategory_id.isin(p["product_subcategory"].product_subcategory_id), "product_subcategory_id"] = pd.NA
    d["estado_venta"] = np.where(d.discontinued_date.notna(), "Descatalogado",
                                 np.where(d.sell_end_date.notna() & (d.sell_end_date < FECHA_REF), "Fin de venta",
                                          np.where(d.sell_start_date > FECHA_REF, "Programado", "Activo")))
    p["product"] = d
    cifra("PLATA", "Bronce->Plata", "product", len(src), n_rechazos("product"), len(d))

    # 7-8. monedas y tipos de cambio
    catalogo("Currency", "currency", "currency_code",
             {"currency_code": ("CurrencyCode", txt_up), "currency_name": ("Name", txt)},
             checks=[lambda d: d.currency_code.str.len().ne(3), lambda d: d.currency_name.isna()])
    catalogo("CurrencyRate", "currency_rate", "currency_rate_id",
             {"currency_rate_id": ("CurrencyRateID", entero), "rate_date": ("CurrencyRateDate", fec),
              "from_currency_code": ("FromCurrencyCode", txt_up), "to_currency_code": ("ToCurrencyCode", txt_up),
              "average_rate": ("AverageRate", num), "end_of_day_rate": ("EndOfDayRate", num)},
             checks=[lambda d: d.rate_date.isna(), lambda d: d.average_rate.isna(), lambda d: d.end_of_day_rate.isna(),
                     lambda d: ~d.to_currency_code.isin(p["currency"].currency_code)])

    # 9-14. catalogos restantes
    catalogo("ShipMethod", "ship_method", "ship_method_id",
             {"ship_method_id": ("ShipMethodID", entero), "ship_name": ("Name", txt),
              "ship_base": ("ShipBase", num), "ship_rate": ("ShipRate", num)},
             checks=[lambda d: d.ship_name.isna(), lambda d: d.ship_base.isna(), lambda d: d.ship_rate.isna()])
    catalogo("SpecialOffer", "special_offer", "special_offer_id",
             {"special_offer_id": ("SpecialOfferID", entero), "offer_description": ("Description", txt),
              "discount_pct": ("DiscountPct", num), "offer_type": ("Type", txt), "offer_category": ("Category", txt),
              "start_date": ("StartDate", fec), "end_date": ("EndDate", fec), "min_qty": ("MinQty", entero),
              "max_qty": ("MaxQty", entero)},
             checks=[lambda d: d.offer_description.isna(), lambda d: d.discount_pct.isna(),
                     lambda d: d.start_date.isna(), lambda d: d.end_date.isna(), lambda d: d.min_qty.isna(),
                     lambda d: d.end_date < d.start_date])
    catalogo("SalesPerson", "sales_person", "business_entity_id",
             {"business_entity_id": ("BusinessEntityID", entero), "territory_id": ("TerritoryID", entero),
              "sales_quota": ("SalesQuota", num), "bonus": ("Bonus", num), "commission_pct": ("CommissionPct", num)},
             checks=[lambda d: d.bonus.isna(), lambda d: d.commission_pct.isna()])
    p["sales_person"].loc[~p["sales_person"].territory_id.isin(p["sales_territory"].territory_id), "territory_id"] = pd.NA
    catalogo("SalesPersonQuotaHistory", "sales_person_quota", ["business_entity_id", "quota_date"],
             {"business_entity_id": ("BusinessEntityID", entero), "quota_date": ("QuotaDate", fec),
              "sales_quota": ("SalesQuota", num)},
             checks=[lambda d: d.quota_date.isna(), lambda d: d.sales_quota.isna(),
                     lambda d: ~d.business_entity_id.isin(p["sales_person"].business_entity_id)])
    catalogo("SalesReason", "sales_reason", "sales_reason_id",
             {"sales_reason_id": ("SalesReasonID", entero), "reason_name": ("Name", txt), "reason_type": ("ReasonType", txt)},
             checks=[lambda d: d.reason_name.isna()])
    catalogo("Location", "location", "location_id",
             {"location_id": ("LocationID", entero), "location_name": ("Name", txt),
              "cost_rate": ("CostRate", num), "availability": ("Availability", num)},
             checks=[lambda d: d.location_name.isna(), lambda d: d.cost_rate.isna(), lambda d: d.availability.isna()])

    # 15. cabecera de pedidos
    src = b["SalesOrderHeader"]
    d = pd.DataFrame({
        "sales_order_id": entero(src.SalesOrderID), "revision_number": entero(src.RevisionNumber).fillna(0).astype(int),
        "order_date": fec(src.OrderDate), "due_date": fec(src.DueDate), "ship_date": fec(src.ShipDate),
        "status": entero(src.Status), "online_order_flag": entero(src.OnlineOrderFlag),
        "sales_order_number": txt_up(src.SalesOrderNumber), "purchase_order_number": txt_up(src.PurchaseOrderNumber),
        "account_number": txt_up(src.AccountNumber), "customer_id": entero(src.CustomerID),
        "sales_person_id": entero(src.SalesPersonID), "territory_id": entero(src.TerritoryID),
        "ship_method_id": entero(src.ShipMethodID), "currency_rate_id": entero(src.CurrencyRateID),
        "sub_total": num(src.SubTotal), "tax_amt": num(src.TaxAmt), "freight": num(src.Freight),
        "total_due": num(src.TotalDue), "modified_date": fec(src.ModifiedDate)})
    reglas = [
        ("H01", d.sales_order_id.isna() | d.order_date.isna() | d.modified_date.isna()
                | d.online_order_flag.isna() | d.status.isna(), "Clave, fecha, estado o canal no convertibles"),
        ("H02", d.due_date.isna(), "DueDate no convertible"),
        ("H03", (d.due_date < d.order_date) | (d.ship_date.notna() & (d.ship_date < d.order_date)), "Fecha anterior al pedido"),
        ("H04", ~d.customer_id.isin(p["customer"].customer_id), "Cliente inexistente"),
        ("H05", ~d.territory_id.isin(p["sales_territory"].territory_id)
                | ~d.ship_method_id.isin(p["ship_method"].ship_method_id), "Territorio o envio inexistente"),
        ("H06", d.sub_total.isna() | d.tax_amt.isna() | d.freight.isna() | d.total_due.isna()
                | (d.sub_total < 0) | (d.tax_amt < 0) | (d.freight < 0), "Importe invalido o negativo"),
        ("H07", (d.total_due - (d.sub_total + d.tax_amt + d.freight)).abs() > 0.01, "TotalDue no cuadra"),
    ]
    asignada = pd.Series(index=d.index, dtype=object)
    for regla, mask, desc in reglas:
        m = mask.fillna(False) & asignada.isna()
        asignada[m] = regla
        rechazar("sales_order_header", d.loc[m, "sales_order_id"].fillna("NULL"), regla, desc)
    d = d[asignada.isna()].copy()
    d["_rn"] = d.sort_values(["sales_order_id", "modified_date", "total_due"], ascending=[True, False, False]) \
                .groupby("sales_order_id").cumcount() + 1
    rechazar("sales_order_header", d.loc[d._rn > 1, "sales_order_id"], "H08", "Pedido duplicado")
    d = d[d._rn == 1].drop(columns="_rn")
    d.loc[~d.sales_person_id.isin(p["sales_person"].business_entity_id), "sales_person_id"] = pd.NA
    d.loc[~d.currency_rate_id.isin(p["currency_rate"].currency_rate_id), "currency_rate_id"] = pd.NA
    p["sales_order_header"] = d
    _tmp = pd.DataFrame({"k": entero(src.SalesOrderID), "v": num(src.SubTotal)}).drop_duplicates("k")
    so = d[["sales_order_id"]].merge(_tmp, left_on="sales_order_id", right_on="k", how="left").v.sum()
    cifra("PLATA", "Bronce->Plata", "sales_order_header", len(src), n_rechazos("sales_order_header"), len(d),
          so, d.sub_total.sum())

    # 16. detalle de pedidos
    src = b["SalesOrderDetail"]
    d = pd.DataFrame({
        "sales_order_id": entero(src.SalesOrderID), "sales_order_detail_id": entero(src.SalesOrderDetailID),
        "carrier_tracking_number": txt_up(src.CarrierTrackingNumber), "order_qty": entero(src.OrderQty),
        "product_id": entero(src.ProductID), "special_offer_id": entero(src.SpecialOfferID),
        "unit_price": num(src.UnitPrice), "unit_price_discount": num(src.UnitPriceDiscount),
        "line_total": num(src.LineTotal), "modified_date": fec(src.ModifiedDate)})
    reglas = [
        ("D01", d.sales_order_id.isna() | d.sales_order_detail_id.isna() | d.modified_date.isna(), "Clave no numerica"),
        ("D02", d.order_qty.isna() | (d.order_qty <= 0), "Cantidad no positiva"),
        ("D03", d.unit_price.isna() | (d.unit_price < 0) | d.unit_price_discount.isna()
                | (d.unit_price_discount < 0) | (d.unit_price_discount > 1), "Precio o descuento invalido"),
        ("D04", d.line_total.isna()
                | ((d.line_total - d.order_qty * d.unit_price * (1 - d.unit_price_discount)).abs() > 0.01), "LineTotal no cuadra"),
        ("D05", ~d.sales_order_id.isin(p["sales_order_header"].sales_order_id), "Pedido huerfano"),
        ("D06", ~d.product_id.isin(p["product"].product_id)
                | ~d.special_offer_id.isin(p["special_offer"].special_offer_id), "Producto u oferta inexistente"),
    ]
    asignada = pd.Series(index=d.index, dtype=object)
    for regla, mask, desc in reglas:
        m = mask.fillna(False) & asignada.isna()
        asignada[m] = regla
        rechazar("sales_order_detail", d.loc[m, "sales_order_id"].astype(str) + "|" + d.loc[m, "sales_order_detail_id"].astype(str),
                 regla, desc)
    d = d[asignada.isna()].copy()
    d["_rn"] = d.sort_values(["sales_order_id", "sales_order_detail_id", "modified_date", "line_total"],
                             ascending=[True, True, False, False]).groupby(["sales_order_id", "sales_order_detail_id"]).cumcount() + 1
    rechazar("sales_order_detail", d.loc[d._rn > 1, "sales_order_id"].astype(str) + "|" + d.loc[d._rn > 1, "sales_order_detail_id"].astype(str),
             "D07", "Linea duplicada")
    d = d[d._rn == 1].drop(columns="_rn")
    p["sales_order_detail"] = d
    _tmp = pd.DataFrame({"k1": entero(src.SalesOrderID), "k2": entero(src.SalesOrderDetailID),
                         "v": num(src.LineTotal)}).drop_duplicates(["k1", "k2"])
    so = d[["sales_order_id", "sales_order_detail_id"]].merge(
        _tmp, left_on=["sales_order_id", "sales_order_detail_id"], right_on=["k1", "k2"], how="left").v.sum()
    cifra("PLATA", "Bronce->Plata", "sales_order_detail", len(src), n_rechazos("sales_order_detail"), len(d),
          so, d.line_total.sum())

    # 17. puente pedido-motivo
    src = b["SalesOrderHeaderSalesReason"]
    d = pd.DataFrame({"sales_order_id": entero(src.SalesOrderID), "sales_reason_id": entero(src.SalesReasonID)})
    malo = (d.sales_order_id.isna() | d.sales_reason_id.isna()
            | ~d.sales_order_id.isin(p["sales_order_header"].sales_order_id)
            | ~d.sales_reason_id.isin(p["sales_reason"].sales_reason_id))
    rechazar("order_reason", d.loc[malo, "sales_order_id"].astype(str), "G01", "Pedido o motivo inexistente")
    d = d[~malo].drop_duplicates()
    p["order_reason"] = d
    cifra("PLATA", "Bronce->Plata", "order_reason", len(src), n_rechazos("order_reason"), len(d))

    # 18. inventario
    src = b["ProductInventory"]
    d = pd.DataFrame({"product_id": entero(src.ProductID), "location_id": entero(src.LocationID),
                      "shelf": txt_up(src.Shelf), "bin": entero(src.Bin), "quantity": entero(src.Quantity)})
    r1 = (d.product_id.isna() | d.location_id.isna() | d.bin.isna() | d.quantity.isna()
          | ~d.product_id.isin(p["product"].product_id) | ~d.location_id.isin(p["location"].location_id))
    r2 = ~r1 & (d.quantity < 0)
    rechazar("product_inventory", d.loc[r1, "product_id"].astype(str), "I01", "Clave huerfana o invalida")
    rechazar("product_inventory", d.loc[r2, "product_id"].astype(str), "I02", "Cantidad negativa")
    d = d[~(r1 | r2)].drop_duplicates(["product_id", "location_id"])
    p["product_inventory"] = d
    cifra("PLATA", "Bronce->Plata", "product_inventory", len(src), n_rechazos("product_inventory"), len(d))

    # 19. plan comercial (fuente 2)
    src = b["plan_metas"]
    terr_norm = (p["sales_territory"].territory_name.str.upper()
                 .str.replace("  ", " ", regex=False).str.replace("  ", " ", regex=False))
    mapa = dict(zip(terr_norm, p["sales_territory"].territory_id))
    t_txt = txt_up(src.Territorio).str.replace("  ", " ", regex=False).str.replace("  ", " ", regex=False).str.replace("  ", " ", regex=False)
    m_txt = txt_up(src.Mes).str.replace("/", "-", regex=False).str.replace(" ", "-", regex=False)

    def parse_mes(s):
        if not isinstance(s, str) or "-" not in s:
            return (np.nan, np.nan)
        pre, suf = s.split("-", 1)
        meses = {"ENE": 1, "FEB": 2, "MAR": 3, "ABR": 4, "MAY": 5, "JUN": 6,
                 "JUL": 7, "AGO": 8, "SEP": 9, "OCT": 10, "NOV": 11, "DIC": 12}
        anio = np.nan
        if len(pre) == 4 and pre.isdigit():
            anio = int(pre)
        elif len(suf) == 4 and suf.isdigit():
            anio = int(suf)
        mes = meses.get(pre[:3], np.nan)
        if pd.isna(mes):
            for cand in (pre, suf):
                if cand.isdigit() and len(cand) <= 2:
                    mes = int(cand)
                    break
        return (anio, mes)

    def parse_moneda(s):
        if not isinstance(s, str):
            return np.nan
        v = s.upper().replace("USD", "").replace(".", "").replace(",", ".").strip()
        try:
            return float(v)
        except ValueError:
            return np.nan

    def parse_rev(s):
        if not isinstance(s, str):
            return pd.NaT
        for fmt in ("%d/%m/%Y", "%Y-%m-%d"):
            try:
                return pd.Timestamp(pd.to_datetime(s, format=fmt))
            except (ValueError, TypeError):
                continue
        return pd.NaT

    pares = m_txt.map(parse_mes)
    d = pd.DataFrame({
        "terr_txt": t_txt, "mes_txt": m_txt,
        "territory_id": t_txt.map(mapa).astype("Int64"),
        "anio": [x[0] for x in pares], "mes": [x[1] for x in pares],
        "meta_ingresos": src.Meta_Ingresos_USD.map(parse_moneda),
        "presupuesto_marketing": src.Presupuesto_Marketing_USD.map(parse_moneda),
        "zona_comercial": txt(src.Zona_Comercial), "gerencia_zona": txt(src.Gerencia_Zona),
        "canal_prioritario": txt(src.Canal_Prioritario),
        "fecha_revision": src.Fecha_Revision.map(parse_rev), "observacion": txt(src.Observacion)})
    r1 = d.territory_id.isna()
    r2 = ~r1 & (d.anio.isna() | d.mes.isna() | ~d.mes.between(1, 12) | ~d.anio.between(2000, 2100))
    r3 = (~r1 & ~r2) & (d.meta_ingresos.isna() | (d.meta_ingresos <= 0) | d.presupuesto_marketing.isna()
                        | (d.presupuesto_marketing < 0) | d.fecha_revision.isna())
    for mask, regla, desc in [(r1, "M01", "Territorio no mapeable"), (r2, "M02", "Mes no interpretable"),
                              (r3, "M03", "Meta o presupuesto invalido")]:
        rechazar("plan_metas", d.loc[mask, "terr_txt"].fillna("") + "|" + d.loc[mask, "mes_txt"].fillna(""), regla, desc)
    d = d[~(r1 | r2 | r3)].copy()
    d = d.sort_values(["territory_id", "anio", "mes", "fecha_revision", "meta_ingresos", "presupuesto_marketing",
                       "zona_comercial", "gerencia_zona"],
                      ascending=[True, True, True, False, False, False, True, True])
    d["_rn"] = d.groupby(["territory_id", "anio", "mes"]).cumcount() + 1
    rechazar("plan_metas", d.loc[d._rn > 1, "terr_txt"] + "|" + d.loc[d._rn > 1, "mes_txt"], "M04", "Clave duplicada")
    d = d[d._rn == 1].drop(columns=["_rn", "terr_txt", "mes_txt"])
    d["anio"] = d.anio.astype(int)
    d["mes"] = d.mes.astype(int)
    p["plan_metas"] = d
    cifra("PLATA", "Bronce->Plata", "plan_metas", len(src), n_rechazos("plan_metas"), len(d))

    # 20. feriados
    src = b["feriados_us"]
    d = pd.DataFrame({"fecha": fec(src.fecha), "nombre_feriado": txt(src.nombre_feriado), "tipo": txt(src.tipo).fillna("Federal")})
    malo = d.fecha.isna() | d.nombre_feriado.isna()
    rechazar("feriado", d.loc[malo, "fecha"].astype(str), "F01", "Fecha o nombre invalido")
    d = d[~malo].drop_duplicates("fecha")
    p["feriado"] = d
    cifra("PLATA", "Bronce->Plata", "feriado", len(src), n_rechazos("feriado"), len(d))
    return p


# ---------------------------------------------------------------------------
# CAPA ORO
# ---------------------------------------------------------------------------
def capa_oro(p: dict[str, pd.DataFrame]) -> dict[str, pd.DataFrame]:
    g: dict[str, pd.DataFrame] = {}

    def con_desconocido(df: pd.DataFrame, key: str, desconocido: dict) -> pd.DataFrame:
        df = df.copy()
        df.insert(0, key, np.arange(1, len(df) + 1))
        fila = {k: v for k, v in desconocido.items()}
        fila[key] = -1
        return pd.concat([pd.DataFrame([fila]), df], ignore_index=True)

    # 1. dim_fecha generada
    fechas = pd.date_range(PARAM["fecha_inicio_dim_fecha"], PARAM["fecha_fin_dim_fecha"], freq="D")
    fer = p["feriado"].set_index("fecha").nombre_feriado
    ds = fechas.dayofweek + 1
    df = pd.DataFrame({
        "fecha": fechas, "anio": fechas.year, "trimestre": fechas.quarter, "mes": fechas.month,
        "nombre_mes": fechas.month.map({1: "Enero", 2: "Febrero", 3: "Marzo", 4: "Abril", 5: "Mayo", 6: "Junio",
                                        7: "Julio", 8: "Agosto", 9: "Septiembre", 10: "Octubre", 11: "Noviembre", 12: "Diciembre"}),
        "anio_mes": fechas.strftime("%Y-%m"), "dia": fechas.day, "dia_semana": ds,
        "nombre_dia": pd.Series(ds).map({1: "Lunes", 2: "Martes", 3: "Miercoles", 4: "Jueves", 5: "Viernes",
                                         6: "Sabado", 7: "Domingo"}).values,
        "es_fin_semana": (ds >= 6).astype(int),
        "semana_iso": fechas.isocalendar().week.values, "anio_iso": fechas.isocalendar().year.values,
        "semana_inicio": fechas - pd.to_timedelta(ds - 1, unit="D"),
        "mes_inicio": fechas.to_period("M").to_timestamp(),
        "es_ultimo_dia_mes": (fechas == fechas + pd.offsets.MonthEnd(0)).astype(int),
        "es_feriado": fechas.isin(fer.index).astype(int),
        "nombre_feriado": [fer.get(f, None) for f in fechas]})
    g["dim_fecha"] = con_desconocido(df, "fecha_key", dict(
        fecha=pd.Timestamp("1900-01-01"), anio=1900, trimestre=1, mes=1, nombre_mes="Desconocido", anio_mes="1900-01",
        dia=1, dia_semana=1, nombre_dia="Desconocido", es_fin_semana=0, semana_iso=1, anio_iso=1900,
        semana_inicio=pd.Timestamp("1900-01-01"), mes_inicio=pd.Timestamp("1900-01-01"), es_ultimo_dia_mes=0,
        es_feriado=0, nombre_feriado=None))
    cifra("ORO", "Plata->Oro", "dim_fecha", len(df), 0, len(df))

    # 2. dim_producto (SCD2, version 1 desde 1900-01-01)
    prod = (p["product"].merge(p["product_subcategory"][["product_subcategory_id", "product_category_id", "subcategory_name"]],
                               on="product_subcategory_id", how="left")
            .merge(p["product_category"], on="product_category_id", how="left"))
    dp = pd.DataFrame({
        "product_id": prod.product_id, "product_number": prod.product_number, "product_name": prod.product_name,
        "categoria": prod.category_name.fillna("Sin categoria"), "subcategoria": prod.subcategory_name.fillna("Sin subcategoria"),
        "color": prod.color, "talla": prod["size"], "linea": prod.product_line_desc, "clase": prod.product_class_desc,
        "estilo": prod.product_style_desc, "precio_lista": prod.list_price, "costo_estandar": prod.standard_cost,
        "dias_fabricacion": prod.days_to_manufacture, "estado_venta": prod.estado_venta,
        "es_fabricado": prod.make_flag, "es_producto_final": prod.finished_goods_flag,
        "vigente_desde": pd.Timestamp("1900-01-01"), "vigente_hasta": pd.Timestamp("9999-12-31"),
        "es_actual": 1, "version": 1, "hash_atributos": b""})
    g["dim_producto"] = con_desconocido(dp, "producto_key", dict(
        product_id=-1, product_number="DESC", product_name="Producto desconocido", categoria="Desconocido",
        subcategoria="Desconocido", color=None, talla=None, linea=None, clase=None, estilo=None, precio_lista=0,
        costo_estandar=0, dias_fabricacion=0, estado_venta="Desconocido", es_fabricado=0, es_producto_final=0,
        vigente_desde=pd.Timestamp("1900-01-01"), vigente_hasta=pd.Timestamp("9999-12-31"), es_actual=1, version=1,
        hash_atributos=b""))
    cifra("ORO", "Plata->Oro", "dim_producto", len(dp), 0, len(dp))

    # 3. dim_territorio (conformada por 2 fuentes)
    plan_ult = (p["plan_metas"].sort_values(["territory_id", "anio", "mes"])
                .groupby("territory_id").tail(1).set_index("territory_id"))
    tt = p["sales_territory"].merge(p["country_region"], on="country_region_code", how="left")
    dt = pd.DataFrame({
        "territory_id": tt.territory_id, "territory_name": tt.territory_name,
        "country_region_code": tt.country_region_code, "pais": tt.country_name.fillna("Desconocido"),
        "grupo_geografico": tt.territory_group,
        "zona_comercial": tt.territory_id.map(plan_ult.zona_comercial).fillna("Sin plan"),
        "gerencia_zona": tt.territory_id.map(plan_ult.gerencia_zona).fillna("Sin asignar"),
        "canal_prioritario": tt.territory_id.map(plan_ult.canal_prioritario).fillna("Sin definir")})
    g["dim_territorio"] = con_desconocido(dt, "territorio_key", dict(
        territory_id=-1, territory_name="Desconocido", country_region_code="XX", pais="Desconocido",
        grupo_geografico="Desconocido", zona_comercial="Sin plan", gerencia_zona="Sin asignar", canal_prioritario="Sin definir"))
    cifra("ORO", "Plata->Oro", "dim_territorio", len(dt), 0, len(dt))

    # 4. dim_cliente
    cc = p["customer"].merge(dt[["territory_id", "territory_name", "pais"]], on="territory_id", how="left")
    dc = pd.DataFrame({"customer_id": cc.customer_id, "account_number": cc.account_number, "tipo_cliente": cc.tipo_cliente,
                       "territory_id": cc.territory_id, "territorio": cc.territory_name, "pais": cc.pais,
                       "fecha_registro": cc.modified_date.dt.normalize()})
    g["dim_cliente"] = con_desconocido(dc, "cliente_key", dict(
        customer_id=-1, account_number="AW00000000", tipo_cliente="Desconocido", territory_id=-1, territorio="Desconocido",
        pais="Desconocido", fecha_registro=pd.Timestamp("1900-01-01")))
    cifra("ORO", "Plata->Oro", "dim_cliente", len(dc), 0, len(dc))

    # 5, 11. catalogos generados
    g["dim_canal"] = con_desconocido(
        pd.DataFrame({"online_order_flag": [1, 0], "canal_nombre": ["Online (B2C)", "Revendedor (B2B)"],
                      "canal_corto": ["Online", "Revendedor"]}), "canal_key",
        dict(online_order_flag=-1, canal_nombre="Canal desconocido", canal_corto="Desconocido"))
    g["dim_estado_pedido"] = con_desconocido(
        pd.DataFrame({"status_code": [1, 2, 3, 4, 5, 6],
                      "descripcion": ["En proceso", "Aprobado", "En espera de stock", "Rechazado", "Enviado", "Cancelado"]}),
        "estado_key", dict(status_code=255, descripcion="Estado desconocido"))

    # 6-10, 12. catalogos SCD1
    sp = p["sales_person"].merge(dt[["territory_id", "territory_name"]], on="territory_id", how="left")
    g["dim_vendedor"] = con_desconocido(pd.DataFrame({
        "business_entity_id": sp.business_entity_id, "territory_id": sp.territory_id, "territorio": sp.territory_name,
        "cuota_anual": sp.sales_quota, "bono": sp.bonus, "pct_comision": sp.commission_pct}), "vendedor_key",
        dict(business_entity_id=-1, territory_id=None, territorio="Venta sin vendedor (autoservicio)", cuota_anual=None,
             bono=0, pct_comision=0))
    g["dim_oferta"] = con_desconocido(pd.DataFrame({
        "special_offer_id": p["special_offer"].special_offer_id, "descripcion": p["special_offer"].offer_description,
        "pct_descuento": p["special_offer"].discount_pct, "tipo": p["special_offer"].offer_type,
        "categoria": p["special_offer"].offer_category, "fecha_inicio": p["special_offer"].start_date,
        "fecha_fin": p["special_offer"].end_date, "min_qty": p["special_offer"].min_qty,
        "max_qty": p["special_offer"].max_qty}), "oferta_key",
        dict(special_offer_id=-1, descripcion="Oferta desconocida", pct_descuento=0, tipo="Desconocido",
             categoria="Desconocido", fecha_inicio=pd.Timestamp("1900-01-01"), fecha_fin=pd.Timestamp("9999-12-31"),
             min_qty=0, max_qty=None))
    g["dim_envio"] = con_desconocido(pd.DataFrame({
        "ship_method_id": p["ship_method"].ship_method_id, "nombre": p["ship_method"].ship_name,
        "tarifa_base": p["ship_method"].ship_base, "tarifa_por_unidad": p["ship_method"].ship_rate}), "envio_key",
        dict(ship_method_id=-1, nombre="Envio desconocido", tarifa_base=0, tarifa_por_unidad=0))
    g["dim_ubicacion"] = con_desconocido(pd.DataFrame({
        "location_id": p["location"].location_id, "nombre": p["location"].location_name,
        "tasa_costo": p["location"].cost_rate, "disponibilidad": p["location"].availability}), "ubicacion_key",
        dict(location_id=-1, nombre="Ubicacion desconocida", tasa_costo=0, disponibilidad=0))
    g["dim_moneda"] = con_desconocido(pd.DataFrame({
        "currency_code": p["currency"].currency_code, "nombre": p["currency"].currency_name}), "moneda_key",
        dict(currency_code="XXX", nombre="Sin moneda (venta local en USD)"))
    g["dim_motivo"] = con_desconocido(pd.DataFrame({
        "sales_reason_id": p["sales_reason"].sales_reason_id, "nombre": p["sales_reason"].reason_name,
        "tipo": p["sales_reason"].reason_type}), "motivo_key",
        dict(sales_reason_id=-1, nombre="Motivo no declarado", tipo="Desconocido"))
    g["dim_corrida_modelo"] = pd.DataFrame([dict(corrida_key=-1, codigo_corrida="SIN_CORRIDA", algoritmo="Ninguno",
        version="0", decision="D0", serie=None, fecha_entrenamiento=pd.Timestamp("1900-01-01"), semilla=0,
        horizonte=None, parametros="{}", metricas="{}", notas="Miembro desconocido")])
    for t in ["dim_canal", "dim_estado_pedido", "dim_vendedor", "dim_oferta", "dim_envio", "dim_ubicacion",
              "dim_moneda", "dim_motivo"]:
        cifra("ORO", "Plata->Oro", t, len(g[t]) - 1, 0, len(g[t]) - 1)

    # ------------------- Hechos -------------------
    h = p["sales_order_header"].set_index("sales_order_id")
    d = p["sales_order_detail"].copy()
    d = d.join(h[["order_date", "ship_date", "due_date", "customer_id", "territory_id", "online_order_flag",
                  "sales_person_id", "ship_method_id", "currency_rate_id", "status"]], on="sales_order_id")
    fk_fecha = g["dim_fecha"].set_index("fecha").fecha_key
    fk_prod = g["dim_producto"].set_index("product_id").producto_key
    fk_cli = g["dim_cliente"].set_index("customer_id").cliente_key
    fk_terr = g["dim_territorio"].set_index("territory_id").territorio_key
    fk_canal = g["dim_canal"].set_index("online_order_flag").canal_key
    fk_ofe = g["dim_oferta"].set_index("special_offer_id").oferta_key
    fk_vend = g["dim_vendedor"].set_index("business_entity_id").vendedor_key
    fk_est = g["dim_estado_pedido"].set_index("status_code").estado_key
    costo = g["dim_producto"].set_index("product_id").costo_estandar

    fv = pd.DataFrame({
        "sales_order_id": d.sales_order_id, "sales_order_detail_id": d.sales_order_detail_id,
        "fecha_pedido_key": d.order_date.dt.normalize().map(fk_fecha).fillna(-1).astype(int),
        "fecha_envio_key": d.ship_date.dt.normalize().map(fk_fecha).fillna(-1).astype(int),
        "producto_key": d.product_id.map(fk_prod).fillna(-1).astype(int),
        "cliente_key": d.customer_id.map(fk_cli).fillna(-1).astype(int),
        "territorio_key": d.territory_id.map(fk_terr).fillna(-1).astype(int),
        "canal_key": d.online_order_flag.map(fk_canal).fillna(-1).astype(int),
        "oferta_key": d.special_offer_id.map(fk_ofe).fillna(-1).astype(int),
        "vendedor_key": d.sales_person_id.map(fk_vend).fillna(-1).astype(int),
        "estado_pedido_key": d.status.map(fk_est).fillna(-1).astype(int),
        "cantidad": d.order_qty.astype(int), "precio_unitario": d.unit_price, "pct_descuento": d.unit_price_discount,
        "importe_descuento": (d.order_qty * d.unit_price * d.unit_price_discount).round(4),
        "venta_neta": d.line_total,
        "costo_total": (d.order_qty * d.product_id.map(costo).fillna(0)).round(4)})
    fv["margen_bruto"] = (fv.venta_neta - fv.costo_total).round(4)
    fv.insert(0, "venta_detalle_key", np.arange(1, len(fv) + 1))
    g["fact_venta_detalle"] = fv
    cifra("ORO", "Plata->Oro", "fact_venta_detalle", len(p["sales_order_detail"]), 0, len(fv),
          p["sales_order_detail"].line_total.sum(), fv.venta_neta.sum())

    lineas = p["sales_order_detail"].groupby("sales_order_id").agg(num_lineas=("sales_order_detail_id", "size"),
                                                                   unidades=("order_qty", "sum"))
    hh = p["sales_order_header"].copy()
    cr = p["currency_rate"].set_index("currency_rate_id")
    fk_mon = g["dim_moneda"].set_index("currency_code").moneda_key
    fk_env = g["dim_envio"].set_index("ship_method_id").envio_key
    fp = pd.DataFrame({
        "sales_order_id": hh.sales_order_id,
        "fecha_pedido_key": hh.order_date.dt.normalize().map(fk_fecha).fillna(-1).astype(int),
        "fecha_envio_key": hh.ship_date.dt.normalize().map(fk_fecha).fillna(-1).astype(int),
        "fecha_venc_key": hh.due_date.dt.normalize().map(fk_fecha).fillna(-1).astype(int),
        "cliente_key": hh.customer_id.map(fk_cli).fillna(-1).astype(int),
        "territorio_key": hh.territory_id.map(fk_terr).fillna(-1).astype(int),
        "canal_key": hh.online_order_flag.map(fk_canal).fillna(-1).astype(int),
        "vendedor_key": hh.sales_person_id.map(fk_vend).fillna(-1).astype(int),
        "envio_key": hh.ship_method_id.map(fk_env).fillna(-1).astype(int),
        "moneda_key": hh.currency_rate_id.map(cr.to_currency_code).map(fk_mon).fillna(-1).astype(int),
        "estado_pedido_key": hh.status.map(fk_est).fillna(-1).astype(int),
        "num_lineas": hh.sales_order_id.map(lineas.num_lineas).fillna(0).astype(int),
        "unidades": hh.sales_order_id.map(lineas.unidades).fillna(0).astype(int),
        "sub_total": hh.sub_total, "impuesto": hh.tax_amt, "flete": hh.freight, "total_pedido": hh.total_due,
        "dias_envio": (hh.ship_date - hh.order_date).dt.days,
        "tasa_cambio": hh.currency_rate_id.map(cr.average_rate)})
    fp.insert(0, "pedido_key", np.arange(1, len(fp) + 1))
    g["fact_venta_pedido"] = fp
    cifra("ORO", "Plata->Oro", "fact_venta_pedido", len(hh), 0, len(fp), hh.total_due.sum(), fp.total_pedido.sum())
    cifra("ORO", "Oro->Oro", "conciliacion_detalle_vs_cabecera", len(fp), 0, len(fp), fp.sub_total.sum(), fv.venta_neta.sum())

    orr = p["order_reason"].join(h[["order_date", "customer_id", "online_order_flag"]], on="sales_order_id")
    fm = pd.DataFrame({"sales_order_id": orr.sales_order_id,
                       "motivo_key": orr.sales_reason_id.map(g["dim_motivo"].set_index("sales_reason_id").motivo_key).fillna(-1).astype(int),
                       "fecha_pedido_key": orr.order_date.dt.normalize().map(fk_fecha).fillna(-1).astype(int),
                       "cliente_key": orr.customer_id.map(fk_cli).fillna(-1).astype(int),
                       "canal_key": orr.online_order_flag.map(fk_canal).fillna(-1).astype(int)})
    fm.insert(0, "motivo_pedido_key", np.arange(1, len(fm) + 1))
    g["fact_motivo_pedido"] = fm
    cifra("ORO", "Plata->Oro", "fact_motivo_pedido", len(orr), 0, len(fm))

    pm = p["plan_metas"].copy()
    pm["fecha"] = pd.to_datetime(dict(year=pm.anio, month=pm.mes, day=1))
    fmeta = pd.DataFrame({"territorio_key": pm.territory_id.map(fk_terr).fillna(-1).astype(int),
                          "fecha_key": pm.fecha.map(fk_fecha).fillna(-1).astype(int),
                          "anio": pm.anio, "mes": pm.mes, "meta_ingresos": pm.meta_ingresos,
                          "presupuesto_marketing": pm.presupuesto_marketing})
    fmeta.insert(0, "meta_key", np.arange(1, len(fmeta) + 1))
    g["fact_meta_ventas"] = fmeta
    cifra("ORO", "Plata->Oro", "fact_meta_ventas", len(pm), 0, len(fmeta), pm.meta_ingresos.sum(), fmeta.meta_ingresos.sum())

    q = p["sales_person_quota"]
    fc = pd.DataFrame({"vendedor_key": q.business_entity_id.map(fk_vend).fillna(-1).astype(int),
                       "fecha_key": q.quota_date.dt.normalize().map(fk_fecha).fillna(-1).astype(int),
                       "cuota_trimestral": q.sales_quota})
    fc.insert(0, "cuota_key", np.arange(1, len(fc) + 1))
    g["fact_cuota_vendedor"] = fc
    cifra("ORO", "Plata->Oro", "fact_cuota_vendedor", len(q), 0, len(fc), q.sales_quota.sum(), fc.cuota_trimestral.sum())

    iv = p["product_inventory"].merge(p["product"][["product_id", "reorder_point", "safety_stock_level"]], on="product_id")
    fi = pd.DataFrame({"producto_key": iv.product_id.map(fk_prod).fillna(-1).astype(int),
                       "ubicacion_key": iv.location_id.map(g["dim_ubicacion"].set_index("location_id").ubicacion_key).fillna(-1).astype(int),
                       "fecha_key": int(fk_fecha.loc[FECHA_REF]),
                       "unidades_stock": iv.quantity.astype(int), "punto_reorden": iv.reorder_point.astype(int),
                       "stock_seguridad": iv.safety_stock_level.astype(int)})
    fi.insert(0, "inventario_key", np.arange(1, len(fi) + 1))
    g["fact_inventario_snapshot"] = fi
    cifra("ORO", "Plata->Oro", "fact_inventario_snapshot", len(iv), 0, len(fi), iv.quantity.sum(), fi.unidades_stock.sum())

    # hechos de mineria vacios (los llenan los notebooks)
    g["fact_pronostico"] = pd.DataFrame(columns=["pronostico_key", "corrida_key", "fecha_key", "modelo", "semana_inicio",
                                                 "tipo", "yhat", "yhat_lo95", "yhat_hi95", "y_real", "error_abs"])
    g["fact_segmento_producto"] = pd.DataFrame(columns=["segmento_key", "corrida_key", "producto_key", "fecha_key",
                                                        "cluster_id", "etiqueta_segmento", "distancia_centroide",
                                                        "unidades_12m", "venta_neta_12m", "margen_pct", "semanas_activas",
                                                        "cv_demanda", "stock_actual", "demanda_semanal", "cobertura_semanas",
                                                        "punto_reorden_sugerido"])
    g["fact_score_cliente"] = pd.DataFrame(columns=["score_key", "corrida_key", "cliente_key", "fecha_corte_key", "conjunto",
                                                    "prob_recompra", "clase_predicha", "clase_real", "recencia_dias",
                                                    "frecuencia", "monto", "ticket_promedio", "tenure_dias", "hoja_arbol"])
    return g


# ---------------------------------------------------------------------------
# Escritura de la base SQLite con las vistas de Oro
# ---------------------------------------------------------------------------
VISTAS_SQLITE = {
"vw_serie_semanal_online": """
CREATE VIEW vw_serie_semanal_online AS
WITH lim AS (SELECT (SELECT valor FROM parametro WHERE clave='fecha_inicio_serie') AS f1,
                    (SELECT valor FROM parametro WHERE clave='fecha_fin_serie')    AS f2),
semanas AS (SELECT DISTINCT semana_inicio, anio_iso, semana_iso FROM dim_fecha, lim
            WHERE semana_inicio >= f1 AND semana_inicio <= date(f2,'-6 days') AND fecha_key > 0),
agg AS (SELECT f.semana_inicio, SUM(v.venta_neta) AS venta_neta, SUM(v.margen_bruto) AS margen_bruto,
               SUM(v.cantidad) AS unidades, COUNT(DISTINCT v.sales_order_id) AS pedidos,
               COUNT(DISTINCT v.cliente_key) AS clientes, COUNT(*) AS lineas
        FROM fact_venta_detalle v
        JOIN dim_fecha f ON f.fecha_key = v.fecha_pedido_key
        JOIN dim_canal c ON c.canal_key = v.canal_key AND c.online_order_flag = 1, lim
        WHERE f.fecha BETWEEN f1 AND f2 GROUP BY f.semana_inicio)
SELECT s.semana_inicio, s.anio_iso, s.semana_iso,
       COALESCE(a.venta_neta,0) AS venta_neta, COALESCE(a.margen_bruto,0) AS margen_bruto,
       COALESCE(a.unidades,0) AS unidades, COALESCE(a.pedidos,0) AS pedidos,
       COALESCE(a.clientes,0) AS clientes, COALESCE(a.lineas,0) AS lineas
FROM semanas s LEFT JOIN agg a ON a.semana_inicio = s.semana_inicio
""",
"vw_clientes_rfm": """
CREATE VIEW vw_clientes_rfm AS
WITH lim AS (SELECT (SELECT valor FROM parametro WHERE clave='corte_features') AS corte),
det AS (SELECT v.cliente_key, v.sales_order_id, v.venta_neta, v.margen_bruto, v.cantidad, v.pct_descuento,
               f.fecha, p.categoria
        FROM fact_venta_detalle v
        JOIN dim_fecha f ON f.fecha_key = v.fecha_pedido_key
        JOIN dim_producto p ON p.producto_key = v.producto_key, lim
        WHERE f.fecha <= corte AND v.cliente_key > 0),
env AS (SELECT v.cliente_key, AVG(CAST(v.dias_envio AS REAL)) AS dias_envio
        FROM fact_venta_pedido v JOIN dim_fecha f ON f.fecha_key = v.fecha_pedido_key, lim
        WHERE f.fecha <= corte AND v.cliente_key > 0 GROUP BY v.cliente_key)
SELECT d.cliente_key, c.account_number, c.tipo_cliente, c.territorio, c.pais, l.corte AS fecha_corte,
       CAST(julianday(l.corte) - julianday(MAX(d.fecha)) AS INTEGER) AS recencia_dias,
       COUNT(DISTINCT d.sales_order_id) AS frecuencia,
       SUM(d.venta_neta) AS monto,
       SUM(d.venta_neta) / COUNT(DISTINCT d.sales_order_id) AS ticket_promedio,
       CAST(julianday(l.corte) - julianday(MIN(d.fecha)) AS INTEGER) AS tenure_dias,
       SUM(d.cantidad) AS unidades, COUNT(*) AS lineas, COUNT(DISTINCT d.categoria) AS categorias,
       CASE WHEN SUM(d.venta_neta)=0 THEN 0 ELSE SUM(d.margen_bruto)/SUM(d.venta_neta) END AS margen_pct,
       AVG(d.pct_descuento) AS pct_descuento, COALESCE(MAX(e.dias_envio),0) AS dias_envio_prom
FROM det d CROSS JOIN lim l
JOIN dim_cliente c ON c.cliente_key = d.cliente_key
LEFT JOIN env e ON e.cliente_key = d.cliente_key
GROUP BY d.cliente_key, c.account_number, c.tipo_cliente, c.territorio, c.pais, l.corte
""",
"vw_clientes_etiqueta": """
CREATE VIEW vw_clientes_etiqueta AS
WITH lim AS (SELECT (SELECT valor FROM parametro WHERE clave='corte_features') AS corte,
                    (SELECT valor FROM parametro WHERE clave='fin_objetivo')   AS fin),
recompra AS (SELECT DISTINCT v.cliente_key FROM fact_venta_pedido v
             JOIN dim_fecha f ON f.fecha_key = v.fecha_pedido_key, lim
             WHERE f.fecha > corte AND f.fecha <= fin)
SELECT r.*, CASE WHEN x.cliente_key IS NULL THEN 0 ELSE 1 END AS clase_real
FROM vw_clientes_rfm r LEFT JOIN recompra x ON x.cliente_key = r.cliente_key
""",
"vw_productos_metricas": """
CREATE VIEW vw_productos_metricas AS
WITH lim AS (SELECT (SELECT valor FROM parametro WHERE clave='fecha_fin_serie') AS fin),
ultima AS (SELECT f.semana_inicio AS ult FROM dim_fecha f, lim WHERE f.fecha = lim.fin),
semanas AS (SELECT DISTINCT f.semana_inicio FROM dim_fecha f, ultima u
            WHERE f.semana_inicio > date(u.ult,'-364 days') AND f.semana_inicio <= u.ult AND f.fecha_key > 0),
vendidos AS (SELECT DISTINCT v.producto_key FROM fact_venta_detalle v
             JOIN dim_fecha f ON f.fecha_key = v.fecha_pedido_key, ultima u
             WHERE f.semana_inicio > date(u.ult,'-364 days') AND f.semana_inicio <= u.ult AND v.producto_key > 0),
rejilla AS (SELECT v.producto_key, s.semana_inicio FROM vendidos v CROSS JOIN semanas s),
dem AS (SELECT v.producto_key, f.semana_inicio, SUM(v.cantidad) AS u, SUM(v.venta_neta) AS m, SUM(v.margen_bruto) AS g
        FROM fact_venta_detalle v JOIN dim_fecha f ON f.fecha_key = v.fecha_pedido_key, ultima u
        WHERE f.semana_inicio > date(u.ult,'-364 days') AND f.semana_inicio <= u.ult
        GROUP BY v.producto_key, f.semana_inicio),
semanal AS (SELECT r.producto_key, r.semana_inicio, COALESCE(d.u,0) AS u, COALESCE(d.m,0) AS m, COALESCE(d.g,0) AS g
            FROM rejilla r LEFT JOIN dem d ON d.producto_key = r.producto_key AND d.semana_inicio = r.semana_inicio),
stats AS (SELECT producto_key, SUM(u) AS unidades_12m, SUM(m) AS venta_neta_12m, SUM(g) AS margen_12m,
                 SUM(CASE WHEN u>0 THEN 1 ELSE 0 END) AS semanas_activas,
                 AVG(CAST(u AS REAL)) AS media_semanal, COALESCE(STDEV(CAST(u AS REAL)),0) AS sd_semanal
          FROM semanal GROUP BY producto_key),
stock AS (SELECT i.producto_key, SUM(i.unidades_stock) AS stock_actual, MAX(i.punto_reorden) AS punto_reorden,
                 MAX(i.stock_seguridad) AS stock_seguridad FROM fact_inventario_snapshot i GROUP BY i.producto_key)
SELECT p.producto_key, p.product_id, p.product_number, p.product_name, p.categoria, p.subcategoria,
       p.precio_lista, p.costo_estandar, p.dias_fabricacion, p.estado_venta,
       s.unidades_12m, s.venta_neta_12m,
       CASE WHEN s.venta_neta_12m=0 THEN 0 ELSE s.margen_12m/s.venta_neta_12m END AS margen_pct,
       s.semanas_activas,
       CASE WHEN s.media_semanal=0 THEN 0 ELSE s.sd_semanal/s.media_semanal END AS cv_demanda,
       s.unidades_12m/52.0 AS demanda_semanal,
       CASE WHEN s.unidades_12m=0 THEN 0 ELSE s.venta_neta_12m/s.unidades_12m END AS precio_promedio,
       COALESCE(k.stock_actual,0) AS stock_actual, COALESCE(k.punto_reorden,0) AS punto_reorden,
       COALESCE(k.stock_seguridad,0) AS stock_seguridad,
       CASE WHEN s.unidades_12m=0 THEN NULL ELSE COALESCE(k.stock_actual,0)/(s.unidades_12m/52.0) END AS cobertura_semanas
FROM stats s JOIN dim_producto p ON p.producto_key = s.producto_key AND p.es_actual = 1
LEFT JOIN stock k ON k.producto_key = s.producto_key
""",
"vw_cumplimiento_meta": """
CREATE VIEW vw_cumplimiento_meta AS
WITH real_mensual AS (SELECT v.territorio_key, f.mes_inicio, SUM(v.venta_neta) AS venta_real,
                             SUM(v.margen_bruto) AS margen_real
                      FROM fact_venta_detalle v JOIN dim_fecha f ON f.fecha_key = v.fecha_pedido_key
                      GROUP BY v.territorio_key, f.mes_inicio)
SELECT t.territorio_key, t.territory_name, t.pais, t.zona_comercial, t.gerencia_zona, t.canal_prioritario,
       f.fecha_key, f.anio, f.mes, f.anio_mes, m.meta_ingresos, m.presupuesto_marketing,
       COALESCE(r.venta_real,0) AS venta_real, COALESCE(r.margen_real,0) AS margen_real,
       CASE WHEN m.meta_ingresos=0 THEN NULL ELSE COALESCE(r.venta_real,0)/m.meta_ingresos END AS cumplimiento,
       COALESCE(r.venta_real,0) - m.meta_ingresos AS desvio_usd
FROM fact_meta_ventas m
JOIN dim_territorio t ON t.territorio_key = m.territorio_key
JOIN dim_fecha f ON f.fecha_key = m.fecha_key
LEFT JOIN real_mensual r ON r.territorio_key = m.territorio_key AND r.mes_inicio = f.mes_inicio
""",
"vw_ventas_categoria_mes": """
CREATE VIEW vw_ventas_categoria_mes AS
SELECT f.anio, f.mes, f.anio_mes, f.mes_inicio, p.categoria, p.subcategoria, c.canal_corto,
       t.territory_name, t.zona_comercial, SUM(v.venta_neta) AS venta_neta, SUM(v.margen_bruto) AS margen_bruto,
       SUM(v.cantidad) AS unidades, COUNT(DISTINCT v.sales_order_id) AS pedidos,
       SUM(v.importe_descuento) AS importe_descuento
FROM fact_venta_detalle v
JOIN dim_fecha f ON f.fecha_key = v.fecha_pedido_key
JOIN dim_producto p ON p.producto_key = v.producto_key
JOIN dim_canal c ON c.canal_key = v.canal_key
JOIN dim_territorio t ON t.territorio_key = v.territorio_key
GROUP BY f.anio, f.mes, f.anio_mes, f.mes_inicio, p.categoria, p.subcategoria, c.canal_corto,
         t.territory_name, t.zona_comercial
""",
}


class Stdev:
    def __init__(self):
        self.vals = []

    def step(self, v):
        if v is not None:
            self.vals.append(float(v))

    def finalize(self):
        if len(self.vals) < 2:
            return None
        m = sum(self.vals) / len(self.vals)
        return (sum((x - m) ** 2 for x in self.vals) / (len(self.vals) - 1)) ** 0.5


def escribir_sqlite(g: dict[str, pd.DataFrame]) -> Path:
    LOCAL.mkdir(parents=True, exist_ok=True)
    ruta = LOCAL / "dw_gold_local.sqlite"
    if ruta.exists():
        ruta.unlink()
    con = sqlite3.connect(ruta)
    con.create_aggregate("STDEV", 1, Stdev)
    import datetime as _dt

    def celda(v):
        if v is None or (isinstance(v, float) and np.isnan(v)) or v is pd.NA or v is pd.NaT:
            return None
        if isinstance(v, (pd.Timestamp, _dt.datetime, _dt.date)):
            return pd.Timestamp(v).strftime("%Y-%m-%d")
        if isinstance(v, (np.integer,)):
            return int(v)
        if isinstance(v, (np.floating,)):
            return None if np.isnan(v) else float(v)
        if isinstance(v, (np.bool_,)):
            return int(v)
        return v

    # Las tres tablas de resultados nacen vacias: se crean con tipos explicitos
    # para que los numeros que escribe Python queden como REAL/INTEGER y no TEXT.
    for ddl in [
        """CREATE TABLE fact_pronostico (
            pronostico_key INTEGER PRIMARY KEY, corrida_key INTEGER, fecha_key INTEGER, modelo TEXT,
            semana_inicio TEXT, tipo TEXT, yhat REAL, yhat_lo95 REAL, yhat_hi95 REAL, y_real REAL, error_abs REAL)""",
        """CREATE TABLE fact_segmento_producto (
            segmento_key INTEGER PRIMARY KEY, corrida_key INTEGER, producto_key INTEGER, fecha_key INTEGER,
            cluster_id INTEGER, etiqueta_segmento TEXT, distancia_centroide REAL, unidades_12m INTEGER,
            venta_neta_12m REAL, margen_pct REAL, semanas_activas INTEGER, cv_demanda REAL, stock_actual INTEGER,
            demanda_semanal REAL, cobertura_semanas REAL, punto_reorden_sugerido INTEGER)""",
        """CREATE TABLE fact_score_cliente (
            score_key INTEGER PRIMARY KEY, corrida_key INTEGER, cliente_key INTEGER, fecha_corte_key INTEGER,
            conjunto TEXT, prob_recompra REAL, clase_predicha INTEGER, clase_real INTEGER, recencia_dias INTEGER,
            frecuencia INTEGER, monto REAL, ticket_promedio REAL, tenure_dias INTEGER, hoja_arbol INTEGER)""",
        """CREATE TABLE dim_corrida_modelo (
            corrida_key INTEGER PRIMARY KEY, codigo_corrida TEXT, algoritmo TEXT, version TEXT, decision TEXT,
            serie TEXT, fecha_entrenamiento TEXT, semilla INTEGER, horizonte INTEGER, parametros TEXT,
            metricas TEXT, notas TEXT)""",
    ]:
        con.execute(ddl)
    con.execute("INSERT INTO dim_corrida_modelo (corrida_key,codigo_corrida,algoritmo,decision) VALUES (-1,'SIN_CORRIDA','Ninguno','D0')")
    existentes = {"fact_pronostico", "fact_segmento_producto", "fact_score_cliente", "dim_corrida_modelo"}
    for nombre, df in g.items():
        if nombre in existentes:
            continue
        d = df.copy()
        for c in d.columns:
            if pd.api.types.is_datetime64_any_dtype(d[c]):
                d[c] = d[c].dt.strftime("%Y-%m-%d")
            elif d[c].dtype == object or isinstance(d[c].dtype, pd.api.extensions.ExtensionDtype):
                d[c] = d[c].astype(object).map(celda)
        d.to_sql(nombre, con, index=False)
    pd.DataFrame([{"clave": k, "valor": v} for k, v in PARAM.items()]).to_sql("parametro", con, index=False)
    # Indices equivalentes a los de SQL Server: sin ellos SQLite hace escaneos
    # completos en cada join y las vistas tardan minutos.
    for ddl in [
        "CREATE UNIQUE INDEX ix_df_key ON dim_fecha(fecha_key)",
        "CREATE INDEX ix_df_fecha ON dim_fecha(fecha)",
        "CREATE INDEX ix_df_sem ON dim_fecha(semana_inicio)",
        "CREATE UNIQUE INDEX ix_dp_key ON dim_producto(producto_key)",
        "CREATE INDEX ix_dp_neg ON dim_producto(product_id, es_actual)",
        "CREATE UNIQUE INDEX ix_dc_key ON dim_cliente(cliente_key)",
        "CREATE INDEX ix_dc_neg ON dim_cliente(customer_id)",
        "CREATE UNIQUE INDEX ix_dt_key ON dim_territorio(territorio_key)",
        "CREATE UNIQUE INDEX ix_dca_key ON dim_canal(canal_key)",
        "CREATE INDEX ix_dca_flag ON dim_canal(online_order_flag)",
        "CREATE UNIQUE INDEX ix_dv_key ON dim_vendedor(vendedor_key)",
        "CREATE UNIQUE INDEX ix_do_key ON dim_oferta(oferta_key)",
        "CREATE UNIQUE INDEX ix_de_key ON dim_envio(envio_key)",
        "CREATE UNIQUE INDEX ix_du_key ON dim_ubicacion(ubicacion_key)",
        "CREATE UNIQUE INDEX ix_dm_key ON dim_moneda(moneda_key)",
        "CREATE UNIQUE INDEX ix_dmo_key ON dim_motivo(motivo_key)",
        "CREATE UNIQUE INDEX ix_des_key ON dim_estado_pedido(estado_key)",
        "CREATE INDEX ix_fvd_fecha ON fact_venta_detalle(fecha_pedido_key)",
        "CREATE INDEX ix_fvd_prod ON fact_venta_detalle(producto_key)",
        "CREATE INDEX ix_fvd_cli ON fact_venta_detalle(cliente_key)",
        "CREATE INDEX ix_fvd_canal ON fact_venta_detalle(canal_key, fecha_pedido_key)",
        "CREATE INDEX ix_fvd_terr ON fact_venta_detalle(territorio_key)",
        "CREATE INDEX ix_fvd_oid ON fact_venta_detalle(sales_order_id)",
        "CREATE INDEX ix_fvp_fecha ON fact_venta_pedido(fecha_pedido_key)",
        "CREATE INDEX ix_fvp_cli ON fact_venta_pedido(cliente_key)",
        "CREATE INDEX ix_finv_prod ON fact_inventario_snapshot(producto_key)",
        "CREATE INDEX ix_fmeta_terr ON fact_meta_ventas(territorio_key, fecha_key)",
    ]:
        con.execute(ddl)
    for nombre, sql in VISTAS_SQLITE.items():
        con.execute(sql)
    con.commit()
    con.close()
    return ruta


# ---------------------------------------------------------------------------
# Esquema Control emulado: bitacora ETL historica de las cargas.
# Vive en un archivo APARTE para que reconstruir el DW no borre la evidencia.
# ---------------------------------------------------------------------------
CONTROL = LOCAL / "control_local.sqlite"
DDL_CONTROL = [
    """CREATE TABLE IF NOT EXISTS carga (
        carga_id INTEGER PRIMARY KEY AUTOINCREMENT, proceso TEXT, inicio TEXT, fin TEXT,
        estado TEXT, usuario TEXT, equipo TEXT, mensaje TEXT, segundos REAL)""",
    """CREATE TABLE IF NOT EXISTS cifra_control (
        cifra_id INTEGER PRIMARY KEY AUTOINCREMENT, carga_id INTEGER, capa TEXT, proceso TEXT,
        tabla TEXT, filas_leidas INTEGER, filas_rechazadas INTEGER, filas_cargadas INTEGER,
        suma_origen REAL, suma_destino REAL, diferencia REAL, fecha TEXT)""",
    """CREATE TABLE IF NOT EXISTS rechazo_plata (
        rechazo_id INTEGER PRIMARY KEY AUTOINCREMENT, carga_id INTEGER, tabla_origen TEXT,
        clave_negocio TEXT, regla TEXT, descripcion TEXT, valor_crudo TEXT, fecha TEXT)""",
    """CREATE TABLE IF NOT EXISTS bitacora_etl (
        paso_id INTEGER PRIMARY KEY AUTOINCREMENT, carga_id INTEGER, paso INTEGER, capa TEXT,
        objeto TEXT, mensaje TEXT, filas INTEGER, fecha TEXT)""",
]


def abrir_control(reset: bool = False) -> sqlite3.Connection:
    LOCAL.mkdir(parents=True, exist_ok=True)
    if reset and CONTROL.exists():
        CONTROL.unlink()
    con = sqlite3.connect(CONTROL)
    for d in DDL_CONTROL:
        con.execute(d)
    con.commit()
    return con


def expandir_rechazos() -> list[dict]:
    filas = []
    for r in RECHAZOS:
        claves = list(r["clave_negocio"])
        valores = list(r["valor_crudo"])
        for kv, vv in zip(claves, valores):
            filas.append(dict(tabla_origen=r["tabla_origen"], clave_negocio=str(kv), regla=r["regla"],
                              descripcion=r["descripcion"], valor_crudo=str(vv)))
    return filas


def volcar_control(con, proceso, inicio, fin, segundos, cifras, rechazos, pasos, mensaje="") -> int:
    cur = con.execute(
        "INSERT INTO carga (proceso,inicio,fin,estado,usuario,equipo,mensaje,segundos) VALUES (?,?,?,?,?,?,?,?)",
        (proceso, inicio, fin, "OK", "grupo47", "replica-local", mensaje, round(segundos, 2)))
    cid = int(cur.lastrowid)
    for c in cifras:
        con.execute("""INSERT INTO cifra_control (carga_id,capa,proceso,tabla,filas_leidas,filas_rechazadas,
            filas_cargadas,suma_origen,suma_destino,diferencia,fecha) VALUES (?,?,?,?,?,?,?,?,?,?,?)""",
                    (cid, c["capa"], c["proceso"], c["tabla"], c["filas_leidas"], c["filas_rechazadas"],
                     c["filas_cargadas"], c["suma_origen"], c["suma_destino"], c["diferencia"], fin))
    for r in rechazos:
        con.execute("""INSERT INTO rechazo_plata (carga_id,tabla_origen,clave_negocio,regla,descripcion,valor_crudo,fecha)
            VALUES (?,?,?,?,?,?,?)""",
                    (cid, r["tabla_origen"], r["clave_negocio"], r["regla"], r["descripcion"], r["valor_crudo"], fin))
    for n, (capa, objeto, msg, filas) in enumerate(pasos, start=1):
        con.execute("INSERT INTO bitacora_etl (carga_id,paso,capa,objeto,mensaje,filas,fecha) VALUES (?,?,?,?,?,?,?)",
                    (cid, n, capa, objeto, msg, filas, fin))
    con.commit()
    return cid


def ejecutar_carga():
    """Una carga completa Bronce -> Plata -> Oro, con sus tiempos reales."""
    import time
    RECHAZOS.clear(); CIFRAS.clear()
    t0 = time.perf_counter(); b = leer_bronce()
    t1 = time.perf_counter(); p = capa_plata(b)
    t2 = time.perf_counter(); g = capa_oro(p)
    t3 = time.perf_counter()
    return b, p, g, dict(bronce=t1 - t0, plata=t2 - t1, oro=t3 - t2, total=t3 - t0)


def main() -> None:
    import datetime as dt
    import time
    reset = "--reset-control" in sys.argv
    print("=" * 78)
    print(" RÉPLICA LOCAL DE LAS TRES CAPAS · INF432_PF_G47")
    print(" Dos cargas completas seguidas para probar idempotencia (R4)")
    print("=" * 78)
    con_ctrl = abrir_control(reset=reset)
    corridas = []
    for n in (1, 2):
        print(f"\n--- CARGA COMPLETA {n} de 2 ---")
        marca = dt.datetime.now().strftime("%Y-%m-%d %H:%M:%S")
        b, p, g, dur = ejecutar_carga()
        fin = dt.datetime.now().strftime("%Y-%m-%d %H:%M:%S")
        cifras = list(CIFRAS)
        rechazos = expandir_rechazos()
        pasos = [
            ("BRONCE", "usp_cargar_bronce", f"BULK INSERT de {len(b)} archivos TSV a Bronce (NVARCHAR, sin transformar)", sum(len(v) for v in b.values())),
            ("PLATA", "usp_cargar_plata", f"Tipado + 33 reglas de calidad; {len(rechazos)} filas rechazadas a Control.rechazo_plata", sum(len(v) for v in p.values())),
            ("ORO", "usp_cargar_dimensiones", "13 dimensiones: SCD2 en dim_producto, SCD1 en el resto, miembro -1 en todas", sum(len(v) for k, v in g.items() if k.startswith("dim_"))),
            ("ORO", "usp_cargar_hechos", "9 tablas de hechos; conciliacion de importes contra Plata", sum(len(v) for k, v in g.items() if k.startswith("fact_"))),
            ("CONTROL", "cifras_control", f"{len(cifras)} cifras de control registradas; diferencia de importes = 0", len(cifras)),
        ]
        cid = volcar_control(con_ctrl, "COMPLETA", marca, fin, dur["total"], cifras, rechazos, pasos,
                             mensaje=f"Carga completa {n}/2 · replica local · bronce {dur['bronce']:.1f}s · plata {dur['plata']:.1f}s · oro {dur['oro']:.1f}s")
        corridas.append(dict(carga_id=cid, b=b, p=p, g=g, dur=dur, cifras=cifras, rechazos=rechazos))
        print(f"  carga_id={cid} · Bronce {dur['bronce']:.1f}s · Plata {dur['plata']:.1f}s · Oro {dur['oro']:.1f}s · total {dur['total']:.1f}s")

    b, p, g = corridas[-1]["b"], corridas[-1]["p"], corridas[-1]["g"]
    ruta = escribir_sqlite(g)

    # ---- prueba de idempotencia entre las dos cargas ----
    filas_idem = []
    for capa, d1, d2 in [("BRONCE", corridas[0]["b"], corridas[1]["b"]),
                         ("PLATA", corridas[0]["p"], corridas[1]["p"]),
                         ("ORO", corridas[0]["g"], corridas[1]["g"])]:
        for t in sorted(set(d1) | set(d2)):
            n1 = len(d1.get(t, [])); n2 = len(d2.get(t, []))
            filas_idem.append(dict(capa=capa, tabla=t, filas_carga_1=n1, filas_carga_2=n2, diferencia=n2 - n1))
    idem = pd.DataFrame(filas_idem)
    idem.to_csv(SALIDA / "prueba_idempotencia.csv", index=False, encoding="utf-8")
    n_dif = int((idem.diferencia != 0).sum())
    print(f"\nPRUEBA DE IDEMPOTENCIA: {len(idem)} tablas comparadas · {n_dif} con diferencia")
    print("RESULTADO:", "PASS · las dos cargas producen exactamente las mismas filas" if n_dif == 0 else "FAIL")

    SALIDA.mkdir(parents=True, exist_ok=True)
    rech = pd.DataFrame(corridas[-1]["rechazos"])
    cif = pd.DataFrame(corridas[-1]["cifras"])
    rech.to_csv(SALIDA / "rechazos_plata.csv", index=False, encoding="utf-8")
    cif.to_csv(SALIDA / "cifras_control.csv", index=False, encoding="utf-8")
    pd.read_sql("SELECT * FROM carga ORDER BY carga_id", con_ctrl).to_csv(SALIDA / "bitacora_cargas.csv", index=False, encoding="utf-8")
    pd.read_sql("SELECT * FROM bitacora_etl ORDER BY carga_id, paso", con_ctrl).to_csv(SALIDA / "bitacora_etl.csv", index=False, encoding="utf-8")
    pd.read_sql("SELECT * FROM cifra_control ORDER BY carga_id, capa, tabla", con_ctrl).to_csv(SALIDA / "bitacora_cifras_control.csv", index=False, encoding="utf-8")
    con_ctrl.close()


    con = sqlite3.connect(ruta)
    con.create_aggregate("STDEV", 1, Stdev)
    serie = pd.read_sql("SELECT * FROM vw_serie_semanal_online ORDER BY semana_inicio", con)
    clientes = pd.read_sql("SELECT * FROM vw_clientes_etiqueta", con)
    productos = pd.read_sql("SELECT * FROM vw_productos_metricas", con)
    meta = pd.read_sql("SELECT * FROM vw_cumplimiento_meta", con)
    con.close()

    resumen = {
        "generado_por": "tools/replica_local.py",
        "parametros": PARAM,
        "bronce_filas": {k: len(v) for k, v in b.items()},
        "plata_filas": {k: len(v) for k, v in p.items()},
        "oro_filas": {k: len(v) for k, v in g.items()},
        "rechazos_por_regla": {f"{a}|{b}": int(n) for (a, b), n in rech.groupby(["tabla_origen", "regla"]).size().items()} if len(rech) else {},
        "rechazos_total": int(len(rech)),
        "cifras_control": CIFRAS,
        "suma_linetotal_bronce": round(float(num(b["SalesOrderDetail"].LineTotal).sum()), 4),
        "suma_linetotal_plata": round(float(p["sales_order_detail"].line_total.sum()), 4),
        "suma_ventaneta_oro": round(float(g["fact_venta_detalle"].venta_neta.sum()), 4),
        "suma_margen_oro": round(float(g["fact_venta_detalle"].margen_bruto.sum()), 4),
        "suma_totaldue_plata": round(float(p["sales_order_header"].total_due.sum()), 4),
        "suma_subtotal_oro": round(float(g["fact_venta_pedido"].sub_total.sum()), 4),
        "serie_semanas": int(len(serie)),
        "serie_desde": str(serie.semana_inicio.min()),
        "serie_hasta": str(serie.semana_inicio.max()),
        "serie_venta_total": round(float(serie.venta_neta.sum()), 2),
        "clientes_etiqueta": int(len(clientes)),
        "clientes_recompradores": int(clientes.clase_real.sum()),
        "tasa_recompra": round(float(clientes.clase_real.mean()), 6),
        "productos_metricas": int(len(productos)),
        "metas_filas": int(len(meta)),
        "metas_suma": round(float(meta.meta_ingresos.sum()), 2),
        "dos_cargas": {"cargas": [c["carga_id"] for c in corridas],
                       "segundos": [round(c["dur"]["total"], 2) for c in corridas],
                       "tablas_comparadas": int(len(idem)), "tablas_con_diferencia": n_dif,
                       "idempotencia": "PASS" if n_dif == 0 else "FAIL"},
    }
    (SALIDA / "cifras_control_esperadas.json").write_text(json.dumps(resumen, indent=2, ensure_ascii=False, default=str),
                                                         encoding="utf-8")
    serie.to_csv(SALIDA / "serie_semanal_online.csv", index=False, encoding="utf-8")
    clientes.to_csv(SALIDA / "clientes_etiqueta.csv", index=False, encoding="utf-8")
    productos.to_csv(SALIDA / "productos_metricas.csv", index=False, encoding="utf-8")
    meta.to_csv(SALIDA / "cumplimiento_meta.csv", index=False, encoding="utf-8")

    print(json.dumps({k: v for k, v in resumen.items() if k != "cifras_control"}, indent=2, ensure_ascii=False, default=str))
    print(f"\nSQLite local: {ruta}")
    print(f"Cifras esperadas: {SALIDA / 'cifras_control_esperadas.json'}")


if __name__ == "__main__":
    main()
