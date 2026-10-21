/*
  RESTOBAR OASIS - complemento compatible con la instalacion de 21 tablas
  Requisito: ejecutar primero RESTOBAR_OASIS_21_TABLAS.sql.
  SQL Server 2019+. Este archivo conserva las 21 tablas existentes.
  No crea schemas, no agrega columnas y no elimina datos.
  Datos de ventas generados aqui son SIMULADOS para Power BI.
*/
USE [Restobar_Oasis_21];
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
GO

/* 1. Reglas de negocio: seis triggers */
CREATE OR ALTER TRIGGER dbo.TR_DetallePedido_RecalcularSubtotal
ON dbo.DetallePedido
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    ;WITH Afectados AS (
        SELECT PedidoId FROM inserted
        UNION
        SELECT PedidoId FROM deleted
    )
    UPDATE p
       SET Subtotal=COALESCE(x.Importe,0)
    FROM dbo.Pedido AS p
    JOIN Afectados AS a ON a.PedidoId=p.Id
    OUTER APPLY (
        SELECT SUM(CONVERT(decimal(18,2),d.Cantidad*d.PrecioUnitario)) AS Importe
        FROM dbo.DetallePedido AS d WHERE d.PedidoId=p.Id
    ) AS x;

    UPDATE f SET Subtotal=p.Subtotal
    FROM dbo.Factura AS f
    JOIN dbo.Pedido AS p ON p.Id=f.PedidoId
    JOIN (SELECT PedidoId FROM inserted UNION SELECT PedidoId FROM deleted) AS a
      ON a.PedidoId=p.Id;
END;
GO

CREATE OR ALTER TRIGGER dbo.TR_DetalleOrdenCompra_RecalcularTotal
ON dbo.DetalleOrdenCompra
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    ;WITH Afectadas AS (
        SELECT OrdenCompraId FROM inserted
        UNION
        SELECT OrdenCompraId FROM deleted
    )
    UPDATE oc SET Total=COALESCE(x.Importe,0)
    FROM dbo.OrdenCompra AS oc
    JOIN Afectadas AS a ON a.OrdenCompraId=oc.Id
    OUTER APPLY (
        SELECT SUM(CONVERT(decimal(18,2),d.Cantidad*d.PrecioUnitario)) AS Importe
        FROM dbo.DetalleOrdenCompra AS d WHERE d.OrdenCompraId=oc.Id
    ) AS x;
END;
GO

CREATE OR ALTER TRIGGER dbo.TR_Insumo_ActualizarFechaInventario
ON dbo.Insumo
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    ;WITH Afectados AS (
        SELECT InventarioId FROM inserted
        UNION
        SELECT InventarioId FROM deleted
    )
    UPDATE i SET FechaActualizacion=SYSUTCDATETIME()
    FROM dbo.Inventario AS i
    JOIN Afectados AS a ON a.InventarioId=i.Id;
END;
GO

CREATE OR ALTER TRIGGER dbo.TR_Reserva_ValidarCapacidadYHorario
ON dbo.Reserva
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (
        SELECT 1 FROM inserted AS r
        JOIN dbo.Mesa AS m ON m.Id=r.MesaId
        WHERE r.NumeroPersonas>m.Capacidad
    )
    BEGIN
        RAISERROR(N'La reserva supera la capacidad de la mesa.',16,1);
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    IF EXISTS (
        SELECT 1
        FROM inserted AS n
        JOIN dbo.Reserva AS r ON r.MesaId=n.MesaId AND r.Id<>n.Id
        CROSS APPLY (SELECT DATEADD(SECOND,DATEDIFF(SECOND,CONVERT(time,'00:00:00'),n.Hora),CONVERT(datetime2(0),n.Fecha)) AS InicioNuevo) AS ni
        CROSS APPLY (SELECT DATEADD(SECOND,DATEDIFF(SECOND,CONVERT(time,'00:00:00'),r.Hora),CONVERT(datetime2(0),r.Fecha)) AS InicioExistente) AS ri
        WHERE n.Estado IN (N'PENDIENTE',N'CONFIRMADA')
          AND r.Estado IN (N'PENDIENTE',N'CONFIRMADA')
          AND ni.InicioNuevo<DATEADD(HOUR,2,ri.InicioExistente)
          AND ri.InicioExistente<DATEADD(HOUR,2,ni.InicioNuevo)
    )
    BEGIN
        RAISERROR(N'La mesa ya tiene otra reserva activa en ese horario.',16,1);
        ROLLBACK TRANSACTION;
        RETURN;
    END;
