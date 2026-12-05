# INF432_PF_G47 · CicloVentas

**Sistema de soporte a la decisión para la comercialización de bicicletas y accesorios.**
Universidad Autónoma Gabriel René Moreno · FICCT · INF432 · Sistemas para el Soporte a la Toma de Decisiones.
Gestión II/2026 · Docente: Ing. Oscar Abuawad · Grupo **G47** · Entrega: 04/12/2026 · Tag: **`entrega-final`**.

| Integrante | Registro | Rol principal | Aporte |
|---|---|---|---|
| Torres Alaniz Dussan Faridh | 214145522 | Arquitectura de datos · capas Bronce y Plata · Control · bitácora ETL | 34 % |
| Yesenia Alison Canaviri Mamani | 220000727 | Capa Oro · Prophet · ARIMA · comparación de modelos | 33 % |
| Cesar Augusto Silva Serrate | 213122057 | Consultas · k-means · árbol · Power BI · documentación | 33 % |

---

## 1. Qué problema resuelve

CicloVentas es una comercializadora de bicicletas y accesorios con dos canales (online y revendedor)
y 10 territorios. Hoy decide con planillas sueltas: no sabe cuánto comprar el próximo trimestre,
qué productos merecen stock permanente, a qué clientes llamar para retenerlos ni si el plan comercial
se está cumpliendo. El proyecto construye el camino completo: **fuentes → Bronce → Plata → Oro →
consultas / minería → informes → cuatro decisiones**.

| # | Decisión | Quién decide | Qué entrega el sistema |
|---|---|---|---|
| **D1** | Cuánto comprar para las próximas 8 semanas | Gerencia de compras | Pronóstico semanal con intervalo 95 % (Prophet) y reserva de contingencia |
| **D2** | Si el plan comercial se cumple y dónde corregir | Gerencia comercial | Cumplimiento de meta por zona, territorio y mes |
| **D3** | A qué clientes dirigir la campaña de retención | Marketing | Score de recompra a 90 días por cliente (árbol de decisión) |
| **D4** | Qué política de inventario aplicar a cada producto | Almacén | Cuatro segmentos de producto (k-means) + lista de quiebres |

## 2. Resultados en una línea

> Prophet gana con **8,21 % de MAPE** frente a **9,37 %** de la media móvil de 4 semanas que la empresa
> usa hoy y **16,21 %** de ARIMA. Compra sugerida a 8 semanas: **USD 3 846 107**
> (IC 95 %: 3 477 571 – 4 236 082) ⇒ reserva de **USD 389 976**.
> El **30 %** de clientes con mayor score concentra el **64,3 %** de las recompras (lift 2,15×).
> **53** productos están en quiebre inminente. Cumplimiento del plan: **139,9 %**.

Todas las cifras del informe, de las diapositivas y de la bitácora se leen de los archivos de
`data/processed/`, que a su vez salen de la ejecución real de los scripts. Nada está escrito a mano.

## 3. Fuentes (3, heterogéneas)

| Fuente | Origen | Formato | Filas | Período |
|---|---|---|---|---|
| 1 · AdventureWorks OLTP | Microsoft, licencia MIT (base de ejemplo oficial) | 18 archivos TSV sin encabezado | 215 973 | 2022-05-30 → 2025-06-29 |
| 2 · Plan comercial 2024-2025 | Elaboración del grupo con semilla 47 sobre la venta real | XLSX (hoja «Metas») + CSV | 134 (120 válidas) | 2024-06 → 2025-05 |
| 3 · Feriados federales de EE. UU. | Dominio público, librería `holidays` | CSV | 60 | 2022 → 2026 |

`dim_territorio` es la **dimensión conformada**: une la base operacional (fuente 1) con el plan
comercial (fuente 2) y aporta la zona comercial A/B/C. Los archivos y su SHA-256 están en
`data/raw/` y `data/raw/MANIFIESTO_FUENTES.md` (25 MB, por debajo del límite de GitHub).

La fuente 2 trae **14 defectos reales** (3 territorios inexistentes, 1 mes fuera de rango, 2 metas
negativas o no numéricas, 8 duplicados territorio-mes). Se rechazan y se registran en
`Control.rechazo_plata`: no se descarta nada en silencio.

> **Si es la primera vez que abres el proyecto, empieza por
> `docs/MANUAL_PASO_A_PASO.pdf`**: explica qué instalar, dónde hacer clic en Power BI,
> qué comando escribir, cómo comprobar que todo funciona y qué archivos entregar.

## 4. Cómo reconstruir todo

### 4.1 Con SQL Server (camino de la entrega)

Requisitos: SQL Server 2019+ y SSMS (o `sqlcmd`), **Python 3.11–3.13** (no 3.14: las versiones fijadas de pandas/scikit-learn no tienen wheel para 3.14), ODBC Driver 17/18 for SQL Server.

