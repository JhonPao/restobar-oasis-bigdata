/*
  RESTOBAR OASIS - ampliacion de datos ficticios para Power BI
  Requisito: base Restobar_Oasis_21 y complemento compatible ya instalados.
  Conserva las 21 tablas; no crea objetos permanentes ni borra datos.
  Genera pedidos, detalles, facturas, pagos y compras simulados.
  Repetible: evita insertar otra vez cada pedido/compra ya generado.
*/
USE [Restobar_Oasis_21];
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
GO

DECLARE @Hoy date=CONVERT(date,GETDATE());
DECLARE @Desde date=DATEADD(MONTH,-6,@Hoy);
DECLARE @InventarioId int=(SELECT MIN(Id) FROM dbo.Inventario);
DECLARE @Error nvarchar(2048);

BEGIN TRY
    BEGIN TRANSACTION;

    IF @InventarioId IS NULL
    BEGIN
        INSERT dbo.Inventario DEFAULT VALUES;
        SET @InventarioId=CONVERT(int,SCOPE_IDENTITY());
    END;

    /* Mas variedad de menu; categorias y nombres ya existentes se respetan. */
    INSERT dbo.Producto(CategoriaId,Nombre,Descripcion,Precio,Disponible)
    SELECT c.Id,v.Nombre,v.Descripcion,v.Precio,1
    FROM (VALUES
      (N'Platos principales',N'Aji de gallina',N'Pollo deshilachado en crema de aji amarillo con arroz.',CONVERT(decimal(10,2),29)),
      (N'Platos principales',N'Tallarin saltado',N'Tallarines salteados al wok con verduras y carne.',CONVERT(decimal(10,2),31)),
      (N'Platos principales',N'Anticuchos',N'Brochetas a la parrilla con papa y salsas.',CONVERT(decimal(10,2),27)),
      (N'Platos principales',N'Causa limeña',N'Causa de papa amarilla rellena de pollo.',CONVERT(decimal(10,2),22)),
      (N'Platos principales',N'Arroz con mariscos',N'Arroz sazonado con mariscos y hierbas.',CONVERT(decimal(10,2),38)),
      (N'Bebidas',N'Jugo de maracuya',N'Jugo natural de maracuya.',CONVERT(decimal(10,2),9)),
      (N'Bebidas',N'Chilcano de pisco',N'Coctel de pisco, limon y ginger ale.',CONVERT(decimal(10,2),20)),
      (N'Postres',N'Picarones',N'Porcion de picarones con miel de chancaca.',CONVERT(decimal(10,2),14)),
      (N'Postres',N'Torta de chocolate',N'Porcion de torta de chocolate de la casa.',CONVERT(decimal(10,2),15))
    ) AS v(Categoria,Nombre,Descripcion,Precio)
    JOIN dbo.Categoria AS c ON c.Nombre=v.Categoria
    WHERE NOT EXISTS(SELECT 1 FROM dbo.Producto p WHERE p.Nombre=v.Nombre);

    /* Insumos adicionales con stock actual y costo de compra aproximado. */
    DECLARE @CatalogoInsumos TABLE(
        Nombre nvarchar(100) PRIMARY KEY,Stock decimal(10,2),Minimo decimal(10,2),
        Unidad nvarchar(20),Costo decimal(10,2)
    );
    INSERT @CatalogoInsumos VALUES
      (N'Carne de res',14,4,N'kg',28.00),(N'Cebolla roja',18,5,N'kg',4.50),
      (N'Tomate',15,4,N'kg',5.00),(N'Aji amarillo',8,2,N'kg',12.00),
      (N'Aceite vegetal',12,3,N'lt',9.50),(N'Queso fresco',7,2,N'kg',19.00),
      (N'Leche',10,3,N'lt',5.80),(N'Choclo',20,5,N'kg',6.00),
      (N'Camote',16,4,N'kg',4.00),(N'Azucar',12,3,N'kg',4.20),
      (N'Maracuya',10,3,N'kg',7.50),(N'Café',5,1,N'kg',32.00),
      (N'Harina',15,4,N'kg',5.50),(N'Huevos',12,3,N'docena',9.00),
      (N'Tallarines',14,4,N'kg',8.00),(N'Mariscos mixtos',8,2,N'kg',26.00);

    INSERT dbo.Insumo(InventarioId,Nombre,StockActual,StockMinimo,UnidadMedida)
    SELECT @InventarioId,v.Nombre,v.Stock,v.Minimo,v.Unidad
    FROM @CatalogoInsumos AS v
    WHERE NOT EXISTS(SELECT 1 FROM dbo.Insumo i WHERE i.Nombre=v.Nombre);

    INSERT dbo.Proveedor(Nombre,Contacto,Telefono,Direccion)
    SELECT v.Nombre,v.Contacto,v.Telefono,v.Direccion
    FROM (VALUES
      (N'Distribuidora Andina Demo',N'Rosa Huaman','999300003',N'Lima, Peru'),
      (N'Verduras del Valle Demo',N'Luis Quispe','999300004',N'Lima, Peru'),
      (N'Bebidas y Abarrotes Demo',N'Paola Rios','999300005',N'Lima, Peru'),
      (N'Mercado Marino Demo',N'Jorge Salas','999300006',N'Lima, Peru')
    ) AS v(Nombre,Contacto,Telefono,Direccion)
    WHERE NOT EXISTS(SELECT 1 FROM dbo.Proveedor p WHERE p.Nombre=v.Nombre);

    /* Aprovisionamiento: dos ordenes por mes, cada una con varios insumos. */
    DECLARE @AgendaCompras TABLE(
        Fecha date NOT NULL,ProveedorId int NOT NULL,MesN int NOT NULL,
        CompraN int NOT NULL,PRIMARY KEY(Fecha,ProveedorId)
    );
    ;WITH Numeros AS (
        SELECT TOP (8) ROW_NUMBER() OVER(ORDER BY (SELECT NULL))-1 AS N
        FROM sys.all_objects
    ), Meses AS (
        SELECT N,DATEADD(MONTH,N,DATEFROMPARTS(YEAR(@Desde),MONTH(@Desde),1)) AS PrimerDia
        FROM Numeros
    ), Fechas AS (
        SELECT N AS MesN,1 AS CompraN,DATEADD(DAY,6,PrimerDia) AS Fecha FROM Meses
        UNION ALL
        SELECT N,2,DATEADD(DAY,20,PrimerDia) FROM Meses
    ), Proveedores AS (
        SELECT Id,ROW_NUMBER() OVER(ORDER BY Id) AS N FROM dbo.Proveedor
    ), Cantidad AS (SELECT COUNT(*) AS N FROM Proveedores)
    INSERT @AgendaCompras(Fecha,ProveedorId,MesN,CompraN)
    SELECT f.Fecha,p.Id,f.MesN,f.CompraN
    FROM Fechas AS f CROSS JOIN Cantidad AS c
    JOIN Proveedores AS p ON p.N=((f.MesN*2+f.CompraN-1)%c.N)+1
    WHERE f.Fecha BETWEEN @Desde AND @Hoy;

    INSERT dbo.OrdenCompra(ProveedorId,Fecha,Total,Estado)
    SELECT a.ProveedorId,a.Fecha,0,
           CASE WHEN (a.MesN+a.CompraN)%5=0 THEN N'PENDIENTE' ELSE N'RECIBIDA' END
    FROM @AgendaCompras AS a
    WHERE NOT EXISTS(SELECT 1 FROM dbo.OrdenCompra oc
                     WHERE oc.ProveedorId=a.ProveedorId AND oc.Fecha=a.Fecha);

    ;WITH Lineas AS (
        SELECT n.N FROM (VALUES(1),(2),(3),(4),(5),(6)) AS n(N)
    ), Insumos AS (
        SELECT i.Id,i.Nombre,i.UnidadMedida,
               COALESCE(c.Costo,CASE i.UnidadMedida WHEN N'kg' THEN 9.00
                          WHEN N'lt' THEN 8.00 ELSE 7.00 END) AS Costo,
               ROW_NUMBER() OVER(ORDER BY i.Id) AS N
        FROM dbo.Insumo AS i
        LEFT JOIN @CatalogoInsumos AS c ON c.Nombre=i.Nombre
    ), Conteo AS (SELECT COUNT(*) AS N FROM Insumos)
    INSERT dbo.DetalleOrdenCompra(OrdenCompraId,InsumoId,Cantidad,PrecioUnitario)
    SELECT oc.Id,i.Id,
           CONVERT(decimal(10,3),2+((a.MesN*7+a.CompraN*3+l.N)%18)),
           i.Costo
    FROM @AgendaCompras AS a
    JOIN dbo.OrdenCompra AS oc ON oc.ProveedorId=a.ProveedorId AND oc.Fecha=a.Fecha
    CROSS JOIN Lineas AS l CROSS JOIN Conteo AS c
    JOIN Insumos AS i ON i.N=((a.MesN*11+a.CompraN*5+l.N*3)%c.N)+1
    WHERE l.N<=3+((a.MesN+a.CompraN)%4)
      AND NOT EXISTS(SELECT 1 FROM dbo.DetalleOrdenCompra d
                     WHERE d.OrdenCompraId=oc.Id AND d.InsumoId=i.Id);

    /* Ventas: 5-11 tickets diarios, mas movimiento en fin de semana,
       horarios variables y entre 1 y 4 productos distintos por ticket. */
    DECLARE @Ventas TABLE(
        FechaHora datetime2(0) PRIMARY KEY,DiaN int NOT NULL,TicketN int NOT NULL,
        MesaId int NOT NULL,ClienteId int NOT NULL,MeseroId int NOT NULL,
        CocineroId int NOT NULL,PromocionId int NULL,Lineas smallint NOT NULL,
        MetodoPago nvarchar(30) NOT NULL,Propina decimal(10,2) NOT NULL
    );
    ;WITH DiasNumerados AS (
        SELECT CONVERT(int,ROW_NUMBER() OVER(ORDER BY (SELECT NULL))-1) AS DiaN
        FROM sys.all_objects a CROSS JOIN sys.all_objects b
    ), Dias AS (
        SELECT DATEADD(DAY,DiaN,@Desde) AS Fecha,DiaN
        FROM DiasNumerados
        WHERE DiaN<=DATEDIFF(DAY,@Desde,@Hoy)
    ), Clientes AS (
        SELECT Id,ROW_NUMBER() OVER(ORDER BY Id) AS N FROM dbo.Cliente
        WHERE Email LIKE N'%@example.com'
    ), Mesas AS (
        SELECT Id,Numero,ROW_NUMBER() OVER(ORDER BY Numero) AS N FROM dbo.Mesa
    ), Productos AS (
        SELECT Id,ROW_NUMBER() OVER(ORDER BY Id) AS N FROM dbo.Producto WHERE Disponible=1
    ), C AS (
        SELECT (SELECT COUNT(*) FROM Clientes) AS NClientes,
               (SELECT COUNT(*) FROM Mesas) AS NMesa,
               (SELECT COUNT(*) FROM Productos) AS NProductos
    ), TicketsDia AS (
        SELECT d.Fecha,d.DiaN,n.N AS TicketN,
               CASE WHEN (DATEDIFF(DAY,CONVERT(date,'19000101'),d.Fecha)+1)%7 IN (0,6)
                    THEN 8+(d.DiaN%4) ELSE 5+(d.DiaN%4) END AS Tickets
        FROM Dias AS d CROSS JOIN (VALUES(1),(2),(3),(4),(5),(6),(7),(8),(9),(10),(11)) AS n(N)
        WHERE n.N<=CASE WHEN (DATEDIFF(DAY,CONVERT(date,'19000101'),d.Fecha)+1)%7 IN (0,6)
                        THEN 8+(d.DiaN%4) ELSE 5+(d.DiaN%4) END
    )
    INSERT @Ventas(FechaHora,DiaN,TicketN,MesaId,ClienteId,MeseroId,CocineroId,
                   PromocionId,Lineas,MetodoPago,Propina)
    SELECT DATEADD(MINUTE,620+((td.DiaN*31+td.TicketN*67)%690),CONVERT(datetime2(0),td.Fecha)),
           td.DiaN,td.TicketN,m.Id,cl.Id,me.EmpleadoId,co.EmpleadoId,pr.Id,
           CONVERT(smallint,1+((td.DiaN+td.TicketN)%4)),
           CASE (td.DiaN*3+td.TicketN*5)%4 WHEN 0 THEN N'EFECTIVO'
                WHEN 1 THEN N'TARJETA' WHEN 2 THEN N'TRANSFERENCIA' ELSE N'BILLETERA' END,
           CONVERT(decimal(10,2),CASE (td.DiaN+td.TicketN)%5 WHEN 0 THEN 0
                WHEN 1 THEN 2 WHEN 2 THEN 3 WHEN 3 THEN 4 ELSE 5 END)
    FROM TicketsDia AS td CROSS JOIN C AS c
    JOIN Clientes AS cl ON cl.N=((td.DiaN*13+td.TicketN*7)%c.NClientes)+1
    JOIN Mesas AS m ON m.N=((td.DiaN*3+td.TicketN*5)%c.NMesa)+1
    JOIN dbo.Mesero AS me ON me.EmpleadoId=(SELECT Id FROM dbo.Empleado WHERE Dni='70000002')
    JOIN dbo.Cocinero AS co ON co.EmpleadoId=(SELECT Id FROM dbo.Empleado WHERE Dni='70000003')
    LEFT JOIN dbo.Promocion AS pr
      ON pr.Nombre=N'Campaña demo Power BI'
     AND (td.DiaN+td.TicketN)%8=0
     AND td.Fecha BETWEEN pr.FechaInicio AND pr.FechaFin
    WHERE NOT EXISTS (
        SELECT 1 FROM dbo.Pedido AS existente
        WHERE existente.FechaHora=DATEADD(MINUTE,
            620+((td.DiaN*31+td.TicketN*67)%690),CONVERT(datetime2(0),td.Fecha))
    );

    INSERT dbo.Pedido(MesaId,ClienteId,MeseroId,CocineroId,PromocionId,
                      FechaHora,Estado,Subtotal,TipoServicio)
    SELECT v.MesaId,v.ClienteId,v.MeseroId,v.CocineroId,v.PromocionId,
           v.FechaHora,N'ENTREGADO',0,N'MESA'
    FROM @Ventas AS v
    WHERE NOT EXISTS(SELECT 1 FROM dbo.Pedido p WHERE p.FechaHora=v.FechaHora);

    ;WITH Lineas AS (SELECT N FROM (VALUES(1),(2),(3),(4)) AS x(N)),
    Productos AS (
        SELECT Id,ROW_NUMBER() OVER(ORDER BY Id) AS N FROM dbo.Producto WHERE Disponible=1
    ), C AS (SELECT COUNT(*) AS N FROM Productos)
    INSERT dbo.DetallePedido(PedidoId,ProductoId,Cantidad,PrecioUnitario,Notas)
    SELECT p.Id,pr.Id,CONVERT(smallint,1+((v.DiaN+v.TicketN+l.N)%3)),
           prod.Precio,N'Venta simulada para dashboard; dato ficticio'
    FROM @Ventas AS v
    JOIN dbo.Pedido AS p ON p.FechaHora=v.FechaHora
    CROSS JOIN Lineas AS l CROSS JOIN C AS c
    JOIN Productos AS pr ON pr.N=((v.DiaN*17+v.TicketN*7+l.N*3)%c.N)+1
    JOIN dbo.Producto AS prod ON prod.Id=pr.Id
    WHERE l.N<=v.Lineas
      AND NOT EXISTS(SELECT 1 FROM dbo.DetallePedido d
                     WHERE d.PedidoId=p.Id AND d.ProductoId=pr.Id);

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

    COMMIT TRANSACTION;
    PRINT N'Carga demostrativa completada. Los registros agregados son simulados.';
END TRY
BEGIN CATCH
    IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
    SET @Error=ERROR_MESSAGE();
    RAISERROR(N'No se completo la carga demostrativa: %s',16,1,@Error);
END CATCH;
GO

/* Resumen para confirmar el volumen generado. */
SELECT N'Ventas' AS Modelo,COUNT_BIG(*) AS Filas FROM dbo.vw_Star_FactVentas
UNION ALL SELECT N'Pagos',COUNT_BIG(*) FROM dbo.vw_Star_FactPagos
UNION ALL SELECT N'Compras',COUNT_BIG(*) FROM dbo.vw_Star_FactCompras;
GO