END;
GO

/* Calcula y persiste Descuento, Impuesto (IGV 18%) y Total en cada factura.
   El descuento queda guardado históricamente aunque se elimine la promoción. */
CREATE OR ALTER TRIGGER dbo.TR_Factura_CalcularDescuentoEImpuesto
ON dbo.Factura
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF TRIGGER_NESTLEVEL(OBJECT_ID(N'dbo.TR_Factura_CalcularDescuentoEImpuesto'))>1 RETURN;

    UPDATE f
       SET Subtotal   = p.Subtotal,
           Descuento  = x.Descuento,                                          -- ← guardado histórico
           Impuesto   = ROUND((p.Subtotal - x.Descuento) * 0.18, 2),
           Total      = (p.Subtotal - x.Descuento)
                        + ROUND((p.Subtotal - x.Descuento) * 0.18, 2)
                        + f.Propina
    FROM dbo.Factura AS f
    JOIN inserted     AS n  ON n.Id  = f.Id
    JOIN dbo.Pedido   AS p  ON p.Id  = f.PedidoId
    LEFT JOIN dbo.Promocion AS pr ON pr.Id = p.PromocionId
    CROSS APPLY (
        SELECT CONVERT(decimal(10,2), ROUND(
            CASE WHEN pr.Id IS NOT NULL
                      AND CONVERT(date, p.FechaHora) BETWEEN pr.FechaInicio AND pr.FechaFin
                 THEN p.Subtotal * pr.DescuentoPorcentaje / 100.0
                 ELSE 0 END, 2)) AS Descuento
    ) AS x;
END;
GO

CREATE OR ALTER TRIGGER dbo.TR_Pago_ValidarTotalFactura
ON dbo.Pago
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (
        SELECT 1
        FROM (SELECT DISTINCT FacturaId FROM inserted) AS x
        JOIN dbo.Factura AS f ON f.Id=x.FacturaId
        CROSS APPLY (
            SELECT SUM(pa.Monto) AS Pagado
            FROM dbo.Pago AS pa
            WHERE pa.FacturaId=f.Id AND pa.EstadoTransaccion=N'APROBADO'
        ) AS s
        WHERE COALESCE(s.Pagado,0)>f.Total
    )
    BEGIN
        RAISERROR(N'Los pagos aprobados superan el total de la factura.',16,1);
        ROLLBACK TRANSACTION;
        RETURN;
    END;
END;
GO

/* 2. Vistas analiticas: importes a nivel factura y linea */
CREATE OR ALTER VIEW dbo.vw_PBI_Facturas
AS
SELECT CONVERT(date,f.FechaEmision) AS FechaVenta,
       f.FechaEmision,f.Id AS FacturaId,p.Id AS PedidoId,
       c.Id AS ClienteId,c.Nombre AS Cliente,m.Numero AS NumeroMesa,
       p.TipoServicio,p.Estado AS EstadoPedido,ca.Nombre AS Cajero,
       f.Subtotal,
       CONVERT(decimal(10,2),CASE WHEN pr.Id IS NOT NULL
          AND CONVERT(date,p.FechaHora) BETWEEN pr.FechaInicio AND pr.FechaFin
          THEN f.Subtotal*pr.DescuentoPorcentaje/100.0 ELSE 0 END) AS Descuento,
       f.Impuesto,f.Propina,f.Total,f.Estado AS EstadoFactura
FROM dbo.Factura AS f
JOIN dbo.Pedido AS p ON p.Id=f.PedidoId
JOIN dbo.Cliente AS c ON c.Id=p.ClienteId
LEFT JOIN dbo.Mesa AS m ON m.Id=p.MesaId
LEFT JOIN dbo.Promocion AS pr ON pr.Id=p.PromocionId
LEFT JOIN dbo.Cajero AS cj ON cj.EmpleadoId=f.CajeroId
LEFT JOIN dbo.Empleado AS ca ON ca.Id=cj.EmpleadoId;
GO

