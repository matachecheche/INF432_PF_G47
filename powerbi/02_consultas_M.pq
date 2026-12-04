// ============================================================================
// INF432 · Proyecto final · Grupo 47
// powerbi/02_consultas_M.pq
//
// Código M (Power Query) de TODAS las consultas del modelo.
// Cada consulta se pega en: Inicio -> Transformar datos -> Editor avanzado.
//
// REGLA R7: todas las consultas leen del esquema Oro. Ninguna lee Bronce, Plata
// ni archivos. Cambie SERVIDOR por el nombre de su instancia.
//
// Modo recomendado: Importar (refresco programado diario). Con DirectQuery el
// mismo código funciona, pero las medidas de tiempo son más lentas.
// ============================================================================

// ---------------------------------------------------------------------------
// PARÁMETROS (Inicio -> Administrar parámetros -> Nuevo)
//   ServidorDW  : Texto : "localhost"          (o el nombre de su instancia)
//   BaseDW      : Texto : "INF432_PF_G47"
// Se usan como Sql.Database(ServidorDW, BaseDW, ...) en cada consulta.
// ---------------------------------------------------------------------------

// ============================ DIMENSIONES ==================================

// ---- dim_fecha  (después: Marcar como tabla de fechas, columna [fecha]) ----
let
    Origen = Sql.Database(ServidorDW, BaseDW),
    Oro = Origen{[Schema="Oro",Item="dim_fecha"]}[Data],
    Tipos = Table.TransformColumnTypes(Oro,{
        {"fecha_key", Int64.Type}, {"fecha", type date}, {"anio", Int64.Type},
        {"trimestre", Int64.Type}, {"mes", Int64.Type}, {"nombre_mes", type text},
        {"anio_mes", type text}, {"dia", Int64.Type}, {"dia_semana", Int64.Type},
        {"nombre_dia", type text}, {"es_fin_semana", Int64.Type},
        {"semana_iso", Int64.Type}, {"anio_iso", Int64.Type},
        {"semana_inicio", type date}, {"mes_inicio", type date},
        {"es_ultimo_dia_mes", Int64.Type}, {"es_feriado", Int64.Type},
        {"nombre_feriado", type text}}),
    SinDesconocido = Table.SelectRows(Tipos, each [fecha_key] <> -1)
in
    SinDesconocido

// ---- dim_producto (SCD2: se queda solo la versión vigente para el informe) --
let
    Origen = Sql.Database(ServidorDW, BaseDW),
    Oro = Origen{[Schema="Oro",Item="dim_producto"]}[Data],
    Tipos = Table.TransformColumnTypes(Oro,{
        {"producto_key", Int64.Type}, {"product_id", Int64.Type},
        {"precio_lista", type number}, {"costo_estandar", type number},
        {"dias_fabricacion", Int64.Type}, {"es_actual", Int64.Type},
        {"version", Int64.Type}, {"vigente_desde", type date}, {"vigente_hasta", type date}}),
    Vigentes = Table.SelectRows(Tipos, each [es_actual] = 1 or [producto_key] = -1)
in
    Vigentes

// ---- dim_cliente -----------------------------------------------------------
let
    Origen = Sql.Database(ServidorDW, BaseDW),
    Oro = Origen{[Schema="Oro",Item="dim_cliente"]}[Data],
    Tipos = Table.TransformColumnTypes(Oro,{
        {"cliente_key", Int64.Type}, {"customer_id", Int64.Type},
        {"territory_id", Int64.Type}, {"fecha_registro", type date}})
in
    Tipos

// ---- dim_territorio (dimensión conformada: base operacional + plan comercial)
let
    Origen = Sql.Database(ServidorDW, BaseDW),
    Oro = Origen{[Schema="Oro",Item="dim_territorio"]}[Data],
    Tipos = Table.TransformColumnTypes(Oro,{
        {"territorio_key", Int64.Type}, {"territory_id", Int64.Type}})
in
    Tipos

// ---- dim_canal -------------------------------------------------------------
let
    Origen = Sql.Database(ServidorDW, BaseDW),
    Oro = Origen{[Schema="Oro",Item="dim_canal"]}[Data],
    Tipos = Table.TransformColumnTypes(Oro,{{"canal_key", Int64.Type},{"online_order_flag", Int64.Type}})
in
    Tipos

// ---- dim_vendedor ----------------------------------------------------------
let
    Origen = Sql.Database(ServidorDW, BaseDW),
    Oro = Origen{[Schema="Oro",Item="dim_vendedor"]}[Data]
in
    Oro

// ---- dim_oferta ------------------------------------------------------------
let
    Origen = Sql.Database(ServidorDW, BaseDW),
    Oro = Origen{[Schema="Oro",Item="dim_oferta"]}[Data]
in
    Oro

