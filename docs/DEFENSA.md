# Guion de defensa · INF432_PF_G47 · CicloVentas

**20 minutos de exposición + 10 minutos de preguntas.** 18 láminas.
Los tres integrantes presentan. La defensa se califica de forma individual y el docente puede
preguntar a cualquiera sobre cualquier parte, incluido el código.

> Regla de oro: **no leer la lámina**. Cada lámina tiene una idea; la lámina es el apoyo.
> Todas las cifras de este guion están en el informe y son verificables con
> `python tools/03_verificar_sqlserver.py`.

---

## 1. Reparto y reloj

| Láminas | Presenta | Tiempo | Acumulado |
|---|---|---|---|
| 1–6 · portada, equipo, organización, requerimientos, solución, datos | **Dussan** | 6:00 | 6:00 |
| 7 · capa Oro | **Yesenia** | 1:30 | 7:30 |
| 8 · proceso ETL | **Dussan** | 1:30 | 9:00 |
| 9 · consultas analíticas | **Cesar** | 1:30 | 10:30 |
| 10–12 · Prophet, ARIMA, comparación | **Yesenia** | 5:00 | 15:30 |
| 13–18 · k-means, árbol, Power BI, decisiones, cierre, gracias | **Cesar** | 4:30 | 20:00 |

Relevos: en la lámina 6 Dussan cierra con «…y de esas tres fuentes sale una sola versión de la verdad;
Yesenia explica cómo está organizada». En la 7 Yesenia cierra «…el modelo está listo; Dussan explica
cómo lo cargamos y cómo sabemos que está bien». En la 8 Dussan cierra «…los datos son confiables;
Cesar muestra qué preguntas responden». En la 9 Cesar cierra «…y ahora Yesenia con el pronóstico».
En la 12 Yesenia cierra «…con el modelo elegido, Cesar muestra los otros dos algoritmos y las decisiones».

**Ensayo:** dos pasadas completas con cronómetro. Si se pasan de 20 min, se recorta la lámina 3
(organización) y la 17 (cierre), nunca la 10 ni la 12.

---

## 2. Guion lámina por lámina

### L1 · Portada — Dussan (0:20)
«Buenas tardes. Somos el grupo 47 y nuestro proyecto se llama CicloVentas: un sistema de soporte a
la decisión para una comercializadora de bicicletas y accesorios. Construimos el camino completo:
tres fuentes, un data warehouse en tres capas, cuatro modelos de minería y seis páginas de informe
que terminan en cuatro decisiones concretas.»

### L2 · Equipo — Dussan (0:25)
Nombrar a los tres y el rol de cada uno en una frase. «Yo trabajé la arquitectura de datos y las
capas Bronce y Plata; Yesenia la capa Oro y los pronósticos; Cesar las consultas, los otros dos
algoritmos, Power BI y la documentación. Los tres tenemos commits en el repositorio.»

### L3 · Organización — Dussan (1:10)
- CicloVentas vende bicicletas y accesorios por dos canales: online y revendedor, en 10 territorios.
- Decide hoy con planillas: compras por intuición, campaña de retención a toda la base, stock igual
  para todos los productos y el plan comercial sin seguimiento.
- **El problema no es falta de datos, es falta de un lugar único y confiable donde estén.**
- Cifra de contexto: USD 109,8 millones de venta histórica, 31 465 pedidos, 19 119 clientes.

### L4 · Requerimientos — Dussan (1:20)
- Cuatro decisiones, cada una con decisor, frecuencia, KPI y pregunta analítica:
  **D1** compras/semanal, **D2** comercial/mensual, **D3** marketing/trimestral, **D4** almacén/quincenal.
- «La matriz de bus no es un adorno: cada hecho y cada dimensión del modelo aparece porque alguna
  decisión lo necesita. Si una tabla no apoyaba ninguna decisión, no entró.»
- Ejemplo de lectura: D1 necesita venta por semana y por canal ⇒ `fact_venta_detalle` + `dim_fecha`
  + `dim_canal`; D2 necesita metas ⇒ `fact_meta_ventas` + `dim_territorio` conformada.

### L5 · La solución — Dussan (1:10)
- Tres capas: **Bronce** guarda el archivo tal cual, **Plata** limpia y tipa, **Oro** es el modelo
  dimensional que consumen consultas, Python y Power BI.
