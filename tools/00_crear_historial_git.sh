#!/bin/bash
# INF432 · Grupo 47
# tools/00_crear_historial_git.sh
#
# SOLO hace falta si descargaste el proyecto como ZIP (el ZIP no incluye la
# carpeta .git). Crea el repositorio, los 17 commits repartidos entre los tres
# integrantes segun los roles del Anexo A, y la etiqueta entrega-final.
#
# Uso, desde Git Bash, parado en la raiz del proyecto:
#     bash tools/00_crear_historial_git.sh
#
# Los correos son provisionales: cambialos por los de cada cuenta de GitHub
# antes de subir (ver Parte 7 del manual).
set -e
cd "$(dirname "$0")/.."
if [ -d .git ]; then echo "El repositorio ya existe: no se hace nada."; exit 0; fi
git init -q
git config user.name "Grupo 47 · INF432"
git config user.email "214145522@est.uagrm.edu.bo"
git config core.autocrlf false
D='Torres Alaniz Dussan Faridh <214145522@est.uagrm.edu.bo>'
Y='Yesenia Alison Canaviri Mamani <220000727@est.uagrm.edu.bo>'
C='Cesar Augusto Silva Serrate <213122057@est.uagrm.edu.bo>'
c(){ git add -A -- $2; git commit -q --author="$1" -m "$3"; }

c "$D" ".gitignore data/raw tools/01_preparar_fuentes.py" "fuentes: 3 fuentes heterogeneas, manifiesto SHA-256 y generador del plan comercial (semilla 47)"
c "$D" "sql/00_base_y_esquemas sql/01_bronze" "bronce: base, 4 esquemas, 5 tablas de Control, parametros y carga BULK INSERT de 20 tablas sin transformar"
c "$D" "sql/02_silver" "plata: 20 tablas tipadas, 33 reglas de calidad, dedup con ROW_NUMBER y registro de rechazos"
c "$Y" "sql/03_gold" "oro: 13 dimensiones (SCD1 + SCD2 en producto), 9 hechos, 6 vistas de mineria, indices, diccionario y SP de resultados"
c "$Y" "mineria/00_comun.py mineria/requirements.txt mineria/01_prophet.ipynb mineria/02_arima_y_comparacion.ipynb mineria/figuras/p01_serie.png mineria/figuras/p02_descomposicion_stl.png mineria/figuras/p03_split.png mineria/figuras/p04_componentes.png mineria/figuras/p05_validacion_cruzada.png mineria/figuras/p06_pronostico.png mineria/figuras/a01_estacionariedad.png mineria/figuras/a02_diagnostico.png mineria/figuras/a03_comparacion.png mineria/figuras/a04_comparacion_mape.png data/processed/prophet_configuraciones.json data/processed/prophet_horizonte.csv data/processed/prophet_prueba.csv data/processed/prophet_resultados.json data/processed/arima_busqueda.json data/processed/comparacion_final.json data/processed/comparacion_pronosticos.csv data/processed/comparacion_semana_a_semana.csv data/processed/serie_semanal_online.csv" "mineria: Prophet con CV rodante e IC95, ARIMA diagnosticado y comparacion de 4 modelos sobre el mismo split"
c "$Y" "sql/05_pruebas/P3_scd2_dimension_producto.sql sql/05_pruebas/P4_integridad_y_requisitos.sql" "pruebas: P3 verifica SCD2 de producto y P4 los 19 requisitos minimos"
c "$D" "tools/replica_local.py sql/05_pruebas/P1_idempotencia_dos_cargas.sql sql/05_pruebas/P2_rechazos_reglas_calidad.sql sql/ejecutar_todo.sql data/processed/bitacora_cargas.csv data/processed/bitacora_cifras_control.csv data/processed/bitacora_etl.csv data/processed/cifras_control.csv data/processed/cifras_control_esperadas.json data/processed/rechazos_plata.csv data/processed/prueba_idempotencia.csv" "etl: replica local de las tres capas, dos cargas completas seguidas y prueba de idempotencia (62 tablas, 0 diferencias)"
c "$C" "sql/04_consultas tools/06_consultas_local.py data/processed/consultas" "consultas: C1-C7 sobre Oro con ROLLUP, CUBE, ventanas, RANK/NTILE y cohortes"
c "$C" "mineria/03_kmeans_productos.ipynb mineria/04_arbol_clasificacion_clientes.ipynb mineria/figuras/k01_eleccion_k.png mineria/figuras/k02_centroides.png mineria/figuras/k03_grupos.png mineria/figuras/t01_evaluacion.png mineria/figuras/t02_importancias.png mineria/figuras/t03_arbol.png mineria/figuras/t04_lift.png data/processed/kmeans_perfiles.csv data/processed/kmeans_resultados.json data/processed/segmentos_producto.csv data/processed/arbol_lift_deciles.csv data/processed/arbol_resultados.json data/processed/scores_cliente.csv data/processed/productos_metricas.csv data/processed/clientes_etiqueta.csv data/processed/cumplimiento_meta.csv" "mineria: k-means de productos (k=4, silueta 0.4396) y arbol de recompra (AUC 0.7768, lift 2.15x en el top 30%)"
c "$C" "powerbi tools/05_generar_powerbi.py" "powerbi: kit de conexion Import solo a Oro, 24 medidas DAX, 6 paginas y datos reales por pagina"
c "$D" "tools/02_cargar_dw.py tools/03_verificar_sqlserver.py tools/04_validar_sql.py data/processed/verificacion_sqlserver.csv" "verificacion: runner de los 14 scripts, validacion T-SQL con sqlglot y 83 verificaciones del DW contra las cifras del informe"
c "$C" "tools/07_diagramas.py docs/figuras tools/08_informe.py docs/INF432_PF_G47_Informe.docx docs/INF432_PF_G47_Informe.pdf" "informe: 30 paginas con la plantilla oficial, 27 figuras comentadas y anexos A/B/C"
c "$D" "tools/09_bitacora.py docs/INF432_PF_G47_Bitacora_ETL.pdf" "bitacora ETL: 6 secciones leidas de las tablas de Control, con las dos cargas y los 14 rechazos"
c "$C" "tools/10_diapositivas.py docs/INF432_PF_G47_Diapositivas.pptx docs/INF432_PF_G47_Diapositivas.pdf docs/DEFENSA.md docs/CHECKLIST_RUBRICA.md README.md" "entrega: 18 laminas (minimo 14 pt) con notas del orador, guion de defensa, checklist de rubrica y README"

git tag -a entrega-final -m "Entrega final INF432 · Grupo 47 · CicloVentas · II/2026"
echo "--- historial ---"
git log --format='%h %an · %s' | cat
echo "--- tag ---"
git tag -n | cat
echo "--- archivos ---"
git ls-files | wc -l
