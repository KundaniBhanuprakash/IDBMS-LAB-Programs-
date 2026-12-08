-- =====================================================================
-- EXPERIMENT 8 : Normalization - 1NF to BCNF
-- Database     : MySQL 8.0+   (database: hospital_norm_db)
-- Relation     : HOSPITAL_BILLING and the FDs of Experiment 7
--   Candidate key of the unnormalized relation :
--        {patient_id, doctor_id, appointment_date}
-- This script is self-contained (it does not need Exp 7 to have been run).
-- =====================================================================
CREATE DATABASE IF NOT EXISTS hospital_norm_db CHARACTER SET utf8mb4;
USE hospital_norm_db;

-- clean up previous runs (children first)
SET FOREIGN_KEY_CHECKS = 0;
DROP TABLE IF EXISTS bill_medicine, appt_bill, ward, ward_type, doctor, department, medicine, patient;
DROP TABLE IF EXISTS n2_bill_medicine, n2_appt_bill, n2_medicine, n2_doctor, n2_patient;
DROP TABLE IF EXISTS HB_1NF, fd_preservation;
SET FOREIGN_KEY_CHECKS = 1;

-- =====================================================================
-- (a) 1NF
-- Problem   : medicine_codes, medicine_names, amounts hold several values in one
--             cell (repeating group), e.g. 'M01,M02' / 'Aspirin,Atorvastatin'.
-- Solution  : one row per medicine; every cell is atomic.
-- New key   : {patient_id, doctor_id, appointment_date, medicine_code}
-- =====================================================================
CREATE TABLE HB_1NF (
    patient_id             INT           NOT NULL,
    patient_name           VARCHAR(60)   NOT NULL,
    patient_phone          CHAR(10)      NOT NULL,
    doctor_id              INT           NOT NULL,
    doctor_name            VARCHAR(60)   NOT NULL,
    doctor_specialization  VARCHAR(60)   NOT NULL,
    dept_id                INT           NOT NULL,
    dept_name              VARCHAR(60)   NOT NULL,
    appointment_date       DATE          NOT NULL,
    medicine_code          VARCHAR(10)   NOT NULL,
    medicine_name          VARCHAR(60)   NOT NULL,
    amount                 DECIMAL(10,2) NOT NULL,     
    bill_date              DATE          NOT NULL,
    total_amount           DECIMAL(10,2) NOT NULL,
    ward_no                INT           NOT NULL,
    ward_type              VARCHAR(20)   NOT NULL,
    ward_charges           DECIMAL(10,2) NOT NULL,
    PRIMARY KEY (patient_id, doctor_id, appointment_date, medicine_code)
) ENGINE=InnoDB;

INSERT INTO HB_1NF VALUES
 (1,'Lakshmi Devi','9440011001',1,'Dr. Ravi Shankar','Cardiologist',1,'Cardiology','2026-01-10',
    'M01','Aspirin',45.00,'2026-01-12',3195.00,301,'Private',3000.00),
 (1,'Lakshmi Devi','9440011001',1,'Dr. Ravi Shankar','Cardiologist',1,'Cardiology','2026-01-10',
    'M02','Atorvastatin',150.00,'2026-01-12',3195.00,301,'Private',3000.00),
 (1,'Lakshmi Devi','9440011001',6,'Dr. Venu Gopal','General Physician',6,'General Medicine','2026-02-05',
    'M03','Metformin',80.00,'2026-02-05',880.00,101,'General',800.00),
 (2,'Suresh Babu','9440011002',1,'Dr. Ravi Shankar','Cardiologist',1,'Cardiology','2026-01-20',
    'M01','Aspirin',45.00,'2026-01-22',5045.00,201,'ICU',5000.00),
 (4,'Venkat Naidu','9440011004',1,'Dr. Ravi Shankar','Cardiologist',1,'Cardiology','2026-03-10',
    'M01','Aspirin',45.00,'2026-03-11',5045.00,201,'ICU',5000.00);

SELECT * FROM HB_1NF;

-- Anomalies visible in 1NF: patient/doctor/department/ward data is repeated in every
-- medicine row (update, insertion and deletion anomalies) -> go to 2NF.