- Por qué separar: si la limpieza está en Bronce, no se puede auditar qué llegó realmente; si Python
  lee de Plata, cada notebook inventa su propia lógica de negocio.
- «La regla que nos impusimos: **Python y Power BI solo leen Oro.** Ni un archivo, ni una tabla de Plata.»

### L6 · Los datos — Dussan (1:35)
- Fuente 1: AdventureWorks OLTP, 18 archivos TSV, 215 973 filas, 2022-05-30 a 2025-06-29.
- Fuente 2: plan comercial 2024-2025, XLSX + CSV, 134 filas de las cuales 120 son válidas.
- Fuente 3: 60 feriados federales de EE. UU., que se usan como eventos del pronóstico.
- **Dimensión conformada:** `dim_territorio` une la fuente 1 con la 2 y aporta la zona A/B/C.
- «La fuente 2 tiene 14 filas defectuosas. No las borramos en silencio: cada una quedó registrada
  con su regla y su valor crudo en `Control.rechazo_plata`.»
- Cierre y relevo a Yesenia.

### L7 · Capa Oro — Yesenia (1:30)
- **Grano declarado:** una fila por línea de pedido (`sales_order_detail_id`). Ese grano es el que
  permite bajar de territory a producto sin cambiar de tabla.
- 9 hechos y 13 dimensiones. Claves sustitutas IDENTITY en todo; claves de negocio conservadas e indexadas.
- `dim_fecha` generada de 2019 a 2026 con feriados; **SCD2 solo en `dim_producto`** con hash SHA2_256,
  porque si el costo estándar cambia y se sobrescribe, el margen de las ventas pasadas cambia solo.
- Miembro desconocido **−1** en las 13 dimensiones: ningún hecho pierde una fila por falta de dimensión.
- Cierre y relevo a Dussan.

### L8 · ETL — Dussan (1:30)
- Bronce: `BULK INSERT` de 20 archivos, todo `NVARCHAR(500)`, `DELETE` previo ⇒ recarga completa.
- Plata: `TRY_CONVERT`, normalización, 33 reglas de calidad, deduplicación con `ROW_NUMBER`.
- Oro: `MERGE` SCD1, SCD2 con hash para producto, hechos con `COALESCE(clave, −1)`.
- **Cada paso es re-ejecutable.** La prueba P1 ejecutó la carga completa **dos veces seguidas**:
  **62 tablas comparadas, 0 diferencias**. Segundos: 2,68 y 2,59.
- Conciliación de importes: `LineTotal` vale **109 846 381,4143** en Bronce, en Plata y en Oro.
- Cierre y relevo a Cesar.

### L9 · Consultas — Cesar (1:30)
- Siete consultas sobre Oro, todas con subtotales o ventanas: C1 `ROLLUP`, C6 `CUBE`,
  C2 ventana móvil y `LAG` año contra año, C3 `RANK`/`NTILE`, C4 cohortes por decil, C5 ABC de
  inventario, C7 comparación de pronósticos.
- **El hallazgo:** el top 30 de productos concentra el **81,1 % del margen**. Y el decil superior de
  clientes recompra al **63,3 %** frente al 26,3 % del decil inferior.
- «Eso ya es una decisión: no se trata de vender más productos, sino de no perder los 30 que pagan el negocio.»
- Cierre y relevo a Yesenia.

### L10 · Prophet — Yesenia (2:00)
- **Cómo funciona, con nuestras palabras:** Prophet ajusta una suma de tres piezas —tendencia
  (lineal por tramos, con puntos de cambio automáticos), estacionalidad (series de Fourier anual y
  semanal) y eventos (feriados)— más un término de error. Es un modelo aditivo o multiplicativo
  ajustado por máxima verosimilitud/MAP en Stan; el intervalo sale del muestreo de la tendencia futura.
- Serie: **155 semanas completas** de venta online, 2022-06-06 a 2025-05-19. Partición **temporal**:
  143 semanas de entrenamiento y **12 de prueba**, sin mezclar.
- 12 configuraciones probadas; validación cruzada rodante de 5 cortes (500/84/90 días).
- Elegida: estacionalidad **multiplicativa**, `changepoint_prior_scale` 0,5, `fourier_order` 5.
- Componentes: la tendencia pasa de **99 408 a 382 433 USD por semana**; el pico estacional es de fin
  de año y los feriados aportan un efecto negativo medible.
