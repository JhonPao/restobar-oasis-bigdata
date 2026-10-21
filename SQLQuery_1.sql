/*
  RESTOBAR OASIS - instalación inicial de las 21 tablas solicitadas
  Microsoft SQL Server 2019+
  Ejecutar el archivo completo una sola vez desde una conexión a SQL Server.
  No contiene DROP DATABASE: conserva las bases de datos que ya existan.
*/

IF DB_ID(N'Restobar_Oasis_21') IS NULL
    EXEC(N'CREATE DATABASE [Restobar_Oasis_21]');
GO
USE [Restobar_Oasis_21];
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
GO

/* 1 */
CREATE TABLE dbo.Usuario (
    Id int IDENTITY(1,1) CONSTRAINT PK_Usuario PRIMARY KEY,
    Nombre nvarchar(100) NOT NULL,
    Usuario nvarchar(50) NOT NULL,
    PasswordHash nvarchar(255) NOT NULL,
    Rol nvarchar(30) NOT NULL,
    Activo bit NOT NULL CONSTRAINT DF_Usuario_Activo DEFAULT (1),
    CONSTRAINT UQ_Usuario_Usuario UNIQUE (Usuario),
    CONSTRAINT CK_Usuario_Rol CHECK (Rol IN (N'ADMIN',N'MESERO',N'COCINERO',N'CAJERO'))
);
GO
/* 2 */
CREATE TABLE dbo.Empleado (
    Id int IDENTITY(1,1) CONSTRAINT PK_Empleado PRIMARY KEY,
    UsuarioId int NOT NULL,
    Nombre nvarchar(100) NOT NULL,
    Dni varchar(15) NOT NULL,
    Telefono varchar(20) NULL,
    Cargo nvarchar(50) NOT NULL,
    FechaContratacion date NOT NULL,
    Salario decimal(10,2) NOT NULL,
    CONSTRAINT UQ_Empleado_Usuario UNIQUE (UsuarioId),
    CONSTRAINT UQ_Empleado_Dni UNIQUE (Dni),
    CONSTRAINT FK_Empleado_Usuario FOREIGN KEY (UsuarioId) REFERENCES dbo.Usuario(Id),
    CONSTRAINT CK_Empleado_Salario CHECK (Salario >= 0)
);
GO
/* 3 */
CREATE TABLE dbo.Mesero (
    EmpleadoId int CONSTRAINT PK_Mesero PRIMARY KEY,
    CONSTRAINT FK_Mesero_Empleado FOREIGN KEY (EmpleadoId) REFERENCES dbo.Empleado(Id)
);
GO
/* 4 */
CREATE TABLE dbo.Cocinero (
    EmpleadoId int CONSTRAINT PK_Cocinero PRIMARY KEY,
    CONSTRAINT FK_Cocinero_Empleado FOREIGN KEY (EmpleadoId) REFERENCES dbo.Empleado(Id)
);
GO
/* 5 */
CREATE TABLE dbo.Cajero (
    EmpleadoId int CONSTRAINT PK_Cajero PRIMARY KEY,
    CONSTRAINT FK_Cajero_Empleado FOREIGN KEY (EmpleadoId) REFERENCES dbo.Empleado(Id)
);
GO
/* 6 */
CREATE TABLE dbo.Cliente (
    Id int IDENTITY(1,1) CONSTRAINT PK_Cliente PRIMARY KEY,
    Nombre nvarchar(100) NOT NULL,
    Telefono varchar(20) NULL,
    Email nvarchar(254) NULL,
    PuntosFidelidad int NOT NULL CONSTRAINT DF_Cliente_Puntos DEFAULT (0),
    CONSTRAINT CK_Cliente_Puntos CHECK (PuntosFidelidad >= 0)
);
GO
/* Índice único filtrado: dos clientes no pueden compartir el mismo email,
   pero se permiten varios registros sin email (NULL). */
CREATE UNIQUE INDEX UX_Cliente_Email
    ON dbo.Cliente(Email)
    WHERE Email IS NOT NULL;
