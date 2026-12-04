# 04 · Especificación de las 6 páginas · Grupo 47

Cada página indica: decisión que apoya, visuales exactos, campos, filtros y la
medida DAX que usa. Las maquetas de referencia están en `paginas/pagina_N.png`
(dibujadas con los datos reales de la capa Oro) y las cifras exactas en
`datos_paginas/*.csv`.

Formato común: lienzo 16:9 (1280×720 px), título arriba a la izquierda,
fila de 5 tarjetas KPI, y pie con «Fuente: capa Oro · INF432_PF_G47».

---

## Página 1 · Resumen gerencial  → D1 y D2

**Pregunta:** ¿cómo va el negocio y qué debe decidir la gerencia esta semana?

| Visual | Campos | Medida |
|---|---|---|
| 5 tarjetas | — | `Venta Neta`, `Margen %`, `Pedidos`, `Clientes con Compra`, `Cumplimiento Meta %` |
| Gráfico de áreas | Eje: `dim_fecha[mes_inicio]` · Valor: `Venta Neta` | `Venta Neta` |
| Barras horizontales | Eje: `dim_territorio[territory_name]` · Valor: `Venta Neta` · Top 10 | `Venta Neta` |
| Anillo | Leyenda: `dim_canal[canal_corto]` · Valor: `Venta Neta` | `Venta Neta` |
| Columnas apiladas | Eje: `dim_territorio[zona_comercial]` · Valores: `Venta Neta`, `Margen Bruto` | ambas |
| Columnas | Eje: `dim_producto[categoria]` · Valor: `Venta Neta` | `Venta Neta` |

**Segmentadores:** año (`dim_fecha[anio]`), canal, zona comercial.
**Verificar contra:** `datos_paginas/p1_ventas_mes_canal_territorio.csv`.

---

## Página 2 · Tiempo y producto  → D4

**Pregunta:** ¿qué se vende, cuándo, y qué productos sostienen el ingreso?

| Visual | Campos | Medida |
|---|---|---|
| 5 tarjetas | — | productos con venta, % del top 20 %, `Margen %`, `Productos Quiebre Inminente`, exceso de stock |
| Líneas | Eje: `dim_fecha[mes_inicio]` · Leyenda: `dim_producto[categoria]` | `Venta Neta` |
| Barras horizontales | `vw_productos_metricas[product_name]` Top 10 por `venta_neta_12m` | — |
| Línea (Pareto) | `vw_productos_metricas` ordenado por venta, % acumulado | columna calculada o medida |
| Columnas | Eje: `dim_fecha[mes]` (1–12) | `Venta Neta` |
| Tabla detalle | `product_number`, `product_name`, `categoria`, `unidades_12m`, `venta_neta_12m`, `margen_pct`, `cobertura_semanas` | — |

**Segmentadores:** categoría, subcategoría, año.
**Verificar contra:** `datos_paginas/p2_productos.csv`.

---

## Página 3 · Clientes y geografía  → D3

**Pregunta:** ¿quién compra, dónde y con qué valor?

| Visual | Campos |
|---|---|
| 5 tarjetas | clientes, valor medio, recencia mediana, % recurrentes, países |
| Barras horizontales | `vw_clientes_rfm[pais]` × suma de `monto` |
| Dispersión | X: `recencia_dias` · Y: `monto` · Detalle: `account_number` |
| Columnas | decil de valor × suma de `monto` |
| Columnas | `tipo_cliente` × conteo de clientes |
| Mapa (opcional) | `pais` × `monto` |

**Segmentadores:** país, territorio, tipo de cliente.
**Verificar contra:** `datos_paginas/p3_clientes_rfm.csv`.

---

## Página 4 · Pronóstico  → D1

**Pregunta:** ¿cuánto se espera vender en las próximas 8 semanas y con qué margen de error?

