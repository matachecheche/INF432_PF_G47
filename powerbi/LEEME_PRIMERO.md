# Power BI · Grupo 47 · Léeme primero

## Qué hay en esta carpeta

| Archivo | Qué es |
|---|---|
| `LEEME_PRIMERO.md` | este archivo: cómo construir el `.pbix` en 30 minutos |
| `01_conexion_y_modelo.md` | conexión **solo a la capa Oro**, modo, relaciones y filtro de fecha |
| `02_consultas_M.pq` | código M listo para pegar en el Editor avanzado (una consulta por tabla) |
| `03_medidas_DAX.dax` | las 24 medidas DAX del modelo, con su fórmula y su explicación |
| `04_paginas.md` | especificación visual exacta de las **6 páginas** (qué visual, qué campos, qué filtros) |
| `paginas/pagina_1..6.png` | maqueta de referencia de cada página, dibujada **con los datos reales de Oro** |
| `INF432_PF_G47_Informes.pdf` | las 6 maquetas juntas, para comparar con lo que quede en Power BI |
| `datos_paginas/*.csv` | el agregado exacto que debe mostrar cada página (para verificar cifras) |

## Por qué no hay un `.pbix` en el repositorio

El formato `.pbix` es binario y propietario: **solo Power BI Desktop puede escribirlo**.
Ningún script de Python puede generar un `.pbix` válido. Por eso el grupo entrega el
kit completo (conexión, código M, medidas DAX, relaciones y la especificación de cada
página) más una maqueta de referencia construida con los datos reales de la capa Oro.
Construir el archivo siguiendo estos pasos toma unos 30 minutos y el resultado debe
coincidir con las maquetas y con `datos_paginas/*.csv`.

> **Al terminar:** guardar como `powerbi/INF432_PF_G47_Informes.pbix` y exportar
> `Archivo → Exportar a PDF`, reemplazando el PDF de maquetas por el exportado real.
> Ese es el único paso que exige Windows + Power BI Desktop.

## Ruta rápida (30 minutos)

1. **Abrir Power BI Desktop → Obtener datos → Base de datos SQL Server.**
   Servidor: el de la entrega (p. ej. `localhost`) · Base de datos: `INF432_PF_G47` ·
   Modo de conectividad: **Importar** (recomendado) o DirectQuery.
   **En el Navegador no marques ninguna tabla**: pulsa directamente **Transformar datos**.
   Si cargas las tablas desde el Navegador y además pegas las consultas, el modelo queda
   duplicado con prefijo `Oro ` (bórralas: conservar las 26 de `02_consultas_M.pq`).
2. En el Editor avanzado, pegar las consultas de `02_consultas_M.pq`.
   **Todas apuntan al esquema `Oro`.** No se carga nada de `Bronce`, `Plata` ni archivos.
   Cada consulta va en su propia ventana del Editor avanzado (una por tabla), con `let` al
   inicio y nada antes; el panel de visuales en español se llama **Compilar** y los iconos
   solo muestran su nombre como **Tooltip** al posar el ratón (ver `04_paginas.md`).
3. Cerrar y aplicar. Crear las relaciones de `01_conexion_y_modelo.md`.
4. Marcar `dim_fecha` como tabla de fechas (`Herramientas de tablas → Marcar como tabla de fechas`, columna `fecha`).
5. Crear las medidas de `03_medidas_DAX.dax` (Nueva medida, pegar cada bloque).
6. Crear las 6 páginas siguiendo `04_paginas.md`, comparando con `paginas/pagina_N.png`.
7. Verificar las cifras contra `datos_paginas/*.csv`.
8. Guardar el `.pbix` y exportar el PDF.

## Regla de oro del enunciado (R7)

> «Conectados **solo a la capa Oro** (no a Bronce, a Plata ni a los archivos fuente).»

Cómo se demuestra en la defensa: `Transformar datos → Editor avanzado` y mostrar que
cada consulta empieza con `Sql.Database(...)` y `[Schema="Oro"]`. Ninguna consulta
usa `File.Contents`, `Csv.Document` ni los esquemas `Bronce`/`Plata`.