// ---- dim_envio -------------------------------------------------------------
let
    Origen = Sql.Database(ServidorDW, BaseDW),
    Oro = Origen{[Schema="Oro",Item="dim_envio"]}[Data]
in
    Oro

// ---- dim_ubicacion ---------------------------------------------------------
let
    Origen = Sql.Database(ServidorDW, BaseDW),
    Oro = Origen{[Schema="Oro",Item="dim_ubicacion"]}[Data]
in
    Oro

// ---- dim_moneda ------------------------------------------------------------
let
    Origen = Sql.Database(ServidorDW, BaseDW),
    Oro = Origen{[Schema="Oro",Item="dim_moneda"]}[Data]
in
    Oro

// ---- dim_estado_pedido -----------------------------------------------------
let
    Origen = Sql.Database(ServidorDW, BaseDW),
    Oro = Origen{[Schema="Oro",Item="dim_estado_pedido"]}[Data]
in
    Oro

// ---- dim_motivo ------------------------------------------------------------
let
    Origen = Sql.Database(ServidorDW, BaseDW),
    Oro = Origen{[Schema="Oro",Item="dim_motivo"]}[Data]
in
    Oro

// ---- dim_corrida_modelo (catálogo de corridas de minería) ------------------
let
    Origen = Sql.Database(ServidorDW, BaseDW),
    Oro = Origen{[Schema="Oro",Item="dim_corrida_modelo"]}[Data],
    Tipos = Table.TransformColumnTypes(Oro,{{"corrida_key", Int64.Type},{"semilla", Int64.Type}})
in
    Tipos

// ============================== HECHOS =====================================

// ---- fact_venta_detalle  (grano: una fila por línea de pedido) -------------
let
    Origen = Sql.Database(ServidorDW, BaseDW),
    Oro = Origen{[Schema="Oro",Item="fact_venta_detalle"]}[Data],
    Tipos = Table.TransformColumnTypes(Oro,{
        {"venta_detalle_key", Int64.Type}, {"sales_order_id", Int64.Type},
        {"sales_order_detail_id", Int64.Type}, {"fecha_pedido_key", Int64.Type},
        {"fecha_envio_key", Int64.Type}, {"producto_key", Int64.Type},
        {"cliente_key", Int64.Type}, {"territorio_key", Int64.Type},
        {"canal_key", Int64.Type}, {"oferta_key", Int64.Type},
        {"vendedor_key", Int64.Type}, {"estado_pedido_key", Int64.Type},
        {"cantidad", Int64.Type}, {"precio_unitario", type number},
        {"pct_descuento", type number}, {"importe_descuento", type number},
        {"venta_neta", type number}, {"costo_total", type number}, {"margen_bruto", type number}})
in
    Tipos

// ---- fact_venta_pedido  (grano: una fila por pedido) -----------------------
let
    Origen = Sql.Database(ServidorDW, BaseDW),
    Oro = Origen{[Schema="Oro",Item="fact_venta_pedido"]}[Data],
    Tipos = Table.TransformColumnTypes(Oro,{
        {"pedido_key", Int64.Type}, {"sales_order_id", Int64.Type},
        {"fecha_pedido_key", Int64.Type}, {"cliente_key", Int64.Type},
        {"territorio_key", Int64.Type}, {"canal_key", Int64.Type},
        {"num_lineas", Int64.Type}, {"unidades", Int64.Type},
        {"sub_total", type number}, {"impuesto", type number}, {"flete", type number},
        {"total_pedido", type number}, {"dias_envio", Int64.Type}, {"tasa_cambio", type number}})
in
    Tipos

// ---- fact_meta_ventas  (grano: territorio × mes; fuente 2, plan comercial) --
let
    Origen = Sql.Database(ServidorDW, BaseDW),
    Oro = Origen{[Schema="Oro",Item="fact_meta_ventas"]}[Data],
    Tipos = Table.TransformColumnTypes(Oro,{
        {"meta_key", Int64.Type}, {"territorio_key", Int64.Type}, {"fecha_key", Int64.Type},
        {"anio", Int64.Type}, {"mes", Int64.Type},
        {"meta_ingresos", type number}, {"presupuesto_marketing", type number}})
in
    Tipos

// ---- fact_cuota_vendedor ---------------------------------------------------
let
    Origen = Sql.Database(ServidorDW, BaseDW),
    Oro = Origen{[Schema="Oro",Item="fact_cuota_vendedor"]}[Data]
in
    Oro

// ---- fact_inventario_snapshot ---------------------------------------------
let
    Origen = Sql.Database(ServidorDW, BaseDW),
    Oro = Origen{[Schema="Oro",Item="fact_inventario_snapshot"]}[Data]
in
    Oro