Entorno de Python, en un comando (sirve aunque tu Python sea 3.14: busca un 3.11–3.13 y crea `.venv`):

```powershell
python tools/00_preparar_entorno.py
.venv\Scripts\Activate.ps1
```

```bash
git clone <repo> INF432_PF_G47 && cd INF432_PF_G47
git checkout entrega-final
pip install -r mineria/requirements.txt

# 1) Carga completa Bronce -> Plata -> Oro (elegir UNA de las dos formas)
#    a) SSMS: abrir sql/ejecutar_todo.sql en Modo SQLCMD, editar la ruta y F5
#    b) consola, desde la raíz del repo:
sqlcmd -S localhost -E -i sql/ejecutar_todo.sql
#    c) asistente de Python (equivalente, y acepta credenciales):
python tools/02_cargar_dw.py --diagnostico   # prueba qué nombre de instancia conecta
python tools/02_cargar_dw.py --servidor localhost --ruta-datos "/ruta/al/repo/data/raw" --con-consultas --con-pruebas

# 2) Minería: los 4 notebooks, en orden, leyendo SOLO vistas de Oro
jupyter nbconvert --to notebook --execute --inplace mineria/01_prophet.ipynb
jupyter nbconvert --to notebook --execute --inplace mineria/02_arima_y_comparacion.ipynb
jupyter nbconvert --to notebook --execute --inplace mineria/03_kmeans_productos.ipynb
jupyter nbconvert --to notebook --execute --inplace mineria/04_arbol_clasificacion_clientes.ipynb

# 3) Verificar que el DW reproduce las cifras del informe (83 verificaciones)
python tools/03_verificar_sqlserver.py --servidor localhost

# 4) Regenerar consultas, figuras y documentos
python tools/05_generar_powerbi.py
python tools/07_diagramas.py
python tools/08_informe.py && python tools/09_bitacora.py && python tools/10_diapositivas.py
```

En `sql/ejecutar_todo.sql` **la única línea que hay que editar es la ruta de los archivos**: debe ser
la carpeta `data/raw` **vista por el servicio de SQL Server**, no por el cliente.
Los notebooks toman la conexión de las variables `INF432_SERVIDOR`, `INF432_BASE`, `INF432_USUARIO`,
`INF432_CLAVE` (ver `mineria/00_comun.py`); no hay credenciales escritas en el repositorio.

### 4.2 Sin SQL Server (réplica local, para revisar en cualquier máquina)

`tools/replica_local.py` reproduce en pandas + SQLite las mismas tres capas, las mismas 33 reglas de
calidad, el mismo esquema `Control` y **ejecuta la carga completa dos veces seguidas** para probar
idempotencia. Tarda ~40 s.

```bash
python tools/01_preparar_fuentes.py          # regenera fuentes 2 y 3 y el manifiesto
python tools/replica_local.py --reset-control # dos cargas completas + cifras de control
INF432_MODO=local jupyter nbconvert --to notebook --execute --inplace mineria/01_prophet.ipynb
INF432_MODO=local jupyter nbconvert --to notebook --execute --inplace mineria/02_arima_y_comparacion.ipynb
INF432_MODO=local jupyter nbconvert --to notebook --execute --inplace mineria/03_kmeans_productos.ipynb
INF432_MODO=local jupyter nbconvert --to notebook --execute --inplace mineria/04_arbol_clasificacion_clientes.ipynb
python tools/03_verificar_sqlserver.py --local --sellar-mineria
INF432_MODO=local python tools/06_consultas_local.py
INF432_MODO=local python tools/05_generar_powerbi.py
```

> **Orden importante.** `replica_local.py` recrea `tools/local/dw_gold_local.sqlite`, así que borra
> los resultados de minería: hay que volver a ejecutar los cuatro notebooks después.
> `--sellar-mineria` toma del DW el conteo de las tablas de resultados y lo fija como cifra esperada.
> El Control local solo se reinicia con `--reset-control`.

### 4.3 Qué se puede pedir en vivo en la defensa

| Petición | Comando | Tiempo |
|---|---|---|
| Carga completa de las tres capas | `sql/ejecutar_todo.sql` (SQLCMD) o `tools/02_cargar_dw.py` | ~3 s |
| Prueba de idempotencia con dos cargas | `sql/05_pruebas/P1_idempotencia_dos_cargas.sql` | ~6 s |
| Una consulta analítica | `sql/04_consultas/C1…C7` | < 1 s |
| Un notebook | `jupyter nbconvert --execute` (01 Prophet ≈ 90 s) | 1–2 min |
| Actualizar los informes | `tools/08_informe.py`, `09_bitacora.py`, `10_diapositivas.py` | ~5 s |
| Verificar todas las cifras | `tools/03_verificar_sqlserver.py` | ~30 s |

