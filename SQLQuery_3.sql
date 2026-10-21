/*
  RESTOBAR OASIS - complemento para la base ya instalada
  Base destino: Restobar_Oasis_21 | Microsoft SQL Server 2019+

  Conserva las 21 tablas existentes. Agrega triggers, vistas para Power BI
  y ventas ficticias de demostración. No borra ni recrea la base.
  Ejecutar conectado a Restobar_Oasis_21. Se puede volver a ejecutar:
  los triggers/vistas se actualizan y las ventas demo no se duplican.
*/

IF DB_NAME() <> N'Restobar_Oasis_21'
    THROW 51000, 'Conectate a la base de datos Restobar_Oasis_21 antes de ejecutar este complemento.', 1;
GO

/* Mantiene el subtotal del pedido al agregar, editar o quitar productos. */
CREATE OR ALTER TRIGGER dbo.TR_DetallePedido_RecalcularSubtotal
ON dbo.DetallePedido
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    ;WITH PedidosAfectados AS (
        SELECT PedidoId FROM inserted
        UNION
        SELECT PedidoId FROM deleted
    )
    UPDATE p
       SET Subtotal = COALESCE(t.Importe, 0)
    FROM dbo.Pedido AS p
    JOIN PedidosAfectados AS a ON a.PedidoId = p.Id
    OUTER APPLY (
        SELECT SUM(CONVERT(decimal(18,2), d.Cantidad * d.PrecioUnitario)) AS Importe
        FROM dbo.DetallePedido AS d
        WHERE d.PedidoId = p.Id
    ) AS t;
END;
GO

/* Mantiene automáticamente el total de la orden de compra. */
CREATE OR ALTER TRIGGER dbo.TR_DetalleOrdenCompra_RecalcularTotal
ON dbo.DetalleOrdenCompra
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    ;WITH OrdenesAfectadas AS (
        SELECT OrdenCompraId FROM inserted
        UNION
        SELECT OrdenCompraId FROM deleted
    )
    UPDATE oc
       SET Total = COALESCE(t.Importe, 0)
    FROM dbo.OrdenCompra AS oc
    JOIN OrdenesAfectadas AS a ON a.OrdenCompraId = oc.Id
    OUTER APPLY (
        SELECT SUM(CONVERT(decimal(18,2), d.Cantidad * d.PrecioUnitario)) AS Importe
        FROM dbo.DetalleOrdenCompra AS d
        WHERE d.OrdenCompraId = oc.Id
    ) AS t;
END;
GO

/* Registra cuándo cambió el inventario asociado a un insumo. */
CREATE OR ALTER TRIGGER dbo.TR_Insumo_ActualizarFechaInventario
ON dbo.Insumo
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    ;WITH InventariosAfectados AS (
        SELECT InventarioId FROM inserted
        UNION
        SELECT InventarioId FROM deleted
    )
    UPDATE i
       SET FechaActualizacion = SYSUTCDATETIME()
    FROM dbo.Inventario AS i
    JOIN InventariosAfectados AS a ON a.InventarioId = i.Id;
END;
GO

/* Evita que los pagos aprobados superen el total facturado. */
CREATE OR ALTER TRIGGER dbo.TR_Pago_ValidarTotalFactura
ON dbo.Pago
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (
        SELECT 1
        FROM (SELECT DISTINCT FacturaId FROM inserted) AS x
        JOIN dbo.Factura AS f ON f.Id = x.FacturaId
        CROSS APPLY (
            SELECT SUM(p.Monto) AS TotalPagado
            FROM dbo.Pago AS p
            WHERE p.FacturaId = f.Id
              AND p.EstadoTransaccion = N'APROBADO'
        ) AS t
        WHERE COALESCE(t.TotalPagado, 0) > f.Total
    )
    BEGIN
        THROW 51001, 'El total de pagos aprobados no puede superar el total de la factura.', 1;
    END;
END;
GO

/* Modelo de consumo para Power BI: una fila por línea de producto vendida. */
CREATE OR ALTER VIEW dbo.vw_PBI_VentasDetalle
AS
SELECT
    CONVERT(date, f.FechaEmision) AS FechaVenta,
    f.FechaEmision,
    p.Id AS PedidoId,
    f.Id AS FacturaId,
    dp.Id AS DetallePedidoId,
    c.Id AS ClienteId,
    c.Nombre AS Cliente,
    pr.Id AS ProductoId,
    pr.Nombre AS Producto,
    cat.Id AS CategoriaId,
    cat.Nombre AS Categoria,
    cat.Tipo AS TipoCategoria,
    dp.Cantidad,
    dp.PrecioUnitario,
    CONVERT(decimal(18,2), dp.Cantidad * dp.PrecioUnitario) AS VentaLinea,
    p.TipoServicio,
    p.Estado AS EstadoPedido,
    me.Nombre AS Mesero,
    CONVERT(decimal(10,2), f.Impuesto) AS ImpuestoFactura,
    CONVERT(decimal(10,2), f.Propina) AS PropinaFactura,
    CONVERT(decimal(10,2), f.Total) AS TotalFactura