CREATE OR ALTER VIEW dbo.vw_PBI_VentasDetalle
AS
SELECT CONVERT(date,f.FechaEmision) AS FechaVenta,f.FechaEmision,
       p.Id AS PedidoId,f.Id AS FacturaId,dp.Id AS DetallePedidoId,
       c.Id AS ClienteId,c.Nombre AS Cliente,pr.Id AS ProductoId,
       pr.Nombre AS Producto,cat.Id AS CategoriaId,cat.Nombre AS Categoria,
       cat.Tipo AS TipoCategoria,dp.Cantidad,dp.PrecioUnitario,
       CONVERT(decimal(18,2),dp.Cantidad*dp.PrecioUnitario) AS VentaBrutaLinea,
       CONVERT(decimal(18,2),CASE WHEN p.Subtotal=0 THEN 0 ELSE
         ROUND(v.Descuento*(dp.Cantidad*dp.PrecioUnitario)/p.Subtotal,2) END) AS DescuentoLinea,
       CONVERT(decimal(18,2),CASE WHEN p.Subtotal=0 THEN 0 ELSE
         (dp.Cantidad*dp.PrecioUnitario)-ROUND(v.Descuento*(dp.Cantidad*dp.PrecioUnitario)/p.Subtotal,2) END) AS VentaNetaLinea,
       p.TipoServicio,p.Estado AS EstadoPedido,me.Nombre AS Mesero
FROM dbo.DetallePedido AS dp
JOIN dbo.Pedido AS p ON p.Id=dp.PedidoId
JOIN dbo.Factura AS f ON f.PedidoId=p.Id
JOIN dbo.Producto AS pr ON pr.Id=dp.ProductoId
JOIN dbo.Categoria AS cat ON cat.Id=pr.CategoriaId
JOIN dbo.Cliente AS c ON c.Id=p.ClienteId
LEFT JOIN dbo.Promocion AS promo ON promo.Id=p.PromocionId
LEFT JOIN dbo.Mesero AS ms ON ms.EmpleadoId=p.MeseroId
LEFT JOIN dbo.Empleado AS me ON me.Id=ms.EmpleadoId
CROSS APPLY (SELECT CONVERT(decimal(10,2),CASE WHEN promo.Id IS NOT NULL
    AND CONVERT(date,p.FechaHora) BETWEEN promo.FechaInicio AND promo.FechaFin
    THEN f.Subtotal*promo.DescuentoPorcentaje/100.0 ELSE 0 END) AS Descuento) AS v;
GO

CREATE OR ALTER VIEW dbo.vw_PBI_VentasDiarias
AS
SELECT CONVERT(date,f.FechaEmision) AS FechaVenta,
       COUNT_BIG(*) AS CantidadFacturas,SUM(f.Subtotal) AS VentaBruta,
       SUM(v.Descuento) AS Descuentos,SUM(f.Impuesto) AS Impuestos,
       SUM(f.Propina) AS Propinas,SUM(f.Total) AS VentaTotal,
       AVG(CONVERT(decimal(18,2),f.Total)) AS TicketPromedio
FROM dbo.Factura AS f
JOIN dbo.Pedido AS p ON p.Id=f.PedidoId
LEFT JOIN dbo.Promocion AS pr ON pr.Id=p.PromocionId
CROSS APPLY (SELECT CONVERT(decimal(10,2),CASE WHEN pr.Id IS NOT NULL
    AND CONVERT(date,p.FechaHora) BETWEEN pr.FechaInicio AND pr.FechaFin
    THEN f.Subtotal*pr.DescuentoPorcentaje/100.0 ELSE 0 END) AS Descuento) AS v
GROUP BY CONVERT(date,f.FechaEmision);
GO

CREATE OR ALTER VIEW dbo.vw_PBI_Pagos
AS
SELECT CONVERT(date,pa.Fecha) AS FechaPago,pa.Fecha,f.Id AS FacturaId,
       p.Id AS PedidoId,c.Id AS ClienteId,c.Nombre AS Cliente,
       pa.MetodoPago,pa.EstadoTransaccion,pa.Monto
