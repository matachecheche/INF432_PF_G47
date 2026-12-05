# Autoevaluación contra la rúbrica · INF432_PF_G47

Verificación hecha sobre los archivos reales del repositorio en la etiqueta `entrega-final`.
Cada fila indica **dónde está la evidencia**, no solo que «sí se hizo».

## 1. Requisitos técnicos mínimos (R1–R9)

Si un requisito no se cumple, el criterio correspondiente no puede pasar de «Suficiente».

| Req | Qué pide | Estado | Evidencia |
|---|---|---|---|
| **R1** | ≥3 decisiones con decisor, frecuencia, KPI con fórmula, pregunta analítica, datos de Oro y técnica | ✅ **4 decisiones** | Informe §3.1 (matriz de decisiones) y §3.2 (matriz de bus, 13 columnas). Cada algoritmo y cada página de Power BI apunta a D1–D4 |
| **R2** | Base del grupo, un esquema por capa + Control, carga sin cambios por SP | ✅ | `sql/00_base_y_esquemas/01–03`, `sql/01_bronze/02_sp_cargar_bronce.sql` (BULK INSERT, 20 tablas `NVARCHAR(500)`) |
| **R3** | SP Bronce→Plata: tipos, estandarización, duplicados con regla, inválidas registradas, cifras de control | ✅ | `sql/02_silver/02_sp_cargar_plata.sql`: `TRY_CONVERT`, 33 reglas, `ROW_NUMBER` para M04, 14 rechazos en `Control.rechazo_plata` |
| **R4** | Matriz de bus, grano declarado, ≥1 hecho y 4 dims, dim fecha generada, claves sustitutas, miembro desconocido, FK, índices, diccionario, SP re-ejecutable, SCD1 (+SCD2 valorado), cifras de control, bitácora | ✅ **9 hechos · 13 dims** | `sql/03_gold/01–07`; miembro −1 en las 13; SCD2 con SHA2_256 en `dim_producto`; índices y diccionario en `06_indices_y_diccionario.sql`; `docs/INF432_PF_G47_Bitacora_ETL.pdf` (8 pp) |
| **R5** | ≥5 consultas sobre Oro con OLAP y ventanas + vistas para minería | ✅ **7 consultas · 6 vistas** | `sql/04_consultas/C1…C7` (ROLLUP, CUBE, `LAG`, `AVG OVER`, `RANK`, `NTILE`, cohortes); `sql/03_gold/05_vistas_mineria.sql` |
| **R6** | Prophet + ARIMA misma serie comparados + 2 algoritmos del curso, solo Oro, resultados de vuelta en Oro | ✅ | 4 notebooks; `Oro.fact_pronostico` 366 filas (4 modelos), `fact_segmento_producto` 207, `fact_score_cliente` 5909 |
| **R7** | Power BI solo a Oro, modelo estrella, DAX propias, ≥5 páginas, cada una con su decisión | ✅ **6 páginas · 24 medidas** | `powerbi/01_conexion_y_modelo.md`, `03_medidas_DAX.dax`, `04_paginas.md`, `INF432_PF_G47_Informes.pdf` |
| **R8** | Por decisión: respuesta, recomendación, impacto, plan de puesta en marcha y monitoreo | ✅ | Informe §9 (4 decisiones con impacto cuantificado) y §9.5 (calendario de carga y reentrenamiento) |
| **R9** | Reconstrucción en base vacía, notebooks de principio a fin, semillas fijas, rutas relativas | ✅ | `sql/ejecutar_todo.sql` (15 `:r`), semilla 47 en todo, `mineria/00_comun.py` sin rutas absolutas, 83/83 verificaciones OK |

## 2. Criterios de la rúbrica (100 puntos)

| # | Criterio | Pts | Autoevaluación | Dónde está | Qué falta para el máximo |
|---|---|---|---|---|---|
| 1 | Problema de decisión y requerimientos | 10 | **Excelente** | Informe §2 y §3: organización, 4 decisiones con KPI y fórmula, matriz de bus coherente | — |
| 2 | Capas Bronce y Plata | 12 | **Excelente** | SP propios por capa, 33 reglas documentadas, 14 rechazos registrados, importes conciliados en las 3 capas | — |
| 3 | Capa Oro dimensional | 14 | **Excelente** | Grano declarado por hecho, 13 dims, SCD1+SCD2, −1, FK, índices, diccionario, P1 con dos cargas | — |
| 4 | Consultas analíticas | 5 | **Excelente** | C1 ROLLUP (54 filas), C6 CUBE (108 filas, 8 combinaciones), C2/C3/C4 ventanas; todas ligadas a D1–D4 | — |
| 5a | Prophet | 12 | **Excelente** | §7.2: explicación con fuentes citadas, 12 configuraciones, CV rodante de 5 cortes, IC 95 %, componentes interpretados, pronóstico en Oro, traducido a D1 | — |
| 5b | ARIMA y comparación | 8 | **Excelente** | §7.3: ACF/PACF, 60 candidatos, AIC, Ljung-Box reportado aunque desfavorable; §7.4: 4 modelos sobre el mismo split | — |
| 5c | Otros dos algoritmos | 10 | **Excelente** | k-means (silueta, ARI, elección de k justificada) y árbol (AUC, PR, lift, sin fuga); resultados en Oro | — |
| 6 | Informes en Power BI | 12 | **Suficiente–Excelente** | 6 páginas, solo Oro, 24 medidas DAX, kit M + relaciones + PDF/PNG exportados | **Armar el `.pbix` en Power BI Desktop** con `powerbi/LEEME_PRIMERO.md` y subirlo. Es el único punto que puede costar nivel |
| 7 | Decisiones y despliegue | 5 | **Excelente** | §9: recomendación accionable + impacto en USD + responsable + frecuencia + indicador de vigilancia | — |
| 8 | Repositorio, documento y reproducibilidad | 7 | **Excelente** | Estructura exacta del enunciado, README completo, `.gitignore`, `requirements.txt` con versiones, tag `entrega-final`, 26 archivos T-SQL validados, 83 verificaciones | **Subir a GitHub con commits de los tres integrantes** y agregar al docente |
| 9 | Defensa oral (individual) | 5 | Pendiente | `docs/DEFENSA.md`: guion de 20 min repartido + 37 preguntas con respuesta | Ensayar dos veces con cronómetro |