FROM dbo.DetallePedido AS dp
JOIN dbo.Pedido AS p ON p.Id = dp.PedidoId
JOIN dbo.Factura AS f ON f.PedidoId = p.Id
JOIN dbo.Producto AS pr ON pr.Id = dp.ProductoId
JOIN dbo.Categoria AS cat ON cat.Id = pr.CategoriaId
JOIN dbo.Cliente AS c ON c.Id = p.ClienteId
LEFT JOIN dbo.Mesero AS ms ON ms.EmpleadoId = p.MeseroId
LEFT JOIN dbo.Empleado AS me ON me.Id = ms.EmpleadoId;
GO

/* Modelo de consumo para Power BI: una fila por factura, sin duplicar importes. */
CREATE OR ALTER VIEW dbo.vw_PBI_Facturas
AS
SELECT
    CONVERT(date, f.FechaEmision) AS FechaVenta,
    f.FechaEmision,
    f.Id AS FacturaId,
    p.Id AS PedidoId,
    c.Id AS ClienteId,
    c.Nombre AS Cliente,
    m.Numero AS NumeroMesa,
    p.TipoServicio,
    p.Estado AS EstadoPedido,
    ca.Nombre AS Cajero,
    f.Subtotal,
    f.Impuesto,
    f.Propina,
    f.Total,
    f.Estado AS EstadoFactura
FROM dbo.Factura AS f
JOIN dbo.Pedido AS p ON p.Id = f.PedidoId
JOIN dbo.Cliente AS c ON c.Id = p.ClienteId
JOIN dbo.Mesa AS m ON m.Id = p.MesaId
LEFT JOIN dbo.Cajero AS cj ON cj.EmpleadoId = f.CajeroId
LEFT JOIN dbo.Empleado AS ca ON ca.Id = cj.EmpleadoId;
GO

/* Vista por método de pago para analizar efectivo, tarjeta y transferencias. */
CREATE OR ALTER VIEW dbo.vw_PBI_Pagos
AS
SELECT
    CONVERT(date, pa.Fecha) AS FechaPago,
    pa.Fecha,
    f.Id AS FacturaId,
    p.Id AS PedidoId,
    c.Id AS ClienteId,
    c.Nombre AS Cliente,
    pa.MetodoPago,
    pa.EstadoTransaccion,
    pa.Monto
FROM dbo.Pago AS pa
JOIN dbo.Factura AS f ON f.Id = pa.FacturaId
JOIN dbo.Pedido AS p ON p.Id = f.PedidoId
JOIN dbo.Cliente AS c ON c.Id = p.ClienteId;
GO

/* Vista para alertas de reposición de inventario. */
CREATE OR ALTER VIEW dbo.vw_PBI_Inventario
AS
SELECT
    i.Id AS InsumoId,
    i.Nombre AS Insumo,
    i.UnidadMedida,
    i.StockActual,
    i.StockMinimo,
    inv.FechaActualizacion,
    CASE WHEN i.StockActual <= i.StockMinimo THEN N'REPONER' ELSE N'OK' END AS EstadoStock
FROM dbo.Insumo AS i
JOIN dbo.Inventario AS inv ON inv.Id = i.InventarioId;
GO

/* Completa el catálogo con datos simulados, sin duplicar nombres existentes. */
INSERT dbo.Cliente (Nombre, Telefono, Email, PuntosFidelidad)
SELECT v.Nombre, v.Telefono, v.Email, v.Puntos
FROM (VALUES
 (N'Diego Paredes','999200004',N'diego.paredes@example.com',45),
 (N'Elena Vargas','999200005',N'elena.vargas@example.com',90),
 (N'Fernando Ruiz','999200006',N'fernando.ruiz@example.com',30),
 (N'Gabriela León','999200007',N'gabriela.leon@example.com',150),
 (N'Hugo Medina','999200008',N'hugo.medina@example.com',20)
) AS v(Nombre,Telefono,Email,Puntos)
WHERE NOT EXISTS (SELECT 1 FROM dbo.Cliente c WHERE c.Email=v.Email);