| Visual | Campos | Medida |
|---|---|---|
| 5 tarjetas | — | semanas de la serie, MAPE del elegido, `Pronostico 8 Semanas`, `Pronostico Piso 95`, `Pronostico Techo 95` |
| Líneas con banda | Eje: `fact_pronostico[semana_inicio]` · Leyenda: `modelo` · Valor: `yhat` · banda: `yhat_lo95`/`yhat_hi95` · serie real: `vw_serie_semanal_online[venta_neta]` | — |
| Barras horizontales | `modelo` × `MAPE Prueba %` (filtrado `tipo = "PRUEBA"`) | `MAPE Prueba %` |
| Tabla | `modelo`, RMSE, MAPE, `Cobertura Intervalo 95 %` | ambas |
| Tarjeta destacada | `Reserva Reposicion USD` | `Reserva Reposicion USD` |

**Filtros de página:** `fact_pronostico[corrida_key]` = la corrida vigente
(`PROPHET_v1_G47`, `ARIMA_v1_G47`, `REF_MM4_G47`, `REF_SNAIVE52_G47`).
**Verificar contra:** `datos_paginas/p4_pronosticos.csv`.

> Esta página es la prueba visible de que el pronóstico **vive en el DW**: si se
> vuelve a ejecutar el notebook y se refresca, los números cambian solos.

---

## Página 5 · Cumplimiento del plan comercial  → D2

**Pregunta:** ¿qué territorios no llegan a la meta y dónde reforzar?

| Visual | Campos | Medida |
|---|---|---|
| 5 tarjetas | — | `Meta Ingresos`, venta real, `Cumplimiento Meta %`, `Territorios Bajo Meta`, `Presupuesto Marketing` |
| Líneas | Eje: `vw_cumplimiento_meta[anio_mes]` · Valores: `meta_ingresos`, `venta_real` | — |
| Barras horizontales | `territory_name` × `cumplimiento` con formato condicional (rojo < 100 %) | — |
| Columnas agrupadas | `zona_comercial` × meta y real | — |
| Tabla | `territory_name`, `anio_mes`, `meta_ingresos`, `venta_real`, `cumplimiento`, `Semaforo Meta` | `Semaforo Meta` |

**Segmentadores:** zona comercial, territorio, año-mes.
**Verificar contra:** `datos_paginas/p5_cumplimiento.csv`.

---

## Página 6 · Resultados de minería (segmentos y recompra)  → D3 y D4

**Pregunta:** ¿qué política aplicar a cada grupo de productos y a quién contactar primero?

| Visual | Campos | Medida |
|---|---|---|
| 5 tarjetas | — | segmentos, productos segmentados, clientes con score, lift del 1er decil, captura del top 30 % |
| Columnas + línea | Eje: `fact_segmento_producto[etiqueta_segmento]` · Columna: `venta_neta_12m` · Línea: `margen_pct` | — |
| Columnas | decil de probabilidad × tasa de recompra real, con línea de base | `Tasa Recompra Real`, `Lift Recompra` |
| Barras horizontales | `etiqueta_segmento` × `Cobertura Mediana Semanas` | `Cobertura Mediana Semanas` |
| Histograma | `fact_score_cliente[prob_recompra]` (agrupado en bins de 0,05) | — |
| Tabla de trabajo | `account_number`, `prob_recompra`, `Tramo Campaña`, `recencia_dias`, `monto` | `Tramo Campaña` |

**Segmentadores:** corrida (`dim_corrida_modelo[codigo_corrida]`), segmento, tramo de campaña.
**Verificar contra:** `datos_paginas/p6_segmentos.csv` y `p6_scores.csv`.

---

## Lista de comprobación antes de exportar

- [ ] Las 6 páginas existen y cada una dice qué decisión apoya.
- [ ] Ninguna consulta toca Bronce, Plata ni archivos.
- [ ] `dim_fecha` está marcada como tabla de fechas.
- [ ] Las 24 medidas están en `_Medidas` y con formato correcto.
- [ ] Los KPI coinciden con `datos_paginas/*.csv`.
- [ ] Guardado como `INF432_PF_G47_Informes.pbix` y exportado a PDF.
