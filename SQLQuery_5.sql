/*
  RESTOBAR OASIS - tres modelos estrella para Power BI
  Requisito: ya deben existir las 21 tablas y las vistas vw_PBI_*.
  No crea tablas ni modifica datos: solo crea/actualiza vistas.
  Ejecutar conectado al servidor donde existe Restobar_Oasis_21.
*/
USE [Restobar_Oasis_21];
GO
SET NOCOUNT ON;
GO

/* Dimension compartida: calendario continuo entre todos los movimientos. */
CREATE OR ALTER VIEW dbo.vw_Star_DimFecha
AS
WITH FechasOrigen AS (
    SELECT CONVERT(date,FechaEmision) AS Fecha FROM dbo.Factura
    UNION SELECT CONVERT(date,Fecha) FROM dbo.Pago
    UNION SELECT CONVERT(date,Fecha) FROM dbo.OrdenCompra
), Limites AS (
    SELECT MIN(Fecha) AS FechaInicio,MAX(Fecha) AS FechaFin FROM FechasOrigen
), Numeros AS (
    SELECT ROW_NUMBER() OVER(ORDER BY (SELECT NULL))-1 AS N
    FROM sys.all_objects AS a CROSS JOIN sys.all_objects AS b
)
SELECT DATEADD(DAY,n.N,l.FechaInicio) AS Fecha,
       YEAR(DATEADD(DAY,n.N,l.FechaInicio)) AS Anio,
       MONTH(DATEADD(DAY,n.N,l.FechaInicio)) AS MesNumero,
       DATENAME(MONTH,DATEADD(DAY,n.N,l.FechaInicio)) AS MesNombre,
       DATEPART(QUARTER,DATEADD(DAY,n.N,l.FechaInicio)) AS Trimestre,
       DAY(DATEADD(DAY,n.N,l.FechaInicio)) AS DiaMes,
       DATEPART(WEEKDAY,DATEADD(DAY,n.N,l.FechaInicio)) AS DiaSemanaNumero
FROM Limites AS l
JOIN Numeros AS n ON n.N<=DATEDIFF(DAY,l.FechaInicio,l.FechaFin);
GO

/* Dimensiones compartidas por los modelos estrella. */
CREATE OR ALTER VIEW dbo.vw_Star_DimCliente
AS
SELECT Id AS ClienteId,Nombre,Telefono,Email,PuntosFidelidad
FROM dbo.Cliente;
GO

CREATE OR ALTER VIEW dbo.vw_Star_DimProducto
AS
SELECT p.Id AS ProductoId,p.Nombre AS Producto,p.CategoriaId,
       p.Descripcion,p.Precio AS PrecioLista,p.Disponible
FROM dbo.Producto AS p;
GO

CREATE OR ALTER VIEW dbo.vw_Star_DimCategoria
AS
SELECT Id AS CategoriaId,Nombre AS Categoria,Tipo AS TipoCategoria
FROM dbo.Categoria;
GO

CREATE OR ALTER VIEW dbo.vw_Star_DimMesa
AS
SELECT Id AS MesaId,Numero AS NumeroMesa,Capacidad,Estado AS EstadoMesa,Ubicacion
FROM dbo.Mesa;
GO

CREATE OR ALTER VIEW dbo.vw_Star_DimServicio
AS
SELECT DISTINCT TipoServicio AS Servicio
FROM dbo.Pedido;
GO

CREATE OR ALTER VIEW dbo.vw_Star_DimPromocion
AS
SELECT Id AS PromocionId,Nombre AS Promocion,Descripcion,
       DescuentoPorcentaje,FechaInicio,FechaFin
FROM dbo.Promocion;
GO

CREATE OR ALTER VIEW dbo.vw_Star_DimMetodoPago
AS
SELECT DISTINCT MetodoPago
FROM dbo.Pago;
GO

CREATE OR ALTER VIEW dbo.vw_Star_DimProveedor
AS
SELECT Id AS ProveedorId,Nombre AS Proveedor,Contacto,Telefono,Direccion
FROM dbo.Proveedor;
GO

CREATE OR ALTER VIEW dbo.vw_Star_DimInsumo
AS
SELECT Id AS InsumoId,Nombre AS Insumo,UnidadMedida,StockActual,StockMinimo
FROM dbo.Insumo;
GO

/* ESTRELLA 1 - VENTAS
   Grano: una fila por producto vendido dentro de una factura. */