## 5. Estructura del repositorio

```
INF432_PF_G47/
├── README.md · .gitignore
├── data/
│   ├── raw/                    3 fuentes + MANIFIESTO_FUENTES.md (SHA-256)
│   └── processed/              cifras de control, resultados de minería, consultas (CSV/JSON)
├── sql/
│   ├── 00_base_y_esquemas/     base, 4 esquemas, 5 tablas de Control, 10 parámetros, utilidades
│   ├── 01_bronze/              20 tablas NVARCHAR(500) + usp_cargar_bronce (BULK INSERT)
│   ├── 02_silver/              20 tablas tipadas + usp_cargar_plata (33 reglas de calidad)
│   ├── 03_gold/                13 dimensiones, 9 hechos, 6 vistas, índices, diccionario, SP de minería
│   ├── 04_consultas/           C1…C7 (ROLLUP, CUBE, ventanas, RANK/NTILE, cohortes)
│   ├── 05_pruebas/             P1 idempotencia · P2 rechazos · P3 SCD2 · P4 requisitos mínimos
│   └── ejecutar_todo.sql       carga completa en Modo SQLCMD
├── mineria/
│   ├── requirements.txt · 00_comun.py (única puerta a Oro)
│   ├── 01_prophet.ipynb · 02_arima_y_comparacion.ipynb
│   ├── 03_kmeans_productos.ipynb · 04_arbol_clasificacion_clientes.ipynb
│   └── figuras/                17 PNG generados por los notebooks
├── powerbi/
│   ├── LEEME_PRIMERO.md        cómo construir el .pbix en 20 minutos
│   ├── 01_conexion_y_modelo.md · 02_consultas_M.pq · 03_medidas_DAX.dax · 04_paginas.md
│   ├── INF432_PF_G47_Informes.pdf   las 6 páginas exportadas
│   ├── paginas/                6 PNG de referencia (maquetas con datos reales de Oro)
│   └── datos_paginas/          7 CSV con los datos de cada página
├── docs/
│   ├── INF432_PF_G47_Informe.docx / .pdf        28 páginas (27 de cuerpo + 1 de anexos)
│   ├── INF432_PF_G47_Bitacora_ETL.pdf           8 páginas, 6 secciones
│   ├── INF432_PF_G47_Diapositivas.pptx / .pdf   18 láminas, ningún texto menor a 14 pt
│   ├── MANUAL_PASO_A_PASO.pdf   guía completa: instalar, cargar, Power BI clic por clic, entregar
│   ├── DEFENSA.md               guion de 20 min + 10 min de preguntas
│   ├── CHECKLIST_RUBRICA.md     autoevaluación criterio por criterio
│   └── figuras/                 arquitectura, modelo estrella, flujo ETL, mapa de decisiones
└── tools/                       10 scripts numerados + réplica local (ver §6)
```

## 6. Los scripts de `tools/`

| Script | Qué hace |
|---|---|
| `conexion_odbc.py` | Preferencia de controlador ODBC (18 → 17 → … → legacy), cadena de conexión y diagnóstico; lo usan 02, 03 y `mineria/00_comun.py` |
| `00_preparar_entorno.py` | Detecta un Python 3.11–3.13, crea `.venv` e instala los requisitos; `--solo-carga` deja listo solo lo necesario para cargar el DW |
| `01_preparar_fuentes.py` | Construye la fuente 2 (plan comercial, semilla 47) y la 3 (feriados), calcula el SHA-256 |
| `02_cargar_dw.py` | Ejecuta los 14 DDL/SP en orden contra SQL Server, expandiendo `:r` y `$(var)` |
| `03_verificar_sqlserver.py` | 83 verificaciones del DW contra `cifras_control_esperadas.json` (`--local` para la réplica) |
| `04_validar_sql.py` | Valida los 26 archivos T-SQL con `sqlglot` (26 archivos · 497 sentencias · 0 errores) |
| `04b_validar_semantica.py` | Comprueba lo que la sintaxis no ve: A) CTE con varios consumidores, B) objetos inexistentes, C) `SELECT INTO` sin alias, D) alias con prefijo de tabla, E) `DISTINCT` dentro de ventana (26 archivos · 0 hallazgos) |
| `12_generar_sql_unico.py` | Concatena los 14 .sql en `ssms/ejecutar_todo_un_archivo.sql`, que se abre en SSMS y se ejecuta con F5 **sin Modo SQLCMD** |
| `consola.py` | Pone la consola de Windows en UTF-8 para que no salgan `Â·` ni `conexiÃ³n` |
| `05_generar_powerbi.py` | Genera los CSV de las páginas, las 6 maquetas PNG y el PDF de informes |
| `06_consultas_local.py` | Ejecuta C1…C7 sobre la réplica y guarda los 9 CSV de resultado |
| `07_diagramas.py` | Los 4 diagramas del informe |
| `08_informe.py` | El informe técnico completo (python-docx) |
| `09_bitacora.py` | La bitácora ETL (reportlab), leída de las tablas de Control |
| `10_diapositivas.py` | Las 18 láminas (python-pptx) con notas del orador |
| `11_manual.py` | El manual paso a paso en PDF (instalación, carga, Power BI, entrega y defensa) |
| `00_crear_historial_git.sh` | Recrea los 17 commits y la etiqueta si descargaste el proyecto como ZIP |
| `replica_local.py` | Espejo pandas/SQLite de los 4 procedimientos + Control + dos cargas |