- Prueba: **MAPE 8,21 %**, RMSE 41 177, sesgo −9 920 (el modelo se queda corto, es conservador).
- **El pronóstico con su intervalo se guarda en `Oro.fact_pronostico`**, no en un CSV.

### L11 · ARIMA — Yesenia (1:30)
- Misma serie, mismo split. ACF/PACF y prueba de estacionalidad ⇒ una diferencia regular y una
  estacional de período 52.
- Búsqueda de 60 candidatos; elegido **SARIMAX(2,1,0)×(1,1,0)₅₂** por AIC 859,78.
- **Diagnóstico Ljung-Box:** p = 0,117 en el lag 10 (no hay autocorrelación corta) pero **p = 0,009 en
  el lag 52**: queda estructura estacional sin capturar. Lo decimos abiertamente, no lo escondemos.
- Prueba: MAPE **16,21 %**, sesgo −60 092: subestima fuerte.
- «Probamos `pmdarima.auto_arima` y el proceso moría por memoria con m=52 en un equipo de 2 GB.
  Hicimos la búsqueda con `statsmodels.SARIMAX` liberando memoria entre ajustes y verificamos que el
  modelo final de `pmdarima` da exactamente el mismo pronóstico: diferencia 0 USD.»

### L12 · Comparación — Yesenia (1:30)
- Cuatro modelos, **mismo período de prueba de 12 semanas**: Prophet 8,21 %, media móvil de 4 semanas
  (la práctica actual de la empresa) 9,37 %, ARIMA 16,21 %, estacional ingenuo 52 semanas 69,57 %.
- **Elegimos Prophet.** Mejora de 1,16 puntos porcentuales sobre lo que la empresa hace hoy.
- Traducción a D1: compra sugerida **USD 3 846 107** para 8 semanas, IC 95 % 3 477 571 – 4 236 082.
  La diferencia entre el límite superior y el central, **USD 389 976**, es la reserva de reposición rápida.
- «No es solo un número: es un presupuesto con su margen de error declarado.»
- Cierre y relevo a Cesar.

### L13 · k-means — Cesar (1:00)
- Pregunta D4: qué política de stock aplicar a cada producto. 207 productos con métricas de 12 meses.
- Variables: log de unidades, margen %, regularidad, coeficiente de variación y log de precio.
  **La cobertura de stock no entra** como variable: es justamente lo que la decisión quiere cambiar.
- `StandardScaler`, k de 2 a 8, `n_init=20`, semilla 47. Elegimos **k=4** con silueta 0,4396 aunque
  k=8 daba 0,4825: ocho políticas de inventario no son operables. **El compromiso está documentado.**
- Estabilidad: ARI = 1,0 con seis semillas.
- Cuatro políticas: comprar contra pedido (41 productos), revisión quincenal (64), revisión continua
  (66), stock de seguridad alto (36). Y **53 productos en quiebre inminente**.

### L14 · Árbol — Cesar (1:00)
- Pregunta D3: a quién llamar. 5 909 clientes con historia al 2024-05-31; etiqueta = compró en los
  90 días siguientes. **Las variables solo usan datos anteriores al corte: no hay fuga.**
- CART, entropía, profundidad 6, hoja mínima 50, clases balanceadas. 20,85 % de positivos.
- AUC-ROC en prueba **0,7768**; exactitud 0,7501 frente a 0,7913 de la regla trivial «nadie recompra».
  **Por eso no miramos la exactitud:** con clases desbalanceadas engaña. Miramos AUC, recall y lift.
- **Decil 1: lift 3,14×. El 30 % superior captura el 64,3 % de las recompras (lift 2,15×).**
- Traducción: la campaña pasa de 5 909 contactos a 1 773, capturando casi dos tercios de las recompras.

### L15 · Power BI — Cesar (0:50)
- Seis páginas, cada una con la decisión que apoya: resumen gerencial, tiempo y producto, clientes y
  geografía, pronóstico, cumplimiento del plan, segmentos y recompra.
- Conexión **Import solo al esquema Oro**, modelo estrella igual al del DW, **24 medidas DAX propias**.
- El pronóstico y los resultados de k-means y del árbol están a la vista, no en un informe aparte.
- «Entregamos el PDF exportado, las seis páginas en PNG, las consultas M, las medidas DAX y el
  detalle de relaciones: el `.pbix` se arma en Power BI Desktop con ese kit.»

