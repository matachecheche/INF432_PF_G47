/* ============================================================================
   INF432 · Proyecto final · Grupo 47
   03_gold/02_hechos.sql

   Capa ORO · 9 tablas de hechos. GRANO DECLARADO de cada una:

   F1 fact_venta_detalle      una fila por LINEA de pedido de venta
   F2 fact_venta_pedido       una fila por PEDIDO de venta (cabecera)
   F3 fact_meta_ventas        una fila por TERRITORIO y MES del plan comercial
   F4 fact_cuota_vendedor     una fila por VENDEDOR y TRIMESTRE de cuota
   F5 fact_inventario_snapshot una fila por PRODUCTO, UBICACION y fecha de corte
   F6 fact_motivo_pedido      una fila por PEDIDO y MOTIVO (hecho sin medidas)
   F7 fact_pronostico         una fila por CORRIDA, SEMANA y tipo de punto
   F8 fact_segmento_producto  una fila por CORRIDA y PRODUCTO (k-means)
   F9 fact_score_cliente      una fila por CORRIDA y CLIENTE (arbol de decision)

   Todas las claves foraneas son NOT NULL: lo que no se resuelve apunta al
   miembro desconocido (-1) de la dimension correspondiente.
   ============================================================================ */
USE INF432_PF_G47;
GO
SET NOCOUNT ON;
GO

IF OBJECT_ID(N'Oro.fact_score_cliente', N'U')     IS NOT NULL DROP TABLE Oro.fact_score_cliente;
IF OBJECT_ID(N'Oro.fact_segmento_producto', N'U') IS NOT NULL DROP TABLE Oro.fact_segmento_producto;
IF OBJECT_ID(N'Oro.fact_pronostico', N'U')        IS NOT NULL DROP TABLE Oro.fact_pronostico;
IF OBJECT_ID(N'Oro.fact_motivo_pedido', N'U')     IS NOT NULL DROP TABLE Oro.fact_motivo_pedido;
IF OBJECT_ID(N'Oro.fact_inventario_snapshot', N'U') IS NOT NULL DROP TABLE Oro.fact_inventario_snapshot;
IF OBJECT_ID(N'Oro.fact_cuota_vendedor', N'U')    IS NOT NULL DROP TABLE Oro.fact_cuota_vendedor;
IF OBJECT_ID(N'Oro.fact_meta_ventas', N'U')       IS NOT NULL DROP TABLE Oro.fact_meta_ventas;
IF OBJECT_ID(N'Oro.fact_venta_pedido', N'U')      IS NOT NULL DROP TABLE Oro.fact_venta_pedido;
IF OBJECT_ID(N'Oro.fact_venta_detalle', N'U')     IS NOT NULL DROP TABLE Oro.fact_venta_detalle;
GO