FROM dbo.Pago AS pa
JOIN dbo.Factura AS f ON f.Id=pa.FacturaId
JOIN dbo.Pedido AS p ON p.Id=f.PedidoId
JOIN dbo.Cliente AS c ON c.Id=p.ClienteId;
GO

CREATE OR ALTER VIEW dbo.vw_PBI_Inventario
AS
SELECT i.Id AS InsumoId,i.Nombre AS Insumo,i.UnidadMedida,
       i.StockActual,i.StockMinimo,inv.FechaActualizacion,
       CASE WHEN i.StockActual<=i.StockMinimo THEN N'REPONER' ELSE N'OK' END AS EstadoStock
FROM dbo.Insumo AS i
JOIN dbo.Inventario AS inv ON inv.Id=i.InventarioId;
GO

/* 3. Datos de demostracion idempotentes: clientes y productos */
INSERT dbo.Cliente(Nombre,Telefono,Email,PuntosFidelidad)
SELECT v.Nombre,v.Telefono,v.Email,v.Puntos
FROM (VALUES
 (N'Diego Paredes','999200004',N'diego.paredes@example.com',45),
 (N'Elena Vargas','999200005',N'elena.vargas@example.com',90),
 (N'Fernando Ruiz','999200006',N'fernando.ruiz@example.com',30),
 (N'Gabriela León','999200007',N'gabriela.leon@example.com',150),
 (N'Hugo Medina','999200008',N'hugo.medina@example.com',20)
) AS v(Nombre,Telefono,Email,Puntos)
WHERE NOT EXISTS(SELECT 1 FROM dbo.Cliente c WHERE c.Email=v.Email);

INSERT dbo.Producto(CategoriaId,Nombre,Descripcion,Precio,Disponible)
SELECT c.Id,v.Nombre,v.Descripcion,v.Precio,1
FROM (VALUES
 (N'Platos principales',N'Arroz chaufa',N'Arroz salteado al wok con verduras y huevo.',CONVERT(decimal(10,2),24)),
 (N'Platos principales',N'Pollo a la parrilla',N'Pollo a la parrilla con guarnición.',CONVERT(decimal(10,2),32)),
 (N'Platos principales',N'Hamburguesa Oasis',N'Hamburguesa de la casa con papas.',CONVERT(decimal(10,2),25)),
 (N'Bebidas',N'Limonada',N'Limonada natural preparada al momento.',CONVERT(decimal(10,2),8)),
 (N'Bebidas',N'Pisco sour',N'Cóctel peruano preparado al momento.',CONVERT(decimal(10,2),18)),
 (N'Platos principales',N'Papas a la huancaína',N'Porción para compartir.',CONVERT(decimal(10,2),18))
) AS v(Categoria,Nombre,Descripcion,Precio)
JOIN dbo.Categoria AS c ON c.Nombre=v.Categoria
WHERE NOT EXISTS(SELECT 1 FROM dbo.Producto p WHERE p.Nombre=v.Nombre);
GO

DECLARE @Hoy date=CONVERT(date,GETDATE());
DECLARE @Inicio date=DATEADD(MONTH,-6,@Hoy);
IF NOT EXISTS(SELECT 1 FROM dbo.Promocion WHERE Nombre=N'Campaña demo Power BI')
    INSERT dbo.Promocion(Nombre,Descripcion,DescuentoPorcentaje,FechaInicio,FechaFin)
    VALUES(N'Campaña demo Power BI',N'Datos ficticios para analizar promociones.',10,@Inicio,@Hoy);
GO

/* Recalcula la venta inicial que vino con el esquema y alinea su pago.
   Las filas se limitan al pedido de demostracion ya documentado. */
UPDATE p SET Subtotal=COALESCE(x.Importe,0)
FROM dbo.Pedido AS p
OUTER APPLY(SELECT SUM(CONVERT(decimal(18,2),d.Cantidad*d.PrecioUnitario)) AS Importe
            FROM dbo.DetallePedido AS d WHERE d.PedidoId=p.Id) AS x
WHERE p.FechaHora='2026-10-20T13:00:00';

UPDATE f SET Subtotal=p.Subtotal
FROM dbo.Factura AS f JOIN dbo.Pedido AS p ON p.Id=f.PedidoId
WHERE p.FechaHora='2026-10-20T13:00:00';