## 7. Notas de honestidad técnica

- **El `.pbix` no está en el repositorio.** Power BI Desktop es una aplicación de Windows y no puede
  ejecutarse en el entorno Linux donde se construyó el proyecto; el formato `.pbix` no se puede
  generar de forma fiable fuera de la aplicación. En su lugar se entrega el **kit completo y
  ejecutable** (`powerbi/LEEME_PRIMERO.md`): conexión Import a `Oro`, 24 consultas M, 24 medidas DAX,
  31 relaciones, especificación página por página, los datos reales de cada página en CSV y las
  **6 páginas exportadas a PDF y PNG**. Construir el `.pbix` con ese kit lleva ~20 minutos y está
  previsto como paso previo a la defensa.
- **La réplica local no reemplaza a SQL Server.** Existe para que el trabajo sea verificable sin
  servidor. El código que se califica es el T-SQL de `sql/`; la réplica reproduce su lógica y produce
  las mismas cifras (83/83 verificaciones OK).
- `Sales.Store` se excluyó de la fuente 1: su campo `Demographics` contiene XML con tabuladores que
  rompe el parseo TSV y no aporta a ninguna de las cuatro decisiones. Está documentado en la bitácora.
- La conciliación detalle-vs-cabecera no da 0: **0,0211 USD en SQL Server** y 0,0104 USD en la réplica
  local, sobre 109,8 millones. No es un error de carga. El `LineTotal` del origen trae **6 decimales**
  (suma exacta 109 846 381,399888) y al tipar a `DECIMAL(19,4)` SQL Server redondea half-up mientras
  pandas redondea half-even: **378 líneas** caen justo en el empate y aportan 0,0001 cada una. El
  `sub_total` es el pre-agregado del OLTP, no la suma recalculada. La prueba P4 usa tolerancia 0,05 USD.
- Se usó un asistente de IA como apoyo en redacción, depuración y maquetas. La declaración completa
  está en el **Anexo B** del informe.

## 8. Cómo publicar el repositorio

El historial ya está armado: **16 commits**, uno por componente, atribuidos a los tres integrantes
según los roles del Anexo A, y la etiqueta **`entrega-final`** apuntando al último commit.

```bash
git log --format='%an' | sort | uniq -c     # 6 Dussan · 4 Yesenia · 6 Cesar
git remote add origin https://github.com/<usuario>/INF432_PF_G47.git
git push -u origin main
git push origin entrega-final
```

Antes de subir, cada integrante debe **reemplazar el correo provisional de sus commits**
(`214145522@est.uagrm.edu.bo`, etc.) por el de su cuenta de GitHub, para que GitHub le atribuya los
commits y el criterio 9 no quede limitado:

```bash
git config user.name  "Nombre Apellido"
git config user.email "correo-de-su-cuenta@users.noreply.github.com"
# reescribir solo los correos, sin cambiar mensajes ni fechas:
git filter-branch --env-filter '
  case "$GIT_AUTHOR_EMAIL" in
    214145522@est.uagrm.edu.bo) export GIT_AUTHOR_EMAIL="<correo real>";;
    220000727@est.uagrm.edu.bo) export GIT_AUTHOR_EMAIL="<correo real>";;
    213122057@est.uagrm.edu.bo) export GIT_AUTHOR_EMAIL="<correo real>";;
  esac' -- --all
git tag -d entrega-final && git tag -a entrega-final -m "Entrega final INF432 G47"
```

Si el repositorio es privado, agregar al docente como colaborador. En el aula virtual solo se sube
el enlace. **La etiqueta debe crearse antes de la fecha límite** (−10 puntos por día de retraso).

## 9. Reproducibilidad

Semilla única del grupo: **47** (fuentes, particiones, k-means, árbol y muestreo de Prophet).
Los parámetros del negocio viven en `Oro.parametro` (9 filas), no en el código.
Versiones exactas en `mineria/requirements.txt`.
Resultados de las dos cargas completas seguidas: **62 tablas comparadas, 0 diferencias, P1 = PASS**.
