-- =====================================================================
-- EXPERIMENT 7 : Functional Dependencies and Attribute Closure
-- Database     : MySQL 8.0+   (database: hospital_norm_db)
-- Relation     : HOSPITAL_BILLING (unnormalized)
-- Part (e) of the experiment asks for a Python closure function. Here the same
-- algorithm is implemented in SQL as a stored procedure, so the whole experiment
-- can be run and verified inside MySQL.
-- =====================================================================
CREATE DATABASE IF NOT EXISTS hospital_norm_db CHARACTER SET utf8mb4;
USE hospital_norm_db;
SET SQL_SAFE_UPDATES = 0;

-- ---------------------------------------------------------------------
-- The unnormalized relation + sample data
-- (medicine_codes / medicine_names / amounts are multivalued, comma-separated)
-- ---------------------------------------------------------------------
DROP TABLE IF EXISTS HOSPITAL_BILLING;
CREATE TABLE HOSPITAL_BILLING (
    patient_id             INT,
    patient_name           VARCHAR(60),
    patient_phone          CHAR(10),
    doctor_id              INT,
    doctor_name            VARCHAR(60),
    doctor_specialization  VARCHAR(60),
    dept_id                INT,
    dept_name              VARCHAR(60),
    appointment_date       DATE,
    medicine_codes         VARCHAR(60),
    medicine_names         VARCHAR(120),
    amounts                VARCHAR(60),
    bill_date              DATE,
    total_amount           DECIMAL(10,2),
    ward_no                INT,
    ward_type              VARCHAR(20),
    ward_charges           DECIMAL(10,2)
) ENGINE=InnoDB;

INSERT INTO HOSPITAL_BILLING VALUES
 (1,'Lakshmi Devi','9440011001',1,'Dr. Ravi Shankar','Cardiologist',1,'Cardiology','2026-01-10',
    'M01,M02','Aspirin,Atorvastatin','45.00,150.00','2026-01-12',3195.00,301,'Private',3000.00),
 (1,'Lakshmi Devi','9440011001',6,'Dr. Venu Gopal','General Physician',6,'General Medicine','2026-02-05',
    'M03','Metformin','80.00','2026-02-05',880.00,101,'General',800.00),
 (2,'Suresh Babu','9440011002',1,'Dr. Ravi Shankar','Cardiologist',1,'Cardiology','2026-01-20',
    'M01','Aspirin','45.00','2026-01-22',5045.00,201,'ICU',5000.00),
 (4,'Venkat Naidu','9440011004',3,'Dr. Anil Reddy','Orthopedic Surgeon',3,'Orthopedics','2026-02-15',
    'M04,M05,M06','Ibuprofen,Paracetamol,Omeprazole','60.00,30.00,55.00','2026-02-16',945.00,101,'General',800.00),
 (5,'Anitha Kumari','9440011005',4,'Dr. Sunita Rao','Pediatrician',4,'Pediatrics','2026-03-01',
    'M05,M07','Paracetamol,Cetirizine','30.00,25.00','2026-03-01',3055.00,301,'Private',3000.00),
 (4,'Venkat Naidu','9440011004',1,'Dr. Ravi Shankar','Cardiologist',1,'Cardiology','2026-03-10',
    'M01','Aspirin','45.00','2026-03-11',5045.00,201,'ICU',5000.00);

-- =====================================================================
-- (a) FUNCTIONAL DEPENDENCIES from the data semantics (16 FDs)
--   FD1  patient_id  -> patient_name
--   FD2  patient_id  -> patient_phone
--   FD3  doctor_id   -> doctor_name
--   FD4  doctor_id   -> doctor_specialization
--   FD5  doctor_id   -> dept_id              (a doctor belongs to one department)
--   FD6  dept_id     -> dept_name
--   FD7  ward_no     -> ward_type
--   FD8  ward_type   -> ward_charges
--   FD9  ward_no     -> ward_charges         (derivable: FD7 + FD8)
--   FD10 doctor_id   -> dept_name            (derivable: FD5 + FD6)
--   FD11 {patient_id, doctor_id, appointment_date} -> bill_date
--   FD12 {patient_id, doctor_id, appointment_date} -> total_amount
--   FD13 {patient_id, doctor_id, appointment_date} -> medicine_codes
--   FD14 {patient_id, doctor_id, appointment_date} -> medicine_names
--   FD15 {patient_id, doctor_id, appointment_date} -> amounts
--   FD16 {patient_id, doctor_id, appointment_date} -> ward_no
-- =====================================================================