GO
/* 7 */
CREATE TABLE dbo.Mesa (
    Id int IDENTITY(1,1) CONSTRAINT PK_Mesa PRIMARY KEY,
    Numero int NOT NULL,
    Capacidad smallint NOT NULL,
    Estado nvarchar(20) NOT NULL CONSTRAINT DF_Mesa_Estado DEFAULT (N'LIBRE'),
    Ubicacion nvarchar(100) NULL,
    CONSTRAINT UQ_Mesa_Numero UNIQUE (Numero),
    CONSTRAINT CK_Mesa_Capacidad CHECK (Capacidad > 0),
    CONSTRAINT CK_Mesa_Estado CHECK (Estado IN (N'LIBRE',N'OCUPADA',N'RESERVADA',N'INACTIVA'))
);
GO
/* 8 */
CREATE TABLE dbo.Reserva (
    Id int IDENTITY(1,1) CONSTRAINT PK_Reserva PRIMARY KEY,
    ClienteId int NOT NULL,
    MesaId int NOT NULL,
    Fecha date NOT NULL,
    Hora time(0) NOT NULL,
    NumeroPersonas smallint NOT NULL,
    Estado nvarchar(20) NOT NULL CONSTRAINT DF_Reserva_Estado DEFAULT (N'PENDIENTE'),
    CONSTRAINT FK_Reserva_Cliente FOREIGN KEY (ClienteId) REFERENCES dbo.Cliente(Id),
    CONSTRAINT FK_Reserva_Mesa FOREIGN KEY (MesaId) REFERENCES dbo.Mesa(Id),
    CONSTRAINT CK_Reserva_Personas CHECK (NumeroPersonas > 0),
    CONSTRAINT CK_Reserva_Estado CHECK (Estado IN (N'PENDIENTE',N'CONFIRMADA',N'ATENDIDA',N'CANCELADA',N'NO_ASISTIO'))
);
GO
/* 9 */
CREATE TABLE dbo.Categoria (
    Id int IDENTITY(1,1) CONSTRAINT PK_Categoria PRIMARY KEY,
    Nombre nvarchar(50) NOT NULL,
    Tipo nvarchar(30) NOT NULL,
    CONSTRAINT UQ_Categoria_Nombre UNIQUE (Nombre),
    CONSTRAINT CK_Categoria_Tipo CHECK (Tipo IN (N'COMIDA',N'BEBIDA',N'POSTRE',N'OTRO'))
);
GO
/* 10 */
CREATE TABLE dbo.Producto (
    Id int IDENTITY(1,1) CONSTRAINT PK_Producto PRIMARY KEY,
    CategoriaId int NOT NULL,
    Nombre nvarchar(100) NOT NULL,
    Descripcion nvarchar(255) NULL,
    Precio decimal(10,2) NOT NULL,
    Disponible bit NOT NULL CONSTRAINT DF_Producto_Disponible DEFAULT (1),
    ImagenUrl nvarchar(255) NULL,
    CONSTRAINT UQ_Producto_Nombre UNIQUE (Nombre),
    CONSTRAINT FK_Producto_Categoria FOREIGN KEY (CategoriaId) REFERENCES dbo.Categoria(Id),
    CONSTRAINT CK_Producto_Precio CHECK (Precio >= 0)
);
GO
/* 11 */
CREATE TABLE dbo.Inventario (
    Id int IDENTITY(1,1) CONSTRAINT PK_Inventario PRIMARY KEY,
    FechaActualizacion datetime2(0) NOT NULL CONSTRAINT DF_Inventario_Fecha DEFAULT (SYSUTCDATETIME())
);
GO
/* 12 */
CREATE TABLE dbo.Insumo (
    Id int IDENTITY(1,1) CONSTRAINT PK_Insumo PRIMARY KEY,
    InventarioId int NOT NULL,
    Nombre nvarchar(100) NOT NULL,
    StockActual decimal(10,2) NOT NULL CONSTRAINT DF_Insumo_Stock DEFAULT (0),
    StockMinimo decimal(10,2) NOT NULL CONSTRAINT DF_Insumo_Minimo DEFAULT (0),
    UnidadMedida nvarchar(20) NOT NULL,
    CONSTRAINT UQ_Insumo_Nombre UNIQUE (Nombre),
    CONSTRAINT FK_Insumo_Inventario FOREIGN KEY (InventarioId) REFERENCES dbo.Inventario(Id),
    CONSTRAINT CK_Insumo_Stock CHECK (StockActual >= 0 AND StockMinimo >= 0)
);
GO
/* 13 */
CREATE TABLE dbo.RecetaInsumo (
    ProductoId int NOT NULL,
    InsumoId int NOT NULL,
    CantidadRequerida decimal(10,3) NOT NULL,
    CONSTRAINT PK_RecetaInsumo PRIMARY KEY (ProductoId, InsumoId),
    CONSTRAINT FK_RecetaInsumo_Producto FOREIGN KEY (ProductoId) REFERENCES dbo.Producto(Id),
    CONSTRAINT FK_RecetaInsumo_Insumo FOREIGN KEY (InsumoId) REFERENCES dbo.Insumo(Id),
    CONSTRAINT CK_RecetaInsumo_Cantidad CHECK (CantidadRequerida > 0)
);
GO
/* 14 */
CREATE TABLE dbo.Proveedor (
    Id int IDENTITY(1,1) CONSTRAINT PK_Proveedor PRIMARY KEY,
    Nombre nvarchar(100) NOT NULL,
    Contacto nvarchar(100) NULL,
    Telefono varchar(20) NULL,
    Direccion nvarchar(200) NULL
);
GO
/* 15 */
CREATE TABLE dbo.OrdenCompra (
    Id int IDENTITY(1,1) CONSTRAINT PK_OrdenCompra PRIMARY KEY,
    ProveedorId int NOT NULL,
    Fecha date NOT NULL,
    Total decimal(10,2) NOT NULL CONSTRAINT DF_OrdenCompra_Total DEFAULT (0),
    Estado nvarchar(20) NOT NULL CONSTRAINT DF_OrdenCompra_Estado DEFAULT (N'PENDIENTE'),
    CONSTRAINT FK_OrdenCompra_Proveedor FOREIGN KEY (ProveedorId) REFERENCES dbo.Proveedor(Id),
    CONSTRAINT CK_OrdenCompra_Total CHECK (Total >= 0),
    CONSTRAINT CK_OrdenCompra_Estado CHECK (Estado IN (N'PENDIENTE',N'RECIBIDA',N'CANCELADA'))
);
GO
/* 16 */
CREATE TABLE dbo.DetalleOrdenCompra (
    OrdenCompraId int NOT NULL,
    InsumoId int NOT NULL,
    Cantidad decimal(10,3) NOT NULL,
    PrecioUnitario decimal(10,2) NOT NULL,
    CONSTRAINT PK_DetalleOrdenCompra PRIMARY KEY (OrdenCompraId, InsumoId),
    CONSTRAINT FK_DetalleOrdenCompra_Orden FOREIGN KEY (OrdenCompraId) REFERENCES dbo.OrdenCompra(Id),
    CONSTRAINT FK_DetalleOrdenCompra_Insumo FOREIGN KEY (InsumoId) REFERENCES dbo.Insumo(Id),
    CONSTRAINT CK_DetalleOrdenCompra_Cantidad CHECK (Cantidad > 0),
    CONSTRAINT CK_DetalleOrdenCompra_Precio CHECK (PrecioUnitario >= 0)
);
GO
/* 17 */
CREATE TABLE dbo.Promocion (
    Id int IDENTITY(1,1) CONSTRAINT PK_Promocion PRIMARY KEY,
    Nombre nvarchar(100) NOT NULL,
    Descripcion nvarchar(255) NULL,
    DescuentoPorcentaje decimal(5,2) NOT NULL,
    FechaInicio date NOT NULL,
    FechaFin date NOT NULL,
    CONSTRAINT CK_Promocion_Descuento CHECK (DescuentoPorcentaje BETWEEN 0 AND 100),
    CONSTRAINT CK_Promocion_Fechas CHECK (FechaFin >= FechaInicio)
);
GO
/* 18 */
CREATE TABLE dbo.Pedido (
    Id int IDENTITY(1,1) CONSTRAINT PK_Pedido PRIMARY KEY,
    MesaId int NOT NULL,
    ClienteId int NOT NULL,
    MeseroId int NULL,
    CocineroId int NULL,
    PromocionId int NULL,
    FechaHora datetime2(0) NOT NULL CONSTRAINT DF_Pedido_Fecha DEFAULT (SYSUTCDATETIME()),
    Estado nvarchar(20) NOT NULL CONSTRAINT DF_Pedido_Estado DEFAULT (N'EN_ESPERA'),
    Subtotal decimal(10,2) NOT NULL CONSTRAINT DF_Pedido_Subtotal DEFAULT (0),
    TipoServicio nvarchar(30) NOT NULL,
    CONSTRAINT FK_Pedido_Mesa FOREIGN KEY (MesaId) REFERENCES dbo.Mesa(Id),
    CONSTRAINT FK_Pedido_Cliente FOREIGN KEY (ClienteId) REFERENCES dbo.Cliente(Id),
    CONSTRAINT FK_Pedido_Mesero FOREIGN KEY (MeseroId) REFERENCES dbo.Mesero(EmpleadoId),
    CONSTRAINT FK_Pedido_Cocinero FOREIGN KEY (CocineroId) REFERENCES dbo.Cocinero(EmpleadoId),
    CONSTRAINT FK_Pedido_Promocion FOREIGN KEY (PromocionId) REFERENCES dbo.Promocion(Id),
    CONSTRAINT CK_Pedido_Subtotal CHECK (Subtotal >= 0),
    CONSTRAINT CK_Pedido_Estado CHECK (Estado IN (N'EN_ESPERA',N'PREPARANDO',N'LISTO',N'ENTREGADO',N'CANCELADO')),
    CONSTRAINT CK_Pedido_Servicio CHECK (TipoServicio IN (N'MESA',N'LLEVAR',N'DOMICILIO'))
);
GO
/* 19 */
CREATE TABLE dbo.DetallePedido (
    Id int IDENTITY(1,1) CONSTRAINT PK_DetallePedido PRIMARY KEY,
    PedidoId int NOT NULL,
    ProductoId int NOT NULL,
    Cantidad smallint NOT NULL,
    PrecioUnitario decimal(10,2) NOT NULL,
    Notas nvarchar(255) NULL,
    CONSTRAINT FK_DetallePedido_Pedido FOREIGN KEY (PedidoId) REFERENCES dbo.Pedido(Id),
    CONSTRAINT FK_DetallePedido_Producto FOREIGN KEY (ProductoId) REFERENCES dbo.Producto(Id),
    CONSTRAINT CK_DetallePedido_Cantidad CHECK (Cantidad > 0),
    CONSTRAINT CK_DetallePedido_Precio CHECK (PrecioUnitario >= 0)
);
GO
/* 20 */
CREATE TABLE dbo.Factura (
    Id int IDENTITY(1,1) CONSTRAINT PK_Factura PRIMARY KEY,
    PedidoId int NOT NULL,
    CajeroId int NULL,
    FechaEmision datetime2(0) NOT NULL CONSTRAINT DF_Factura_Fecha DEFAULT (SYSUTCDATETIME()),
    Subtotal decimal(10,2) NOT NULL,
    Descuento decimal(10,2) NOT NULL CONSTRAINT DF_Factura_Descuento DEFAULT (0),
    Impuesto decimal(10,2) NOT NULL CONSTRAINT DF_Factura_Impuesto DEFAULT (0),
    Propina decimal(10,2) NOT NULL CONSTRAINT DF_Factura_Propina DEFAULT (0),
    Total decimal(10,2) NOT NULL,
    Estado nvarchar(20) NOT NULL CONSTRAINT DF_Factura_Estado DEFAULT (N'EMITIDA'),
    CONSTRAINT UQ_Factura_Pedido UNIQUE (PedidoId),
    CONSTRAINT FK_Factura_Pedido FOREIGN KEY (PedidoId) REFERENCES dbo.Pedido(Id),
    CONSTRAINT FK_Factura_Cajero FOREIGN KEY (CajeroId) REFERENCES dbo.Cajero(EmpleadoId),
    CONSTRAINT CK_Factura_Montos CHECK (Subtotal >= 0 AND Descuento >= 0 AND Impuesto >= 0 AND Propina >= 0 AND Total >= 0)
);
GO
/* 21 */
CREATE TABLE dbo.Pago (
    Id int IDENTITY(1,1) CONSTRAINT PK_Pago PRIMARY KEY,
    FacturaId int NOT NULL,
    Monto decimal(10,2) NOT NULL,
    MetodoPago nvarchar(30) NOT NULL,
    Fecha datetime2(0) NOT NULL CONSTRAINT DF_Pago_Fecha DEFAULT (SYSUTCDATETIME()),
    EstadoTransaccion nvarchar(30) NOT NULL CONSTRAINT DF_Pago_Estado DEFAULT (N'PENDIENTE'),
    CONSTRAINT FK_Pago_Factura FOREIGN KEY (FacturaId) REFERENCES dbo.Factura(Id),
    CONSTRAINT CK_Pago_Monto CHECK (Monto > 0),
    CONSTRAINT CK_Pago_Metodo CHECK (MetodoPago IN (N'EFECTIVO',N'TARJETA',N'TRANSFERENCIA',N'BILLETERA')),
    CONSTRAINT CK_Pago_Estado CHECK (EstadoTransaccion IN (N'PENDIENTE',N'APROBADO',N'RECHAZADO'))
);
GO