-- =====================================================================
-- (b) 2NF  - remove PARTIAL dependencies on the composite key
--     K = {patient_id, doctor_id, appointment_date, medicine_code}
--     patient_id                         -> patient_name, patient_phone        (part of K)
--     doctor_id                          -> doctor_name, doctor_specialization,
--                                           dept_id, dept_name                 (part of K)
--     medicine_code                      -> medicine_name                      (part of K)
--     {patient_id,doctor_id,appt_date}   -> bill_date, total_amount, ward_no,
--                                           ward_type, ward_charges            (part of K)
--     K                                  -> amount                             (full)
-- =====================================================================
CREATE TABLE n2_patient (
    patient_id     INT         NOT NULL PRIMARY KEY,
    patient_name   VARCHAR(60) NOT NULL,
    patient_phone  CHAR(10)    NOT NULL
) ENGINE=InnoDB;

CREATE TABLE n2_doctor (
    doctor_id              INT         NOT NULL PRIMARY KEY,
    doctor_name            VARCHAR(60) NOT NULL,
    doctor_specialization  VARCHAR(60) NOT NULL,
    dept_id                INT         NOT NULL,
    dept_name              VARCHAR(60) NOT NULL          
) ENGINE=InnoDB;

CREATE TABLE n2_medicine (
    medicine_code  VARCHAR(10) NOT NULL PRIMARY KEY,
    medicine_name  VARCHAR(60) NOT NULL
) ENGINE=InnoDB;

CREATE TABLE n2_appt_bill (
    patient_id        INT           NOT NULL,
    doctor_id         INT           NOT NULL,
    appointment_date  DATE          NOT NULL,
    bill_date         DATE          NOT NULL,
    total_amount      DECIMAL(10,2) NOT NULL,
    ward_no           INT           NOT NULL,
    ward_type         VARCHAR(20)   NOT NULL,            
    ward_charges      DECIMAL(10,2) NOT NULL,            
    PRIMARY KEY (patient_id, doctor_id, appointment_date)
) ENGINE=InnoDB;

CREATE TABLE n2_bill_medicine (
    patient_id        INT           NOT NULL,
    doctor_id         INT           NOT NULL,
    appointment_date  DATE          NOT NULL,
    medicine_code     VARCHAR(10)   NOT NULL,
    amount            DECIMAL(10,2) NOT NULL,
    PRIMARY KEY (patient_id, doctor_id, appointment_date, medicine_code)
) ENGINE=InnoDB;

INSERT INTO n2_patient
SELECT DISTINCT patient_id, patient_name, patient_phone FROM HB_1NF;

INSERT INTO n2_doctor
SELECT DISTINCT doctor_id, doctor_name, doctor_specialization, dept_id, dept_name FROM HB_1NF;

INSERT INTO n2_medicine
SELECT DISTINCT medicine_code, medicine_name FROM HB_1NF;

INSERT INTO n2_appt_bill
SELECT DISTINCT patient_id, doctor_id, appointment_date, bill_date, total_amount,
                ward_no, ward_type, ward_charges
FROM HB_1NF;

INSERT INTO n2_bill_medicine
SELECT patient_id, doctor_id, appointment_date, medicine_code, amount FROM HB_1NF;

-- =====================================================================
-- (c) 3NF  - remove TRANSITIVE dependencies
--     doctor_id -> dept_id -> dept_name                  (n2_doctor)
--     ward_no   -> ward_type -> ward_charges             (n2_appt_bill)
--   Decompose:  doctor(doctor_id, name, specialization, dept_id)  + department(dept_id, dept_name)
--               appt_bill(..., ward_no) + ward(ward_no, ward_type) + ward_type(ward_type, ward_charges)
-- =====================================================================
CREATE TABLE patient (
    patient_id     INT         NOT NULL PRIMARY KEY,
    patient_name   VARCHAR(60) NOT NULL,
    patient_phone  CHAR(10)    NOT NULL
) ENGINE=InnoDB;

CREATE TABLE department (
    dept_id    INT         NOT NULL PRIMARY KEY,
    dept_name  VARCHAR(60) NOT NULL UNIQUE
) ENGINE=InnoDB;

CREATE TABLE doctor (
    doctor_id              INT         NOT NULL PRIMARY KEY,
    doctor_name            VARCHAR(60) NOT NULL,
    doctor_specialization  VARCHAR(60) NOT NULL,
    dept_id                INT         NOT NULL,
    FOREIGN KEY (dept_id) REFERENCES department (dept_id)
) ENGINE=InnoDB;

CREATE TABLE medicine (
    medicine_code  VARCHAR(10) NOT NULL PRIMARY KEY,
    medicine_name  VARCHAR(60) NOT NULL
) ENGINE=InnoDB;