// ---- fact_motivo_pedido (hecho sin medidas: motivo × pedido) ---------------
let
    Origen = Sql.Database(ServidorDW, BaseDW),
    Oro = Origen{[Schema="Oro",Item="fact_motivo_pedido"]}[Data]
in
    Oro

// ================== RESULTADOS DE MINERÍA (escritos por Python) =============

// ---- fact_pronostico -------------------------------------------------------
let
    Origen = Sql.Database(ServidorDW, BaseDW),
    Oro = Origen{[Schema="Oro",Item="fact_pronostico"]}[Data],
    Tipos = Table.TransformColumnTypes(Oro,{
        {"pronostico_key", Int64.Type}, {"corrida_key", Int64.Type}, {"fecha_key", Int64.Type},
        {"semana_inicio", type date}, {"yhat", type number}, {"yhat_lo95", type number},
        {"yhat_hi95", type number}, {"y_real", type number}, {"error_abs", type number}})
in
    Tipos

// ---- fact_segmento_producto ------------------------------------------------
let
    Origen = Sql.Database(ServidorDW, BaseDW),
    Oro = Origen{[Schema="Oro",Item="fact_segmento_producto"]}[Data],
    Tipos = Table.TransformColumnTypes(Oro,{
        {"segmento_key", Int64.Type}, {"corrida_key", Int64.Type}, {"producto_key", Int64.Type},
        {"fecha_key", Int64.Type}, {"cluster_id", Int64.Type}, {"unidades_12m", Int64.Type},
        {"venta_neta_12m", type number}, {"margen_pct", type number},
        {"semanas_activas", Int64.Type}, {"cv_demanda", type number},
        {"stock_actual", Int64.Type}, {"demanda_semanal", type number},
        {"cobertura_semanas", type number}, {"punto_reorden_sugerido", Int64.Type}})
in
    Tipos

// ---- fact_score_cliente ----------------------------------------------------
let
    Origen = Sql.Database(ServidorDW, BaseDW),
    Oro = Origen{[Schema="Oro",Item="fact_score_cliente"]}[Data],
    Tipos = Table.TransformColumnTypes(Oro,{
        {"score_key", Int64.Type}, {"corrida_key", Int64.Type}, {"cliente_key", Int64.Type},
        {"fecha_corte_key", Int64.Type}, {"prob_recompra", type number},
        {"clase_predicha", Int64.Type}, {"clase_real", Int64.Type},
        {"recencia_dias", Int64.Type}, {"frecuencia", Int64.Type},
        {"monto", type number}, {"ticket_promedio", type number},
        {"tenure_dias", Int64.Type}, {"hoja_arbol", Int64.Type}})
in
    Tipos

// ======================= VISTAS DE MINERÍA DE ORO ===========================
// Se cargan como tablas de apoyo para las páginas 4, 5 y 6.

// ---- vw_serie_semanal_online (la serie EXACTA que usan Prophet y ARIMA) -----
let
    Origen = Sql.Database(ServidorDW, BaseDW),
    Oro = Origen{[Schema="Oro",Item="vw_serie_semanal_online"]}[Data],
    Tipos = Table.TransformColumnTypes(Oro,{
        {"semana_inicio", type date}, {"venta_neta", type number},
        {"margen_bruto", type number}, {"unidades", Int64.Type},
        {"pedidos", Int64.Type}, {"clientes", Int64.Type}})
in
    Tipos

// ---- vw_cumplimiento_meta (meta vs. real, ya conciliado en Oro) -------------
let
    Origen = Sql.Database(ServidorDW, BaseDW),
    Oro = Origen{[Schema="Oro",Item="vw_cumplimiento_meta"]}[Data],
    Tipos = Table.TransformColumnTypes(Oro,{
        {"territorio_key", Int64.Type}, {"fecha_key", Int64.Type},
        {"anio", Int64.Type}, {"mes", Int64.Type},
        {"meta_ingresos", type number}, {"presupuesto_marketing", type number},
        {"venta_real", type number}, {"margen_real", type number},
        {"cumplimiento", type number}, {"desvio_usd", type number}})
in
    Tipos

// ---- vw_productos_metricas -------------------------------------------------
let
    Origen = Sql.Database(ServidorDW, BaseDW),
    Oro = Origen{[Schema="Oro",Item="vw_productos_metricas"]}[Data]
in
    Oro

// ---- vw_clientes_rfm -------------------------------------------------------
let
    Origen = Sql.Database(ServidorDW, BaseDW),
    Oro = Origen{[Schema="Oro",Item="vw_clientes_rfm"]}[Data]
in
    Oro

// ========================= TABLA DE MEDIDAS =================================
// Cree una tabla vacía llamada "_Medidas" (Inicio -> Especificar datos -> una
// columna dummy -> Cargar) y mueva ahí todas las medidas. Después oculte la
// columna dummy. Así todas las medidas quedan juntas en el panel de campos.