/* ---------------------- F1 · fact_venta_detalle --------------------------- */
CREATE TABLE Oro.fact_venta_detalle (
    venta_detalle_key     BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_oro_fvd PRIMARY KEY,
    sales_order_id        INT           NOT NULL,   -- dimension degenerada
    sales_order_detail_id INT           NOT NULL,   -- dimension degenerada
    fecha_pedido_key      INT           NOT NULL CONSTRAINT FK_oro_fvd_fped  REFERENCES Oro.dim_fecha(fecha_key),
    fecha_envio_key       INT           NOT NULL CONSTRAINT FK_oro_fvd_fenv  REFERENCES Oro.dim_fecha(fecha_key),
    producto_key          INT           NOT NULL CONSTRAINT FK_oro_fvd_prod  REFERENCES Oro.dim_producto(producto_key),
    cliente_key           INT           NOT NULL CONSTRAINT FK_oro_fvd_cli   REFERENCES Oro.dim_cliente(cliente_key),
    territorio_key        INT           NOT NULL CONSTRAINT FK_oro_fvd_terr  REFERENCES Oro.dim_territorio(territorio_key),
    canal_key             INT           NOT NULL CONSTRAINT FK_oro_fvd_canal REFERENCES Oro.dim_canal(canal_key),
    oferta_key            INT           NOT NULL CONSTRAINT FK_oro_fvd_ofe   REFERENCES Oro.dim_oferta(oferta_key),
    vendedor_key          INT           NOT NULL CONSTRAINT FK_oro_fvd_vend  REFERENCES Oro.dim_vendedor(vendedor_key),
    estado_pedido_key     INT           NOT NULL CONSTRAINT FK_oro_fvd_est   REFERENCES Oro.dim_estado_pedido(estado_key),
    cantidad              SMALLINT      NOT NULL,
    precio_unitario       DECIMAL(19,4) NOT NULL,
    pct_descuento         DECIMAL(9,4)  NOT NULL,
    importe_descuento     DECIMAL(19,4) NOT NULL,
    venta_neta            DECIMAL(19,4) NOT NULL,
    costo_total           DECIMAL(19,4) NOT NULL,
    margen_bruto          DECIMAL(19,4) NOT NULL,
    CONSTRAINT UQ_oro_fvd_neg UNIQUE (sales_order_id, sales_order_detail_id)
);
GO

/* ---------------------- F2 · fact_venta_pedido ---------------------------- */
CREATE TABLE Oro.fact_venta_pedido (
    pedido_key          BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_oro_fvp PRIMARY KEY,
    sales_order_id      INT           NOT NULL,
    fecha_pedido_key    INT           NOT NULL CONSTRAINT FK_oro_fvp_fped  REFERENCES Oro.dim_fecha(fecha_key),
    fecha_envio_key     INT           NOT NULL CONSTRAINT FK_oro_fvp_fenv  REFERENCES Oro.dim_fecha(fecha_key),
    fecha_venc_key      INT           NOT NULL CONSTRAINT FK_oro_fvp_fven  REFERENCES Oro.dim_fecha(fecha_key),
    cliente_key         INT           NOT NULL CONSTRAINT FK_oro_fvp_cli   REFERENCES Oro.dim_cliente(cliente_key),
    territorio_key      INT           NOT NULL CONSTRAINT FK_oro_fvp_terr  REFERENCES Oro.dim_territorio(territorio_key),
    canal_key           INT           NOT NULL CONSTRAINT FK_oro_fvp_canal REFERENCES Oro.dim_canal(canal_key),
    vendedor_key        INT           NOT NULL CONSTRAINT FK_oro_fvp_vend  REFERENCES Oro.dim_vendedor(vendedor_key),
    envio_key           INT           NOT NULL CONSTRAINT FK_oro_fvp_env   REFERENCES Oro.dim_envio(envio_key),
    moneda_key          INT           NOT NULL CONSTRAINT FK_oro_fvp_mon   REFERENCES Oro.dim_moneda(moneda_key),
    estado_pedido_key   INT           NOT NULL CONSTRAINT FK_oro_fvp_est   REFERENCES Oro.dim_estado_pedido(estado_key),
    num_lineas          INT           NOT NULL,
    unidades            INT           NOT NULL,
    sub_total           DECIMAL(19,4) NOT NULL,
    impuesto            DECIMAL(19,4) NOT NULL,
    flete               DECIMAL(19,4) NOT NULL,
    total_pedido        DECIMAL(19,4) NOT NULL,
    dias_envio          INT           NULL,
    tasa_cambio         DECIMAL(19,6) NULL,
    CONSTRAINT UQ_oro_fvp_neg UNIQUE (sales_order_id)
);
GO

