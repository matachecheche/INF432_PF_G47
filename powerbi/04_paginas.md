# 04 · Especificación de las 6 páginas · Grupo 47

**Edición revisada con nombres reales del Power BI en español.** Cada página indica:
decisión que apoya, visuales exactos, campos, filtros y la medida DAX que usa.
Las maquetas de referencia están en `paginas/pagina_N.png` (dibujadas con los datos reales de la capa Oro) y las cifras exactas en `datos_paginas/*.csv`.

Lienzo: 16:9 (1280×720 px) · título arriba a la izquierda · fila de 5 tarjetas KPI · pie con «Fuente: capa Oro · INF432_PF_G47».

## Cómo se llama cada cosa en tu Power BI (léelo primero)

1. **El panel de visuales se llama Compilar** (muchas guías lo llaman «Visualizaciones»).
   En el borde derecho hay una tirita de iconos que abre/cierra paneles: base de datos =
   **Datos**, dos gráficos = **Compilar**, brocha = **Formato**, embudo = **Filtros**.
   También en **Ver → Mostrar paneles**: botones **Datos / Compilar / Formato**.
2. **Los iconos no llevan nombre escrito. Posa el ratón 1 segundo** y aparece el
   Tooltip con el nombre exacto («Tarjeta», «Gráfico de áreas», …). Busca siempre así.
3. **«Columnas» = barras verticales · «Barras» = barras horizontales.**
   - `Gráfico de columnas agrupadas` / `agrupadas apiladas` → verticales
   - `Gráfico de barras agrupadas` → horizontales (las "barras horizontales" del manual)
4. **Regla del espacio vacío:** antes de insertar cualquier visual, haz clic en un
   espacio vacío del lienzo. Si otro visual queda seleccionado, lo nuevo se le añade a él.
5. **Copiar = Ctrl+C, pegar = Ctrl+V** (visuales, incluidas tarjetas). Para mover o
   redimensionar: arrastra el interior o las esquinas del marco del visual.
6. **_Medidas[Dummy]** nunca se usa en un visual. Existe solo para que la tabla no esté vacía.
7. **Ocultar claves:** clic en la columna en el panel Datos → pestaña **Herramientas de
   columnas** → **Está oculta → Sí** (o clic derecho → Ocultar).
8. **Segmentadores** = icono **Segmentación de datos** (embudo dentro de un rectángulo).
9. Los **Filtros** de cada visual viven en el panel **Filtros**, sección
   **«Filtros de este objeto visual»**; los de toda la página en **«Filtros de esta página»**.
   Tipo de filtro **N superior** = Top N; siempre **Aplicar filtro** después.

## Antes de empezar (pre-requisitos, 5.7–5.13 del manual)

- [ ] 26 consultas cargadas (sin duplicados «Oro …»), parámetros ServidorDW/BaseDW.
- [ ] `dim_fecha` marcada como tabla de fechas (columna `fecha`).
- [ ] 31 relaciones; una única inactiva (`fact_venta_detalle[fecha_envio_key]`).
- [ ] 24 medidas + 4 auxiliares en `_Medidas` (icono fx).
- [ ] Claves `*_key` de los hechos ocultas; `dim_fecha[nombre_mes]` ordenado por `mes`.
- [ ] 3 columnas calculadas creadas (Es Modelo Elegido · Tramo Campaña · Riesgo Inventario).

## Página 1 · Resumen gerencial  → D1 y D2

**Pregunta:** ¿cómo va el negocio y qué debe decidir la gerencia esta semana?
Pestaña: `1 · Resumen gerencial` · Título: «Resumen gerencial · D1 y D2»

| # | Visual (tooltip exacto) | Configuración |
|---|---|---|
| 1 | **Tarjeta** ×5 | `Venta Neta` → **109 846 381** · `Margen %` → **8,53 %** · `Pedidos` → **31 465** · `Clientes con Compra` → **19 119** · `Cumplimiento Meta %` → **139,9 %** |
| 2 | **Gráfico de áreas** | Eje X: `dim_fecha[mes_inicio]` · Valores: `Venta Neta` (montaña rellena; tooltip «Gráfico de áreas») |
| 3 | **Gráfico de barras agrupadas** | Eje Y: `dim_territorio[territory_name]` · Eje X: `Venta Neta` · Filtro: tipo **N superior = 10**, por **Venta Neta**, **Aplicar filtro** |
| 4 | **Gráfico de anillos** | Leyenda: `dim_canal[canal_corto]` · Valores: `Venta Neta` → Online **26,7 %** · Revendedor **73,3 %** |
| 5 | **Gráfico de columnas apiladas** | Eje X: `dim_territorio[zona_comercial]` · Valores: `Venta Neta` y `Margen Bruto` |
| 6 | **Gráfico de columnas agrupadas** | Eje X: `dim_producto[categoria]` · Valores: `Venta Neta` |
| 7 | **Segmentación de datos** ×3 | `dim_fecha[anio]` · `dim_canal[canal_corto]` · `dim_territorio[zona_comercial]` |
| 8 | Pie (Cuadro de texto) | «Fuente: capa Oro · INF432_PF_G47» |