-- Store the FDs in tables (one row per attribute of an LHS / RHS)
DROP TABLE IF EXISTS fd_lhs;
DROP TABLE IF EXISTS fd_rhs;
DROP TABLE IF EXISTS relation_attrs;
DROP TABLE IF EXISTS closure_work;

CREATE TABLE fd_lhs (fd_id INT NOT NULL, attr VARCHAR(40) NOT NULL, PRIMARY KEY (fd_id, attr));
CREATE TABLE fd_rhs (fd_id INT NOT NULL, attr VARCHAR(40) NOT NULL, PRIMARY KEY (fd_id, attr));
CREATE TABLE relation_attrs (attr VARCHAR(40) NOT NULL PRIMARY KEY);
CREATE TABLE closure_work   (attr VARCHAR(40) NOT NULL PRIMARY KEY);

INSERT INTO relation_attrs (attr) VALUES
 ('patient_id'),('patient_name'),('patient_phone'),('doctor_id'),('doctor_name'),
 ('doctor_specialization'),('dept_id'),('dept_name'),('appointment_date'),
 ('medicine_codes'),('medicine_names'),('amounts'),('bill_date'),('total_amount'),
 ('ward_no'),('ward_type'),('ward_charges');

INSERT INTO fd_lhs (fd_id, attr) VALUES
 (1,'patient_id'),(2,'patient_id'),
 (3,'doctor_id'),(4,'doctor_id'),(5,'doctor_id'),
 (6,'dept_id'),
 (7,'ward_no'),(8,'ward_type'),(9,'ward_no'),(10,'doctor_id'),
 (11,'patient_id'),(11,'doctor_id'),(11,'appointment_date'),
 (12,'patient_id'),(12,'doctor_id'),(12,'appointment_date'),
 (13,'patient_id'),(13,'doctor_id'),(13,'appointment_date'),
 (14,'patient_id'),(14,'doctor_id'),(14,'appointment_date'),
 (15,'patient_id'),(15,'doctor_id'),(15,'appointment_date'),
 (16,'patient_id'),(16,'doctor_id'),(16,'appointment_date');

INSERT INTO fd_rhs (fd_id, attr) VALUES
 (1,'patient_name'),(2,'patient_phone'),
 (3,'doctor_name'),(4,'doctor_specialization'),(5,'dept_id'),
 (6,'dept_name'),(7,'ward_type'),(8,'ward_charges'),(9,'ward_charges'),(10,'dept_name'),
 (11,'bill_date'),(12,'total_amount'),(13,'medicine_codes'),(14,'medicine_names'),
 (15,'amounts'),(16,'ward_no');

-- ---------------------------------------------------------------------
-- Check each FD against the sample data. violations = 0  =>  FD holds in the data.
-- (A data check can only DISAGREE with an FD, it can never prove one; the FD
--  comes from the meaning of the data.)
-- ---------------------------------------------------------------------
SELECT 'FD1  patient_id -> patient_name' AS fd, COUNT(*) AS violations FROM
  (SELECT patient_id FROM HOSPITAL_BILLING GROUP BY patient_id HAVING COUNT(DISTINCT patient_name) > 1) x
UNION ALL SELECT 'FD2  patient_id -> patient_phone', COUNT(*) FROM
  (SELECT patient_id FROM HOSPITAL_BILLING GROUP BY patient_id HAVING COUNT(DISTINCT patient_phone) > 1) x
UNION ALL SELECT 'FD3  doctor_id -> doctor_name', COUNT(*) FROM
  (SELECT doctor_id FROM HOSPITAL_BILLING GROUP BY doctor_id HAVING COUNT(DISTINCT doctor_name) > 1) x
UNION ALL SELECT 'FD4  doctor_id -> doctor_specialization', COUNT(*) FROM
  (SELECT doctor_id FROM HOSPITAL_BILLING GROUP BY doctor_id HAVING COUNT(DISTINCT doctor_specialization) > 1) x