/* ---------------------- F3 · fact_meta_ventas ----------------------------- */
CREATE TABLE Oro.fact_meta_ventas (
    meta_key              INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_oro_fmeta PRIMARY KEY,
    territorio_key        INT           NOT NULL CONSTRAINT FK_oro_fmeta_terr REFERENCES Oro.dim_territorio(territorio_key),
    fecha_key             INT           NOT NULL CONSTRAINT FK_oro_fmeta_fech REFERENCES Oro.dim_fecha(fecha_key),
    anio                  SMALLINT      NOT NULL,
    mes                   TINYINT       NOT NULL,
    meta_ingresos         DECIMAL(19,4) NOT NULL,
    presupuesto_marketing DECIMAL(19,4) NOT NULL,
    CONSTRAINT UQ_oro_fmeta_neg UNIQUE (territorio_key, fecha_key)
);
GO

/* ---------------------- F4 · fact_cuota_vendedor -------------------------- */
CREATE TABLE Oro.fact_cuota_vendedor (
    cuota_key        INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_oro_fcuota PRIMARY KEY,
    vendedor_key     INT           NOT NULL CONSTRAINT FK_oro_fcuota_vend REFERENCES Oro.dim_vendedor(vendedor_key),
    fecha_key        INT           NOT NULL CONSTRAINT FK_oro_fcuota_fech REFERENCES Oro.dim_fecha(fecha_key),
    cuota_trimestral DECIMAL(19,4) NOT NULL,
    CONSTRAINT UQ_oro_fcuota_neg UNIQUE (vendedor_key, fecha_key)
);
GO

/* ---------------------- F5 · fact_inventario_snapshot --------------------- */
CREATE TABLE Oro.fact_inventario_snapshot (
    inventario_key   INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_oro_finv PRIMARY KEY,
    producto_key     INT      NOT NULL CONSTRAINT FK_oro_finv_prod REFERENCES Oro.dim_producto(producto_key),
    ubicacion_key    INT      NOT NULL CONSTRAINT FK_oro_finv_ubi  REFERENCES Oro.dim_ubicacion(ubicacion_key),
    fecha_key        INT      NOT NULL CONSTRAINT FK_oro_finv_fech REFERENCES Oro.dim_fecha(fecha_key),
    unidades_stock   SMALLINT NOT NULL,
    punto_reorden    SMALLINT NOT NULL,
    stock_seguridad  SMALLINT NOT NULL,
    CONSTRAINT UQ_oro_finv_neg UNIQUE (producto_key, ubicacion_key, fecha_key)
);
GO

/* ---------------------- F6 · fact_motivo_pedido (sin medidas) ------------- */
CREATE TABLE Oro.fact_motivo_pedido (
    motivo_pedido_key BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_oro_fmp PRIMARY KEY,
    sales_order_id    INT NOT NULL,
    motivo_key        INT NOT NULL CONSTRAINT FK_oro_fmp_mot   REFERENCES Oro.dim_motivo(motivo_key),
    fecha_pedido_key  INT NOT NULL CONSTRAINT FK_oro_fmp_fech  REFERENCES Oro.dim_fecha(fecha_key),
    cliente_key       INT NOT NULL CONSTRAINT FK_oro_fmp_cli   REFERENCES Oro.dim_cliente(cliente_key),
    canal_key         INT NOT NULL CONSTRAINT FK_oro_fmp_canal REFERENCES Oro.dim_canal(canal_key),
    CONSTRAINT UQ_oro_fmp_neg UNIQUE (sales_order_id, motivo_key)
);
GO

