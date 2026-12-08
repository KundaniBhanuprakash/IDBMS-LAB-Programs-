-- =====================================================================
-- EXPERIMENT 5 : Advanced SQL - Window Functions, CTEs, Views and Indexes
-- Database     : hospital_db   (Exp02 and Exp04 must have been run)
-- Requires     : MySQL 8.0+ (window functions, recursive CTE)
-- =====================================================================
USE hospital_db;

-- ---------------------------------------------------------------------
-- Extra tables: BILLING and REFERRAL
-- ---------------------------------------------------------------------
DROP TABLE IF EXISTS Billing;
CREATE TABLE Billing (
    bill_id     INT           NOT NULL AUTO_INCREMENT,
    patient_id  INT           NOT NULL,
    amount      DECIMAL(10,2) NOT NULL,
    bill_date   DATE          NOT NULL,
    paid        DECIMAL(10,2) NOT NULL DEFAULT 0,      -- amount paid against the bill
    CONSTRAINT pk_billing PRIMARY KEY (bill_id),
    CONSTRAINT chk_bill_amount CHECK (amount > 0),
    CONSTRAINT chk_bill_paid   CHECK (paid >= 0 AND paid <= amount),
    CONSTRAINT fk_bill_patient FOREIGN KEY (patient_id) REFERENCES Patient(patient_id)
        ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB;

INSERT INTO Billing (patient_id, amount, bill_date, paid) VALUES
 (1, 2500.00, DATE_SUB(CURDATE(), INTERVAL 120 DAY), 2500.00),
 (1, 1800.00, DATE_SUB(CURDATE(), INTERVAL 60 DAY),  1000.00),
 (1, 3200.00, DATE_SUB(CURDATE(), INTERVAL 10 DAY),     0.00),
 (2, 1200.00, DATE_SUB(CURDATE(), INTERVAL 200 DAY), 1200.00),
 (2, 4500.00, DATE_SUB(CURDATE(), INTERVAL 45 DAY),  4500.00),
 (2,  800.00, DATE_SUB(CURDATE(), INTERVAL 5 DAY),    400.00),
 (3, 5000.00, DATE_SUB(CURDATE(), INTERVAL 90 DAY),  5000.00),
 (3, 2200.00, DATE_SUB(CURDATE(), INTERVAL 30 DAY),  2200.00),
 (4,15000.00, DATE_SUB(CURDATE(), INTERVAL 3 DAY),  10000.00),
 (4, 2500.00, DATE_SUB(CURDATE(), INTERVAL 70 DAY),  2500.00),
 (5,  900.00, DATE_SUB(CURDATE(), INTERVAL 4 DAY),    900.00),
 (5, 1500.00, DATE_SUB(CURDATE(), INTERVAL 50 DAY),  1500.00),
 (6, 7000.00, DATE_SUB(CURDATE(), INTERVAL 5 DAY),   3000.00),
 (7, 1100.00, DATE_SUB(CURDATE(), INTERVAL 1 DAY),   1100.00),
 (7,  600.00, DATE_SUB(CURDATE(), INTERVAL 25 DAY),   600.00),
 (8, 1000.00, DATE_SUB(CURDATE(), INTERVAL 18 DAY),  1000.00),
 (9,12000.00, DATE_SUB(CURDATE(), INTERVAL 2 DAY),   6000.00),
 (9, 3000.00, DATE_SUB(CURDATE(), INTERVAL 80 DAY),  3000.00),
 (10,2000.00, DATE_SUB(CURDATE(), INTERVAL 30 DAY),  2000.00),
 (11,3500.00, DATE_SUB(CURDATE(), INTERVAL 55 DAY),  3500.00),
 (12,1300.00, DATE_SUB(CURDATE(), INTERVAL 40 DAY),     0.00),
 (13,20000.00,DATE_SUB(CURDATE(), INTERVAL 1 DAY),  12000.00);

DROP TABLE IF EXISTS Referral;
CREATE TABLE Referral (
    doctor_id              INT NOT NULL,
    referred_by_doctor_id  INT NULL,          -- NULL = original source of the chain
    CONSTRAINT pk_referral PRIMARY KEY (doctor_id),
    CONSTRAINT fk_ref_doctor FOREIGN KEY (doctor_id) REFERENCES Doctor(doctor_id)
        ON DELETE CASCADE ON UPDATE CASCADE,
    CONSTRAINT fk_ref_by FOREIGN KEY (referred_by_doctor_id) REFERENCES Doctor(doctor_id)
        ON DELETE SET NULL ON UPDATE CASCADE
) ENGINE=InnoDB;

INSERT INTO Referral (doctor_id, referred_by_doctor_id) VALUES
 (1, NULL),      
 (2, 1),
 (3, 1),
 (9, 1),
 (5, 2),
 (10,2),
 (6, 3),
 (7, 6),
 (8, 6);        

-- =====================================================================
-- (a) WINDOW FUNCTIONS
-- =====================================================================

-- (a1) ROW_NUMBER() of patients by total bill per department.
--      A patient's department = department of the patient's most recent appointment.
WITH latest_dept AS (
    SELECT patient_id, dept_name
    FROM (
        SELECT a.patient_id,
               dep.name AS dept_name,
               ROW_NUMBER() OVER (PARTITION BY a.patient_id
                                  ORDER BY a.appt_date DESC, a.appointment_id DESC) AS rn
        FROM   Appointment a
        JOIN   Doctor     d   ON d.doctor_id = a.doctor_id
        JOIN   Department dep ON dep.dept_id = d.dept_id
    ) x
    WHERE rn = 1
),
patient_totals AS (
    SELECT b.patient_id, SUM(b.amount) AS total_billed
    FROM   Billing b
    GROUP BY b.patient_id
)
SELECT COALESCE(ld.dept_name, 'No Department') AS department,
       p.name                                  AS patient,
       pt.total_billed,
       ROW_NUMBER() OVER (PARTITION BY COALESCE(ld.dept_name, 'No Department')
                          ORDER BY pt.total_billed DESC) AS position_in_dept
FROM   patient_totals pt
JOIN   Patient p          ON p.patient_id  = pt.patient_id
LEFT JOIN latest_dept ld  ON ld.patient_id = pt.patient_id
ORDER BY department, position_in_dept;

-- (a2) RANK() of doctors by number of appointments per month
WITH monthly AS (
    SELECT doctor_id,
           DATE_FORMAT(appt_date, '%Y-%m') AS ym,
           COUNT(*)                        AS appt_count
    FROM   Appointment
    GROUP BY doctor_id, DATE_FORMAT(appt_date, '%Y-%m')
)
SELECT m.ym,
       d.name AS doctor,
       m.appt_count,
       RANK() OVER (PARTITION BY m.ym ORDER BY m.appt_count DESC) AS doctor_rank
FROM   monthly m
JOIN   Doctor d ON d.doctor_id = m.doctor_id
ORDER BY m.ym, doctor_rank, doctor;

-- (a3) LAG() - each patient's previous bill amount
SELECT b.patient_id, p.name, b.bill_date, b.amount,
       LAG(b.amount) OVER (PARTITION BY b.patient_id ORDER BY b.bill_date) AS previous_bill,
       b.amount - LAG(b.amount) OVER (PARTITION BY b.patient_id ORDER BY b.bill_date) AS change_from_previous
FROM   Billing b
JOIN   Patient p ON p.patient_id = b.patient_id
ORDER BY b.patient_id, b.bill_date;

-- (a4) Running total per patient
SELECT b.patient_id, p.name, b.bill_date, b.amount,
       SUM(b.amount) OVER (PARTITION BY b.patient_id
                           ORDER BY b.bill_date, b.bill_id) AS running_total
FROM   Billing b
JOIN   Patient p ON p.patient_id = b.patient_id
ORDER BY b.patient_id, b.bill_date;

-- (a5) NTILE(4) - billing quartiles (1 = lowest spenders, 4 = highest)
SELECT t.patient_id, p.name, t.total_billed,
       NTILE(4) OVER (ORDER BY t.total_billed) AS billing_quartile
FROM  (SELECT patient_id, SUM(amount) AS total_billed
       FROM   Billing
       GROUP BY patient_id) t
JOIN   Patient p ON p.patient_id = t.patient_id
ORDER BY billing_quartile, t.total_billed;

-- =====================================================================
-- (b) RECURSIVE CTE - full referral chain for a given doctor
-- =====================================================================
WITH RECURSIVE chain AS (
    SELECT r.doctor_id,
           r.referred_by_doctor_id,
           0                                  AS depth,
           CAST(r.doctor_id AS CHAR(200))     AS path
    FROM   Referral r
    WHERE  r.doctor_id = 8                    -- <<< change to trace another doctor
    UNION ALL
    SELECT r.doctor_id,
           r.referred_by_doctor_id,
           c.depth + 1,
           CONCAT(c.path, ' <- ', r.doctor_id)
    FROM   Referral r
    JOIN   chain    c ON r.doctor_id = c.referred_by_doctor_id
)
SELECT c.depth,
       c.doctor_id,
       d.name                                  AS doctor,
       c.referred_by_doctor_id,
       IF(c.referred_by_doctor_id IS NULL, 'ORIGINAL SOURCE', '') AS note,
       c.path
FROM   chain c
JOIN   Doctor d ON d.doctor_id = c.doctor_id
ORDER BY c.depth;

-- =====================================================================
-- (c) VIEWS
-- =====================================================================

-- PATIENT_BILL_SUMMARY : patient name, total billed, total paid, balance
CREATE OR REPLACE VIEW PATIENT_BILL_SUMMARY AS
SELECT p.patient_id,
       p.name                              AS patient_name,
       COALESCE(SUM(b.amount), 0)          AS total_billed,
       COALESCE(SUM(b.paid),   0)          AS total_paid,
       COALESCE(SUM(b.amount - b.paid), 0) AS balance
FROM   Patient p
LEFT JOIN Billing b ON b.patient_id = p.patient_id
GROUP BY p.patient_id, p.name;

-- WARD_OCCUPANCY : ward_no, type, capacity, current_count, available
CREATE OR REPLACE VIEW WARD_OCCUPANCY AS
SELECT w.ward_no,
       w.type,
       w.capacity,
       COUNT(a.admission_id)                AS current_count,
       w.capacity - COUNT(a.admission_id)   AS available
FROM   Ward w
LEFT JOIN Admission a
       ON a.ward_no = w.ward_no AND a.discharge_date IS NULL
GROUP BY w.ward_no, w.type, w.capacity;

SELECT * FROM PATIENT_BILL_SUMMARY ORDER BY balance DESC;
SELECT * FROM WARD_OCCUPANCY ORDER BY ward_no;

-- =====================================================================
-- (d) INDEXES - EXPLAIN before and after
-- With only a few rows the optimizer may still prefer a full scan.
-- To see a clear speed-up repeat this part after loading the 100,000 row
-- tables of Exp06 (or copy the three queries to appointment_big).
-- Record: type, possible_keys, key, rows, Extra for each plan.
-- =====================================================================
ANALYZE TABLE Billing, Appointment, Patient;

-- ---- BEFORE (no supporting index) -----------------------------------
-- Slow query 1 : bills in a date range
EXPLAIN SELECT bill_id, patient_id, amount
        FROM   Billing
        WHERE  bill_date BETWEEN DATE_SUB(CURDATE(), INTERVAL 60 DAY) AND CURDATE();

-- Slow query 2 : pending appointments ordered by date
EXPLAIN SELECT appointment_id, patient_id, doctor_id, appt_date
        FROM   Appointment
        WHERE  status = 'pending'
        ORDER BY appt_date;

-- Slow query 3 : patients of one city
EXPLAIN SELECT patient_id, name, phone
        FROM   Patient
        WHERE  city = 'Anantapur';

-- ---- CREATE INDEXES ---------------------------------------------------
CREATE INDEX idx_billing_bill_date      ON Billing (bill_date);
CREATE INDEX idx_appt_status_date       ON Appointment (status, appt_date);
CREATE INDEX idx_patient_city           ON Patient (city);

ANALYZE TABLE Billing, Appointment, Patient;

-- ---- AFTER (same three queries) -------------------------------------
EXPLAIN SELECT bill_id, patient_id, amount
        FROM   Billing
        WHERE  bill_date BETWEEN DATE_SUB(CURDATE(), INTERVAL 60 DAY) AND CURDATE();

EXPLAIN SELECT appointment_id, patient_id, doctor_id, appt_date
        FROM   Appointment
        WHERE  status = 'pending'
        ORDER BY appt_date;

EXPLAIN SELECT patient_id, name, phone
        FROM   Patient
        WHERE  city = 'Anantapur';

-- Optional: actual run-time (MySQL 8.0.18+)
-- EXPLAIN ANALYZE SELECT ... (same statements as above)

-- Documentation template (fill from your own EXPLAIN output):
--  Query | access type before | key before | rows before | access type after | key after | rows after | speed-up
--  Q1    | ALL                | NULL       |             | range              | idx_billing_bill_date |  |
--  Q2    | ALL + filesort     | NULL       |             | ref (no filesort)  | idx_appt_status_date  |  |
--  Q3    | ALL                | NULL       |             | ref                | idx_patient_city      |  |