UNION ALL SELECT 'FD5  doctor_id -> dept_id', COUNT(*) FROM
  (SELECT doctor_id FROM HOSPITAL_BILLING GROUP BY doctor_id HAVING COUNT(DISTINCT dept_id) > 1) x
UNION ALL SELECT 'FD6  dept_id -> dept_name', COUNT(*) FROM
  (SELECT dept_id FROM HOSPITAL_BILLING GROUP BY dept_id HAVING COUNT(DISTINCT dept_name) > 1) x
UNION ALL SELECT 'FD7  ward_no -> ward_type', COUNT(*) FROM
  (SELECT ward_no FROM HOSPITAL_BILLING GROUP BY ward_no HAVING COUNT(DISTINCT ward_type) > 1) x
UNION ALL SELECT 'FD8  ward_type -> ward_charges', COUNT(*) FROM
  (SELECT ward_type FROM HOSPITAL_BILLING GROUP BY ward_type HAVING COUNT(DISTINCT ward_charges) > 1) x
UNION ALL SELECT 'FD9  ward_no -> ward_charges', COUNT(*) FROM
  (SELECT ward_no FROM HOSPITAL_BILLING GROUP BY ward_no HAVING COUNT(DISTINCT ward_charges) > 1) x
UNION ALL SELECT 'FD10 doctor_id -> dept_name', COUNT(*) FROM
  (SELECT doctor_id FROM HOSPITAL_BILLING GROUP BY doctor_id HAVING COUNT(DISTINCT dept_name) > 1) x
UNION ALL SELECT 'FD11-16 {patient_id,doctor_id,appointment_date} -> all billing attributes', COUNT(*) FROM
  (SELECT patient_id, doctor_id, appointment_date
   FROM   HOSPITAL_BILLING
   GROUP BY patient_id, doctor_id, appointment_date
   HAVING COUNT(DISTINCT CONCAT_WS('|', bill_date, total_amount, medicine_codes,
                                    medicine_names, amounts, ward_no)) > 1) x
-- negative control: this is NOT a functional dependency (patient 1 saw two doctors)
UNION ALL SELECT 'NOT an FD: patient_id -> doctor_id (expect > 0)', COUNT(*) FROM
  (SELECT patient_id FROM HOSPITAL_BILLING GROUP BY patient_id HAVING COUNT(DISTINCT doctor_id) > 1) x;

-- =====================================================================
-- (b), (e) ATTRIBUTE CLOSURE  -  stored procedure
-- Algorithm :  result = X ;  repeat { for every FD  L -> R  with L subset of result,
--              add R to result } until nothing new is added.
--   p_attrs    comma separated attribute set X
--   p_exclude  comma separated FD ids to IGNORE ('' = use all FDs)
-- =====================================================================
DROP PROCEDURE IF EXISTS attribute_closure;
DELIMITER $$
CREATE PROCEDURE attribute_closure(IN p_attrs VARCHAR(500), IN p_exclude VARCHAR(100))
BEGIN
    DECLARE v_new   INT DEFAULT 1;
    DECLARE v_total INT DEFAULT 0;

    DELETE FROM closure_work;

    -- start with X itself  (reflexivity)
    INSERT IGNORE INTO closure_work (attr)
    SELECT TRIM(jt.a)
    FROM   JSON_TABLE(CONCAT('["', REPLACE(REPLACE(p_attrs, ' ', ''), ',', '","'), '"]'),
                      '$[*]' COLUMNS (a VARCHAR(40) PATH '$')) AS jt;

    -- apply Armstrong's axioms (augmentation + transitivity) until a fixed point
    WHILE v_new > 0 DO
        INSERT IGNORE INTO closure_work (attr)
        SELECT r.attr
        FROM   fd_rhs r
        JOIN  (SELECT l.fd_id
               FROM   fd_lhs l
               LEFT JOIN closure_work c ON c.attr = l.attr
               GROUP BY l.fd_id
               HAVING COUNT(c.attr) = COUNT(*)) f ON f.fd_id = r.fd_id
        WHERE  FIND_IN_SET(r.fd_id, p_exclude) = 0;
        SET v_new = ROW_COUNT();
    END WHILE;

    SELECT COUNT(*) INTO v_total FROM relation_attrs;

    SELECT p_attrs                                   AS attribute_set,
           GROUP_CONCAT(attr ORDER BY attr)          AS closure,
           COUNT(*)                                  AS closure_size,
           IF(COUNT(*) = v_total, 'SUPERKEY', 'not a superkey') AS verdict
    FROM   closure_work;