**Segmentadores:** año, canal, zona comercial.
**Verificar contra:** `datos_paginas/p1_ventas_mes_canal_territorio.csv` → Venta 109 846 381 · margen 9 371 904.

## Página 2 · Tiempo y producto  → D4

**Pregunta:** ¿qué se vende, cuándo, y qué productos sostienen el ingreso?
Pestaña: `2 · Tiempo y producto` · Título: «Tiempo y producto · D4»

| # | Visual (tooltip exacto) | Configuración |
|---|---|---|
| 1 | **Tarjeta** ×5 | productos con venta · % del top 20 % · `Margen %` · «Productos Quiebre Inminente» (**53**) · exceso de stock (**72**) |
| 2 | **Gráfico de líneas** | Eje X: `dim_fecha[mes_inicio]` · Leyenda: `dim_producto[categoria]` · Valores: `Venta Neta` |
| 3 | **Gráfico de barras agrupadas** | `vw_productos_metricas[product_name]`, **N superior 10** por `venta_neta_12m` (suma) |
| 4 | **Pareto** (columnas + línea, opcional) | Eje X: product_name ordenado por venta descendente · Valores: % acumulado |
| 5 | **Gráfico de columnas agrupadas** | Eje X: `dim_fecha[mes]` (1–12) · Valores: `Venta Neta` |
| 6 | **Tabla** | product_number · product_name · categoria · unidades_12m · venta_neta_12m · margen_pct · cobertura_semanas |
| 7 | **Segmentación de datos** ×3 | categoría · subcategoría · año |

**Verificar contra:** `datos_paginas/p2_productos.csv` → Bikes 42 750 976 · 53 en quiebre.

## Página 3 · Clientes y geografía  → D3

**Pregunta:** ¿quién compra, dónde y con qué valor?
Pestaña: `3 · Clientes y geografía` · Título: «Clientes y geografía · D3»

| # | Visual (tooltip exacto) | Configuración |
|---|---|---|
| 1 | **Tarjeta** ×5 | clientes (**19 119**) · valor medio · recencia mediana · % recurrentes · países |
| 2 | **Gráfico de barras agrupadas** | `vw_clientes_rfm[pais]` × suma de `monto` |
| 3 | **Dispersión** | Eje X: `recencia_dias` · Eje Y: `monto` · Detalle: `account_number` |
| 4 | **Gráfico de columnas agrupadas** | decil de valor × suma de `monto` |
| 5 | **Gráfico de columnas agrupadas** | `tipo_cliente` × conteo de clientes |
| 6 | **Segmentación de datos** ×3 | país · territorio · tipo de cliente |

**Verificar contra:** `datos_paginas/p3_clientes_rfm.csv` → 19 119 clientes con compra.

## Página 4 · Pronóstico  → D1

**Pregunta:** ¿cuánto se espera vender en las próximas 8 semanas y con qué margen de error?
Pestaña: `4 · Pronóstico` · Título: «Pronóstico de ventas · D1»

**Filtro de página:** panel Filtros → «Filtros de esta página» → `fact_pronostico[corrida_key]` = corrida elegida (`PROPHET_v1_G47` o la vigente en `dim_corrida_modelo`), tipo Básico.

| # | Visual (tooltip exacto) | Configuración |
|---|---|---|
| 1 | **Tarjeta** ×5 | semanas de la serie (**155**) · «MAPE Prueba %» del elegido (**8,21 %**) · «Pronostico 8 Semanas» (**3 846 107**) · «Pronostico Piso 95» (**3 477 571**) · «Pronostico Techo 95» (**4 236 082**) |
| 2 | **Gráfico de líneas** | Eje X: `fact_pronostico[semana_inicio]` · Leyenda: `modelo` · Valores: `yhat`, `yhat_lo95`, `yhat_hi95` |
| 3 | **Gráfico de líneas** (historia) | Eje X: `vw_serie_semanal_online[semana_inicio]` · Valores: `venta_neta` |
| 4 | **Gráfico de barras agrupadas** | Eje Y: `modelo` · Eje X: `MAPE Prueba %` · Filtro del visual: `tipo = "PRUEBA"` |
| 5 | **Tabla** | modelo · `MAPE Prueba %` · `Cobertura Intervalo 95 %` |
| 6 | **Tarjeta** destacada (mayor) | `Reserva Reposicion USD` (**389 976**), con fondo de color |