INSERT dbo.Producto (CategoriaId, Nombre, Descripcion, Precio, Disponible)
SELECT c.Id, v.Nombre, v.Descripcion, v.Precio, 1
FROM (VALUES
 (N'Platos principales',N'Arroz chaufa',N'Arroz salteado al wok con verduras y huevo.',CONVERT(decimal(10,2),24)),
 (N'Platos principales',N'Pollo a la parrilla',N'Pollo a la parrilla con guarnición de temporada.',CONVERT(decimal(10,2),32)),
 (N'Platos principales',N'Hamburguesa Oasis',N'Hamburguesa de la casa con papas.',CONVERT(decimal(10,2),25)),
 (N'Bebidas',N'Limonada',N'Limonada natural preparada al momento.',CONVERT(decimal(10,2),8)),
 (N'Bebidas',N'Pisco sour',N'Cóctel peruano preparado al momento.',CONVERT(decimal(10,2),18)),
 (N'Platos principales',N'Papas a la huancaína',N'Porción para compartir con salsa de la casa.',CONVERT(decimal(10,2),18))
) AS v(Categoria,Nombre,Descripcion,Precio)
JOIN dbo.Categoria c ON c.Nombre=v.Categoria
WHERE NOT EXISTS (SELECT 1 FROM dbo.Producto p WHERE p.Nombre=v.Nombre);
GO

/* Corrige el pedido inicial de demostración según el detalle realmente vendido. */
UPDATE p
   SET Subtotal = COALESCE(t.Importe,0)
FROM dbo.Pedido AS p
OUTER APPLY (
    SELECT SUM(CONVERT(decimal(18,2),d.Cantidad*d.PrecioUnitario)) AS Importe
    FROM dbo.DetallePedido AS d WHERE d.PedidoId=p.Id
) AS t
WHERE p.FechaHora='2026-10-20T13:00:00';

UPDATE f
   SET Subtotal=p.Subtotal,
       Total=p.Subtotal+f.Impuesto+f.Propina
FROM dbo.Factura AS f
JOIN dbo.Pedido AS p ON p.Id=f.PedidoId
WHERE p.FechaHora='2026-10-20T13:00:00';

UPDATE pa
   SET Monto=f.Total
FROM dbo.Pago AS pa
JOIN dbo.Factura AS f ON f.Id=pa.FacturaId
JOIN dbo.Pedido AS p ON p.Id=f.PedidoId
WHERE pa.EstadoTransaccion=N'APROBADO'
  AND p.FechaHora='2026-10-20T13:00:00';
GO

/* Ventas ficticias distribuidas en varias fechas para probar filtros y gráficos.
   Los datos son demostrativos, no corresponden a clientes reales. */
DECLARE @VentasDemo TABLE (
    FechaHora datetime2(0) PRIMARY KEY,
    MesaNumero int NOT NULL,
    EmailCliente nvarchar(254) NOT NULL,
    Producto nvarchar(100) NOT NULL,
    Cantidad smallint NOT NULL,
    MetodoPago nvarchar(30) NOT NULL,
    Propina decimal(10,2) NOT NULL
);
INSERT @VentasDemo VALUES
('2026-10-01T12:15:00',1,N'ana.torres@example.com',N'Ceviche clásico',1,N'TARJETA',3),
('2026-10-02T13:05:00',2,N'bruno.salas@example.com',N'Lomo saltado',2,N'EFECTIVO',5),
('2026-10-03T19:20:00',3,N'carla.rojas@example.com',N'Hamburguesa Oasis',2,N'TARJETA',4),
('2026-10-04T20:10:00',4,N'diego.paredes@example.com',N'Pisco sour',2,N'BILLETERA',3),
('2026-10-05T12:40:00',1,N'elena.vargas@example.com',N'Arroz chaufa',1,N'TRANSFERENCIA',2),
('2026-10-06T13:25:00',2,N'fernando.ruiz@example.com',N'Pollo a la parrilla',1,N'TARJETA',4),
('2026-10-07T18:55:00',3,N'gabriela.leon@example.com',N'Ceviche clásico',2,N'EFECTIVO',5),
('2026-10-08T19:35:00',4,N'hugo.medina@example.com',N'Lomo saltado',1,N'TARJETA',3),
('2026-10-09T12:30:00',1,N'ana.torres@example.com',N'Arroz chaufa',2,N'BILLETERA',3),
('2026-10-10T14:00:00',2,N'bruno.salas@example.com',N'Pollo a la parrilla',2,N'TRANSFERENCIA',5),
('2026-10-11T20:15:00',3,N'carla.rojas@example.com',N'Hamburguesa Oasis',1,N'TARJETA',2),
('2026-10-12T19:05:00',4,N'diego.paredes@example.com',N'Ceviche clásico',1,N'EFECTIVO',3),
('2026-10-13T13:45:00',1,N'elena.vargas@example.com',N'Lomo saltado',2,N'TARJETA',5),
('2026-10-14T18:40:00',2,N'fernando.ruiz@example.com',N'Papas a la huancaína',1,N'BILLETERA',2),
('2026-10-15T20:30:00',3,N'gabriela.leon@example.com',N'Pollo a la parrilla',1,N'TARJETA',4),
('2026-10-16T12:20:00',4,N'hugo.medina@example.com',N'Arroz chaufa',2,N'EFECTIVO',3),
('2026-10-17T14:10:00',1,N'ana.torres@example.com',N'Hamburguesa Oasis',1,N'TRANSFERENCIA',2),
('2026-10-18T19:50:00',2,N'bruno.salas@example.com',N'Ceviche clásico',2,N'TARJETA',5),
('2026-10-19T20:25:00',3,N'carla.rojas@example.com',N'Lomo saltado',1,N'BILLETERA',3),
('2026-10-20T20:40:00',4,N'diego.paredes@example.com',N'Pollo a la parrilla',2,N'TARJETA',5);