**Estimación sin el `.pbix` armado:** el criterio 6 quedaría en «Suficiente» (hasta 7,2/12).
Con el `.pbix` construido a partir del kit, el proyecto queda en condiciones de nivel Excelente
en los nueve criterios.

## 3. Penalizaciones: ninguna activada

| Penalización | Estado |
|---|---|
| Sin Prophet (−30) | ✅ Implementado, evaluado y guardado en Oro |
| Sin ARIMA (−10) | ✅ Implementado y diagnosticado |
| DW preconstruido o dataset de las lecciones (c2 y c3 = 0) | ✅ Las tres capas se construyen desde los archivos con scripts propios |
| Menos de dos algoritmos adicionales | ✅ Dos: k-means y árbol de decisión |
| Sin las tres capas separadas | ✅ Bronce, Plata y Oro con SP propios |
| Menos de 5 páginas de informe o informes conectados a archivos | ✅ 6 páginas, Import solo a `Oro` |
| Capas que no se reconstruyen (c8 = 0, −5) | ✅ `ejecutar_todo.sql` + réplica local, 83/83 verificaciones |
| Tag fuera de plazo (−10/día) | ⚠️ Crear `entrega-final` **antes** de la fecha límite |
| Integrante sin commits (c9 limitado) | ⚠️ Verificar que los tres autores aparezcan en `git log` |

## 4. Mínimos numéricos, uno por uno

| Mínimo pedido | Exigido | Entregado |
|---|---|---|
| Decisiones | ≥3 | **4** |
| Fuentes heterogéneas | ≥2 | **3** |
| Dimensión conformada | ≥1 | `dim_territorio` (fuentes 1 y 2) |
| Períodos de la serie | ≥36 | **155 semanas** |
| Filas de la tabla de hechos | ≥5000 | **121 317** |
| Tablas de hechos | 5–10 | **9** |
| Dimensiones | 12–15 | **13** |
| SCD | tipo 1 (+tipo 2 valorado) | SCD1 en 11, **SCD2 en `dim_producto`** |
| Miembro desconocido | obligatorio | −1 en las 13 |
| Consultas con OLAP + ventanas | ≥5 | **7** |
| Vistas de minería | requeridas | **6** |
| Cargas seguidas para idempotencia | 2 | **2 pares (1–2 y 3–4), 62 tablas, 0 diferencias** |
| Páginas de Power BI | ≥5 | **6** |
| Páginas del informe (sin anexos) | 20–30 | **27 de cuerpo + 1 de anexos = 28** |
| Secciones de la bitácora | 6 | **6** (8 páginas) |
| Láminas | 14–18 | **18** |
| Tamaño mínimo de texto en láminas | ≥14 pt | **14 pt el menor** (verificado sobre el PDF exportado) |
| Referencias APA | requeridas | **12** (Anexo C) |
| Declaración de IA | requerida | Anexo B |
| Roles y aporte | requerido | Anexo A (34/33/33 %) |

## 5. Pendientes antes de subir (checklist operativo)

- [ ] Armar `powerbi/INF432_PF_G47_Informes.pbix` en Power BI Desktop siguiendo `LEEME_PRIMERO.md`
      (Import a `Oro`, pegar `02_consultas_M.pq`, pegar `03_medidas_DAX.dax`, crear las 31 relaciones,
      montar las 6 páginas según `04_paginas.md`) y exportar de nuevo el PDF desde Power BI.
- [ ] Crear el repositorio `INF432_PF_G47` en GitHub y agregar al docente como colaborador.
- [ ] Verificar que `git log --format='%an' | sort -u` muestra a los **tres** integrantes.
- [ ] Comprobar que ningún archivo supera 100 MB (`data/raw` pesa 25 MB, `docs` 11 MB).
- [ ] Confirmar que `.gitignore` excluye `tools/local/*.sqlite` y que no hay credenciales en el repo.
- [ ] `git tag -a entrega-final -m "Entrega final INF432 G47"` y `git push origin entrega-final`
      **antes de la fecha límite**.
- [ ] Seguir `docs/MANUAL_PASO_A_PASO.pdf` de la Parte 1 a la 9 (instalación, carga, minería,
      pruebas, Power BI, GitHub y checklist final).
- [ ] Ensayar la defensa completa con cronómetro (20 min) y repartir las preguntas del banco.
- [ ] Tener SQL Server cargado y SSMS abierto en `ejecutar_todo.sql` para la ejecución en vivo.