/* Índices para relaciones consultadas frecuentemente. */
CREATE INDEX IX_Reserva_ClienteId ON dbo.Reserva(ClienteId);
CREATE INDEX IX_Reserva_MesaId ON dbo.Reserva(MesaId);
CREATE INDEX IX_Producto_CategoriaId ON dbo.Producto(CategoriaId);
CREATE INDEX IX_Insumo_InventarioId ON dbo.Insumo(InventarioId);
CREATE INDEX IX_OrdenCompra_ProveedorId ON dbo.OrdenCompra(ProveedorId);
CREATE INDEX IX_DetalleOrdenCompra_InsumoId ON dbo.DetalleOrdenCompra(InsumoId);
CREATE INDEX IX_Pedido_FechaHora ON dbo.Pedido(FechaHora);
CREATE INDEX IX_Pedido_ClienteId ON dbo.Pedido(ClienteId);
CREATE INDEX IX_DetallePedido_PedidoId ON dbo.DetallePedido(PedidoId);
CREATE INDEX IX_DetallePedido_ProductoId ON dbo.DetallePedido(ProductoId);
CREATE INDEX IX_Factura_CajeroId ON dbo.Factura(CajeroId);
CREATE INDEX IX_Pago_FacturaId ON dbo.Pago(FacturaId);
GO

