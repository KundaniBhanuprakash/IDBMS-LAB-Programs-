-- =====================================================================
-- EXPERIMENT 2 : ER-to-Relational Mapping and Schema Creation
-- Course       : Intelligent Database Management Systems Lab
-- Database     : MySQL 8.0.16+  (CHECK constraints are enforced from 8.0.16)
-- Schema       : Hospital Management System  (database: hospital_db)
-- =====================================================================
-- RUN ORDER FOR THE HOSPITAL EXPERIMENTS:  Exp02 -> Exp04 -> Exp05 -> Exp06
-- =====================================================================
-- (a) ER-TO-RELATIONAL MAPPING RULES APPLIED
--  Rule 1  Strong entity           -> Department, Doctor, Patient, Ward
--                                     (simple attributes become columns;
--                                      composite 'address' is flattened to
--                                      street/city/state)
--  Rule 2  Weak entity             -> Prescription (owner = Appointment).
--                                     PK = owner PK + partial key
--                                     (appointment_id, prescription_no)
--  Rule 3  Binary 1:1              -> Department HEADED_BY Doctor :
--                                     FK head_doctor_id (UNIQUE) in Department
--  Rule 4  Binary 1:N              -> Department EMPLOYS Doctor :
--                                     FK dept_id on the N-side (Doctor)
--  Rule 5  Binary M:N              -> Patient-Doctor  => Appointment (relation)
--                                     Patient-Ward    => Admission   (relation)
--  Rule 6  Multivalued attribute   -> Patient.allergy => Patient_Allergy table
--  Rule 7  N-ary (ternary)         -> Patient-Doctor-Ward SURGERY => Surgery table
--  Derived attribute 'age' is NOT stored (compute from dob when required).
-- =====================================================================

DROP DATABASE IF EXISTS hospital_db;
CREATE DATABASE hospital_db CHARACTER SET utf8mb4;
USE hospital_db;

-- ---------------------------------------------------------------------
-- (b) CREATE TABLE statements with constraints
-- ---------------------------------------------------------------------

-- Rule 1 : strong entity
CREATE TABLE Department (
    dept_id   INT          NOT NULL AUTO_INCREMENT,
    name      VARCHAR(60)  NOT NULL,
    location  VARCHAR(60)  NOT NULL DEFAULT 'Main Block',
    CONSTRAINT pk_department      PRIMARY KEY (dept_id),
    CONSTRAINT uq_department_name UNIQUE (name)
) ENGINE=InnoDB;