UPDATE pa SET Monto=f.Total
FROM dbo.Pago AS pa JOIN dbo.Factura AS f ON f.Id=pa.FacturaId
JOIN dbo.Pedido AS p ON p.Id=f.PedidoId
WHERE p.FechaHora='2026-10-20T13:00:00'
  AND pa.EstadoTransaccion=N'APROBADO';
GO

/* 4. Tres ventas simuladas al dia durante los ultimos seis meses.
   Se usa el esquema original: todos los pedidos ocupan una mesa. */
DECLARE @FechaFin date=CONVERT(date,GETDATE());
DECLARE @FechaInicio date=DATEADD(MONTH,-6,@FechaFin);
DECLARE @Ventas TABLE(
    FechaHora datetime2(0) PRIMARY KEY,
    MesaId int NOT NULL,ClienteId int NOT NULL,MeseroId int NOT NULL,
    CocineroId int NOT NULL,PromocionId int NULL,ProductoId int NOT NULL,
    Cantidad smallint NOT NULL,MetodoPago nvarchar(30) NOT NULL,
    Propina decimal(10,2) NOT NULL
);
;WITH Dias AS (
    SELECT TOP (DATEDIFF(DAY,@FechaInicio,@FechaFin)+1)
           ROW_NUMBER() OVER(ORDER BY (SELECT NULL))-1 AS DiaN
    FROM sys.all_objects AS a CROSS JOIN sys.all_objects AS b
), Turnos AS (
    SELECT * FROM (VALUES
        (1,CONVERT(time(0),'12:07:00')),
        (2,CONVERT(time(0),'17:37:00')),
        (3,CONVERT(time(0),'20:07:00'))
    ) AS t(Turno,Hora)
), Clientes AS (
    SELECT Id,ROW_NUMBER() OVER(ORDER BY Id) AS N
    FROM dbo.Cliente WHERE Email LIKE N'%@example.com'
), Productos AS (
    SELECT Id,ROW_NUMBER() OVER(ORDER BY Id) AS N
    FROM dbo.Producto WHERE Disponible=1
), Conteos AS (
    SELECT (SELECT COUNT(*) FROM Clientes) AS NClientes,
           (SELECT COUNT(*) FROM Productos) AS NProductos
), Calendario AS (
    SELECT DATEADD(DAY,d.DiaN,@FechaInicio) AS Fecha,d.DiaN,t.Turno,t.Hora,
           ((d.DiaN*3+t.Turno-1)%c.NClientes)+1 AS ClienteN,
           ((d.DiaN*5+t.Turno-1)%c.NProductos)+1 AS ProductoN
    FROM Dias AS d CROSS JOIN Turnos AS t CROSS JOIN Conteos AS c
)
INSERT @Ventas(FechaHora,MesaId,ClienteId,MeseroId,CocineroId,PromocionId,
               ProductoId,Cantidad,MetodoPago,Propina)
SELECT DATEADD(SECOND,DATEDIFF(SECOND,CONVERT(time,'00:00:00'),x.Hora),CONVERT(datetime2(0),x.Fecha)),
       m.Id,c.Id,me.EmpleadoId,co.EmpleadoId,prm.Id,prod.Id,
       CONVERT(smallint,1+((x.DiaN+x.Turno)%3)),
       CASE (x.DiaN+x.Turno)%4 WHEN 0 THEN N'EFECTIVO' WHEN 1 THEN N'TARJETA'
            WHEN 2 THEN N'TRANSFERENCIA' ELSE N'BILLETERA' END,
       CONVERT(decimal(10,2),CASE (x.DiaN+x.Turno)%4 WHEN 0 THEN 0 WHEN 1 THEN 2 WHEN 2 THEN 3 ELSE 4 END)
FROM Calendario AS x
JOIN Clientes AS c ON c.N=x.ClienteN
JOIN Productos AS prod ON prod.N=x.ProductoN
JOIN dbo.Mesero AS me ON me.EmpleadoId=(SELECT Id FROM dbo.Empleado WHERE Dni='70000002')
JOIN dbo.Cocinero AS co ON co.EmpleadoId=(SELECT Id FROM dbo.Empleado WHERE Dni='70000003')
JOIN dbo.Mesa AS m ON m.Numero=((x.DiaN%4)+1)
LEFT JOIN dbo.Promocion AS prm ON prm.Nombre=N'Campaña demo Power BI'
    AND (x.DiaN*3+x.Turno)%6=0