CREATE OR ALTER VIEW dbo.vw_Star_FactVentas
AS
SELECT d.FechaVenta,d.FacturaId,d.PedidoId,d.DetallePedidoId,
       d.ClienteId,d.ProductoId,d.CategoriaId,p.MesaId,p.PromocionId,
       p.TipoServicio AS Servicio,
       d.Cantidad,d.PrecioUnitario,d.VentaBrutaLinea,
       d.DescuentoLinea,d.VentaNetaLinea,
       CONVERT(decimal(18,2),CASE WHEN f.Subtotal-vf.Descuento=0 THEN 0
          ELSE ROUND(d.VentaNetaLinea*f.Impuesto/(f.Subtotal-vf.Descuento),2) END) AS ImpuestoAsignado,
       CONVERT(decimal(18,2),d.VentaNetaLinea+
          CASE WHEN f.Subtotal-vf.Descuento=0 THEN 0
               ELSE ROUND(d.VentaNetaLinea*f.Impuesto/(f.Subtotal-vf.Descuento),2) END) AS VentaConImpuestoLinea
FROM dbo.vw_PBI_VentasDetalle AS d
JOIN dbo.Pedido AS p ON p.Id=d.PedidoId
JOIN dbo.Factura AS f ON f.Id=d.FacturaId
JOIN dbo.vw_PBI_Facturas AS vf ON vf.FacturaId=f.Id;
GO

/* ESTRELLA 2 - PAGOS
   Grano: una fila por transacción de pago. */
CREATE OR ALTER VIEW dbo.vw_Star_FactPagos
AS
SELECT CONVERT(date,p.Fecha) AS FechaPago,p.Id AS PagoId,
       p.FacturaId,f.PedidoId,pe.ClienteId,p.MetodoPago,
       p.EstadoTransaccion,p.Monto
FROM dbo.Pago AS p
JOIN dbo.Factura AS f ON f.Id=p.FacturaId
JOIN dbo.Pedido AS pe ON pe.Id=f.PedidoId;
GO

/* ESTRELLA 3 - COMPRAS / ABASTECIMIENTO
   Grano: una fila por insumo dentro de una orden de compra.
   Es historial de compras; la tabla actual no conserva movimientos de stock. */
CREATE OR ALTER VIEW dbo.vw_Star_FactCompras
AS
SELECT oc.Fecha AS FechaCompra,oc.Id AS OrdenCompraId,
       oc.ProveedorId,doc.InsumoId,oc.Estado AS EstadoOrden,
       doc.Cantidad,doc.PrecioUnitario,
       CONVERT(decimal(18,2),doc.Cantidad*doc.PrecioUnitario) AS ImporteCompra
FROM dbo.DetalleOrdenCompra AS doc
JOIN dbo.OrdenCompra AS oc ON oc.Id=doc.OrdenCompraId;
GO

/* Verificacion: deben salir 3 modelos hechos y 10 dimensiones. */
SELECT name AS VistaEstrella
FROM sys.views
WHERE name LIKE N'vw_Star_%'
ORDER BY name;
GO

/* RELACIONES EN POWER BI (1 a muchos, filtro desde Dimension hacia Hecho)

   ESTRELLA VENTAS
   vw_Star_DimFecha[Fecha]             -> vw_Star_FactVentas[FechaVenta]
   vw_Star_DimCliente[ClienteId]        -> vw_Star_FactVentas[ClienteId]
   vw_Star_DimProducto[ProductoId]     -> vw_Star_FactVentas[ProductoId]
   vw_Star_DimCategoria[CategoriaId]   -> vw_Star_FactVentas[CategoriaId]
   vw_Star_DimMesa[MesaId]             -> vw_Star_FactVentas[MesaId]
   vw_Star_DimPromocion[PromocionId]   -> vw_Star_FactVentas[PromocionId]
   vw_Star_DimServicio[Servicio]       -> vw_Star_FactVentas[Servicio]

   ESTRELLA PAGOS
   vw_Star_DimFecha[Fecha]             -> vw_Star_FactPagos[FechaPago]
   vw_Star_DimCliente[ClienteId]        -> vw_Star_FactPagos[ClienteId]
   vw_Star_DimMetodoPago[MetodoPago]    -> vw_Star_FactPagos[MetodoPago]

   ESTRELLA COMPRAS
   vw_Star_DimFecha[Fecha]             -> vw_Star_FactCompras[FechaCompra]
   vw_Star_DimProveedor[ProveedorId]   -> vw_Star_FactCompras[ProveedorId]
   vw_Star_DimInsumo[InsumoId]         -> vw_Star_FactCompras[InsumoId]

   En Power BI, cada dimension debe tener cardinalidad "Uno" y cada hecho
   "Varios". No conectes las tablas de hechos directamente entre si.
*/
