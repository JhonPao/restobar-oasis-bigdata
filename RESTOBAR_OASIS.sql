CREATE DATABASE Restobar_Oasis
GO

USE Restobar_Oasis
GO

CREATE TABLE Usuario (
    Id INT IDENTITY(1,1) PRIMARY KEY,
    Nombre NVARCHAR(100) NOT NULL,
    Usuario NVARCHAR(50) NOT NULL UNIQUE,
    PasswordHash NVARCHAR(255) NOT NULL,
    Rol NVARCHAR(30) NOT NULL,
    Activo BIT NOT NULL DEFAULT 1
);
GO

CREATE TABLE Empleado (
    Id INT IDENTITY(1,1) PRIMARY KEY,
    UsuarioId INT NOT NULL UNIQUE,
    Nombre NVARCHAR(100) NOT NULL,
    Dni NVARCHAR(15) NOT NULL UNIQUE,
    Telefono NVARCHAR(20) NULL,
    Cargo NVARCHAR(50) NOT NULL,
    FechaContratacion DATE NOT NULL,
    Salario DECIMAL(10,2) NOT NULL,
    CONSTRAINT FK_Empleado_Usuario FOREIGN KEY (UsuarioId) REFERENCES Usuario(Id)
);
GO

CREATE TABLE Mesero (
    EmpleadoId INT PRIMARY KEY,
    CONSTRAINT FK_Mesero_Empleado FOREIGN KEY (EmpleadoId) REFERENCES Empleado(Id)
);
GO

CREATE TABLE Cocinero (
    EmpleadoId INT PRIMARY KEY,
    CONSTRAINT FK_Cocinero_Empleado FOREIGN KEY (EmpleadoId) REFERENCES Empleado(Id)
);
GO

CREATE TABLE Cajero (
    EmpleadoId INT PRIMARY KEY,
    CONSTRAINT FK_Cajero_Empleado FOREIGN KEY (EmpleadoId) REFERENCES Empleado(Id)
);
GO

CREATE TABLE Cliente (
    Id INT IDENTITY(1,1) PRIMARY KEY,
    Nombre NVARCHAR(100) NOT NULL,
    Telefono NVARCHAR(20) NULL,
    Email NVARCHAR(100) NULL,
    PuntosFidelidad INT NOT NULL DEFAULT 0
);
GO

CREATE TABLE Mesa (
    Id INT IDENTITY(1,1) PRIMARY KEY,
    Numero INT NOT NULL UNIQUE,
    Capacidad INT NOT NULL,
    Estado NVARCHAR(20) NOT NULL DEFAULT 'Libre',
    Ubicacion NVARCHAR(100) NULL
);
GO

CREATE TABLE Reserva (
    Id INT IDENTITY(1,1) PRIMARY KEY,
    ClienteId INT NOT NULL,
    MesaId INT NOT NULL,
    Fecha DATE NOT NULL,
    Hora NVARCHAR(10) NOT NULL,
    NumeroPersonas INT NOT NULL,
    Estado NVARCHAR(20) NOT NULL DEFAULT 'Pendiente',
    CONSTRAINT FK_Reserva_Cliente FOREIGN KEY (ClienteId) REFERENCES Cliente(Id),
    CONSTRAINT FK_Reserva_Mesa FOREIGN KEY (MesaId) REFERENCES Mesa(Id)
);
GO

CREATE TABLE Categoria (
    Id INT IDENTITY(1,1) PRIMARY KEY,
    Nombre NVARCHAR(50) NOT NULL,
    Tipo NVARCHAR(30) NOT NULL
);
GO

CREATE TABLE Producto (
    Id INT IDENTITY(1,1) PRIMARY KEY,
    CategoriaId INT NOT NULL,
    Nombre NVARCHAR(100) NOT NULL,
    Descripcion NVARCHAR(255) NULL,
    Precio DECIMAL(10,2) NOT NULL,
    Disponible BIT NOT NULL DEFAULT 1,
    ImagenUrl NVARCHAR(255) NULL,
    CONSTRAINT FK_Producto_Categoria FOREIGN KEY (CategoriaId) REFERENCES Categoria(Id)
);
GO