**Banda del intervalo (truco):** líneas yhat punteadas y claras para piso/techo; las tres series en el mismo visual. Alternativa: áreas apiladas piso + (techo − piso) con piso transparente.
**Verificar contra:** `datos_paginas/p4_pronosticos.csv` → Prophet 8,21 % · 3 846 107 a 8 semanas.

> Esta página es la prueba visible de que el pronóstico **vive en el DW**: si se
> vuelve a ejecutar el notebook y se refresca, los números cambian solos.

## Página 5 · Cumplimiento del plan comercial  → D2

**Pregunta:** ¿qué territorios no llegan a la meta y dónde reforzar?
Pestaña: `5 · Cumplimiento de meta` · Título: «Cumplimiento del plan comercial · D2»

| # | Visual (tooltip exacto) | Configuración |
|---|---|---|
| 1 | **Tarjeta** ×5 | `Meta Ingresos` (**35 750 000**) · venta real · `Cumplimiento Meta %` (**139,9 %**) · `Territorios Bajo Meta` · `Presupuesto Marketing` |
| 2 | **Gráfico de líneas** | Eje X: `vw_cumplimiento_meta[anio_mes]` · Valores: `meta_ingresos` y `venta_real` |
| 3 | **Gráfico de barras agrupadas** | `territory_name` × `cumplimiento` · Formato condicional: rojo si < 1 (Formato → Elementos de celda → fx → Reglas) |
| 4 | **Gráfico de columnas agrupadas** | Eje X: `zona_comercial` · Valores: `meta_ingresos` y `venta_real` |
| 5 | **Tabla** | territory_name · anio_mes · meta_ingresos · venta_real · cumplimiento · `Semaforo Meta` |
| 6 | **Segmentación de datos** ×3 | zona comercial · territorio · año-mes |

**Verificar contra:** `datos_paginas/p5_cumplimiento.csv` → meta 35 750 000 · cumplimiento 139,9 %.

## Página 6 · Resultados de minería (segmentos y recompra)  → D3 y D4

**Pregunta:** ¿qué política aplicar a cada grupo de productos y a quién contactar primero?
Pestaña: `6 · Segmentos y recompra` · Título: «Segmentos y recompra · D3 y D4»

| # | Visual (tooltip exacto) | Configuración |
|---|---|---|
| 1 | **Tarjeta** ×5 | segmentos (**4**) · productos segmentados (**207**) · clientes con score (**5 909**) · lift del 1er decil (**3,14**) · captura del top 30 % (**64,3 %**) |
| 2 | **Gráfico de columnas y líneas** | Eje X: `fact_segmento_producto[etiqueta_segmento]` · Columna: `venta_neta_12m` · Línea: `margen_pct` |
| 3 | **Gráfico de columnas agrupadas** | decil de probabilidad × `Tasa Recompra Real` (con `Lift Recompra` en el título/leyenda) |
| 4 | **Gráfico de barras agrupadas** | Eje Y: `etiqueta_segmento` · Eje X: `Cobertura Mediana Semanas` |
| 5 | **Gráfico de columnas agrupadas** (histograma) | `fact_score_cliente[prob_recompra]` en intervalos de 0,05 (ver abajo) · Valores: recuento |
| 6 | **Tabla** | account_number · prob_recompra · `Tramo Campaña` · recencia_dias · monto (ordenar por prob_recompra desc) |
| 7 | **Segmentación de datos** ×3 | corrida (`dim_corrida_modelo[codigo_corrida]`) · segmento · tramo de campaña |

**Histograma:** clic derecho sobre `prob_recompra` en el panel Datos → **Nuevo grupo** → Tipo: **Intervalo** → Tamaño del intervalo: **0,05** → Aceptar. Usa la columna creada como Eje y recuento de clientes como Valor.
**Verificar contra:** `datos_paginas/p6_segmentos.csv` y `p6_scores.csv` → 4 segmentos · 207 productos · 5 909 scores.

**Segmentadores:** corrida, segmento, tramo.

## Sincronizar segmentadores entre páginas

**Ver → Sincronización de segmentaciones**: marca en qué páginas aplica cada
segmentador (año, canal, zona). Evita filtrar página por página en la defensa.

## Comprobación final

1. `Archivo → Guardar como` → `powerbi\INF432_PF_G47_Informes.pbix`.
2. `Archivo → Exportar → Exportar a PDF` → reemplaza `powerbi/INF432_PF_G47_Informes.pdf`.
3. Las 6 páginas deben coincidir con `paginas/pagina_N.png` y los CSV de `datos_paginas/`.
