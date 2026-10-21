/*=============================================================================
  RESTOBAR OASIS - consultas analiticas para el Data Warehouse logico
  SQL Server 2019+

  Usa las vistas estrella existentes (vw_Star_*) como capa dimensional para
  analisis y Power BI. No crea, elimina ni modifica tablas, datos, triggers
  ni vistas. Conserva las 21 tablas operacionales.

  Requisito: ejecutar despues de RESTOBAR_OASIS_3_ESTRELLAS.sql.
  Ejecutar todo el archivo para obtener varios resultados analiticos.
  Los datos de ejemplo son simulados, no ventas reales.
=============================================================================*/
USE [Restobar_Oasis_21];
GO
SET NOCOUNT ON;
GO

/* 1. Resumen mensual: facturas, unidades, venta neta, impuesto y total. */
WITH PorFactura AS (
    SELECT FacturaId,
           MIN(FechaVenta) AS FechaVenta,
           SUM(Cantidad) AS Unidades,
           SUM(VentaNetaLinea) AS VentaNeta,
           SUM(ImpuestoAsignado) AS Impuesto,
           SUM(VentaConImpuestoLinea) AS VentaTotal
    FROM dbo.vw_Star_FactVentas
    GROUP BY FacturaId
)
SELECT YEAR(FechaVenta) AS Anio, MONTH(FechaVenta) AS Mes,
       COUNT_BIG(*) AS Facturas, SUM(Unidades) AS UnidadesVendidas,
       CONVERT(decimal(18,2),SUM(VentaNeta)) AS VentaNeta,
       CONVERT(decimal(18,2),SUM(Impuesto)) AS Impuestos,
       CONVERT(decimal(18,2),SUM(VentaTotal)) AS VentaTotal,
       CONVERT(decimal(18,2),AVG(VentaTotal)) AS TicketPromedio
FROM PorFactura
GROUP BY YEAR(FechaVenta), MONTH(FechaVenta)
ORDER BY Anio, Mes;
GO

/* 2. Productos con mayor venta: cantidad, ingresos y numero de facturas. */
SELECT TOP (10) v.ProductoId, p.Producto,
       SUM(v.Cantidad) AS UnidadesVendidas,
       COUNT(DISTINCT v.FacturaId) AS Facturas,
       CONVERT(decimal(18,2),SUM(v.VentaNetaLinea)) AS VentaNeta
FROM dbo.vw_Star_FactVentas AS v
JOIN dbo.vw_Star_DimProducto AS p ON p.ProductoId=v.ProductoId
GROUP BY v.ProductoId, p.Producto
ORDER BY VentaNeta DESC, UnidadesVendidas DESC;
GO

/* 3. Desempeno por categoria de producto. */
SELECT v.CategoriaId, c.Categoria, c.TipoCategoria,
       SUM(v.Cantidad) AS UnidadesVendidas,
       COUNT(DISTINCT v.FacturaId) AS Facturas,
       CONVERT(decimal(18,2),SUM(v.VentaBrutaLinea)) AS VentaBruta,
       CONVERT(decimal(18,2),SUM(v.DescuentoLinea)) AS Descuentos,
       CONVERT(decimal(18,2),SUM(v.VentaNetaLinea)) AS VentaNeta
FROM dbo.vw_Star_FactVentas AS v
JOIN dbo.vw_Star_DimCategoria AS c ON c.CategoriaId=v.CategoriaId
GROUP BY v.CategoriaId, c.Categoria, c.TipoCategoria
ORDER BY VentaNeta DESC;
GO

/* 4. Comparacion de canales: mesa, para llevar y domicilio. */
WITH PorFacturaServicio AS (
    SELECT FacturaId, Servicio,
           SUM(VentaConImpuestoLinea) AS VentaTotal,
           SUM(VentaNetaLinea) AS VentaNeta
    FROM dbo.vw_Star_FactVentas
    GROUP BY FacturaId, Servicio
)
SELECT Servicio, COUNT_BIG(*) AS Facturas,
       CONVERT(decimal(18,2),SUM(VentaNeta)) AS VentaNeta,
       CONVERT(decimal(18,2),SUM(VentaTotal)) AS VentaTotal,
       CONVERT(decimal(18,2),AVG(VentaTotal)) AS TicketPromedio
FROM PorFacturaServicio
GROUP BY Servicio
ORDER BY VentaTotal DESC;
GO

/* 5. Metodos de pago aprobados: transacciones y dinero recaudado. */
SELECT MetodoPago, COUNT_BIG(*) AS TransaccionesAprobadas,
       COUNT(DISTINCT FacturaId) AS FacturasPagadas,
       CONVERT(decimal(18,2),SUM(Monto)) AS MontoRecaudado
FROM dbo.vw_Star_FactPagos
WHERE EstadoTransaccion=N'APROBADO'
GROUP BY MetodoPago
ORDER BY MontoRecaudado DESC;
GO

