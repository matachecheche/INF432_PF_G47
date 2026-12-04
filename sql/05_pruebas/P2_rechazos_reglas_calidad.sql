/* ============================================================================
   P2 · PRUEBA DE LAS REGLAS DE CALIDAD DE PLATA
   La fuente operacional AdventureWorks es integra (0 rechazos reales), asi que
   esta prueba INYECTA 12 filas defectuosas en Bronce, ejecuta Plata y comprueba
   que cada una cae en la regla que le corresponde. Todo dentro de una
   transaccion que se REVIERTE: el DW queda exactamente como estaba.
   Los rechazos que si quedan en el DW son los 12 de la fuente 2 (plan comercial).
   ============================================================================ */
USE INF432_PF_G47;
GO
SET NOCOUNT ON;
GO
BEGIN TRANSACTION;
BEGIN TRY
    DECLARE @antes INT = (SELECT COUNT(*) FROM Control.rechazo_plata);

    /* --- 12 filas defectuosas --- */
    INSERT INTO Bronce.aw_SalesOrderHeader (SalesOrderID, RevisionNumber, OrderDate, DueDate, ShipDate, Status,
        OnlineOrderFlag, SalesOrderNumber, PurchaseOrderNumber, AccountNumber, CustomerID, SalesPersonID, TerritoryID,
        BillToAddressID, ShipToAddressID, ShipMethodID, CreditCardID, CreditCardApprovalCode, CurrencyRateID,
        SubTotal, TaxAmt, Freight, TotalDue, Comment, rowguid, ModifiedDate)
    SELECT TOP (1) '900001', RevisionNumber, 'no-es-fecha', DueDate, ShipDate, Status, OnlineOrderFlag, 'SO900001',
        PurchaseOrderNumber, AccountNumber, CustomerID, SalesPersonID, TerritoryID, BillToAddressID, ShipToAddressID,
        ShipMethodID, CreditCardID, CreditCardApprovalCode, CurrencyRateID, SubTotal, TaxAmt, Freight, TotalDue,
        Comment, rowguid, ModifiedDate FROM Bronce.aw_SalesOrderHeader;          -- H02 fecha invalida
    INSERT INTO Bronce.aw_SalesOrderHeader (SalesOrderID, RevisionNumber, OrderDate, DueDate, ShipDate, Status,
        OnlineOrderFlag, SalesOrderNumber, PurchaseOrderNumber, AccountNumber, CustomerID, SalesPersonID, TerritoryID,
        BillToAddressID, ShipToAddressID, ShipMethodID, CreditCardID, CreditCardApprovalCode, CurrencyRateID,
        SubTotal, TaxAmt, Freight, TotalDue, Comment, rowguid, ModifiedDate)
    SELECT TOP (1) '900002', RevisionNumber, OrderDate, '2000-01-01', ShipDate, Status, OnlineOrderFlag, 'SO900002',
        PurchaseOrderNumber, AccountNumber, CustomerID, SalesPersonID, TerritoryID, BillToAddressID, ShipToAddressID,
        ShipMethodID, CreditCardID, CreditCardApprovalCode, CurrencyRateID, SubTotal, TaxAmt, Freight, TotalDue,
        Comment, rowguid, ModifiedDate FROM Bronce.aw_SalesOrderHeader;          -- H03 vencimiento anterior
    INSERT INTO Bronce.aw_SalesOrderHeader (SalesOrderID, RevisionNumber, OrderDate, DueDate, ShipDate, Status,
        OnlineOrderFlag, SalesOrderNumber, PurchaseOrderNumber, AccountNumber, CustomerID, SalesPersonID, TerritoryID,
        BillToAddressID, ShipToAddressID, ShipMethodID, CreditCardID, CreditCardApprovalCode, CurrencyRateID,
        SubTotal, TaxAmt, Freight, TotalDue, Comment, rowguid, ModifiedDate)
    SELECT TOP (1) '900003', RevisionNumber, OrderDate, DueDate, ShipDate, Status, OnlineOrderFlag, 'SO900003',
        PurchaseOrderNumber, AccountNumber, '99999999', SalesPersonID, TerritoryID, BillToAddressID, ShipToAddressID,
        ShipMethodID, CreditCardID, CreditCardApprovalCode, CurrencyRateID, SubTotal, TaxAmt, Freight, TotalDue,
        Comment, rowguid, ModifiedDate FROM Bronce.aw_SalesOrderHeader;          -- H04 cliente inexistente
    INSERT INTO Bronce.aw_SalesOrderHeader (SalesOrderID, RevisionNumber, OrderDate, DueDate, ShipDate, Status,
        OnlineOrderFlag, SalesOrderNumber, PurchaseOrderNumber, AccountNumber, CustomerID, SalesPersonID, TerritoryID,
        BillToAddressID, ShipToAddressID, ShipMethodID, CreditCardID, CreditCardApprovalCode, CurrencyRateID,
        SubTotal, TaxAmt, Freight, TotalDue, Comment, rowguid, ModifiedDate)
    SELECT TOP (1) '900004', RevisionNumber, OrderDate, DueDate, ShipDate, Status, OnlineOrderFlag, 'SO900004',
        PurchaseOrderNumber, AccountNumber, CustomerID, SalesPersonID, TerritoryID, BillToAddressID, ShipToAddressID,
        ShipMethodID, CreditCardID, CreditCardApprovalCode, CurrencyRateID, '-100', TaxAmt, Freight, TotalDue,
        Comment, rowguid, ModifiedDate FROM Bronce.aw_SalesOrderHeader;          -- H06 importe negativo
    INSERT INTO Bronce.aw_SalesOrderHeader (SalesOrderID, RevisionNumber, OrderDate, DueDate, ShipDate, Status,
        OnlineOrderFlag, SalesOrderNumber, PurchaseOrderNumber, AccountNumber, CustomerID, SalesPersonID, TerritoryID,
        BillToAddressID, ShipToAddressID, ShipMethodID, CreditCardID, CreditCardApprovalCode, CurrencyRateID,
        SubTotal, TaxAmt, Freight, TotalDue, Comment, rowguid, ModifiedDate)
    SELECT TOP (1) '900005', RevisionNumber, OrderDate, DueDate, ShipDate, Status, OnlineOrderFlag, 'SO900005',
        PurchaseOrderNumber, AccountNumber, CustomerID, SalesPersonID, TerritoryID, BillToAddressID, ShipToAddressID,
        ShipMethodID, CreditCardID, CreditCardApprovalCode, CurrencyRateID, SubTotal, TaxAmt, Freight, '999999',
        Comment, rowguid, ModifiedDate FROM Bronce.aw_SalesOrderHeader;          -- H07 total no cuadra
    INSERT INTO Bronce.aw_SalesOrderHeader (SalesOrderID, RevisionNumber, OrderDate, DueDate, ShipDate, Status,
        OnlineOrderFlag, SalesOrderNumber, PurchaseOrderNumber, AccountNumber, CustomerID, SalesPersonID, TerritoryID,
        BillToAddressID, ShipToAddressID, ShipMethodID, CreditCardID, CreditCardApprovalCode, CurrencyRateID,
        SubTotal, TaxAmt, Freight, TotalDue, Comment, rowguid, ModifiedDate)
    SELECT TOP (1) SalesOrderID, RevisionNumber, OrderDate, DueDate, ShipDate, Status, OnlineOrderFlag, SalesOrderNumber,
        PurchaseOrderNumber, AccountNumber, CustomerID, SalesPersonID, TerritoryID, BillToAddressID, ShipToAddressID,
        ShipMethodID, CreditCardID, CreditCardApprovalCode, CurrencyRateID, SubTotal, TaxAmt, Freight, TotalDue,
        Comment, rowguid, '2099-01-01 00:00:00.000' FROM Bronce.aw_SalesOrderHeader ORDER BY SalesOrderID;  -- H08 duplicado

    INSERT INTO Bronce.aw_SalesOrderDetail (SalesOrderID, SalesOrderDetailID, CarrierTrackingNumber, OrderQty, ProductID,
        SpecialOfferID, UnitPrice, UnitPriceDiscount, LineTotal, rowguid, ModifiedDate)
    SELECT TOP (1) SalesOrderID, '900001', CarrierTrackingNumber, '0', ProductID, SpecialOfferID, UnitPrice,
        UnitPriceDiscount, LineTotal, rowguid, ModifiedDate FROM Bronce.aw_SalesOrderDetail;   -- D02 cantidad 0
    INSERT INTO Bronce.aw_SalesOrderDetail (SalesOrderID, SalesOrderDetailID, CarrierTrackingNumber, OrderQty, ProductID,
        SpecialOfferID, UnitPrice, UnitPriceDiscount, LineTotal, rowguid, ModifiedDate)
    SELECT TOP (1) SalesOrderID, '900002', CarrierTrackingNumber, OrderQty, ProductID, SpecialOfferID, UnitPrice,
        '1.5', LineTotal, rowguid, ModifiedDate FROM Bronce.aw_SalesOrderDetail;               -- D03 descuento 150 %
    INSERT INTO Bronce.aw_SalesOrderDetail (SalesOrderID, SalesOrderDetailID, CarrierTrackingNumber, OrderQty, ProductID,
        SpecialOfferID, UnitPrice, UnitPriceDiscount, LineTotal, rowguid, ModifiedDate)
    SELECT TOP (1) SalesOrderID, '900003', CarrierTrackingNumber, OrderQty, ProductID, SpecialOfferID, UnitPrice,
        UnitPriceDiscount, '12345.67', rowguid, ModifiedDate FROM Bronce.aw_SalesOrderDetail;  -- D04 total no cuadra
    INSERT INTO Bronce.aw_SalesOrderDetail (SalesOrderID, SalesOrderDetailID, CarrierTrackingNumber, OrderQty, ProductID,
        SpecialOfferID, UnitPrice, UnitPriceDiscount, LineTotal, rowguid, ModifiedDate)
    SELECT TOP (1) '999999', '900004', CarrierTrackingNumber, OrderQty, ProductID, SpecialOfferID, UnitPrice,
        UnitPriceDiscount, LineTotal, rowguid, ModifiedDate FROM Bronce.aw_SalesOrderDetail;   -- D05 pedido huerfano
    INSERT INTO Bronce.aw_SalesOrderDetail (SalesOrderID, SalesOrderDetailID, CarrierTrackingNumber, OrderQty, ProductID,
        SpecialOfferID, UnitPrice, UnitPriceDiscount, LineTotal, rowguid, ModifiedDate)
    SELECT TOP (1) SalesOrderID, '900005', CarrierTrackingNumber, OrderQty, '999999', SpecialOfferID, UnitPrice,
        UnitPriceDiscount, LineTotal, rowguid, ModifiedDate FROM Bronce.aw_SalesOrderDetail;   -- D06 producto inexistente
    INSERT INTO Bronce.aw_SalesOrderDetail (SalesOrderID, SalesOrderDetailID, CarrierTrackingNumber, OrderQty, ProductID,
        SpecialOfferID, UnitPrice, UnitPriceDiscount, LineTotal, rowguid, ModifiedDate)
    SELECT TOP (1) SalesOrderID, SalesOrderDetailID, CarrierTrackingNumber, OrderQty, ProductID, SpecialOfferID, UnitPrice,
        UnitPriceDiscount, LineTotal, rowguid, '2099-01-01 00:00:00.000'
    FROM Bronce.aw_SalesOrderDetail ORDER BY SalesOrderID, SalesOrderDetailID;                 -- D07 duplicado

    EXEC Plata.usp_cargar_plata;

    DECLARE @carga INT = (SELECT MAX(carga_id) FROM Control.carga WHERE proceso = 'PLATA');
    PRINT '--- Rechazos generados por el lote de prueba ---';
    SELECT regla, COUNT(*) AS filas, MIN(descripcion) AS descripcion
    FROM Control.rechazo_plata WHERE carga_id = @carga GROUP BY regla ORDER BY regla;

    DECLARE @esperadas TABLE (regla VARCHAR(20));
    INSERT INTO @esperadas VALUES ('H02'),('H03'),('H04'),('H06'),('H07'),('H08'),('D02'),('D03'),('D04'),('D05'),('D06'),('D07');
    DECLARE @faltan INT = (SELECT COUNT(*) FROM @esperadas e
                           WHERE NOT EXISTS (SELECT 1 FROM Control.rechazo_plata r
                                             WHERE r.carga_id = @carga AND r.regla = e.regla));
    IF @faltan = 0 PRINT 'PRUEBA P2 = PASS: las 12 reglas de rechazo se activaron correctamente.';
    ELSE PRINT 'PRUEBA P2 = FAIL: faltan ' + CAST(@faltan AS VARCHAR(5)) + ' reglas por activar.';
END TRY
BEGIN CATCH
    PRINT 'PRUEBA P2 = ERROR: ' + ERROR_MESSAGE();
END CATCH
ROLLBACK TRANSACTION;
PRINT 'Transaccion revertida: el DW queda igual que antes de la prueba.';
GO
