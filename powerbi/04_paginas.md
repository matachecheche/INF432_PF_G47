# 04 · Especificación de las 6 páginas · Grupo 47

**Edición revisada: cada página va paso a paso**, visual por visual, con nombres reales del
Power BI Desktop en español. Hay que seguir las páginas **en orden** (1 → 6). Las maquetas
de referencia están en `paginas/pagina_N.png`; las cifras exactas en `datos_paginas/*.csv`.

Lienzo: 16:9 (1280×720 px) · título arriba a la izquierda · fila de 5 tarjetas · pie con
«Fuente: capa Oro · INF432_PF_G47».

## Cómo se llama cada cosa en tu Power BI (léelo primero)

1. **El panel de visuales se llama Compilar** (muchas guías lo llaman «Visualizaciones»).
   Bordes derechos: base de datos = **Datos**, dos gráficos = **Compilar**, brocha =
   **Formato**, embudo = **Filtros**. También **Ver → Mostrar paneles → Datos / Compilar / Formato**.
2. **Los iconos no llevan nombre escrito. Posa el ratón 1 segundo**: aparece el Tooltip
   con el nombre exacto («Tarjeta», «Gráfico de áreas»…). Búscalos siempre así.
3. **«Columnas» = barras verticales · «Barras» = barras horizontales.**
4. **Regla del espacio vacío:** clic en un espacio vacío del lienzo antes de insertar cada visual.
5. **Ctrl+C / Ctrl+V** duplican un visual configurado: solo cambias la medida (quita la X del campo).
6. **_Medidas[Dummy]** nunca se usa en un visual.
7. Cada visual se configura arrastrando campos a la derecha del panel Compilar: **Eje X / Eje Y / Leyenda / Valores / Detalle / Campos**.
8. **Segmentadores** = icono **Segmentación de datos** (embudo dentro de un rectángulo).
9. **Filtros por visual** en **Filtros → «Filtros de este objeto visual»** (Tipo de filtro
   **N superior** = Top N); **filtros de página** en **«Filtros de esta página»**.
   Siempre pulsa **Aplicar filtro**.

## Antes de empezar (pre-requisitos, §5.7–5.13 del manual)

- [ ] 26 consultas cargadas (sin duplicados «Oro …»), parámetros ServidorDW/BaseDW.
- [ ] `dim_fecha` marcada como tabla de fechas (columna `fecha`).
- [ ] 31 relaciones; una única inactiva (`fact_venta_detalle[fecha_envio_key]`).
- [ ] 24 medidas + 4 auxiliares en `_Medidas` (icono fx).
- [ ] Claves `*_key` de los hechos ocultas; `dim_fecha[nombre_mes]` ordenado por `mes`.

## Medidas nuevas (ya están en `powerbi/03_medidas_DAX.dax`, medidas 25–35)

Créalas en `_Medidas` igual que las demás (§5.11). También están aquí para consulta:

| Medida | DAX | Pág. |
|---|---|---|
| Productos con Venta | `Productos con Venta = DISTINCTCOUNT ( fact_venta_detalle[producto_key] )` | 2 |
| Top 20 % | `Top 20 % = VAR Top20 = TOPN ( 20, ADDCOLUMNS ( VALUES ( fact_venta_detalle[producto_key] ), "v", CALCULATE ( [Venta Neta] ) ), [v], DESC ) RETURN DIVIDE ( SUMX ( Top20, [v] ), [Venta Neta] )` | 2 |
| Exceso de Stock | `Exceso de Stock = CALCULATE ( DISTINCTCOUNT ( fact_segmento_producto[producto_key] ), fact_segmento_producto[cobertura_semanas] > 26 )` | 2 |
| Clientes | `Clientes = DISTINCTCOUNT ( vw_clientes_rfm[cliente_key] )` | 3 |
| Valor Medio | `Valor Medio = AVERAGE ( vw_clientes_rfm[monto] )` | 3 |
| Recencia Mediana | `Recencia Mediana = MEDIAN ( vw_clientes_rfm[recencia_dias] )` | 3 |
| % Recurrentes | `% Recurrentes = VAR R = CALCULATE ( COUNTROWS ( vw_clientes_rfm ), vw_clientes_rfm[frecuencia] >= 2 ) RETURN DIVIDE ( R, COUNTROWS ( vw_clientes_rfm ) )` | 3 |
| Países | `Países = DISTINCTCOUNT ( vw_clientes_rfm[pais] )` | 3 |
| Semanas Serie | `Semanas Serie = DISTINCTCOUNT ( vw_serie_semanal_online[semana_inicio] )` | 4 |
| Productos Segmentados | `Productos Segmentados = DISTINCTCOUNT ( fact_segmento_producto[producto_key] )` | 6 |
| Clientes con Score | `Clientes con Score = COUNTROWS ( fact_score_cliente )` | 6 |