### L16 · Decisiones — Cesar (0:50)
Una frase por decisión, con número y acción:
- **D1:** comprar USD 3,85 M para 8 semanas y reservar USD 390 k. Responsable: compras. Revisión semanal.
- **D2:** el cumplimiento global es 139,9 %, pero la zona C está en 436 % y la A en 121 %:
  **las metas están mal calibradas**, no la venta. Recalibrar el plan del próximo ciclo.
- **D3:** campaña dirigida al 30 % superior: 1 773 clientes, 64,3 % de las recompras esperadas.
- **D4:** cuatro políticas de stock y atención inmediata a los 53 productos en quiebre.
- Monitoreo: carga semanal, reentrenamiento trimestral y alerta si el MAPE se degrada.

### L17 · Cierre — Cesar (0:35)
- Qué aprendimos: la parte difícil no es el modelo, es que las tres capas cuadren y que el número
  del informe sea el mismo que sale de la base.
- Qué sigue: `.pbix` publicado, SHAP para explicar el árbol cliente por cliente, y reentrenamiento
  automático con el Agente SQL Server.

### L18 · Gracias — Cesar (0:15)
«Gracias. El repositorio está en la etiqueta `entrega-final`; podemos ejecutar en vivo la carga,
cualquier consulta, cualquier notebook o regenerar los informes. ¿Preguntas?»

---

## 3. Banco de preguntas (10 minutos)

### Sobre el problema y el diseño
1. **¿Por qué eligieron este rubro?** Porque tiene transacciones con fecha, dos canales comparables y
   un ciclo de compra estacional: permite construir serie de tiempo y hechos con volumen real.
2. **¿Qué decisión no pudieron apoyar?** La fijación de precios: no hay historial de cambios de precio
   suficiente ni elasticidad estimable con estos datos. Está declarado como límite.
3. **¿Por qué estrella y no copo de nieve?** Porque las consultas de la matriz son de agregación por
   pocas dimensiones y la estrella evita joins extra. `dim_producto` sí conserva subcategoría y
   categoría como atributos, no como tablas aparte.
4. **¿Por qué SCD2 solo en producto?** Porque el costo estándar y el precio de lista afectan el margen
   histórico. En cliente o territorio, sobrescribir no altera ningún importe ya calculado.
5. **¿Qué pasa si llega un territorio nuevo?** El `MERGE` SCD1 lo inserta. Si un hecho llega con una
   clave que no existe, `COALESCE(..., −1)` lo apunta al miembro desconocido y la fila no se pierde.
6. **¿Por qué −1 y no NULL?** Porque NULL no se puede agrupar ni filtrar en Power BI y rompe los joins;
   −1 es un miembro real, con descripción «Desconocido», que se puede contar y auditar.

### Sobre el ETL y las capas
7. **¿Por qué Bronce guarda todo como texto?** Para que la carga nunca falle por un tipo y para poder
   auditar exactamente qué llegó. Si el archivo trae «abc» en un importe, en Bronce se ve «abc».
8. **¿Cómo garantizan que la carga es idempotente?** Bronce hace `DELETE` antes del `BULK INSERT`;
   Plata hace `DELETE` de hijo a padre y reinserta; Oro usa `MERGE` en dimensiones y `TRUNCATE` en
   hechos transaccionales. P1 lo prueba con dos cargas: 62 tablas, 0 diferencias.
9. **¿Por qué DELETE y no TRUNCATE en Plata?** `TRUNCATE` no se puede sobre una tabla referenciada por
   una clave foránea. En los hechos de Oro sí se puede porque no tienen FK entrantes.
10. **¿Qué hacen con una fila rechazada?** Se registra en `Control.rechazo_plata` con tabla, clave de
    negocio, regla, descripción y valor crudo, y no entra a Plata. Las 14 están en la bitácora.
11. **Deme un ejemplo de regla.** M04: duplicado territorio-mes. Se conserva la primera aparición con
    `ROW_NUMBER() OVER (PARTITION BY territorio, anio, mes ORDER BY orden_de_archivo)` y las 8 restantes
    se registran.