-- Rule 1 + Rule 4 (1:N Department -> Doctor)
CREATE TABLE Doctor (
    doctor_id       INT          NOT NULL AUTO_INCREMENT,
    name            VARCHAR(60)  NOT NULL,
    specialization  VARCHAR(60)  NOT NULL,
    phone           CHAR(10)     NOT NULL,
    dept_id         INT          NOT NULL,
    CONSTRAINT pk_doctor       PRIMARY KEY (doctor_id),
    CONSTRAINT uq_doctor_phone UNIQUE (phone),
    CONSTRAINT chk_doctor_phone CHECK (phone REGEXP '^[0-9]{10}$'),
    CONSTRAINT fk_doctor_dept  FOREIGN KEY (dept_id) REFERENCES Department(dept_id)
        ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB;

-- Rule 3 : 1:1 (Department HEADED_BY Doctor) - FK + UNIQUE on Department
ALTER TABLE Department
    ADD COLUMN head_doctor_id INT NULL,
    ADD CONSTRAINT uq_department_head UNIQUE (head_doctor_id),
    ADD CONSTRAINT fk_department_head FOREIGN KEY (head_doctor_id)
        REFERENCES Doctor(doctor_id) ON DELETE SET NULL ON UPDATE CASCADE;

-- Rule 1 : strong entity (composite attribute 'address' flattened)
CREATE TABLE Patient (
    patient_id   INT          NOT NULL AUTO_INCREMENT,
    name         VARCHAR(60)  NOT NULL,
    dob          DATE         NOT NULL,
    blood_group  VARCHAR(3)   NOT NULL,
    phone        CHAR(10)     NOT NULL,   -- not UNIQUE: family members may share a number
    street       VARCHAR(80)  NULL,
    city         VARCHAR(40)  NOT NULL DEFAULT 'Anantapur',
    state        VARCHAR(40)  NOT NULL DEFAULT 'Andhra Pradesh',
    registered_on DATE        NOT NULL DEFAULT (CURRENT_DATE),
    CONSTRAINT pk_patient PRIMARY KEY (patient_id),
    CONSTRAINT chk_patient_blood CHECK
        (blood_group IN ('A+','A-','B+','B-','O+','O-','AB+','AB-')),
    CONSTRAINT chk_patient_phone CHECK (phone REGEXP '^[0-9]{10}$')
) ENGINE=InnoDB;

-- Rule 6 : multivalued attribute
CREATE TABLE Patient_Allergy (
    patient_id  INT         NOT NULL,
    allergy     VARCHAR(50) NOT NULL,
    CONSTRAINT pk_patient_allergy PRIMARY KEY (patient_id, allergy),
    CONSTRAINT fk_allergy_patient FOREIGN KEY (patient_id) REFERENCES Patient(patient_id)
        ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB;

-- Rule 1 : strong entity
CREATE TABLE Ward (
    ward_no   INT         NOT NULL,
    type      VARCHAR(15) NOT NULL DEFAULT 'General',
    capacity  INT         NOT NULL,
    CONSTRAINT pk_ward PRIMARY KEY (ward_no),
    CONSTRAINT chk_ward_type CHECK (type IN ('General','ICU','Private','Maternity','Pediatric')),
    CONSTRAINT chk_ward_capacity CHECK (capacity > 0)
) ENGINE=InnoDB;

-- Rule 5 : M:N  Patient - Doctor  => Appointment
CREATE TABLE Appointment (
    appointment_id  INT         NOT NULL AUTO_INCREMENT,
    patient_id      INT         NOT NULL,
    doctor_id       INT         NOT NULL,
    appt_date       DATE        NOT NULL,
    appt_time       TIME        NOT NULL,
    status          VARCHAR(10) NOT NULL DEFAULT 'pending',
    duration_min    INT         NOT NULL DEFAULT 30,
    CONSTRAINT pk_appointment PRIMARY KEY (appointment_id),
    CONSTRAINT uq_doctor_slot UNIQUE (doctor_id, appt_date, appt_time),
    CONSTRAINT chk_appt_status CHECK (status IN ('pending','confirmed','completed','cancelled')),
    CONSTRAINT chk_appt_duration CHECK (duration_min BETWEEN 5 AND 180),
    CONSTRAINT fk_appt_patient FOREIGN KEY (patient_id) REFERENCES Patient(patient_id)
        ON DELETE CASCADE ON UPDATE CASCADE,
    CONSTRAINT fk_appt_doctor  FOREIGN KEY (doctor_id)  REFERENCES Doctor(doctor_id)
        ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB;

-- Rule 2 : WEAK entity Prescription (identified by Appointment)
CREATE TABLE Prescription (
    appointment_id   INT          NOT NULL,
    prescription_no  INT          NOT NULL,     -- partial key
    medicines        VARCHAR(80)  NOT NULL,
    dosage           VARCHAR(60)  NOT NULL DEFAULT 'As directed',
    CONSTRAINT pk_prescription PRIMARY KEY (appointment_id, prescription_no),
    CONSTRAINT fk_presc_appt FOREIGN KEY (appointment_id) REFERENCES Appointment(appointment_id)
        ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB;

-- Rule 5 : M:N  Patient - Ward  => Admission
CREATE TABLE Admission (
    admission_id    INT  NOT NULL AUTO_INCREMENT,
    patient_id      INT  NOT NULL,
    ward_no         INT  NOT NULL,
    admit_date      DATE NOT NULL,
    discharge_date  DATE NULL,                   -- NULL = currently admitted
    CONSTRAINT pk_admission PRIMARY KEY (admission_id),
    CONSTRAINT chk_discharge CHECK (discharge_date IS NULL OR discharge_date >= admit_date),
    CONSTRAINT fk_adm_patient FOREIGN KEY (patient_id) REFERENCES Patient(patient_id)
        ON DELETE CASCADE ON UPDATE CASCADE,
    CONSTRAINT fk_adm_ward FOREIGN KEY (ward_no) REFERENCES Ward(ward_no)
        ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB;

-- Rule 7 : N-ary (ternary) relationship  Patient - Doctor - Ward
CREATE TABLE Surgery (
    surgery_id      INT          NOT NULL AUTO_INCREMENT,
    patient_id      INT          NOT NULL,
    doctor_id       INT          NOT NULL,
    ward_no         INT          NOT NULL,
    surgery_date    DATE         NOT NULL,
    procedure_name  VARCHAR(80)  NOT NULL,
    CONSTRAINT pk_surgery PRIMARY KEY (surgery_id),
    CONSTRAINT fk_surg_patient FOREIGN KEY (patient_id) REFERENCES Patient(patient_id)
        ON DELETE CASCADE ON UPDATE CASCADE,
    CONSTRAINT fk_surg_doctor  FOREIGN KEY (doctor_id)  REFERENCES Doctor(doctor_id)
        ON DELETE CASCADE ON UPDATE CASCADE,
    CONSTRAINT fk_surg_ward    FOREIGN KEY (ward_no)    REFERENCES Ward(ward_no)
        ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- (c) INSERT sample data  (15+ rows in each major table)
-- ---------------------------------------------------------------------

INSERT INTO Department (dept_id, name, location) VALUES
 (1,'Cardiology','Block A'),
 (2,'Neurology','Block A'),
 (3,'Orthopedics','Block B'),
 (4,'Pediatrics','Block C'),
 (5,'Dermatology','Block B'),
 (6,'General Medicine','Main Block'),
 (7,'ENT','Block C'),
 (8,'Gynecology','Block D');

INSERT INTO Doctor (doctor_id, name, specialization, phone, dept_id) VALUES
 (1,'Dr. Ravi Shankar','Cardiologist','9885000001',1),
 (2,'Dr. Meera Iyer','Neurologist','9885000002',2),
 (3,'Dr. Anil Reddy','Orthopedic Surgeon','9885000003',3),
 (4,'Dr. Sunita Rao','Pediatrician','9885000004',4),
 (5,'Dr. Pooja Sharma','Dermatologist','9885000005',5),
 (6,'Dr. Venu Gopal','General Physician','9885000006',6),
 (7,'Dr. Farhan Ali','ENT Specialist','9885000007',7),
 (8,'Dr. Kavitha Nair','Gynecologist','9885000008',8),
 (9,'Dr. Prakash Rao','Cardiologist','9885000009',1),
 (10,'Dr. Neha Gupta','Neurologist','9885000010',2),
 (11,'Dr. Sridhar Babu','Orthopedic Surgeon','9885000011',3),
 (12,'Dr. Latha Kumari','Pediatrician','9885000012',4),
 (13,'Dr. Imran Khan','General Physician','9885000013',6),
 (14,'Dr. Divya Menon','Dermatologist','9885000014',5),
 (15,'Dr. Harish Chandra','ENT Specialist','9885000015',7);

-- Rule 3 : assign department heads (1:1)
UPDATE Department SET head_doctor_id = dept_id WHERE dept_id BETWEEN 1 AND 8;

INSERT INTO Patient (patient_id, name, dob, blood_group, phone, street, city) VALUES
 (1,'Lakshmi Devi','1985-03-12','B+','9440011001','12-3 Gandhi Nagar','Anantapur'),
 (2,'Suresh Babu','1978-07-25','O+','9440011002','4-56 Tower Clock Rd','Anantapur'),
 (3,'Fatima Begum','1992-11-02','A+','9440011003','8-21 Kamalanagar','Anantapur'),
 (4,'Venkat Naidu','1965-01-30','AB+','9440011004','22-9 Subhash Rd','Dharmavaram'),
 (5,'Anitha Kumari','2015-05-18','O-','9440011005','5-14 Ashok Nagar','Anantapur'),
 (6,'Ramana Murthy','1950-09-09','B-','9440011006','1-88 Bukkaraya Rd','Hindupur'),
 (7,'Sandhya Rani','2000-12-21','A-','9440011007','9-12 Rajiv Colony','Anantapur'),
 (8,'Mohammed Irfan','1988-04-14','O+','9440011008','3-77 Gulzarpet','Tadipatri'),
 (9,'Padmavathi','1972-08-08','AB-','9440011009','6-45 Srinagar Colony','Anantapur'),
 (10,'Harsha Vardhan','1995-06-30','B+','9440011010','14-2 Saptagiri Circle','Anantapur'),
 (11,'Kiran Kumar','1983-02-17','A+','9440011011','7-19 Rudrampeta','Anantapur'),
 (12,'Swathi Reddy','1990-10-05','O+','9440011012','11-6 Nagarjuna Nagar','Kalyandurg'),
 (13,'Gopal Krishna','1969-03-03','B+','9440011013','2-31 Housing Board','Anantapur'),
 (14,'Meena Kumari','2010-01-19','A+','9440011002','4-56 Tower Clock Rd','Anantapur'),   -- shares phone with Suresh Babu
 (15,'Narasimha Rao','1958-11-11','O+','9440011004','22-9 Subhash Rd','Dharmavaram');   -- shares phone with Venkat Naidu

INSERT INTO Patient_Allergy (patient_id, allergy) VALUES
 (1,'Penicillin'),(1,'Dust'),(2,'Sulfa drugs'),(4,'Aspirin'),(5,'Peanuts'),
 (7,'Pollen'),(9,'Latex'),(12,'Penicillin');

INSERT INTO Ward (ward_no, type, capacity) VALUES
 (101,'General',20),(102,'General',20),(201,'ICU',6),(202,'ICU',6),
 (301,'Private',4),(302,'Private',4),(401,'Maternity',10),(501,'Pediatric',12);

-- Appointment dates are relative to today so that the experiments always have
-- "this month", "last year" and "future" data.
INSERT INTO Appointment (appointment_id, patient_id, doctor_id, appt_date, appt_time, status, duration_min) VALUES
 (1, 1, 1, CURDATE(),                          '09:00:00','confirmed',30),
 (2, 2, 1, CURDATE(),                          '09:30:00','pending',  20),
 (3, 3, 2, DATE_ADD(CURDATE(), INTERVAL 1 DAY),'10:00:00','pending',  45),
 (4, 4, 3, DATE_SUB(CURDATE(), INTERVAL 2 DAY),'11:00:00','completed',30),
 (5, 5, 4, DATE_SUB(CURDATE(), INTERVAL 5 DAY),'14:00:00','completed',25),
 (6, 6, 6, DATE_ADD(CURDATE(), INTERVAL 2 DAY),'09:00:00','pending',  30),
 (7, 7, 6, DATE_SUB(CURDATE(), INTERVAL 1 DAY),'10:30:00','completed',15),
 (8, 8, 5, DATE_ADD(CURDATE(), INTERVAL 3 DAY),'15:00:00','confirmed',20),
 (9, 9, 7, DATE_SUB(CURDATE(), INTERVAL 10 DAY),'12:00:00','completed',30),
 (10,10,8, DATE_ADD(CURDATE(), INTERVAL 5 DAY),'16:00:00','pending',  40),
 (11, 1, 6, DATE_SUB(CURDATE(), INTERVAL 3 DAY),'11:30:00','completed',20),
 (12, 2, 3, DATE_SUB(CURDATE(), INTERVAL 400 DAY),'10:00:00','completed',30),   
 (13,11, 1, DATE_SUB(CURDATE(), INTERVAL 500 DAY),'09:00:00','completed',30),   
 (14,12, 2, DATE_ADD(CURDATE(), INTERVAL 7 DAY),'13:00:00','pending',  30),
 (15, 3, 6, DATE_SUB(CURDATE(), INTERVAL 20 DAY),'10:00:00','completed',30);

INSERT INTO Prescription (appointment_id, prescription_no, medicines, dosage) VALUES
 (1, 1,'Aspirin','75 mg once daily'),
 (1, 2,'Atorvastatin','10 mg at night'),
 (4, 1,'Ibuprofen','400 mg twice daily'),
 (4, 2,'Paracetamol','500 mg thrice daily'),
 (5, 1,'Paracetamol','5 ml syrup thrice daily'),
 (5, 2,'Cetirizine','5 mg once daily'),
 (7, 1,'Paracetamol','500 mg SOS'),
 (9, 1,'Omeprazole','20 mg before breakfast'),
 (9, 2,'Paracetamol','500 mg twice daily'),
 (11,1,'Metformin','500 mg twice daily'),
 (11,2,'Omeprazole','20 mg once daily'),
 (15,1,'Amoxicillin','500 mg thrice daily'),
 (15,2,'Paracetamol','500 mg thrice daily'),
 (12,1,'Metformin','500 mg twice daily'),
 (13,1,'Aspirin','75 mg once daily');

INSERT INTO Admission (patient_id, ward_no, admit_date, discharge_date) VALUES
 (2, 101, DATE_SUB(CURDATE(), INTERVAL 10 DAY),  NULL),
 (4, 201, DATE_SUB(CURDATE(), INTERVAL 3 DAY),   NULL),
 (6, 201, DATE_SUB(CURDATE(), INTERVAL 5 DAY),   NULL),
 (9, 201, DATE_SUB(CURDATE(), INTERVAL 2 DAY),   NULL),
 (13,301, DATE_SUB(CURDATE(), INTERVAL 1 DAY),   NULL),
 (5, 501, DATE_SUB(CURDATE(), INTERVAL 4 DAY),   NULL),
 (14,501, DATE_SUB(CURDATE(), INTERVAL 6 DAY),   NULL),
 (3, 401, DATE_SUB(CURDATE(), INTERVAL 7 DAY),   NULL),
 (10,101, DATE_SUB(CURDATE(), INTERVAL 30 DAY),  DATE_SUB(CURDATE(), INTERVAL 25 DAY)),
 (11,102, DATE_SUB(CURDATE(), INTERVAL 60 DAY),  DATE_SUB(CURDATE(), INTERVAL 50 DAY)),
 (1, 302, DATE_SUB(CURDATE(), INTERVAL 90 DAY),  DATE_SUB(CURDATE(), INTERVAL 85 DAY)),
 (7, 401, DATE_SUB(CURDATE(), INTERVAL 15 DAY),  DATE_SUB(CURDATE(), INTERVAL 12 DAY)),
 (8, 101, DATE_SUB(CURDATE(), INTERVAL 20 DAY),  DATE_SUB(CURDATE(), INTERVAL 18 DAY)),
 (12,301, DATE_SUB(CURDATE(), INTERVAL 40 DAY),  DATE_SUB(CURDATE(), INTERVAL 35 DAY)),
 (15,201, DATE_SUB(CURDATE(), INTERVAL 100 DAY), DATE_SUB(CURDATE(), INTERVAL 95 DAY));

INSERT INTO Surgery (patient_id, doctor_id, ward_no, surgery_date, procedure_name) VALUES
 (4, 1, 201, DATE_SUB(CURDATE(), INTERVAL 3 DAY),  'Coronary angioplasty'),
 (6, 3, 201, DATE_SUB(CURDATE(), INTERVAL 5 DAY),  'Knee arthroscopy'),
 (9, 2, 201, DATE_SUB(CURDATE(), INTERVAL 2 DAY),  'Craniotomy'),
 (13,1, 301, DATE_SUB(CURDATE(), INTERVAL 1 DAY),  'Bypass grafting'),
 (11,3, 102, DATE_SUB(CURDATE(), INTERVAL 55 DAY), 'Fracture fixation');

-- Quick row-count check
SELECT 'Department' AS tbl, COUNT(*) AS rows_ FROM Department UNION ALL
SELECT 'Doctor', COUNT(*) FROM Doctor UNION ALL
SELECT 'Patient', COUNT(*) FROM Patient UNION ALL
SELECT 'Ward', COUNT(*) FROM Ward UNION ALL
SELECT 'Appointment', COUNT(*) FROM Appointment UNION ALL
SELECT 'Prescription', COUNT(*) FROM Prescription UNION ALL
SELECT 'Admission', COUNT(*) FROM Admission UNION ALL
SELECT 'Surgery', COUNT(*) FROM Surgery;

-- ---------------------------------------------------------------------
-- Demonstration of ON DELETE CASCADE (rolled back, data is preserved)
-- ---------------------------------------------------------------------
START TRANSACTION;
SELECT COUNT(*) AS doctors_before FROM Doctor;
DELETE FROM Department WHERE dept_id = 8;         
SELECT COUNT(*) AS doctors_after_cascade FROM Doctor;
ROLLBACK;
SELECT COUNT(*) AS doctors_after_rollback FROM Doctor;

-- ---------------------------------------------------------------------
-- (d) CONSTRAINT VIOLATION TESTS
-- Each statement below is EXPECTED TO FAIL. A MySQL script stops at the first
-- error, so run them ONE BY ONE (select a statement -> Execute Selection in
-- Workbench) or run the file with:  mysql --force -u root -p < Exp02...sql
-- Copy the actual error message into your record.
-- ---------------------------------------------------------------------

-- V1. Wrong blood group  (CHECK constraint)
-- Expected: ERROR 3819 (HY000): Check constraint 'chk_patient_blood' is violated.
INSERT INTO Patient (name, dob, blood_group, phone) VALUES ('Test One','2000-01-01','C+','9999999991');

-- V2. Duplicate primary key
-- Expected: ERROR 1062 (23000): Duplicate entry '1' for key 'patient.PRIMARY'
INSERT INTO Patient (patient_id, name, dob, blood_group, phone) VALUES (1,'Test Two','2000-01-01','A+','9999999992');

-- V3. Orphan foreign key (patient 999 does not exist)
-- Expected: ERROR 1452 (23000): Cannot add or update a child row: a foreign key constraint fails
--           (`hospital_db`.`appointment`, CONSTRAINT `fk_appt_patient` ...)
INSERT INTO Appointment (patient_id, doctor_id, appt_date, appt_time) VALUES (999,1,CURDATE(),'17:00:00');

-- V4. NOT NULL violation
-- Expected: ERROR 1048 (23000): Column 'name' cannot be null
INSERT INTO Doctor (name, specialization, phone, dept_id) VALUES (NULL,'Cardiologist','9885000099',1);

-- V5. UNIQUE violation (doctor phone already used by Dr. Ravi Shankar)
-- Expected: ERROR 1062 (23000): Duplicate entry '9885000001' for key 'doctor.uq_doctor_phone'
INSERT INTO Doctor (name, specialization, phone, dept_id) VALUES ('Dr. Dup','ENT Specialist','9885000001',7);

-- V6 (bonus). Ward capacity must be positive
-- Expected: ERROR 3819 (HY000): Check constraint 'chk_ward_capacity' is violated.
INSERT INTO Ward (ward_no, type, capacity) VALUES (999,'General',0);