CREATE TABLE Inventario (
    Id INT IDENTITY(1,1) PRIMARY KEY,
    FechaActualizacion DATETIME2 NOT NULL DEFAULT SYSUTCDATETIME()
);
GO

CREATE TABLE Insumo (
    Id INT IDENTITY(1,1) PRIMARY KEY,
    InventarioId INT NOT NULL,
    Nombre NVARCHAR(100) NOT NULL,
    StockActual DECIMAL(10,2) NOT NULL DEFAULT 0,
    StockMinimo DECIMAL(10,2) NOT NULL DEFAULT 0,
    UnidadMedida NVARCHAR(20) NOT NULL,
    CONSTRAINT FK_Insumo_Inventario FOREIGN KEY (InventarioId) REFERENCES Inventario(Id)
);
GO

CREATE TABLE RecetaInsumo (
    ProductoId INT NOT NULL,
    InsumoId INT NOT NULL,
    CantidadRequerida DECIMAL(10,2) NOT NULL,
    CONSTRAINT PK_RecetaInsumo PRIMARY KEY (ProductoId, InsumoId),
    CONSTRAINT FK_RecetaInsumo_Producto FOREIGN KEY (ProductoId) REFERENCES Producto(Id),
    CONSTRAINT FK_RecetaInsumo_Insumo FOREIGN KEY (InsumoId) REFERENCES Insumo(Id)
);
GO

CREATE TABLE Proveedor (
    Id INT IDENTITY(1,1) PRIMARY KEY,
    Nombre NVARCHAR(100) NOT NULL,
    Contacto NVARCHAR(100) NULL,
    Telefono NVARCHAR(20) NULL,
    Direccion NVARCHAR(200) NULL
);
GO

CREATE TABLE OrdenCompra (
    Id INT IDENTITY(1,1) PRIMARY KEY,
    ProveedorId INT NOT NULL,
    Fecha DATE NOT NULL,
    Total DECIMAL(10,2) NOT NULL DEFAULT 0,
    Estado NVARCHAR(20) NOT NULL DEFAULT 'Pendiente',
    CONSTRAINT FK_OrdenCompra_Proveedor FOREIGN KEY (ProveedorId) REFERENCES Proveedor(Id)
);
GO

CREATE TABLE DetalleOrdenCompra (
    OrdenCompraId INT NOT NULL,
    InsumoId INT NOT NULL,
    Cantidad DECIMAL(10,2) NOT NULL,
    PrecioUnitario DECIMAL(10,2) NOT NULL,
    CONSTRAINT PK_DetalleOrdenCompra PRIMARY KEY (OrdenCompraId, InsumoId),
    CONSTRAINT FK_DetalleOrdenCompra_OrdenCompra FOREIGN KEY (OrdenCompraId) REFERENCES OrdenCompra(Id),
    CONSTRAINT FK_DetalleOrdenCompra_Insumo FOREIGN KEY (InsumoId) REFERENCES Insumo(Id)
);
GO

CREATE TABLE Promocion (
    Id INT IDENTITY(1,1) PRIMARY KEY,
    Nombre NVARCHAR(100) NOT NULL,
    Descripcion NVARCHAR(255) NULL,
    DescuentoPorcentaje DECIMAL(5,2) NOT NULL,
    FechaInicio DATE NOT NULL,
    FechaFin DATE NOT NULL
);
GO

