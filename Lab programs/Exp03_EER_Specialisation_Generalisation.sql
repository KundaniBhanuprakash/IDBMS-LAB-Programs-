-- =====================================================================
-- EXPERIMENT 3 : Enhanced ER - Specialisation and Generalisation
-- Database     : MySQL 8.0.16+   (database: hospital_eer_db)
-- =====================================================================
-- (a) EER DESIGN (draw this in draw.io / MySQL Workbench)
--
--                         PERSON (person_id, name, dob, phone)
--                              |
--             +----------------+------------------+
--            (d)  disjoint, TOTAL                (o)  overlapping, PARTIAL
--       +------+-------+                              |
--     DOCTOR        PATIENT                         STAFF
--  (specialization, (blood_group,                (role, salary,
--   license_no)      registered_on)               hire_date)
--
--  * Doctor / Patient : DISJOINT (d)  - a person is a doctor OR a patient.
--                       TOTAL        - every person is classified (person_type NOT NULL).
--  * Staff            : OVERLAPPING (o) with Doctor - a doctor may also be staff
--                       (e.g. Head of Department). Participation PARTIAL.
--
-- (b) TABLE-PER-TYPE MAPPING
--  Every subclass table has its own PK that is also an FK to Person(person_id).
--  DISJOINTNESS of Doctor/Patient is enforced with a discriminator column:
--     Person.person_type  ('D' doctor, 'P' patient, 'S' staff-only)
--     Doctor / Patient carry a fixed person_type and a composite FK
--     (person_id, person_type) -> Person(person_id, person_type).
--  So a Person marked 'D' can never be inserted into Patient, and vice versa.
--  (MySQL does not allow CHECK together with CASCADE actions on the same
--   column, so these FKs use the default RESTRICT.)
-- =====================================================================

DROP DATABASE IF EXISTS hospital_eer_db;
CREATE DATABASE hospital_eer_db CHARACTER SET utf8mb4;
USE hospital_eer_db;

-- Superclass
CREATE TABLE Person (
    person_id    INT          NOT NULL AUTO_INCREMENT,
    name         VARCHAR(60)  NOT NULL,
    dob          DATE         NOT NULL,
    phone        CHAR(10)     NOT NULL,
    person_type  CHAR(1)      NOT NULL,     -- discriminator: D / P / S
    CONSTRAINT pk_person PRIMARY KEY (person_id),
    CONSTRAINT chk_person_type CHECK (person_type IN ('D','P','S')),
    CONSTRAINT uq_person_type UNIQUE (person_id, person_type)   -- target of composite FKs
) ENGINE=InnoDB;

-- Subclass 1 : Doctor  (disjoint with Patient)
CREATE TABLE Doctor (
    person_id       INT         NOT NULL,
    person_type     CHAR(1)     NOT NULL DEFAULT 'D',
    specialization  VARCHAR(60) NOT NULL,
    license_no      VARCHAR(20) NOT NULL,
    CONSTRAINT pk_doctor PRIMARY KEY (person_id),
    CONSTRAINT uq_license UNIQUE (license_no),
    CONSTRAINT chk_doctor_type CHECK (person_type = 'D'),
    CONSTRAINT fk_doctor_person FOREIGN KEY (person_id, person_type)
        REFERENCES Person (person_id, person_type)
) ENGINE=InnoDB;

-- Subclass 2 : Patient (disjoint with Doctor)
CREATE TABLE Patient (
    person_id      INT        NOT NULL,
    person_type    CHAR(1)    NOT NULL DEFAULT 'P',
    blood_group    VARCHAR(3) NOT NULL,
    registered_on  DATE       NOT NULL DEFAULT (CURRENT_DATE),
    CONSTRAINT pk_patient PRIMARY KEY (person_id),
    CONSTRAINT chk_patient_type CHECK (person_type = 'P'),
    CONSTRAINT chk_patient_blood CHECK
        (blood_group IN ('A+','A-','B+','B-','O+','O-','AB+','AB-')),
    CONSTRAINT fk_patient_person FOREIGN KEY (person_id, person_type)
        REFERENCES Person (person_id, person_type)
) ENGINE=InnoDB;

