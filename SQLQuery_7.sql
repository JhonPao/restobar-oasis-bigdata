/*
  RESTOBAR OASIS - PASO 7 de 9 - Script de validación y salud del sistema
  Base destino : Restobar_Oasis_21 | Microsoft SQL Server 2019+
  Requisito    : haber ejecutado los pasos 1 al 6 en orden.
  Propósito    : verificar que las 21 tablas, triggers, vistas e índices
                 están correctamente instalados y que los datos de demo
                 son consistentes. No modifica ningún objeto ni dato.
*/

USE [Restobar_Oasis_21];
GO
SET NOCOUNT ON;
GO

/* ═══════════════════════════════════════════════════════════════════
   1. INVENTARIO DE OBJETOS — debe mostrar los totales esperados
   ═══════════════════════════════════════════════════════════════════ */
SELECT
    N'Tablas (esperado: 21)'        AS Verificacion,
    COUNT(*) AS Encontrado,
    CASE WHEN COUNT(*) = 21 THEN N'OK' ELSE N'REVISAR' END AS Estado
FROM sys.tables
WHERE schema_id = SCHEMA_ID(N'dbo')

UNION ALL

SELECT
    N'Triggers (esperado: 6)',
    COUNT(*),
    CASE WHEN COUNT(*) = 6 THEN N'OK' ELSE N'REVISAR' END
FROM sys.triggers
WHERE parent_class = 1 AND is_ms_shipped = 0
  AND name IN (
        N'TR_DetallePedido_RecalcularSubtotal',
        N'TR_DetalleOrdenCompra_RecalcularTotal',
        N'TR_Insumo_ActualizarFechaInventario',
        N'TR_Reserva_ValidarCapacidadYHorario',
        N'TR_Factura_CalcularDescuentoEImpuesto',
        N'TR_Pago_ValidarTotalFactura')

UNION ALL

SELECT
    N'Vistas Power BI (esperado: 4)',
    COUNT(*),
    CASE WHEN COUNT(*) = 4 THEN N'OK' ELSE N'REVISAR' END
FROM sys.views WHERE name LIKE N'vw_PBI_%'

UNION ALL

SELECT
    N'Vistas Estrella (esperado: 13)',
    COUNT(*),
    CASE WHEN COUNT(*) = 13 THEN N'OK' ELSE N'REVISAR' END
FROM sys.views WHERE name LIKE N'vw_Star_%'

UNION ALL

SELECT
    N'Indice unico Email cliente (esperado: 1)',
    COUNT(*),
    CASE WHEN COUNT(*) = 1 THEN N'OK' ELSE N'REVISAR' END
FROM sys.indexes
WHERE object_id = OBJECT_ID(N'dbo.Cliente')
  AND name = N'UX_Cliente_Email'

UNION ALL

SELECT
    N'Columna Descuento en Factura (esperado: 1)',
    COUNT(*),
    CASE WHEN COUNT(*) = 1 THEN N'OK' ELSE N'REVISAR' END
FROM sys.columns
WHERE object_id = OBJECT_ID(N'dbo.Factura')
  AND name = N'Descuento';
GO

/* ═══════════════════════════════════════════════════════════════════
   2. DETALLE DE LAS 21 TABLAS — nombre, filas y fecha de creacion
   ═══════════════════════════════════════════════════════════════════ */
SELECT
    ROW_NUMBER() OVER (ORDER BY t.create_date) AS Nro,
    t.name                       AS Tabla,
    p.rows                       AS FilasAproximadas,
    CONVERT(date, t.create_date) AS FechaCreacion
FROM sys.tables AS t
JOIN sys.partitions AS p
     ON p.object_id = t.object_id AND p.index_id IN (0, 1)
WHERE t.schema_id = SCHEMA_ID(N'dbo')
ORDER BY t.create_date;
GO

/* ═══════════════════════════════════════════════════════════════════
   3. INTEGRIDAD REFERENCIAL — constraints violadas (debe estar vacio)
   ═══════════════════════════════════════════════════════════════════ */
DBCC CHECKCONSTRAINTS WITH ALL_CONSTRAINTS;
GO

/* ═══════════════════════════════════════════════════════════════════
   4. CONSISTENCIA DE DATOS CLAVE
   ═══════════════════════════════════════════════════════════════════ */

