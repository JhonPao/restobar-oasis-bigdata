# Restobar Oasis — Base de Datos Big Data 🍹

Proyecto final del curso **Base de Datos Avanzadas y Big Data** (NRC 16811)  
Motor: **Microsoft SQL Server 2019+** | Base de datos: `Restobar_Oasis_21`

---

## ⚠️ Importante antes de ejecutar

- Ejecuta los scripts **en el orden indicado** (1 → 9).
- Conéctate siempre a la misma instancia de SQL Server.
- Cada script verifica la base de datos al inicio; si no existe, la crea.
- Los scripts son **idempotentes** a partir del paso 2: puedes volver a ejecutarlos sin duplicar datos.

---

## 📋 Orden de ejecución

| Paso | Archivo | Descripción | Depende de |
|------|---------|-------------|------------|
| 1 | `SQLQuery_1.sql` | **Instalación base** — crea las 21 tablas, índices y datos iniciales de demo | — |
| 2 | `SQLQuery_2.sql` | **Consultas analíticas** — 11 queries de análisis sobre vistas estrella (solo lectura) | Paso 5 |
| 3 | `SQLQuery_3.sql` | **Complemento v1** — triggers básicos, vistas Power BI y 20 ventas demo de octubre | Paso 1 |
| 4 | `SQLQuery_4.sql` | **Complemento v2** *(reemplaza al paso 3)* — 6 triggers robustos, 5 vistas PBI, datos 6 meses | Paso 1 |
| 5 | `SQLQuery_5.sql` | **Modelos estrella** — 3 tablas de hechos + 10 dimensiones (`vw_Star_*`) | Paso 4 |
| 6 | `SQLQuery_6.sql` | **Verificación rápida** — conteo de objetos e integridad de constraints | Paso 5 |
| 7 | `SQLQuery_7.sql` | **Validación completa** — salud del sistema, consistencia de datos y resumen financiero | Paso 5 |
| 8 | `SQLQuery_8.sql` | **Ampliación de datos** — más productos, insumos, proveedores y ventas masivas (6 meses) | Paso 4 |
| 9 | `SQLQuery_9.sql` | **Multi-canal** — habilita pedidos LLEVAR y DOMICILIO con constraint de integridad | Paso 8 |
| 10 | `22restobar_oasis_colab.py` | **Instalación base Google Colab** — versión en Python para Google Colab | — |
| 11 | `bigdata/bench.py` | **Experimento Big Data** — genera datos sintéticos (semilla 42), ejecuta ETL a Parquet y consultas Q1–Q5 con PySpark | — |

> **Nota sobre los pasos 3 y 4:** el paso 4 usa `CREATE OR ALTER TRIGGER` y por tanto *reemplaza* los triggers del paso 3. Si ejecutas ambos, el resultado es correcto. Si solo ejecutas uno, elige el **paso 4** ya que es la versión más completa.

---

## 🗂️ Las 21 tablas

```
#   Tabla                 Categoría
─────────────────────────────────────────────
 1  Usuario               Personal / acceso
 2  Empleado              Personal / acceso
 3  Mesero                Personal / acceso
 4  Cocinero              Personal / acceso
 5  Cajero                Personal / acceso
 6  Cliente               Clientes
 7  Mesa                  Operaciones de salón
 8  Reserva               Operaciones de salón
 9  Categoria             Menú
10  Producto              Menú
11  Inventario            Almacén
12  Insumo                Almacén
13  RecetaInsumo          Almacén
14  Proveedor             Compras
15  OrdenCompra           Compras
16  DetalleOrdenCompra    Compras
17  Promocion             Ventas
18  Pedido                Ventas
19  DetallePedido         Ventas
20  Factura               Facturación
21  Pago                  Facturación
```

---

## ⚙️ Triggers implementados (6)

| Trigger | Tabla | Función |
|---------|-------|---------|
| `TR_DetallePedido_RecalcularSubtotal` | DetallePedido | Mantiene el subtotal del pedido al agregar/editar/quitar productos |
| `TR_DetalleOrdenCompra_RecalcularTotal` | DetalleOrdenCompra | Mantiene el total de la orden de compra automáticamente |
| `TR_Insumo_ActualizarFechaInventario` | Insumo | Registra la fecha de última modificación del inventario |
| `TR_Reserva_ValidarCapacidadYHorario` | Reserva | Valida capacidad de mesa y evita solapamiento de horarios |
| `TR_Factura_CalcularDescuentoEImpuesto` | Factura | Calcula y guarda históricamente Descuento, IGV (18%) y Total |
| `TR_Pago_ValidarTotalFactura` | Pago | Evita que los pagos aprobados superen el total facturado |