---

## Página 1 · Resumen gerencial  → D1 y D2

**Pregunta:** ¿cómo va el negocio y qué debe decidir la gerencia esta semana?
Pestaña: `1 · Resumen gerencial` · Título: «Resumen gerencial · D1 y D2»

1. Renombra la pestaña (doble clic) y pon el título (Insertar → Cuadro de texto, 20 pt negrita).
2. **5 tarjetas** (clic en vacío → icono **Tarjeta** → `_Medidas` → medida):
   `Venta Neta` → **109 846 381** · `Margen %` → **8,53 %** · `Pedidos` → **31 465** · `Clientes con Compra` → **19 119** · `Cumplimiento Meta %` → **139,9 %**.
3. **Gráfico de áreas** (tooltip «Gráfico de áreas»): Eje X `dim_fecha[mes_inicio]` · Valores `Venta Neta`.
4. **Gráfico de barras agrupadas** (barras horizontales): Eje Y `dim_territorio[territory_name]` · Eje X `Venta Neta` ·
   Filtro (embudo): «Filtros de este objeto visual» → N superior = **10**, por `Venta Neta` → **Aplicar filtro**.
5. **Gráfico de anillos**: Leyenda `dim_canal[canal_corto]` · Valores `Venta Neta` → Online **26,7 %** · Revendedor **73,3 %**.
6. **Gráfico de columnas apiladas**: Eje X `dim_territorio[zona_comercial]` · Valores `Venta Neta` y `Margen Bruto`.
7. **Gráfico de columnas agrupadas**: Eje X `dim_producto[categoria]` · Valores `Venta Neta`.
8. **Segmentación de datos** ×3: `dim_fecha[anio]` · `dim_canal[canal_corto]` · `dim_territorio[zona_comercial]`.
9. Pie (Cuadro de texto): «Fuente: capa Oro · INF432_PF_G47».

**Verificar contra:** `datos_paginas/p1_ventas_mes_canal_territorio.csv` → Venta 109 846 381 · margen 9 371 904.

## Página 2 · Tiempo y producto  → D4

**Pregunta:** ¿qué se vende, cuándo, y qué productos sostienen el ingreso?
Pestaña: `2 · Tiempo y producto` · Título: «Tiempo y producto · D4»

1. «+» → doble clic → `2 · Tiempo y producto`. Título: «Tiempo y producto · D4».
2. **5 tarjetas**: `Productos con Venta` · `Top 20 %` · `Margen %` · `Productos Quiebre Inminente` (**53**) · `Exceso de Stock` (**72**).
3. **Gráfico de líneas**: Eje X `dim_fecha[mes_inicio]` · Leyenda `dim_producto[categoria]` · Valores `Venta Neta`.
4. **Gráfico de barras agrupadas**: Eje Y `vw_productos_metricas[product_name]` · Eje X `venta_neta_12m` ·
   Filtro N superior = **10** por suma de `venta_neta_12m`.