/* ---------------------- F7 · fact_pronostico ------------------------------ */
CREATE TABLE Oro.fact_pronostico (
    pronostico_key BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_oro_fpron PRIMARY KEY,
    corrida_key    INT           NOT NULL CONSTRAINT FK_oro_fpron_corr REFERENCES Oro.dim_corrida_modelo(corrida_key),
    fecha_key      INT           NOT NULL CONSTRAINT FK_oro_fpron_fech REFERENCES Oro.dim_fecha(fecha_key),
    modelo         NVARCHAR(30)  NOT NULL,   -- PROPHET | ARIMA | REFERENCIA | REFERENCIA_ESTACIONAL
    semana_inicio  DATE          NOT NULL,
    tipo           VARCHAR(10)   NOT NULL,   -- AJUSTE | PRUEBA | FUTURO
    yhat           DECIMAL(19,4) NOT NULL,
    yhat_lo95      DECIMAL(19,4) NULL,
    yhat_hi95      DECIMAL(19,4) NULL,
    y_real         DECIMAL(19,4) NULL,
    error_abs      DECIMAL(19,4) NULL,
    CONSTRAINT UQ_oro_fpron_neg UNIQUE (corrida_key, semana_inicio, tipo),
    CONSTRAINT CK_oro_fpron_tipo CHECK (tipo IN ('AJUSTE','PRUEBA','FUTURO'))
);
GO

/* ---------------------- F8 · fact_segmento_producto ----------------------- */
CREATE TABLE Oro.fact_segmento_producto (
    segmento_key           INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_oro_fseg PRIMARY KEY,
    corrida_key            INT           NOT NULL CONSTRAINT FK_oro_fseg_corr REFERENCES Oro.dim_corrida_modelo(corrida_key),
    producto_key           INT           NOT NULL CONSTRAINT FK_oro_fseg_prod REFERENCES Oro.dim_producto(producto_key),
    fecha_key              INT           NOT NULL CONSTRAINT FK_oro_fseg_fech REFERENCES Oro.dim_fecha(fecha_key),
    cluster_id             INT           NOT NULL,
    etiqueta_segmento      NVARCHAR(40)  NOT NULL,
    distancia_centroide    DECIMAL(19,6) NOT NULL,
    unidades_12m           INT           NOT NULL,
    venta_neta_12m         DECIMAL(19,4) NOT NULL,
    margen_pct             DECIMAL(9,4)  NOT NULL,
    semanas_activas        INT           NOT NULL,
    cv_demanda             DECIMAL(9,4)  NOT NULL,
    stock_actual           INT           NOT NULL,
    demanda_semanal        DECIMAL(19,4) NOT NULL,
    cobertura_semanas      DECIMAL(9,2)  NULL,
    punto_reorden_sugerido INT           NOT NULL,
    CONSTRAINT UQ_oro_fseg_neg UNIQUE (corrida_key, producto_key)
);
GO

/* ---------------------- F9 · fact_score_cliente --------------------------- */
CREATE TABLE Oro.fact_score_cliente (
    score_key       INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_oro_fscore PRIMARY KEY,
    corrida_key     INT           NOT NULL CONSTRAINT FK_oro_fscore_corr REFERENCES Oro.dim_corrida_modelo(corrida_key),
    cliente_key     INT           NOT NULL CONSTRAINT FK_oro_fscore_cli  REFERENCES Oro.dim_cliente(cliente_key),
    fecha_corte_key INT           NOT NULL CONSTRAINT FK_oro_fscore_fech REFERENCES Oro.dim_fecha(fecha_key),
    conjunto        VARCHAR(6)    NOT NULL,   -- TRAIN | TEST
    prob_recompra   DECIMAL(9,6)  NOT NULL,
    clase_predicha  BIT           NOT NULL,
    clase_real      BIT           NOT NULL,
    recencia_dias   INT           NOT NULL,
    frecuencia      INT           NOT NULL,
    monto           DECIMAL(19,4) NOT NULL,
    ticket_promedio DECIMAL(19,4) NOT NULL,
    tenure_dias     INT           NOT NULL,
    hoja_arbol      INT           NULL,
    CONSTRAINT UQ_oro_fscore_neg UNIQUE (corrida_key, cliente_key),
    CONSTRAINT CK_oro_fscore_conj CHECK (conjunto IN ('TRAIN','TEST'))
);
GO

PRINT '03/02 OK: 9 tablas de hechos creadas con grano declarado, FK NOT NULL y claves de negocio unicas.';
GO