---

## 📊 Modelos estrella para Power BI

### Estrella 1 — Ventas
```
vw_Star_DimFecha       →  vw_Star_FactVentas
vw_Star_DimCliente     →  vw_Star_FactVentas
vw_Star_DimProducto    →  vw_Star_FactVentas
vw_Star_DimCategoria   →  vw_Star_FactVentas
vw_Star_DimMesa        →  vw_Star_FactVentas
vw_Star_DimPromocion   →  vw_Star_FactVentas
vw_Star_DimServicio    →  vw_Star_FactVentas
```

### Estrella 2 — Pagos
```
vw_Star_DimFecha       →  vw_Star_FactPagos
vw_Star_DimCliente     →  vw_Star_FactPagos
vw_Star_DimMetodoPago  →  vw_Star_FactPagos
```

### Estrella 3 — Compras / Abastecimiento
```
vw_Star_DimFecha       →  vw_Star_FactCompras
vw_Star_DimProveedor   →  vw_Star_FactCompras
vw_Star_DimInsumo      →  vw_Star_FactCompras
```

---

## 🔑 Mejoras de integridad aplicadas

- **Email único en Cliente** — índice filtrado `UX_Cliente_Email` que permite `NULL` pero impide emails repetidos.
- **Descuento histórico en Factura** — columna `Descuento` que guarda el monto descontado en el momento de la venta, independientemente de si la promoción se elimina después.
- **Canal de servicio** — constraint `CK_Pedido_MesaServicio`: los pedidos MESA deben tener mesa asignada; LLEVAR y DOMICILIO no pueden tenerla.

---

## ⚡ Experimento Big Data (PySpark)

Carpeta `bigdata/`:

| Archivo | Descripción |
|---------|-------------|
| `bench.py` | Genera datos sintéticos (semilla 42), ejecuta el ETL a Parquet particionado por año/mes y las consultas Q1–Q5 con Spark; mide 1 calentamiento + 5 repeticiones |
| `resultados_completos.csv` | Resultados crudos (mediana, media, desviación y throughput) usados en el informe (evidencias E-08 y E-09) |

**Requisitos:** Python 3.10+, Java 17 o 21, `pip install pyspark==3.5.1 pandas numpy pyarrow psutil`

**Ejecución:**
```bash
cd bigdata
python bench.py 2 S1,S2,S3   # p = 2 hilos; escalas S1 (1e4), S2 (1e5), S3 (1e6) pedidos
python bench.py 1 S3         # EXP-04: paralelismo p = 1
```
Los datos se generan en `bigdata/data/` (ignorada por git). Cada ejecución produce `res_p<p>.csv`.

**Escalas:** S1 = 10 000 pedidos · S2 = 100 000 · S3 = 1 000 000 (≈ 3 millones de detalles).

**Resultados (Spark local[2], 2 vCPU, 7 GB RAM, mediana de 5 repeticiones):**

| Escala | ETL (s) | Throughput ETL (filas/s) | Q1–Q5 Spark (s) | Línea base 1 hilo, pandas (s) |
|--------|---------|--------------------------|-----------------|-------------------------------|
| S1 | 1,47 | 20 554 | 1,18 | 0,03 |
| S2 | 1,82 | 165 519 | 1,25 | 0,13 |
| S3 | 7,46 | 404 102 | 4,24 | 1,33 |

En S3, pasar de 1 a 2 hilos redujo el ETL de 11,38 s a 7,46 s (speedup 1,53).

> **Limitaciones:** datos sintéticos; no se midió CPU/RAM; la línea base es pandas de un hilo (no SQL Server); no se ejecutaron S0, S4 ni la prueba de falla de worker.

---

## ⚠️ Datos de demostración

Todos los datos insertados por los scripts SQL y generados por `bench.py` son **ficticios y simulados** con fines académicos. Los nombres de clientes, empleados, proveedores y correos son datos de prueba que no corresponden a personas reales.

---

## 👥 Equipo

Proyecto académico — Curso Big Data  
Carrera: Ingeniería de Sistemas Computacionales  
Semestre: 2026-2