5. **Gráfico de columnas agrupadas**: Eje X `dim_fecha[mes]` (1–12) · Valores `Venta Neta`.
6. **Tabla**: `product_number` · `product_name` · `categoria` · `unidades_12m` · `venta_neta_12m` · `margen_pct` · `cobertura_semanas`.
7. **Segmentación de datos** ×3: `dim_producto[categoria]` · `dim_producto[subcategoria]` · `dim_fecha[anio]`.

**Verificar contra:** `datos_paginas/p2_productos.csv` → Bikes 42 750 976 · 53 en quiebre.

## Página 3 · Clientes y geografía  → D3

**Pregunta:** ¿quién compra, dónde y con qué valor?
Pestaña: `3 · Clientes y geografía` · Título: «Clientes y geografía · D3»

1. «+» → doble clic → `3 · Clientes y geografía`. Título: «Clientes y geografía · D3».
2. **5 tarjetas**: `Clientes` (**19 119**) · `Valor Medio` · `Recencia Mediana` · `% Recurrentes` · `Países`.
3. **Gráfico de barras agrupadas**: `vw_clientes_rfm[pais]` × suma de `monto`.
4. **Dispersión**: Eje X `recencia_dias` · Eje Y `monto` · Detalle `account_number`.
5. **Gráfico de columnas agrupadas**: Eje X = grupo sobre `monto` (clic derecho → Nuevo grupo → Intervalo → tamaño **250 000**) · Valores: suma de `monto`.
6. **Gráfico de columnas agrupadas**: Eje X `vw_clientes_rfm[tipo_cliente]` · Valores: `Clientes`.
7. **Segmentación de datos** ×3: `vw_clientes_rfm[pais]` · `dim_territorio[zona_comercial]` · `vw_clientes_rfm[tipo_cliente]`.

**Verificar contra:** `datos_paginas/p3_clientes_rfm.csv` → 19 119 clientes con compra.

## Página 4 · Pronóstico  → D1

**Pregunta:** ¿cuánto se espera vender en las próximas 8 semanas y con qué margen de error?
Pestaña: `4 · Pronóstico` · Título: «Pronóstico de ventas · D1»

**Filtro de página:** Filtros → «Filtros de esta página» → `fact_pronostico[corrida_key]` = corrida elegida (`PROPHET_v1_G47` o la vigente en `dim_corrida_modelo`), tipo Básico.

1. «+» → doble clic → `4 · Pronóstico`. Título: «Pronóstico de ventas · D1». Aplica el filtro de página.
2. **5 tarjetas**: `Semanas Serie` (**155**) · `MAPE Prueba %` (**8,21 %**) · `Pronostico 8 Semanas` (**3 846 107**) · `Pronostico Piso 95` (**3 477 571**) · `Pronostico Techo 95` (**4 236 082**).
3. **Gráfico de líneas**: Eje X `fact_pronostico[semana_inicio]` · Leyenda `modelo` · Valores `yhat`, `yhat_lo95`, `yhat_hi95` (las del intervalo en línea punteada clara).
4. **Gráfico de líneas** (historia): Eje X `vw_serie_semanal_online[semana_inicio]` · Valores `venta_neta`.
5. **Gráfico de barras agrupadas**: Eje Y `modelo` · Eje X `MAPE Prueba %` · Filtro del visual: `tipo = PRUEBA`.
6. **Tabla**: `modelo` · `MAPE Prueba %` · `Cobertura Intervalo 95 %`.
7. **Tarjeta destacada** (más grande, fondo de color): `Reserva Reposicion USD` (**389 976**).

**Banda del intervalo:** líneas yhat en punteado y color claro para piso/techo, las tres en el mismo visual; o áreas apiladas piso + (techo − piso) con piso transparente.
**Verificar contra:** `datos_paginas/p4_pronosticos.csv` → Prophet 8,21 % · 3 846 107 a 8 semanas.

> Esta página es la prueba visible de que el pronóstico **vive en el DW**: si se
> vuelve a ejecutar el notebook y se refresca, los números cambian solos.

## Página 5 · Cumplimiento del plan comercial  → D2

