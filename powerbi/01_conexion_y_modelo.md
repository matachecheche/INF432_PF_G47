# 01 · Conexión y modelo · Grupo 47

## 1. Conexión (R7: solo capa Oro)

| Campo | Valor |
|---|---|
| Origen | Base de datos SQL Server |
| Servidor | el de la entrega (p. ej. `localhost` o `localhost\SQLEXPRESS`) |
| Base de datos | `INF432_PF_G47` |
| Modo | **Importar** (recomendado) · DirectQuery también válido |
| Esquema | **`Oro` exclusivamente** |
| Credenciales | Windows o base de datos; **nunca se guardan en el repositorio** |

Comprobación en la defensa: abrir el Editor avanzado de cualquier consulta y mostrar
que la única llamada a datos es `Sql.Database(ServidorDW, BaseDW)` seguida de
`{[Schema="Oro", Item="..."]}`. No hay `File.Contents`, `Csv.Document`, `Bronce` ni `Plata`.

## 2. Tablas que se cargan (24)

**13 dimensiones:** `dim_fecha`, `dim_producto`, `dim_cliente`, `dim_territorio`,
`dim_canal`, `dim_vendedor`, `dim_oferta`, `dim_envio`, `dim_ubicacion`, `dim_moneda`,
`dim_estado_pedido`, `dim_motivo`, `dim_corrida_modelo`.

**9 hechos:** `fact_venta_detalle`, `fact_venta_pedido`, `fact_meta_ventas`,
`fact_cuota_vendedor`, `fact_inventario_snapshot`, `fact_motivo_pedido`,
`fact_pronostico`, `fact_segmento_producto`, `fact_score_cliente`.

**4 vistas de apoyo de Oro:** `vw_serie_semanal_online`, `vw_cumplimiento_meta`,
`vw_productos_metricas`, `vw_clientes_rfm`.

> Las vistas se dejan **sin relaciones** (tablas de apoyo para gráficos específicos).
> Así no crean rutas ambiguas en el modelo.

## 3. Relaciones (todas 1 a varios, dirección simple)

| Desde (lado 1) | Hacia (lado *) | Activa | Nota |
|---|---|---|---|
| `dim_fecha[fecha_key]` | `fact_venta_detalle[fecha_pedido_key]` | Sí | relación principal de tiempo |
| `dim_fecha[fecha_key]` | `fact_venta_detalle[fecha_envio_key]` | **No** | rol secundario; se activa con `USERELATIONSHIP` |
| `dim_fecha[fecha_key]` | `fact_venta_pedido[fecha_pedido_key]` | Sí | |
| `dim_fecha[fecha_key]` | `fact_meta_ventas[fecha_key]` | Sí | la meta usa el primer día del mes |
| `dim_fecha[fecha_key]` | `fact_cuota_vendedor[fecha_key]` | Sí | |
| `dim_fecha[fecha_key]` | `fact_inventario_snapshot[fecha_key]` | Sí | |
| `dim_fecha[fecha_key]` | `fact_pronostico[fecha_key]` | Sí | |
| `dim_fecha[fecha_key]` | `fact_segmento_producto[fecha_key]` | Sí | |
| `dim_fecha[fecha_key]` | `fact_score_cliente[fecha_corte_key]` | Sí | |
| `dim_producto[producto_key]` | `fact_venta_detalle[producto_key]` | Sí | |
| `dim_producto[producto_key]` | `fact_inventario_snapshot[producto_key]` | Sí | |
| `dim_producto[producto_key]` | `fact_segmento_producto[producto_key]` | Sí | |
| `dim_cliente[cliente_key]` | `fact_venta_detalle[cliente_key]` | Sí | |
| `dim_cliente[cliente_key]` | `fact_venta_pedido[cliente_key]` | Sí | |
| `dim_cliente[cliente_key]` | `fact_score_cliente[cliente_key]` | Sí | |
| `dim_territorio[territorio_key]` | `fact_venta_detalle[territorio_key]` | Sí | dimensión conformada |
| `dim_territorio[territorio_key]` | `fact_venta_pedido[territorio_key]` | Sí | |
| `dim_territorio[territorio_key]` | `fact_meta_ventas[territorio_key]` | Sí | une base operacional y plan comercial |
| `dim_canal[canal_key]` | `fact_venta_detalle[canal_key]` | Sí | |
| `dim_canal[canal_key]` | `fact_venta_pedido[canal_key]` | Sí | |
| `dim_vendedor[vendedor_key]` | `fact_venta_detalle[vendedor_key]` | Sí | |
| `dim_vendedor[vendedor_key]` | `fact_cuota_vendedor[vendedor_key]` | Sí | |
| `dim_oferta[oferta_key]` | `fact_venta_detalle[oferta_key]` | Sí | |
| `dim_envio[envio_key]` | `fact_venta_pedido[envio_key]` | Sí | |
| `dim_moneda[moneda_key]` | `fact_venta_pedido[moneda_key]` | Sí | |
| `dim_estado_pedido[estado_key]` | `fact_venta_detalle[estado_pedido_key]` | Sí | |
| `dim_motivo[motivo_key]` | `fact_motivo_pedido[motivo_key]` | Sí | |
| `dim_ubicacion[ubicacion_key]` | `fact_inventario_snapshot[ubicacion_key]` | Sí | |
| `dim_corrida_modelo[corrida_key]` | `fact_pronostico[corrida_key]` | Sí | audita qué corrida produjo el número |
| `dim_corrida_modelo[corrida_key]` | `fact_segmento_producto[corrida_key]` | Sí | |
| `dim_corrida_modelo[corrida_key]` | `fact_score_cliente[corrida_key]` | Sí | |

`fact_motivo_pedido` también se relaciona con `fact_venta_pedido` por
`sales_order_id` **solo si se necesita**; por defecto se deja sin esa relación para
evitar un ciclo, y se usa únicamente con `dim_motivo`.

## 4. Configuración obligatoria después de cargar

1. `dim_fecha` → **Marcar como tabla de fechas** → columna `fecha`.
2. Ocultar todas las columnas `*_key` de los hechos (son internas).
3. Crear la tabla `_Medidas` y mover ahí las 24 medidas.
4. Formato: importes en USD con separador de miles; porcentajes con 1–2 decimales.
5. En `dim_producto` la consulta ya filtra `es_actual = 1` (SCD2): el informe muestra
   la foto vigente; el histórico completo sigue estando en el DW.

## 5. Por qué Importar y no DirectQuery

El DW tiene 121 317 líneas de venta: cabe holgadamente en memoria y el refresco
completo tarda segundos. Importar da respuesta inmediata en la defensa y permite
todas las funciones de inteligencia de tiempo. Con DirectQuery el modelo es idéntico,
pero `SAMEPERIODLASTYEAR` y las medias móviles generan más consultas al servidor.
