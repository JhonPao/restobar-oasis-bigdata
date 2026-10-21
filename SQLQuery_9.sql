/*
  RESTOBAR OASIS - habilitar pedidos en mesa, para llevar y domicilio
  Mantiene las 21 tablas y conserva ventas/facturas/pagos existentes.
  Actualiza unicamente pedidos marcados como datos simulados del dashboard.
  Requisito: ejecutar conectado a Restobar_Oasis_21.
*/
USE [Restobar_Oasis_21];
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
GO

/* MesaId debe ser NULL para pedidos que no ocupan mesa. */
IF EXISTS (SELECT 1 FROM sys.check_constraints
           WHERE parent_object_id=OBJECT_ID(N'dbo.Pedido')
             AND name=N'CK_Pedido_MesaServicio')
    ALTER TABLE dbo.Pedido DROP CONSTRAINT CK_Pedido_MesaServicio;
GO

IF EXISTS (SELECT 1 FROM sys.foreign_keys
           WHERE parent_object_id=OBJECT_ID(N'dbo.Pedido')
             AND name=N'FK_Pedido_Mesa')
    ALTER TABLE dbo.Pedido DROP CONSTRAINT FK_Pedido_Mesa;
GO

IF EXISTS (SELECT 1 FROM sys.columns
           WHERE object_id=OBJECT_ID(N'dbo.Pedido')
             AND name=N'MesaId' AND is_nullable=0)
    ALTER TABLE dbo.Pedido ALTER COLUMN MesaId int NULL;
GO

IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys
               WHERE parent_object_id=OBJECT_ID(N'dbo.Pedido')
                 AND name=N'FK_Pedido_Mesa')
    ALTER TABLE dbo.Pedido ADD CONSTRAINT FK_Pedido_Mesa
        FOREIGN KEY (MesaId) REFERENCES dbo.Mesa(Id);
GO

ALTER TABLE dbo.Pedido ADD CONSTRAINT CK_Pedido_MesaServicio CHECK (
    (TipoServicio=N'MESA' AND MesaId IS NOT NULL)
    OR (TipoServicio IN (N'LLEVAR',N'DOMICILIO') AND MesaId IS NULL)
);
GO

/* Clasifica de manera estable las ventas generadas con el complemento de datos.
   Aproximadamente 40% mesa, 40% llevar y 20% domicilio. */
UPDATE p
   SET TipoServicio=CASE WHEN p.Id%10 IN (0,1,2,3) THEN N'LLEVAR'
                         WHEN p.Id%10 IN (4,5) THEN N'DOMICILIO'
                         ELSE N'MESA' END,
       MesaId=CASE WHEN p.Id%10 IN (0,1,2,3,4,5) THEN NULL ELSE p.MesaId END
FROM dbo.Pedido AS p
WHERE EXISTS (
    SELECT 1 FROM dbo.DetallePedido AS d
    WHERE d.PedidoId=p.Id
      AND d.Notas LIKE N'%Venta simulada para dashboard%'
);
GO

SELECT TipoServicio,COUNT(*) AS Pedidos,
       SUM(CASE WHEN MesaId IS NULL THEN 1 ELSE 0 END) AS SinMesa,
       SUM(CASE WHEN MesaId IS NOT NULL THEN 1 ELSE 0 END) AS ConMesa
FROM dbo.Pedido
GROUP BY TipoServicio
ORDER BY TipoServicio;
GO