/* 6. Clientes frecuentes y valor de compra acumulado. */
WITH PorClienteFactura AS (
    SELECT ClienteId, FacturaId,
           SUM(VentaConImpuestoLinea) AS ImporteFactura
    FROM dbo.vw_Star_FactVentas
    GROUP BY ClienteId, FacturaId
), TotalesCliente AS (
    SELECT ClienteId, COUNT_BIG(*) AS Facturas,
           SUM(ImporteFactura) AS VentaAcumulada,
           AVG(ImporteFactura) AS TicketPromedio
    FROM PorClienteFactura
    GROUP BY ClienteId
)
SELECT TOP (20) c.ClienteId, c.Nombre, c.Telefono, c.Email,
       tc.Facturas,
       CONVERT(decimal(18,2),tc.VentaAcumulada) AS VentaAcumulada,
       CONVERT(decimal(18,2),tc.TicketPromedio) AS TicketPromedio,
       c.PuntosFidelidad,
       CASE WHEN tc.Facturas>=2 THEN N'RECURRENTE' ELSE N'UNA COMPRA' END AS Segmento
FROM TotalesCliente AS tc
JOIN dbo.vw_Star_DimCliente AS c ON c.ClienteId=tc.ClienteId
ORDER BY tc.VentaAcumulada DESC;
GO

/* 7. Compras por proveedor: gasto y volumen historico. */
SELECT f.ProveedorId, p.Proveedor,
       COUNT(DISTINCT f.OrdenCompraId) AS OrdenesCompra,
       SUM(f.Cantidad) AS CantidadInsumos,
       CONVERT(decimal(18,2),SUM(f.ImporteCompra)) AS GastoTotal
FROM dbo.vw_Star_FactCompras AS f
JOIN dbo.vw_Star_DimProveedor AS p ON p.ProveedorId=f.ProveedorId
GROUP BY f.ProveedorId, p.Proveedor
ORDER BY GastoTotal DESC;
GO

/* 8. Promociones: uso, venta neta y descuento aplicado en lineas. */
SELECT v.PromocionId, COALESCE(p.Promocion,N'Sin promocion') AS Promocion,
       COUNT(DISTINCT v.FacturaId) AS Facturas,
       SUM(v.Cantidad) AS Unidades,
       CONVERT(decimal(18,2),SUM(v.DescuentoLinea)) AS DescuentoAplicado,
       CONVERT(decimal(18,2),SUM(v.VentaNetaLinea)) AS VentaNeta
FROM dbo.vw_Star_FactVentas AS v
LEFT JOIN dbo.vw_Star_DimPromocion AS p ON p.PromocionId=v.PromocionId
GROUP BY v.PromocionId, p.Promocion
ORDER BY VentaNeta DESC;
GO

/* 9. Insumos que requieren reposicion. */
SELECT InsumoId, Insumo, UnidadMedida, StockActual, StockMinimo,
       CONVERT(decimal(18,2),StockMinimo-StockActual) AS CantidadSugerida,
       EstadoStock, FechaActualizacion
FROM dbo.vw_PBI_Inventario
WHERE EstadoStock=N'REPONER'
ORDER BY CantidadSugerida DESC, Insumo;
GO

/* 10. Conciliacion de facturas frente a pagos aprobados. */
WITH PagosAprobados AS (
    SELECT FacturaId, SUM(Monto) AS TotalPagado
    FROM dbo.vw_Star_FactPagos
    WHERE EstadoTransaccion=N'APROBADO'
    GROUP BY FacturaId
)
SELECT f.FacturaId, f.PedidoId, f.FechaVenta, f.Cliente,
       CONVERT(decimal(18,2),f.Total) AS TotalFactura,
       CONVERT(decimal(18,2),COALESCE(pa.TotalPagado,0)) AS TotalPagado,
       CONVERT(decimal(18,2),f.Total-COALESCE(pa.TotalPagado,0)) AS Diferencia,
       CASE WHEN ABS(f.Total-COALESCE(pa.TotalPagado,0))<0.01
            THEN N'CONCILIADA' ELSE N'REVISAR' END AS EstadoConciliacion
FROM dbo.vw_PBI_Facturas AS f
LEFT JOIN PagosAprobados AS pa ON pa.FacturaId=f.FacturaId
ORDER BY f.FechaVenta DESC, f.FacturaId;
GO

/* 11. Pedidos por dia de semana: volumen e ingresos por factura. */
WITH PorFacturaDia AS (
    SELECT FacturaId, MIN(FechaVenta) AS FechaVenta,
           SUM(VentaConImpuestoLinea) AS VentaTotal
    FROM dbo.vw_Star_FactVentas
    GROUP BY FacturaId
)
SELECT DATENAME(WEEKDAY,FechaVenta) AS DiaSemana,
       DATEPART(WEEKDAY,FechaVenta) AS NumeroDia,
       COUNT_BIG(*) AS Facturas,
       CONVERT(decimal(18,2),SUM(VentaTotal)) AS VentaTotal,
       CONVERT(decimal(18,2),AVG(VentaTotal)) AS TicketPromedio
FROM PorFacturaDia
GROUP BY DATENAME(WEEKDAY,FechaVenta), DATEPART(WEEKDAY,FechaVenta)
ORDER BY NumeroDia;
GO