12. **¿Las cifras de control cuadran entre capas?** Sí: `LineTotal` suma 109 846 381,4 en las tres
    capas y `total_due` 123 216 786,1159. La conciliación detalle-vs-cabecera no da 0 sino **0,0211 USD
    en SQL Server** (0,0104 en la réplica local), y está explicado: el `LineTotal` del origen trae
    **6 decimales** (suma exacta 109 846 381,399888); al tipar a `DECIMAL(19,4)` SQL Server redondea
    half-up y pandas half-even, y **378 líneas** caen justo en el empate (0,0001 cada una). El
    `sub_total` es el pre-agregado que traía el OLTP, no la suma recalculada. P4 usa tolerancia 0,05 USD.
    Es una diferencia de 2 diezmilésimas de centavo por línea: 0,00000002 % del total.
13. **¿Cuánto tarda la carga?** Unos 3 segundos en la réplica; en SQL Server depende del disco, pero el
    volumen es 276 mil filas en Bronce.

### Sobre Prophet
14. **Explíqueme Prophet sin leer.** Es un modelo de componentes: tendencia lineal por tramos +
    estacionalidad como serie de Fourier + eventos + error. La tendencia tiene puntos de cambio
    automáticos; `changepoint_prior_scale` controla cuánta flexibilidad se le da. Ajusta en Stan.
15. **¿Por qué multiplicativa?** Porque la amplitud de la estacionalidad crece con el nivel de la serie:
    a mayor venta, mayor pico de fin de año. Con aditiva el pico sería constante en USD.
16. **¿Cómo eligieron los hiperparámetros?** 12 configuraciones con validación cruzada rodante de 5
    cortes (horizonte 90 días, 500 días de entrenamiento inicial, paso 84). Se eligió por RMSE de CV,
    no por el ajuste en entrenamiento.
17. **¿De dónde sale el intervalo 95 %?** De la simulación de trayectorias futuras de la tendencia y
    del ruido observado; no es un intervalo de confianza de la media, es un intervalo predictivo.
18. **¿Por qué el sesgo es negativo?** El modelo se queda corto en las semanas de mayor crecimiento.
    Es preferible para compras: subestimar levemente es menos costoso que sobrestock, y la reserva
    cubre el escenario alto.
19. **¿Qué son los feriados en el modelo?** Un regresor de eventos: cada feriado se traslada al lunes
    de su semana porque la serie es semanal, y el modelo estima un coeficiente por evento.

### Sobre ARIMA y la comparación
20. **¿Qué significan los órdenes (2,1,0)×(1,1,0)₅₂?** Dos retardos autorregresivos, una diferencia
    regular, sin medias móviles; y un retardo autorregresivo estacional con una diferencia estacional
    de período 52 semanas.
21. **¿Por qué 52 y no 12?** La serie es semanal: el ciclo es anual, y un año tiene 52 semanas.
22. **¿El diagnóstico les dio bien?** Parcialmente. Ljung-Box no rechaza en el lag 10 (p=0,117) pero
    sí en el 52 (p=0,009): queda estructura estacional. Es una de las razones por las que no se eligió.
23. **¿La comparación es justa?** Sí: los cuatro modelos se evalúan sobre las mismas 12 semanas de
    prueba, con las mismas métricas y contra la misma referencia (media móvil de 4 semanas).
24. **¿Por qué la media móvil como referencia?** Porque es lo que la empresa hace hoy. Ganarle al
    modelo actual es lo que justifica el proyecto; ganarle a un modelo inventado no.

### Sobre k-means y el árbol
25. **¿Por qué k=4 si k=8 tenía mejor silueta?** Por operatividad: cada grupo es una política de
    inventario distinta y el almacén no puede operar ocho. La diferencia de silueta es 0,04.
26. **¿Por qué escalaron?** Porque las variables tienen escalas muy distintas (unidades en miles,
    margen en porcentaje). Sin `StandardScaler` el volumen dominaría toda la distancia.
27. **¿Cómo saben que los grupos son estables?** ARI = 1,0 frente a la solución oficial con seis
    semillas distintas.
28. **¿Por qué la exactitud del árbol es peor que la trivial?** Porque solo el 20,85 % recompra:
    decir «nadie recompra» acierta 79,13 % pero no sirve para decidir. El árbol prioriza recall
    (0,646) y lift: el 30 % superior captura el 64,3 % de las recompras.