/* Datos de demostración profesionales (nombres y credenciales ficticios).
   PasswordHash es un marcador: la aplicación debe guardar hashes seguros. */
INSERT dbo.Usuario (Nombre, Usuario, PasswordHash, Rol) VALUES
(N'Administrador Demo',N'admin.demo',N'REEMPLAZAR_POR_HASH_SEGURO',N'ADMIN'),
(N'Mariana López',N'mlopez.demo',N'REEMPLAZAR_POR_HASH_SEGURO',N'MESERO'),
(N'Carlos Ruiz',N'cruiz.demo',N'REEMPLAZAR_POR_HASH_SEGURO',N'COCINERO'),
(N'Lucía Torres',N'ltorres.demo',N'REEMPLAZAR_POR_HASH_SEGURO',N'CAJERO');
INSERT dbo.Empleado (UsuarioId,Nombre,Dni,Telefono,Cargo,FechaContratacion,Salario)
SELECT u.Id,v.Nombre,v.Dni,v.Telefono,v.Cargo,v.Fecha, v.Salario
FROM (VALUES
 (N'admin.demo',N'Administrador Demo','70000001','999100001',N'Administrador',CONVERT(date,'2024-01-15'),CONVERT(decimal(10,2),3200)),
 (N'mlopez.demo',N'Mariana López','70000002','999100002',N'Mesera',CONVERT(date,'2024-03-01'),CONVERT(decimal(10,2),1800)),
 (N'cruiz.demo',N'Carlos Ruiz','70000003','999100003',N'Cocinero',CONVERT(date,'2023-11-10'),CONVERT(decimal(10,2),2400)),
 (N'ltorres.demo',N'Lucía Torres','70000004','999100004',N'Cajera',CONVERT(date,'2024-02-12'),CONVERT(decimal(10,2),1900))
) v(Usuario,Nombre,Dni,Telefono,Cargo,Fecha,Salario)
JOIN dbo.Usuario u ON u.Usuario=v.Usuario;
INSERT dbo.Mesero(EmpleadoId) SELECT Id FROM dbo.Empleado WHERE Dni='70000002';
INSERT dbo.Cocinero(EmpleadoId) SELECT Id FROM dbo.Empleado WHERE Dni='70000003';
INSERT dbo.Cajero(EmpleadoId) SELECT Id FROM dbo.Empleado WHERE Dni='70000004';
INSERT dbo.Cliente(Nombre,Telefono,Email,PuntosFidelidad) VALUES
(N'Ana Torres','999200001',N'ana.torres@example.com',120),
(N'Bruno Salas','999200002',N'bruno.salas@example.com',65),
(N'Carla Rojas','999200003',N'carla.rojas@example.com',210);
INSERT dbo.Mesa(Numero,Capacidad,Estado,Ubicacion) VALUES
(1,2,N'LIBRE',N'Salón principal'),(2,4,N'LIBRE',N'Salón principal'),
(3,4,N'LIBRE',N'Terraza'),(4,6,N'LIBRE',N'Terraza');
INSERT dbo.Reserva(ClienteId,MesaId,Fecha,Hora,NumeroPersonas,Estado)
SELECT c.Id,m.Id,'2026-10-25','19:30',2,N'CONFIRMADA'
FROM dbo.Cliente c CROSS JOIN dbo.Mesa m
WHERE c.Email=N'ana.torres@example.com' AND m.Numero=1;
INSERT dbo.Categoria(Nombre,Tipo) VALUES
(N'Platos principales',N'COMIDA'),(N'Bebidas',N'BEBIDA'),(N'Postres',N'POSTRE');
INSERT dbo.Producto(CategoriaId,Nombre,Descripcion,Precio,Disponible)
SELECT c.Id,v.Nombre,v.Descripcion,v.Precio,1
FROM (VALUES
 (N'Platos principales',N'Lomo saltado',N'Lomo fino salteado con verduras y papas.',CONVERT(decimal(10,2),32)),
 (N'Platos principales',N'Ceviche clásico',N'Pescado fresco marinado en limón.',CONVERT(decimal(10,2),35)),
 (N'Bebidas',N'Chicha morada',N'Bebida tradicional de maíz morado.',CONVERT(decimal(10,2),9)),
 (N'Postres',N'Suspiro limeño',N'Postre tradicional con merengue.',CONVERT(decimal(10,2),12))
) v(Categoria,Nombre,Descripcion,Precio)
JOIN dbo.Categoria c ON c.Nombre=v.Categoria;
INSERT dbo.Inventario DEFAULT VALUES;
INSERT dbo.Insumo(InventarioId,Nombre,StockActual,StockMinimo,UnidadMedida)
SELECT i.Id,v.Nombre,v.Stock,v.Minimo,v.Unidad
FROM (VALUES
 (N'Pollo',18,5,N'kg'),(N'Pescado',12,4,N'kg'),(N'Papa',30,8,N'kg'),
 (N'Arroz',25,6,N'kg'),(N'Limón',8,3,N'kg')
) v(Nombre,Stock,Minimo,Unidad)
CROSS JOIN dbo.Inventario i;
INSERT dbo.RecetaInsumo(ProductoId,InsumoId,CantidadRequerida)
SELECT p.Id,i.Id,v.Cantidad
FROM (VALUES
 (N'Ceviche clásico',N'Pescado',CONVERT(decimal(10,3),0.200)),
 (N'Ceviche clásico',N'Limón',CONVERT(decimal(10,3),0.080)),
 (N'Lomo saltado',N'Papa',CONVERT(decimal(10,3),0.200))
) v(Producto,Insumo,Cantidad)
JOIN dbo.Producto p ON p.Nombre=v.Producto
JOIN dbo.Insumo i ON i.Nombre=v.Insumo;
INSERT dbo.Proveedor(Nombre,Contacto,Telefono,Direccion) VALUES
(N'Mercado Fresco Demo',N'Rosa Medina','999300001',N'Lima, Perú'),
(N'Abastecimientos Central Demo',N'Jorge Paredes','999300002',N'Lima, Perú');
INSERT dbo.OrdenCompra(ProveedorId,Fecha,Total,Estado)
SELECT Id,'2026-10-20',CONVERT(decimal(10,2),125),N'PENDIENTE'
FROM dbo.Proveedor WHERE Nombre=N'Mercado Fresco Demo';
INSERT dbo.DetalleOrdenCompra(OrdenCompraId,InsumoId,Cantidad,PrecioUnitario)
SELECT oc.Id,i.Id,10,12.50 FROM dbo.OrdenCompra oc
JOIN dbo.Proveedor p ON p.Id=oc.ProveedorId
JOIN dbo.Insumo i ON i.Nombre=N'Pollo'
WHERE p.Nombre=N'Mercado Fresco Demo' AND oc.Fecha='2026-10-20';
INSERT dbo.Promocion(Nombre,Descripcion,DescuentoPorcentaje,FechaInicio,FechaFin)
VALUES(N'Almuerzo Oasis',N'Descuento demostrativo para almuerzos.',10,'2026-10-01','2026-12-31');
INSERT dbo.Pedido(MesaId,ClienteId,MeseroId,CocineroId,PromocionId,FechaHora,Estado,Subtotal,TipoServicio)
SELECT m.Id,c.Id,me.EmpleadoId,co.EmpleadoId,pr.Id,'2026-10-20T13:00:00',N'ENTREGADO',44,N'MESA'
FROM dbo.Mesa m CROSS JOIN dbo.Cliente c
JOIN dbo.Mesero me ON me.EmpleadoId=(SELECT Id FROM dbo.Empleado WHERE Dni='70000002')
JOIN dbo.Cocinero co ON co.EmpleadoId=(SELECT Id FROM dbo.Empleado WHERE Dni='70000003')
JOIN dbo.Promocion pr ON pr.Nombre=N'Almuerzo Oasis'
WHERE m.Numero=2 AND c.Email=N'ana.torres@example.com';
INSERT dbo.DetallePedido(PedidoId,ProductoId,Cantidad,PrecioUnitario,Notas)
SELECT pe.Id,p.Id,1,p.Precio,N'Pedido de demostración'
FROM dbo.Pedido pe CROSS JOIN dbo.Producto p
WHERE pe.FechaHora='2026-10-20T13:00:00' AND p.Nombre=N'Lomo saltado';
INSERT dbo.Factura(PedidoId,CajeroId,FechaEmision,Subtotal,Descuento,Impuesto,Propina,Total,Estado)
SELECT pe.Id,ca.EmpleadoId,'2026-10-20T13:30:00',44,4.40,7.13,4,50.73,N'EMITIDA'
FROM dbo.Pedido pe
JOIN dbo.Cajero ca ON ca.EmpleadoId=(SELECT Id FROM dbo.Empleado WHERE Dni='70000004')
WHERE pe.FechaHora='2026-10-20T13:00:00';
INSERT dbo.Pago(FacturaId,Monto,MetodoPago,EstadoTransaccion)
SELECT f.Id,48,N'TARJETA',N'APROBADO'
FROM dbo.Factura f JOIN dbo.Pedido pe ON pe.Id=f.PedidoId
WHERE pe.FechaHora='2026-10-20T13:00:00';
GO

/* Verificación: debe mostrar 21 tablas. */
SELECT COUNT(*) AS TotalTablas
FROM sys.tables
WHERE schema_id=SCHEMA_ID(N'dbo');
GO