OPTION(MAXRECURSION 0);

INSERT dbo.Pedido(MesaId,ClienteId,MeseroId,CocineroId,PromocionId,
                  FechaHora,Estado,Subtotal,TipoServicio)
SELECT v.MesaId,v.ClienteId,v.MeseroId,v.CocineroId,v.PromocionId,
       v.FechaHora,N'ENTREGADO',0,N'MESA'
FROM @Ventas AS v
WHERE NOT EXISTS(SELECT 1 FROM dbo.Pedido p WHERE p.FechaHora=v.FechaHora);

INSERT dbo.DetallePedido(PedidoId,ProductoId,Cantidad,PrecioUnitario,Notas)
SELECT p.Id,v.ProductoId,v.Cantidad,pr.Precio,N'Venta simulada para dashboard'
FROM @Ventas AS v JOIN dbo.Pedido AS p ON p.FechaHora=v.FechaHora
JOIN dbo.Producto AS pr ON pr.Id=v.ProductoId
WHERE NOT EXISTS(SELECT 1 FROM dbo.DetallePedido d
                 WHERE d.PedidoId=p.Id AND d.ProductoId=v.ProductoId);

INSERT dbo.Factura(PedidoId,CajeroId,FechaEmision,Subtotal,Impuesto,Propina,Total,Estado)
SELECT p.Id,ca.EmpleadoId,DATEADD(MINUTE,20,p.FechaHora),p.Subtotal,0,v.Propina,
       p.Subtotal+v.Propina,N'EMITIDA'
FROM @Ventas AS v JOIN dbo.Pedido AS p ON p.FechaHora=v.FechaHora
JOIN dbo.Cajero AS ca ON ca.EmpleadoId=(SELECT Id FROM dbo.Empleado WHERE Dni='70000004')
WHERE NOT EXISTS(SELECT 1 FROM dbo.Factura f WHERE f.PedidoId=p.Id);

INSERT dbo.Pago(FacturaId,Monto,MetodoPago,Fecha,EstadoTransaccion)
SELECT f.Id,f.Total,v.MetodoPago,DATEADD(MINUTE,30,p.FechaHora),N'APROBADO'
FROM @Ventas AS v JOIN dbo.Pedido AS p ON p.FechaHora=v.FechaHora
JOIN dbo.Factura AS f ON f.PedidoId=p.Id
WHERE NOT EXISTS(SELECT 1 FROM dbo.Pago pa
                 WHERE pa.FacturaId=f.Id AND pa.EstadoTransaccion=N'APROBADO');
GO

/* 5. Comprobaciones finales: 21 tablas, 6 triggers y 5 vistas */
SELECT N'Tablas' AS Tipo,COUNT(*) AS Cantidad FROM sys.tables
WHERE schema_id=SCHEMA_ID(N'dbo')
UNION ALL SELECT N'Triggers',COUNT(*) FROM sys.triggers
WHERE parent_class=1 AND is_ms_shipped=0
UNION ALL SELECT N'Vistas Power BI',COUNT(*) FROM sys.views
WHERE name LIKE N'vw_PBI_%';
GO

SELECT MIN(FechaVenta) AS Desde,MAX(FechaVenta) AS Hasta,
       COUNT(*) AS Facturas,SUM(Total) AS VentaTotal
FROM dbo.vw_PBI_Facturas;
SELECT TOP (10) * FROM dbo.vw_PBI_VentasDiarias ORDER BY FechaVenta DESC;
SELECT TOP (20) FechaVenta,Producto,Categoria,
       SUM(Cantidad) AS Unidades,SUM(VentaBrutaLinea) AS VentaBruta
FROM dbo.vw_PBI_VentasDetalle
GROUP BY FechaVenta,Producto,Categoria
ORDER BY FechaVenta DESC;
SELECT * FROM dbo.vw_PBI_Inventario ORDER BY EstadoStock,Insumo;
GO