INSERT dbo.Pedido (MesaId,ClienteId,MeseroId,CocineroId,FechaHora,Estado,Subtotal,TipoServicio)
SELECT m.Id,c.Id,me.EmpleadoId,co.EmpleadoId,v.FechaHora,N'ENTREGADO',0,N'MESA'
FROM @VentasDemo AS v
JOIN dbo.Mesa AS m ON m.Numero=v.MesaNumero
JOIN dbo.Cliente AS c ON c.Email=v.EmailCliente
JOIN dbo.Mesero AS me ON me.EmpleadoId=(SELECT Id FROM dbo.Empleado WHERE Dni='70000002')
JOIN dbo.Cocinero AS co ON co.EmpleadoId=(SELECT Id FROM dbo.Empleado WHERE Dni='70000003')
WHERE NOT EXISTS (SELECT 1 FROM dbo.Pedido p WHERE p.FechaHora=v.FechaHora);

INSERT dbo.DetallePedido (PedidoId,ProductoId,Cantidad,PrecioUnitario,Notas)
SELECT p.Id,pr.Id,v.Cantidad,pr.Precio,N'Consumo de demostración'
FROM @VentasDemo AS v
JOIN dbo.Pedido AS p ON p.FechaHora=v.FechaHora
JOIN dbo.Producto AS pr ON pr.Nombre=v.Producto
WHERE NOT EXISTS (
    SELECT 1 FROM dbo.DetallePedido d WHERE d.PedidoId=p.Id AND d.ProductoId=pr.Id
);

INSERT dbo.Factura (PedidoId,CajeroId,FechaEmision,Subtotal,Impuesto,Propina,Total,Estado)
SELECT p.Id,ca.EmpleadoId,DATEADD(minute,20,p.FechaHora),p.Subtotal,0,v.Propina,
       p.Subtotal+v.Propina,N'EMITIDA'
FROM @VentasDemo AS v
JOIN dbo.Pedido AS p ON p.FechaHora=v.FechaHora
JOIN dbo.Cajero AS ca ON ca.EmpleadoId=(SELECT Id FROM dbo.Empleado WHERE Dni='70000004')
WHERE NOT EXISTS (SELECT 1 FROM dbo.Factura f WHERE f.PedidoId=p.Id);

INSERT dbo.Pago (FacturaId,Monto,MetodoPago,Fecha,EstadoTransaccion)
SELECT f.Id,f.Total,v.MetodoPago,DATEADD(minute,30,p.FechaHora),N'APROBADO'
FROM @VentasDemo AS v
JOIN dbo.Pedido AS p ON p.FechaHora=v.FechaHora
JOIN dbo.Factura AS f ON f.PedidoId=p.Id
WHERE NOT EXISTS (
    SELECT 1 FROM dbo.Pago pa WHERE pa.FacturaId=f.Id AND pa.EstadoTransaccion=N'APROBADO'
);
GO

/* Verificación de las tablas, triggers y vistas analíticas instaladas. */
SELECT N'Tablas base' AS Tipo,COUNT(*) AS Cantidad FROM sys.tables WHERE schema_id=SCHEMA_ID(N'dbo')
UNION ALL
SELECT N'Triggers',COUNT(*) FROM sys.triggers WHERE parent_class=1 AND is_ms_shipped=0
UNION ALL
SELECT N'Vistas Power BI',COUNT(*) FROM sys.views WHERE name LIKE N'vw_PBI_%';
GO

/* Pruebas rápidas para validar los datos desde SQL Server. */
SELECT TOP (20) * FROM dbo.vw_PBI_Facturas ORDER BY FechaEmision DESC;
SELECT FechaVenta,Categoria,Producto,SUM(Cantidad) AS Unidades,SUM(VentaLinea) AS Venta
FROM dbo.vw_PBI_VentasDetalle
GROUP BY FechaVenta,Categoria,Producto
ORDER BY FechaVenta,Venta DESC;
SELECT * FROM dbo.vw_PBI_Inventario ORDER BY EstadoStock,Insumo;
GO