CREATE TABLE ward_type (
    ward_type     VARCHAR(20)   NOT NULL PRIMARY KEY,
    ward_charges  DECIMAL(10,2) NOT NULL
) ENGINE=InnoDB;

CREATE TABLE ward (
    ward_no    INT         NOT NULL PRIMARY KEY,
    ward_type  VARCHAR(20) NOT NULL,
    FOREIGN KEY (ward_type) REFERENCES ward_type (ward_type)
) ENGINE=InnoDB;

CREATE TABLE appt_bill (
    patient_id        INT           NOT NULL,
    doctor_id         INT           NOT NULL,
    appointment_date  DATE          NOT NULL,
    bill_date         DATE          NOT NULL,
    total_amount      DECIMAL(10,2) NOT NULL,
    ward_no           INT           NOT NULL,
    PRIMARY KEY (patient_id, doctor_id, appointment_date),
    FOREIGN KEY (patient_id) REFERENCES patient (patient_id),
    FOREIGN KEY (doctor_id)  REFERENCES doctor  (doctor_id),
    FOREIGN KEY (ward_no)    REFERENCES ward    (ward_no)
) ENGINE=InnoDB;

CREATE TABLE bill_medicine (
    patient_id        INT           NOT NULL,
    doctor_id         INT           NOT NULL,
    appointment_date  DATE          NOT NULL,
    medicine_code     VARCHAR(10)   NOT NULL,
    amount            DECIMAL(10,2) NOT NULL,
    PRIMARY KEY (patient_id, doctor_id, appointment_date, medicine_code),
    FOREIGN KEY (patient_id, doctor_id, appointment_date)
        REFERENCES appt_bill (patient_id, doctor_id, appointment_date),
    FOREIGN KEY (medicine_code) REFERENCES medicine (medicine_code)
) ENGINE=InnoDB;

-- load the 3NF tables from the 2NF tables
INSERT INTO patient    SELECT * FROM n2_patient;
INSERT INTO department SELECT DISTINCT dept_id, dept_name FROM n2_doctor;
INSERT INTO doctor     SELECT doctor_id, doctor_name, doctor_specialization, dept_id FROM n2_doctor;
INSERT INTO medicine   SELECT * FROM n2_medicine;
INSERT INTO ward_type  SELECT DISTINCT ward_type, ward_charges FROM n2_appt_bill;
INSERT INTO ward       SELECT DISTINCT ward_no, ward_type FROM n2_appt_bill;
INSERT INTO appt_bill  SELECT patient_id, doctor_id, appointment_date, bill_date, total_amount, ward_no
                       FROM n2_appt_bill;
INSERT INTO bill_medicine SELECT * FROM n2_bill_medicine;

-- =====================================================================
-- (d) BCNF CHECK : for every non-trivial FD X -> Y, X must be a superkey
--   patient        patient_id -> patient_name, patient_phone         X = key       OK
--   department     dept_id -> dept_name   (dept_name -> dept_id too)  both are keys OK
--   doctor         doctor_id -> name, specialization, dept_id        X = key       OK
--   medicine       medicine_code -> medicine_name                    X = key       OK
--   ward_type      ward_type -> ward_charges                         X = key       OK
--   ward           ward_no -> ward_type                              X = key       OK
--   appt_bill      {patient_id,doctor_id,appointment_date} -> bill_date,
--                  total_amount, ward_no                             X = key       OK
--   bill_medicine  {patient_id,doctor_id,appointment_date,medicine_code} -> amount
--                                                                    X = key       OK
-- No relation violates BCNF, so no further decomposition is needed.
-- FINAL BCNF SCHEMA = the 8 tables above:
--   patient, department, doctor, medicine, ward_type, ward, appt_bill, bill_medicine
-- =====================================================================

-- Data check of the BCNF determinants: every query must return 0 rows
SELECT 'department.dept_name is not unique per dept_id' AS problem
FROM   department GROUP BY dept_id HAVING COUNT(DISTINCT dept_name) > 1
UNION ALL
SELECT 'ward has two types for one ward_no'
FROM   ward GROUP BY ward_no HAVING COUNT(DISTINCT ward_type) > 1
UNION ALL
SELECT 'ward_type has two charges'
FROM   ward_type GROUP BY ward_type HAVING COUNT(DISTINCT ward_charges) > 1;

-- =====================================================================
-- (e) LOSSLESS JOIN : natural join of all BCNF relations must give back exactly the
--     tuples of HB_1NF (same count, same set)
-- =====================================================================
SELECT COUNT(*) AS original_tuples FROM HB_1NF;