**Pregunta:** ¿qué territorios no llegan a la meta y dónde reforzar?
Pestaña: `5 · Cumplimiento de meta` · Título: «Cumplimiento del plan comercial · D2»

1. «+» → doble clic → `5 · Cumplimiento de meta`. Título: «Cumplimiento del plan comercial · D2».
2. **5 tarjetas**: `Meta Ingresos` (**35 750 000**) · `Venta Neta` · `Cumplimiento Meta %` (**139,9 %**) · `Territorios Bajo Meta` · `Presupuesto Marketing`.
3. **Gráfico de líneas**: Eje X `vw_cumplimiento_meta[anio_mes]` · Valores `venta_real` y `meta_ingresos`.
4. **Gráfico de barras agrupadas**: `territory_name` × `cumplimiento` · Formato condicional rojo < 1 (Formato → Elementos de celda → Color de fuente → fx → Reglas).
5. **Gráfico de columnas agrupadas**: Eje X `zona_comercial` · Valores `venta_real` y `meta_ingresos`.
6. **Tabla**: `territory_name` · `anio_mes` · `meta_ingresos` · `venta_real` · `cumplimiento` · `Semaforo Meta`.
7. **Segmentación de datos** ×3: `zona_comercial` · `territory_name` · `anio_mes`.

**Verificar contra:** `datos_paginas/p5_cumplimiento.csv` → meta 35 750 000 · cumplimiento 139,9 %.

## Página 6 · Resultados de minería (segmentos y recompra)  → D3 y D4

**Pregunta:** ¿qué política aplicar a cada grupo de productos y a quién contactar primero?
Pestaña: `6 · Segmentos y recompra` · Título: «Segmentos y recompra · D3 y D4»

1. «+» → doble clic → `6 · Segmentos y recompra`. Título: «Segmentos y recompra · D3 y D4».
2. **5 tarjetas**: `Productos Segmentados` (**207**) · `Clientes con Score` (**5 909**) · `Lift Recompra` · `Prob Recompra Media` · una con las cifras del informe para el 1er decil (lift **3,14** · captura **64,3 %**) vía Cuadro de texto. Los **4 segmentos** se ven en el gráfico siguiente.
3. **Gráfico de columnas y líneas**: Eje X `fact_segmento_producto[etiqueta_segmento]` · Columna (eje izquierdo): `venta_neta_12m` · Línea (eje derecho): `margen_pct`.
4. **Gráfico de columnas agrupadas**: Eje X = grupo sobre `prob_recompra` (clic derecho → Nuevo grupo → Intervalo → **0,1**) · Valores `Tasa Recompra Real`.
5. **Gráfico de barras agrupadas**: Eje Y `etiqueta_segmento` · Eje X `Cobertura Mediana Semanas`.
6. **Gráfico de columnas agrupadas** (histograma): Eje X = grupo `prob_recompra` con intervalo **0,05** · Valores: recuento de clientes.
7. **Tabla**: `account_number` · `prob_recompra` · `Tramo Campaña` · `recencia_dias` · `monto`; ordenar por `prob_recompra` descendente.
8. **Segmentación de datos** ×3: `dim_corrida_modelo[codigo_corrida]` · `etiqueta_segmento` · `Tramo Campaña`.

**Verificar contra:** `datos_paginas/p6_segmentos.csv` y `p6_scores.csv` → 4 segmentos · 207 productos · 5 909 scores.

**Segmentadores:** corrida, segmento, tramo.

## Sincronizar segmentadores entre páginas

**Ver → Sincronización de segmentaciones**: marca en qué páginas aplica cada
segmentador (año, canal, zona). Evita filtrar página por página en la defensa.

## Comprobación final

1. `Archivo → Guardar como` → `powerbi\INF432_PF_G47_Informes.pbix`.
2. `Archivo → Exportar → Exportar a PDF` → reemplaza `powerbi/INF432_PF_G47_Informes.pdf`.
3. Las 6 páginas deben coincidir con `paginas/pagina_N.png` y los CSV de `datos_paginas/`.