-- Subclass 3 : Staff (overlapping with Doctor, never a Patient)
CREATE TABLE Staff (
    person_id  INT           NOT NULL,
    role       VARCHAR(40)   NOT NULL,
    salary     DECIMAL(10,2) NOT NULL,
    hire_date  DATE          NOT NULL,
    CONSTRAINT pk_staff PRIMARY KEY (person_id),
    CONSTRAINT chk_staff_salary CHECK (salary > 0),
    CONSTRAINT fk_staff_person FOREIGN KEY (person_id) REFERENCES Person (person_id)
        ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB;

-- A patient can not be a staff member (keeps Staff overlapping with Doctor only)
DELIMITER $$
CREATE TRIGGER trg_staff_not_patient
BEFORE INSERT ON Staff
FOR EACH ROW
BEGIN
    IF (SELECT person_type FROM Person WHERE person_id = NEW.person_id) = 'P' THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'A patient cannot be registered as staff';
    END IF;
END$$
DELIMITER ;

-- ---------------------------------------------------------------------
-- (c) INSERT 10 persons demonstrating the hierarchy
-- ---------------------------------------------------------------------
INSERT INTO Person (person_id, name, dob, phone, person_type) VALUES
 (1 ,'Dr. Ravi Shankar' ,'1975-04-10','9885000001','D'),
 (2 ,'Dr. Meera Iyer'   ,'1980-09-22','9885000002','D'),
 (3 ,'Dr. Anil Reddy'   ,'1972-01-15','9885000003','D'),   
 (4 ,'Lakshmi Devi'     ,'1985-03-12','9440011001','P'),
 (5 ,'Suresh Babu'      ,'1978-07-25','9440011002','P'),
 (6 ,'Fatima Begum'     ,'1992-11-02','9440011003','P'),
 (7 ,'Venkat Naidu'     ,'1965-01-30','9440011004','P'),
 (8 ,'Padma Kumari'     ,'1988-06-05','9440022008','S'),   
 (9 ,'Ravi Teja'        ,'1994-12-12','9440022009','S'),   
 (10,'Dr. Kavitha Nair' ,'1983-02-28','9885000008','D');  

INSERT INTO Doctor (person_id, specialization, license_no) VALUES
 (1 ,'Cardiologist'      ,'APMC-10021'),
 (2 ,'Neurologist'       ,'APMC-10022'),
 (3 ,'Orthopedic Surgeon','APMC-10023'),
 (10,'Gynecologist'      ,'APMC-10024');

INSERT INTO Patient (person_id, blood_group) VALUES
 (4,'B+'),(5,'O+'),(6,'A+'),(7,'AB+');

INSERT INTO Staff (person_id, role, salary, hire_date) VALUES
 (3 ,'Head of Orthopedics', 150000.00,'2015-06-01'),  
 (10,'Head of Gynecology' , 145000.00,'2018-04-15'),   
 (8 ,'Senior Nurse'       ,  38000.00,'2019-08-20'),
 (9 ,'Receptionist'       ,  25000.00,'2021-01-10');

-- ---------------------------------------------------------------------
-- (d) All persons with their subclass type(s) - LEFT JOIN across subclasses
-- ---------------------------------------------------------------------
SELECT  p.person_id,
        p.name,
        CONCAT_WS(' + ',
            CASE WHEN d.person_id  IS NOT NULL THEN 'Doctor'  END,
            CASE WHEN pt.person_id IS NOT NULL THEN 'Patient' END,
            CASE WHEN s.person_id  IS NOT NULL THEN 'Staff'   END
        )                    AS subclass_type,
        d.specialization,
        pt.blood_group,
        s.role
FROM    Person  p
LEFT JOIN Doctor  d  ON d.person_id  = p.person_id
LEFT JOIN Patient pt ON pt.person_id = p.person_id
LEFT JOIN Staff   s  ON s.person_id  = p.person_id
ORDER BY p.person_id;

-- Overlap check : persons who are both Doctor and Staff
SELECT p.person_id, p.name
FROM   Person p
JOIN   Doctor d ON d.person_id = p.person_id
JOIN   Staff  s ON s.person_id = p.person_id;

-- Disjointness check : must return 0 rows
SELECT d.person_id FROM Doctor d JOIN Patient p ON p.person_id = d.person_id;

-- ---------------------------------------------------------------------
-- Constraint tests (each statement is EXPECTED TO FAIL - run one by one)
-- ---------------------------------------------------------------------
-- T1. Make person 1 (a doctor) also a patient -> violates disjointness
--     Expected: ERROR 1452 - foreign key (person_id, person_type) fails
INSERT INTO Patient (person_id, blood_group) VALUES (1,'O+');

-- T2. Make person 4 (a patient) a staff member -> trigger blocks it
--     Expected: ERROR 1644 (45000): A patient cannot be registered as staff
INSERT INTO Staff (person_id, role, salary, hire_date) VALUES (4,'Clerk',20000,CURDATE());

-- ---------------------------------------------------------------------
-- Reverse engineering (MySQL Workbench):
-- Database > Reverse Engineer... > select hospital_eer_db > Execute.
-- The generated EER diagram must show Doctor, Patient and Staff each
-- linked to Person; compare it with the hand-drawn EER diagram.
-- ---------------------------------------------------------------------