SELECT COUNT(*) AS tuples_after_natural_join
FROM   patient
NATURAL JOIN appt_bill
NATURAL JOIN doctor
NATURAL JOIN department
NATURAL JOIN ward
NATURAL JOIN ward_type
NATURAL JOIN bill_medicine
NATURAL JOIN medicine;

-- Set comparison: rows_union = rows_original = rows_joined  => identical sets, no spurious tuples
WITH orig AS (
    SELECT patient_id, patient_name, patient_phone, doctor_id, doctor_name, doctor_specialization,
           dept_id, dept_name, appointment_date, medicine_code, medicine_name, amount,
           bill_date, total_amount, ward_no, ward_type, ward_charges
    FROM   HB_1NF
),
joined AS (
    SELECT patient_id, patient_name, patient_phone, doctor_id, doctor_name, doctor_specialization,
           dept_id, dept_name, appointment_date, medicine_code, medicine_name, amount,
           bill_date, total_amount, ward_no, ward_type, ward_charges
    FROM   patient
    NATURAL JOIN appt_bill
    NATURAL JOIN doctor
    NATURAL JOIN department
    NATURAL JOIN ward
    NATURAL JOIN ward_type
    NATURAL JOIN bill_medicine
    NATURAL JOIN medicine
)
SELECT (SELECT COUNT(*) FROM orig)   AS rows_original,
       (SELECT COUNT(*) FROM joined) AS rows_joined,
       (SELECT COUNT(*) FROM (SELECT * FROM orig UNION SELECT * FROM joined) u) AS rows_union,
       IF((SELECT COUNT(*) FROM orig) = (SELECT COUNT(*) FROM joined)
          AND (SELECT COUNT(*) FROM orig) = (SELECT COUNT(*) FROM (SELECT * FROM orig UNION SELECT * FROM joined) u),
          'LOSSLESS', 'LOSSY') AS verdict;

-- =====================================================================
-- (e) DEPENDENCY PRESERVATION : every original FD must be enforced inside one
--     relation, or be derivable from the FDs of the decomposed relations.
-- =====================================================================
CREATE TABLE fd_preservation (
    fd_no        INT          NOT NULL PRIMARY KEY,
    original_fd  VARCHAR(120) NOT NULL,
    how_preserved VARCHAR(160) NOT NULL
);

INSERT INTO fd_preservation VALUES
 (1 ,'patient_id -> patient_name',                  'Directly: PRIMARY KEY of patient'),
 (2 ,'patient_id -> patient_phone',                 'Directly: PRIMARY KEY of patient'),
 (3 ,'doctor_id -> doctor_name',                    'Directly: PRIMARY KEY of doctor'),
 (4 ,'doctor_id -> doctor_specialization',          'Directly: PRIMARY KEY of doctor'),
 (5 ,'doctor_id -> dept_id',                        'Directly: PRIMARY KEY of doctor'),
 (6 ,'dept_id -> dept_name',                        'Directly: PRIMARY KEY of department'),
 (7 ,'ward_no -> ward_type',                        'Directly: PRIMARY KEY of ward'),
 (8 ,'ward_type -> ward_charges',                   'Directly: PRIMARY KEY of ward_type'),
 (9 ,'ward_no -> ward_charges',                     'Derived: ward_no -> ward_type (ward), ward_type -> ward_charges (ward_type)'),
 (10,'doctor_id -> dept_name',                      'Derived: doctor_id -> dept_id (doctor), dept_id -> dept_name (department)'),
 (11,'{patient_id,doctor_id,appointment_date} -> bill_date, total_amount, ward_no',
                                                    'Directly: PRIMARY KEY of appt_bill'),
 (12,'{patient_id,doctor_id,appointment_date,medicine_code} -> amount',
                                                    'Directly: PRIMARY KEY of bill_medicine'),
 (13,'medicine_code -> medicine_name',              'Directly: PRIMARY KEY of medicine');

SELECT * FROM fd_preservation;
-- All FDs are preserved: 11 enforced directly by a PRIMARY KEY, 2 (FD9, FD10)
-- derivable by transitivity => the decomposition is dependency preserving.

-- Redundancy gone: change a ward charge in ONE place only
UPDATE ward_type SET ward_charges = 3200.00 WHERE ward_type = 'Private';
SELECT ward_no, ward_type, ward_charges FROM ward NATURAL JOIN ward_type;