29. **¿Cómo evitaron la fuga de datos?** Las variables se calculan con compras hasta 2024-05-31 y la
    etiqueta con los 90 días siguientes. Ninguna variable usa información posterior al corte.
30. **¿Por qué `class_weight='balanced'`?** Para que el árbol no ignore la clase minoritaria; sin eso
    predecía casi todo negativo.

### Sobre Power BI, repositorio y reproducibilidad
31. **¿A qué se conecta Power BI?** Import, únicamente al esquema Oro. Ninguna página lee archivos,
    Bronce ni Plata.
32. **Deme una medida DAX propia.** `Margen % = DIVIDE([Margen bruto], [Venta neta])`, o
    `Venta YoY % = DIVIDE([Venta neta] - [Venta neta año anterior], [Venta neta año anterior])`,
    donde el año anterior usa `SAMEPERIODLASTYEAR('dim_fecha'[fecha])`.
33. **¿Por qué no está el `.pbix`?** Power BI Desktop es de Windows y no se ejecutó en el entorno de
    construcción. Entregamos el kit completo (M, DAX, relaciones, especificación), los datos de cada
    página y las seis páginas exportadas; armar el `.pbix` lleva unos 20 minutos.
34. **¿Cómo reconstruyo todo desde cero?** `sql/ejecutar_todo.sql` en Modo SQLCMD, o
    `python tools/02_cargar_dw.py`. Después los cuatro notebooks y `tools/03_verificar_sqlserver.py`,
    que hace 83 verificaciones contra las cifras del informe.
35. **¿Qué pasa si ejecuto los notebooks dos veces?** `registrar_corrida` + `usp_limpiar_resultados`
    borran los resultados de la corrida anterior antes de insertar: no se duplican.
36. **¿Dónde están los parámetros?** En `Oro.parametro`, 9 filas: rango de la dimensión fecha, rango de
    la serie, semanas de prueba, corte de features, fin del objetivo, semilla y horizonte.
37. **¿Usaron IA?** Sí, como apoyo en redacción, depuración y maquetas. Está declarado en el Anexo B.
    El diseño, las reglas, la configuración de los modelos y la interpretación son del grupo.

---

## 4. Si piden ejecutar en vivo

| Petición | Qué hacer | Qué mostrar |
|---|---|---|
| «Cargue las tres capas» | `sqlcmd -S localhost -E -i sql/ejecutar_todo.sql` | resumen de cifras de control al final |
| «Cárguelo otra vez» | repetir el comando | `P1`: 62 tablas, 0 diferencias |
| «Muéstreme los rechazos» | `sql/05_pruebas/P2_rechazos_reglas_calidad.sql` | 14 filas con regla y valor crudo |
| «Una consulta con ventana» | `C2_ventana_evolucion_semanal_online.sql` | MM4, YoY, acumulado |
| «El pronóstico guardado» | `SELECT * FROM Oro.fact_pronostico WHERE modelo='PROPHET' AND tipo='HORIZONTE'` | 8 semanas con yhat_lo95 / yhat_hi95 |
| «Ejecute un notebook» | `jupyter nbconvert --to notebook --execute --inplace mineria/03_kmeans_productos.ipynb` | ~20 s, figuras y filas en Oro |
| «Verifique las cifras» | `python tools/03_verificar_sqlserver.py --servidor localhost` | 83/83 OK |
| «Actualice el informe» | `python tools/08_informe.py` | el .docx regenerado con las mismas cifras |

**Antes de entrar a la defensa:** tener SQL Server arriba con la base cargada, SSMS abierto en
`ejecutar_todo.sql` con la ruta ya editada, una terminal en la raíz del repo y Power BI Desktop con
el `.pbix` armado a partir del kit.

## 5. Errores a evitar

- Decir «el modelo predice con 92 % de precisión»: la métrica es **MAPE 8,21 %**, no exactitud.
- Confundir el intervalo predictivo con un intervalo de confianza de la media.
- Decir que la exactitud del árbol es mala sin explicar el desbalance.
- Afirmar que la zona C «vende muchísimo»: lo que está mal calibrada es la meta.
- Prometer que el `.pbix` está en el repositorio si todavía no se armó.
- Pasarse de 20 minutos: el docente corta, y la lámina de decisiones es la que más pesa.
