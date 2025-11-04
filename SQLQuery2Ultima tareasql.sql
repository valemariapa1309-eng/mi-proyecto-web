CREATE TABLE Medicos (
    MedicoID INT IDENTITY(1,1) PRIMARY KEY,
    Nombre VARCHAR(100) NOT NULL,
    Especialidad VARCHAR(100) NOT NULL,
    Licencia VARCHAR(50) UNIQUE NOT NULL
);
 
CREATE TABLE Pacientes (
    PacienteID INT IDENTITY(1000,1) PRIMARY KEY,
    Nombre VARCHAR(100) NOT NULL,
    FechaNacimiento DATE NOT NULL,
    Telefono VARCHAR(15),
    Email VARCHAR(100)
);

CREATE TABLE Servicios (
    ServicioID INT IDENTITY(1,1) PRIMARY KEY,
    Descripcion VARCHAR(100) NOT NULL,
    Precio DECIMAL(10, 2) NOT NULL
);
 

CREATE TABLE AuditoriaPrecios (
    AuditoriaID INT IDENTITY(1,1) PRIMARY KEY,
    ServicioID INT NOT NULL,
    PrecioAnterior DECIMAL(10, 2) NOT NULL,
    PrecioNuevo DECIMAL(10, 2) NOT NULL,
    FechaCambio DATETIME DEFAULT GETDATE(),
    
    UsuarioCambio VARCHAR(128) DEFAULT SUSER_SNAME(),
    FOREIGN KEY (ServicioID) REFERENCES Servicios(ServicioID)
);
 

CREATE TABLE Citas (
    CitaID INT IDENTITY(1,1) PRIMARY KEY,
    FechaCita DATETIME NOT NULL,
    MedicoID INT NOT NULL,
    PacienteID INT NOT NULL,
    ServicioID INT NOT NULL,
    Estado VARCHAR(20) DEFAULT 'Pendiente' CHECK (Estado IN ('Pendiente', 'Realizada', 'Cancelada')),
    FOREIGN KEY (MedicoID) REFERENCES Medicos(MedicoID),
    FOREIGN KEY (PacienteID) REFERENCES Pacientes(PacienteID),
    FOREIGN KEY (ServicioID) REFERENCES Servicios(ServicioID)
);
 

CREATE TABLE Facturacion (
    FacturaID INT IDENTITY(100,1) PRIMARY KEY,
    CitaID INT UNIQUE NOT NULL,
    MontoTotal DECIMAL(10, 2) NOT NULL,
    FechaFactura DATETIME DEFAULT GETDATE(),
    FOREIGN KEY (CitaID) REFERENCES Citas(CitaID)
);
 

 
INSERT INTO Medicos (Nombre, Especialidad, Licencia) VALUES
('Dr. Juan Pérez', 'Cardiología', 'CAR-1234'),
('Dra. Ana Gómez', 'Medicina General', 'MG-5678'),
('Dr. Carlos Soto', 'Pediatría', 'PED-9012');
 
INSERT INTO Pacientes (Nombre, FechaNacimiento, Telefono, Email) VALUES
('Elena Castro', '1985-10-20', '555-1234', 'elena@mail.com'),
('Ricardo Varela', '1998-03-15', '555-5678', 'ricardo@mail.com'),
('Sofía Ramos', '2010-07-01', '555-9012', 'sofia@mail.com');
 
INSERT INTO Servicios (Descripcion, Precio) VALUES
('Consulta General', 50.00),
('Consulta Cardiología', 120.00),
('Examen de Sangre', 35.00);
 
INSERT INTO Citas (FechaCita, MedicoID, PacienteID, ServicioID, Estado) VALUES
(GETDATE(), 1, 1000, 2, 'Realizada'),    -- Cita 1: Dr. Juan (120)
(DATEADD(day, -5, GETDATE()), 2, 1001, 1, 'Realizada'), -- Cita 2: Dra. Ana (50)
(DATEADD(day, 3, GETDATE()), 3, 1002, 1, 'Pendiente'),   -- Cita 3: Dr. Carlos (Pendiente)
(DATEADD(day, -10, GETDATE()), 2, 1000, 1, 'Realizada'), -- Cita 4: Dra. Ana (50)
(DATEADD(day, -2, GETDATE()), 1, 1001, 2, 'Realizada');  -- Cita 5: Dr. Juan (120)
 
INSERT INTO Facturacion (CitaID, MontoTotal) VALUES
(1, 120.00), -- Dr. Juan
(2, 50.00),  -- Dra. Ana
(4, 50.00),  -- Dra. Ana
(5, 120.00); -- Dr. Juan
 