CREATE TABLE Pedido (
    Id INT IDENTITY(1,1) PRIMARY KEY,
    MesaId INT NOT NULL,
    ClienteId INT NOT NULL,
    MeseroId INT NULL,
    CocineroId INT NULL,
    PromocionId INT NULL,
    FechaHora DATETIME2 NOT NULL DEFAULT SYSUTCDATETIME(),
    Estado NVARCHAR(20) NOT NULL DEFAULT 'En espera',
    Subtotal DECIMAL(10,2) NOT NULL DEFAULT 0,
    TipoServicio NVARCHAR(30) NOT NULL,
    CONSTRAINT FK_Pedido_Mesa FOREIGN KEY (MesaId) REFERENCES Mesa(Id),
    CONSTRAINT FK_Pedido_Cliente FOREIGN KEY (ClienteId) REFERENCES Cliente(Id),
    CONSTRAINT FK_Pedido_Mesero FOREIGN KEY (MeseroId) REFERENCES Mesero(EmpleadoId),
    CONSTRAINT FK_Pedido_Cocinero FOREIGN KEY (CocineroId) REFERENCES Cocinero(EmpleadoId),
    CONSTRAINT FK_Pedido_Promocion FOREIGN KEY (PromocionId) REFERENCES Promocion(Id)
);
GO

CREATE TABLE DetallePedido (
    Id INT IDENTITY(1,1) PRIMARY KEY,
    PedidoId INT NOT NULL,
    ProductoId INT NOT NULL,
    Cantidad INT NOT NULL,
    PrecioUnitario DECIMAL(10,2) NOT NULL,
    Notas NVARCHAR(255) NULL,
    CONSTRAINT FK_DetallePedido_Pedido FOREIGN KEY (PedidoId) REFERENCES Pedido(Id),
    CONSTRAINT FK_DetallePedido_Producto FOREIGN KEY (ProductoId) REFERENCES Producto(Id)
);
GO

CREATE TABLE Factura (
    Id INT IDENTITY(1,1) PRIMARY KEY,
    PedidoId INT NOT NULL UNIQUE,
    CajeroId INT NULL,
    FechaEmision DATETIME2 NOT NULL DEFAULT SYSUTCDATETIME(),
    Subtotal DECIMAL(10,2) NOT NULL,
    Impuesto DECIMAL(10,2) NOT NULL DEFAULT 0,
    Propina DECIMAL(10,2) NOT NULL DEFAULT 0,
    Total DECIMAL(10,2) NOT NULL,
    Estado NVARCHAR(20) NOT NULL DEFAULT 'Emitida',
    CONSTRAINT FK_Factura_Pedido FOREIGN KEY (PedidoId) REFERENCES Pedido(Id),
    CONSTRAINT FK_Factura_Cajero FOREIGN KEY (CajeroId) REFERENCES Cajero(EmpleadoId)
);
GO

CREATE TABLE Pago (
    Id INT IDENTITY(1,1) PRIMARY KEY,
    FacturaId INT NOT NULL,
    Monto DECIMAL(10,2) NOT NULL,
    MetodoPago NVARCHAR(30) NOT NULL,
    Fecha DATETIME2 NOT NULL DEFAULT SYSUTCDATETIME(),
    EstadoTransaccion NVARCHAR(30) NOT NULL DEFAULT 'Pendiente',
    CONSTRAINT FK_Pago_Factura FOREIGN KEY (FacturaId) REFERENCES Factura(Id)
);
GO

CREATE INDEX IX_Reserva_ClienteId ON Reserva(ClienteId);
CREATE INDEX IX_Reserva_MesaId ON Reserva(MesaId);
CREATE INDEX IX_Producto_CategoriaId ON Producto(CategoriaId);
CREATE INDEX IX_Insumo_InventarioId ON Insumo(InventarioId);
CREATE INDEX IX_OrdenCompra_ProveedorId ON OrdenCompra(ProveedorId);
CREATE INDEX IX_Pedido_MesaId ON Pedido(MesaId);
CREATE INDEX IX_Pedido_ClienteId ON Pedido(ClienteId);
CREATE INDEX IX_Pedido_MeseroId ON Pedido(MeseroId);
CREATE INDEX IX_Pedido_CocineroId ON Pedido(CocineroId);
CREATE INDEX IX_DetallePedido_PedidoId ON DetallePedido(PedidoId);
CREATE INDEX IX_DetallePedido_ProductoId ON DetallePedido(ProductoId);
CREATE INDEX IX_Factura_CajeroId ON Factura(CajeroId);
CREATE INDEX IX_Pago_FacturaId ON Pago(FacturaId);
GO

