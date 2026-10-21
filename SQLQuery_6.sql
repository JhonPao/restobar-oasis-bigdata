USE [Restobar_Oasis_21];
GO

SELECT
    DB_NAME() AS BaseActual,
    (SELECT COUNT(*) FROM sys.tables
     WHERE schema_id = SCHEMA_ID(N'dbo')) AS Tablas,
    (SELECT COUNT(*) FROM sys.triggers
     WHERE name IN (
        N'TR_DetallePedido_RecalcularSubtotal',
        N'TR_DetalleOrdenCompra_RecalcularTotal',
        N'TR_Insumo_ActualizarFechaInventario',
        N'TR_Reserva_ValidarCapacidadYHorario',
        N'TR_Factura_CalcularDescuentoEImpuesto',
        N'TR_Pago_ValidarTotalFactura'
     )) AS TriggersDelProyecto,
    (SELECT COUNT(*) FROM sys.views
     WHERE name LIKE N'vw_PBI_%') AS VistasPowerBI,
    (SELECT COUNT(*) FROM sys.views
     WHERE name LIKE N'vw_Star_%') AS VistasEstrella;
GO

SELECT N'Ventas' AS Modelo, COUNT_BIG(*) AS Filas FROM dbo.vw_Star_FactVentas
UNION ALL
SELECT N'Pagos', COUNT_BIG(*) FROM dbo.vw_Star_FactPagos
UNION ALL
SELECT N'Compras', COUNT_BIG(*) FROM dbo.vw_Star_FactCompras;
GO

DBCC CHECKCONSTRAINTS WITH ALL_CONSTRAINTS;
GO