GO
CREATE TRIGGER tr_AuditarCambioPrecio
ON Servicios
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;
 
   
    IF UPDATE(Precio)
    BEGIN
        INSERT INTO AuditoriaPrecios (ServicioID, PrecioAnterior, PrecioNuevo, UsuarioCambio)
        SELECT
            d.ServicioID,
            d.Precio AS PrecioAnterior,
            i.Precio AS PrecioNuevo,
            SUSER_SNAME() -- Usuario que ejecutó la sentencia
        FROM
            deleted d
        INNER JOIN
            inserted i ON d.ServicioID = i.ServicioID
        WHERE
            d.Precio <> i.Precio;
    END
END;
GO
 

GO
CREATE PROCEDURE sp_ReporteFacturacionMedico (
    @MedicoIdentifier NVARCHAR(100) -- Puede ser ID (INT) o Nombre (STRING)
)
AS
BEGIN
    SET NOCOUNT ON;
 
    -- CTE para obtener todas las facturas del médico en el mes actual
    WITH MedicoFacturacion AS (
        SELECT
            M.Nombre AS NombreMedico,
            M.Especialidad,
            P.Nombre AS NombrePaciente,
            C.FechaCita,
            F.MontoTotal,
            F.FechaFactura
        FROM
            Medicos M
        INNER JOIN
            Citas C ON M.MedicoID = C.MedicoID
        INNER JOIN
            Facturacion F ON C.CitaID = F.CitaID
        INNER JOIN
            Pacientes P ON C.PacienteID = P.PacienteID
        WHERE
            (M.MedicoID = TRY_CAST(@MedicoIdentifier AS INT)
            OR M.Nombre LIKE '%' + @MedicoIdentifier + '%')
            AND MONTH(F.FechaFactura) = MONTH(GETDATE())
            AND YEAR(F.FechaFactura) = YEAR(GETDATE())
    )
    -- Primer conjunto de resultados: Detalle de citas facturadas (Responde: "¿Qué pacientes...?")
    SELECT
        NombreMedico,
        Especialidad,
        NombrePaciente,
        FechaCita,
        MontoTotal,
        FechaFactura
    FROM MedicoFacturacion
    ORDER BY FechaCita DESC;
 
    -- Segundo conjunto de resultados: Total Facturado (Responde: "¿Cuánto dinero...?")
    SELECT
        NombreMedico,
        SUM(MontoTotal) AS TotalFacturadoEsteMes
    FROM MedicoFacturacion
    GROUP BY NombreMedico;
 
END;
GO
 

GO
CREATE FUNCTION fn_TotalFacturadoPaciente (
    @PacienteID INT
)
RETURNS DECIMAL(10, 2)
AS
BEGIN
    DECLARE @Total DECIMAL(10, 2);
 
    SELECT @Total = SUM(F.MontoTotal)
    FROM Facturacion F
    INNER JOIN Citas C ON F.CitaID = C.CitaID
    WHERE C.PacienteID = @PacienteID;
 
    -- Retorna 0.00 si el paciente no tiene facturas
    RETURN ISNULL(@Total, 0.00);
END;
GO
 

GO
CREATE VIEW vw_ReporteEjecutivoFacturacion
AS
SELECT
    M.Nombre AS [Nombre del Médico],
    M.Especialidad,
    P.Nombre AS [Nombre del Paciente],
    C.FechaCita AS [Fecha de la Cita],
    F.MontoTotal AS [Monto Cobrado],
    F.FechaFactura
FROM
    Facturacion F
INNER JOIN
    Citas C ON F.CitaID = C.CitaID
INNER JOIN
    Medicos M ON C.MedicoID = M.MedicoID
INNER JOIN
    Pacientes P ON C.PacienteID = P.PacienteID;
GO
 

GO

DECLARE @MontoMinimo DECIMAL(10, 2) = 150.00;
 

WITH TotalFacturadoPorMedico AS (
    SELECT
        M.Nombre AS NombreMedico,
        M.Especialidad,
        SUM(F.MontoTotal) AS IngresoTotal
    FROM
        Medicos M
    INNER JOIN
        Citas C ON M.MedicoID = C.MedicoID
    INNER JOIN
        Facturacion F ON C.CitaID = F.CitaID
    GROUP BY
        M.Nombre, M.Especialidad
)
SELECT
    NombreMedico,
    Especialidad,
    IngresoTotal
FROM
    TotalFacturadoPorMedico
WHERE
    IngresoTotal > @MontoMinimo
ORDER BY
    IngresoTotal DESC;
GO