END$$
DELIMITER ;

-- ---- (b) closure of 5 attribute sets ------------------------------------
-- 1. {patient_id}+  = patient_id, patient_name, patient_phone
CALL attribute_closure('patient_id', '');
-- 2. {doctor_id}+   = doctor_id, doctor_name, doctor_specialization, dept_id, dept_name
CALL attribute_closure('doctor_id', '');
-- 3. {ward_no}+     = ward_no, ward_type, ward_charges
CALL attribute_closure('ward_no', '');
-- 4. {patient_id, doctor_id, appointment_date}+  = ALL 17 attributes
CALL attribute_closure('patient_id,doctor_id,appointment_date', '');
-- 5. {dept_id, ward_type}+ = dept_id, dept_name, ward_type, ward_charges
CALL attribute_closure('dept_id,ward_type', '');

-- Hand derivation for set 4 (Armstrong's axioms), to be written step by step:
--   1) X = {patient_id, doctor_id, appointment_date}            (reflexivity)
--   2) patient_id -> patient_name, patient_phone                (FD1,FD2; patient_id in X)
--   3) doctor_id  -> doctor_name, doctor_specialization, dept_id (FD3,FD4,FD5)
--   4) dept_id    -> dept_name                                  (FD6, transitivity from 3)
--   5) X -> bill_date,total_amount,medicine_codes,medicine_names,amounts,ward_no
--                                                                (FD11-FD16)
--   6) ward_no -> ward_type (FD7);  ward_type -> ward_charges (FD8)   (transitivity)
--   => X+ contains all 17 attributes.

-- =====================================================================
-- (c) CANDIDATE KEYS
-- No attribute appears on the RHS of an FD unless it is a non-key attribute, and
-- patient_id, doctor_id, appointment_date never appear on any RHS, so every key MUST
-- contain all three. Test X and each proper subset:
-- =====================================================================
CALL attribute_closure('patient_id,doctor_id,appointment_date', '');   
CALL attribute_closure('patient_id,doctor_id', '');                    
CALL attribute_closure('patient_id,appointment_date', '');             
CALL attribute_closure('doctor_id,appointment_date', '');              
-- => the ONLY candidate key is {patient_id, doctor_id, appointment_date}.

-- =====================================================================
-- (d) CANONICAL (MINIMAL) COVER  - steps
-- Step 1  Single attribute on every RHS : already true for FD1..FD16.
-- Step 2  Remove extraneous LHS attributes (only FD11-FD16 have composite LHS):
--         test whether  patient_id  /  doctor_id  /  appointment_date  can be dropped.
--         Closure of the REDUCED LHS under the full F must still contain the RHS:
-- =====================================================================
CALL attribute_closure('doctor_id,appointment_date', '');   
CALL attribute_closure('patient_id,appointment_date', '');   
CALL attribute_closure('patient_id,doctor_id', '');          
--         => no extraneous attribute in FD11-FD16.
-- Step 3  Remove redundant FDs: FD is redundant if its RHS is in the closure of its LHS
--         computed WITHOUT that FD  (p_exclude = id of the FD under test).
CALL attribute_closure('ward_no', '9');     
CALL attribute_closure('doctor_id', '10');   
CALL attribute_closure('ward_no', '7');      
CALL attribute_closure('ward_type', '8');    
CALL attribute_closure('doctor_id', '5');    
CALL attribute_closure('dept_id', '6');      
-- Step 4  Merge FDs with the same LHS  => CANONICAL COVER:
--   patient_id  -> patient_name, patient_phone
--   doctor_id   -> doctor_name, doctor_specialization, dept_id
--   dept_id     -> dept_name
--   ward_no     -> ward_type
--   ward_type   -> ward_charges
--   {patient_id, doctor_id, appointment_date} -> bill_date, total_amount,
--                 medicine_codes, medicine_names, amounts, ward_no

SET SQL_SAFE_UPDATES = 1;