/* 4a. Pedidos ENTREGADO sin factura */
SELECT
    N'Pedidos ENTREGADO sin factura' AS Verificacion,
    COUNT(*)                         AS Cantidad,
    CASE WHEN COUNT(*) = 0 THEN N'OK' ELSE N'REVISAR' END AS Estado
FROM dbo.Pedido AS p
WHERE p.Estado = N'ENTREGADO'
  AND NOT EXISTS (SELECT 1 FROM dbo.Factura f WHERE f.PedidoId = p.Id);
GO

/* 4b. Facturas EMITIDA sin pago aprobado */
SELECT
    N'Facturas EMITIDA sin pago aprobado' AS Verificacion,
    COUNT(*)                               AS Cantidad,
    CASE WHEN COUNT(*) = 0 THEN N'OK' ELSE N'REVISAR' END AS Estado
FROM dbo.Factura AS f
WHERE f.Estado = N'EMITIDA'
  AND NOT EXISTS (
        SELECT 1 FROM dbo.Pago pa
        WHERE pa.FacturaId = f.Id
          AND pa.EstadoTransaccion = N'APROBADO');
GO

/* 4c. Insumos bajo stock minimo */
SELECT
    Nombre        AS Insumo,
    UnidadMedida,
    StockActual,
    StockMinimo,
    CONVERT(decimal(10,2), StockMinimo - StockActual) AS FaltanteEstimado
FROM dbo.Insumo
WHERE StockActual < StockMinimo
ORDER BY FaltanteEstimado DESC;
GO

/* 4d. Emails duplicados (debe estar vacio gracias a UX_Cliente_Email) */
SELECT Email, COUNT(*) AS Veces
FROM dbo.Cliente
WHERE Email IS NOT NULL
GROUP BY Email
HAVING COUNT(*) > 1;
GO

/* 4e. Coherencia financiera: (Subtotal - Descuento) + IGV + Propina = Total */
SELECT
    COUNT(*)                                              AS TotalFacturas,
    SUM(CASE WHEN ABS(f.Total
                     - (f.Subtotal - f.Descuento)
                     - f.Impuesto
                     - f.Propina) > 0.02
             THEN 1 ELSE 0 END)                           AS FacturasConDiferencia,
    CONVERT(decimal(18,2), SUM(f.Subtotal))               AS SumaSubtotales,
    CONVERT(decimal(18,2), SUM(f.Descuento))              AS SumaDescuentos,
    CONVERT(decimal(18,2), SUM(f.Impuesto))               AS SumaIGV,
    CONVERT(decimal(18,2), SUM(f.Propina))                AS SumaPropinas,
    CONVERT(decimal(18,2), SUM(f.Total))                  AS SumaTotales
FROM dbo.Factura AS f;
GO

/* ═══════════════════════════════════════════════════════════════════
   5. RESUMEN DE TRIGGERS — tabla y eventos que los activan
   ═══════════════════════════════════════════════════════════════════ */
SELECT
    tr.name                                               AS Trigger_Nombre,
    OBJECT_NAME(tr.parent_id)                             AS Tabla,
    CASE WHEN OBJECTPROPERTY(tr.object_id,'ExecIsInsertTrigger')=1 THEN 'INSERT ' ELSE '' END +
    CASE WHEN OBJECTPROPERTY(tr.object_id,'ExecIsUpdateTrigger')=1 THEN 'UPDATE ' ELSE '' END +
    CASE WHEN OBJECTPROPERTY(tr.object_id,'ExecIsDeleteTrigger')=1 THEN 'DELETE'  ELSE '' END
                                                          AS Eventos,
    CONVERT(date, tr.create_date)                         AS Creado,
    CONVERT(date, tr.modify_date)                         AS UltimaModificacion
FROM sys.triggers AS tr
WHERE tr.parent_class = 1 AND tr.is_ms_shipped = 0
ORDER BY Tabla, Trigger_Nombre;
GO

/* ═══════════════════════════════════════════════════════════════════
   6. MODELOS ESTRELLA — conteo de filas por cada hecho
   ═══════════════════════════════════════════════════════════════════ */
SELECT N'Ventas'  AS Modelo, COUNT_BIG(*) AS Filas FROM dbo.vw_Star_FactVentas
UNION ALL
SELECT N'Pagos',             COUNT_BIG(*)           FROM dbo.vw_Star_FactPagos
UNION ALL
SELECT N'Compras',           COUNT_BIG(*)           FROM dbo.vw_Star_FactCompras;
GO

PRINT N'Validacion completada. Revisa los resultados de cada seccion.';
GO
