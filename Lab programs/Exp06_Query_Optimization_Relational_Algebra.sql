-- =====================================================================
-- EXPERIMENT 6 : Query Optimization and Relational Algebra
-- Database     : hospital_db   (run Exp02 first; Exp05 is needed only for 6(d) Q5)
-- Requires     : MySQL 8.0.18+  (EXPLAIN ANALYZE)
-- NOTE         : The experiment asks for 100,000 appointments generated with
--                Python Faker.  This script generates the same volume entirely
--                in SQL (recursive CTE + RAND()) so it runs without Python.
--                If you prefer Faker, generate a CSV and use LOAD DATA INFILE
--                into appointment_big instead of Step 1.
-- =====================================================================
USE hospital_db;
SET SESSION cte_max_recursion_depth = 1000000;

-- =====================================================================
-- STEP 1 : Create and load the large tables
-- =====================================================================
DROP TABLE IF EXISTS seq_numbers;
CREATE TABLE seq_numbers (n INT NOT NULL PRIMARY KEY);
INSERT INTO seq_numbers
WITH RECURSIVE s AS (
    SELECT 1 AS n
    UNION ALL
    SELECT n + 1 FROM s WHERE n < 100000
)
SELECT n FROM s;

-- 10,000 patients
DROP TABLE IF EXISTS patient_big;
CREATE TABLE patient_big (
    patient_id   INT         NOT NULL PRIMARY KEY,
    name         VARCHAR(40) NOT NULL,
    city         VARCHAR(30) NOT NULL,
    blood_group  VARCHAR(3)  NOT NULL,
    dob          DATE        NOT NULL
) ENGINE=InnoDB;

INSERT INTO patient_big (patient_id, name, city, blood_group, dob)
SELECT n,
       CONCAT('Patient_', n),
       ELT(1 + MOD(n, 6), 'Anantapur','Hindupur','Dharmavaram','Tadipatri','Kadiri','Guntakal'),
       ELT(1 + MOD(n, 8), 'A+','A-','B+','B-','O+','O-','AB+','AB-'),
       DATE_SUB('2012-01-01', INTERVAL MOD(n * 37, 25000) DAY)
FROM   seq_numbers
WHERE  n <= 10000;

-- 100,000 appointments - deliberately created WITHOUT any secondary index
DROP TABLE IF EXISTS appointment_big;
CREATE TABLE appointment_big (
    appointment_id  INT         NOT NULL AUTO_INCREMENT PRIMARY KEY,
    patient_id      INT         NOT NULL,
    doctor_id       INT         NOT NULL,
    appt_date       DATE        NOT NULL,
    appt_time       TIME        NOT NULL,
    status          VARCHAR(10) NOT NULL,
    duration_min    INT         NOT NULL
) ENGINE=InnoDB;

INSERT INTO appointment_big (patient_id, doctor_id, appt_date, appt_time, status, duration_min)
SELECT 1 + FLOOR(RAND() * 10000),
       1 + FLOOR(RAND() * 15),
       DATE_SUB(CURDATE(), INTERVAL FLOOR(RAND() * 730) DAY),
       SEC_TO_TIME(28800 + FLOOR(RAND() * 36) * 900),
       ELT(1 + FLOOR(RAND() * 4), 'pending','confirmed','completed','cancelled'),
       10 + 5 * FLOOR(RAND() * 10)
FROM   seq_numbers;

SELECT COUNT(*) AS appointment_big_rows FROM appointment_big;
ANALYZE TABLE appointment_big, patient_big;

-- Table to record timings (fill in from EXPLAIN ANALYZE output: "actual time=..")
DROP TABLE IF EXISTS perf_log;
CREATE TABLE perf_log (
    query_id    VARCHAR(5)    NOT NULL,
    phase       ENUM('before','after') NOT NULL,
    index_type  VARCHAR(40)   NULL,
    time_ms     DECIMAL(10,3) NOT NULL,
    PRIMARY KEY (query_id, phase)
);

-- =====================================================================
-- (a) 5 ANALYTICAL QUERIES  -  BEFORE INDEXES
--     Look at the top line of the output:  actual time=<first>..<last>
-- =====================================================================
-- Q1 : appointment count for one doctor                         -> single-column index
EXPLAIN ANALYZE
SELECT COUNT(*) FROM appointment_big WHERE doctor_id = 7;

-- Q2 : completed appointments in a date range                    -> composite index
EXPLAIN ANALYZE
SELECT appointment_id, appt_date
FROM   appointment_big
WHERE  status = 'completed'
  AND  appt_date BETWEEN DATE_SUB(CURDATE(), INTERVAL 90 DAY) AND CURDATE();

-- Q3 : appointments per doctor in the last 90 days               -> covering index
EXPLAIN ANALYZE
SELECT doctor_id, COUNT(*) AS cnt
FROM   appointment_big
WHERE  appt_date >= DATE_SUB(CURDATE(), INTERVAL 90 DAY)
GROUP BY doctor_id;

-- Q4 : history of one patient, newest first                      -> composite (filter + sort)
EXPLAIN ANALYZE
SELECT appointment_id, doctor_id, appt_date, status
FROM   appointment_big
WHERE  patient_id = 4242
ORDER BY appt_date DESC;

-- Q5 : average duration per status for one doctor                -> covering index
EXPLAIN ANALYZE
SELECT status, AVG(duration_min) AS avg_duration
FROM   appointment_big
WHERE  doctor_id = 3
GROUP BY status;

-- Record the "before" times (replace the numbers with YOUR measured values):
-- INSERT INTO perf_log VALUES ('Q1','before',NULL,0.000), ('Q2','before',NULL,0.000),
--        ('Q3','before',NULL,0.000), ('Q4','before',NULL,0.000), ('Q5','before',NULL,0.000);

-- ---------------------------------------------------------------------
-- CREATE INDEXES  (single-column, composite, covering)
-- ---------------------------------------------------------------------
CREATE INDEX idx_big_doctor          ON appointment_big (doctor_id);                          -- single-column  (Q1)
CREATE INDEX idx_big_status_date     ON appointment_big (status, appt_date);                  -- composite      (Q2)
CREATE INDEX idx_big_date_doctor     ON appointment_big (appt_date, doctor_id);               -- covering       (Q3)
CREATE INDEX idx_big_patient_date    ON appointment_big (patient_id, appt_date);              -- composite      (Q4)
CREATE INDEX idx_big_doc_stat_dur    ON appointment_big (doctor_id, status, duration_min);    -- covering       (Q5)
ANALYZE TABLE appointment_big;

-- ---------------------------------------------------------------------
-- AFTER INDEXES : re-run the same 5 queries
-- (for a covering index the plan shows "Using index" in Extra)
-- ---------------------------------------------------------------------
EXPLAIN ANALYZE
SELECT COUNT(*) FROM appointment_big WHERE doctor_id = 7;

EXPLAIN ANALYZE
SELECT appointment_id, appt_date
FROM   appointment_big
WHERE  status = 'completed'
  AND  appt_date BETWEEN DATE_SUB(CURDATE(), INTERVAL 90 DAY) AND CURDATE();

EXPLAIN ANALYZE
SELECT doctor_id, COUNT(*) AS cnt
FROM   appointment_big
WHERE  appt_date >= DATE_SUB(CURDATE(), INTERVAL 90 DAY)
GROUP BY doctor_id;

EXPLAIN ANALYZE
SELECT appointment_id, doctor_id, appt_date, status
FROM   appointment_big
WHERE  patient_id = 4242
ORDER BY appt_date DESC;

EXPLAIN ANALYZE
SELECT status, AVG(duration_min) AS avg_duration
FROM   appointment_big
WHERE  doctor_id = 3
GROUP BY status;

-- Record the "after" times, then compute the speed-up ratio:
-- INSERT INTO perf_log VALUES ('Q1','after','single-column',0.000), ('Q2','after','composite',0.000),
--        ('Q3','after','covering',0.000), ('Q4','after','composite',0.000), ('Q5','after','covering',0.000);
SELECT b.query_id,
       a.index_type,
       b.time_ms                         AS before_ms,
       a.time_ms                         AS after_ms,
       ROUND(b.time_ms / a.time_ms, 2)   AS speedup_ratio
FROM   perf_log b
JOIN   perf_log a ON a.query_id = b.query_id AND a.phase = 'after'
WHERE  b.phase = 'before'
ORDER BY speedup_ratio DESC;     -- the top row = query type that benefited most

-- =====================================================================
-- (b) RELATIONAL ALGEBRA  <->  SQL   (on the small hospital tables)
-- Symbols: sigma = selection, pi = projection, |x| = natural join,
--          U = union, - = set difference, rho = rename
-- For each pair the harness below counts rows of both versions and of their
-- UNION: if rows_sql = rows_ra = rows_union the two result SETS are identical.
-- =====================================================================

-- ---- RA-1 : selection + projection --------------------------------------
-- RA : pi_{patient_id, name} ( sigma_{blood_group = 'O+'} (Patient) )
WITH a AS (   -- SQL form
    SELECT DISTINCT patient_id, name FROM Patient WHERE blood_group = 'O+'
),
b AS (        -- RA form: one nested table expression per operator
    SELECT DISTINCT patient_id, name
    FROM  (SELECT * FROM Patient WHERE blood_group = 'O+') AS sel
)
SELECT 'RA-1' AS query_no,
       (SELECT COUNT(*) FROM a) AS rows_sql,
       (SELECT COUNT(*) FROM b) AS rows_ra,
       (SELECT COUNT(*) FROM (SELECT * FROM a UNION SELECT * FROM b) u) AS rows_union,
       IF((SELECT COUNT(*) FROM a) = (SELECT COUNT(*) FROM b)
          AND (SELECT COUNT(*) FROM a) = (SELECT COUNT(*) FROM (SELECT * FROM a UNION SELECT * FROM b) u),
          'MATCH', 'DIFFERENT') AS result;

-- ---- RA-2 : natural join of three relations -----------------------------
-- RA : pi_{patient_name, doctor_name}
--        ( rho(Patient)  |x|  pi_{patient_id,doctor_id}(Appointment)  |x|  rho(Doctor) )
--      (attributes are renamed first so NATURAL JOIN only joins on the keys)
WITH a AS (
    SELECT DISTINCT p.name AS patient_name, d.name AS doctor_name
    FROM   Patient p
    JOIN   Appointment ap ON ap.patient_id = p.patient_id
    JOIN   Doctor d       ON d.doctor_id   = ap.doctor_id
),
b AS (
    SELECT DISTINCT patient_name, doctor_name
    FROM  (SELECT patient_id, name AS patient_name FROM Patient) AS p
    NATURAL JOIN (SELECT patient_id, doctor_id FROM Appointment) AS ap
    NATURAL JOIN (SELECT doctor_id, name AS doctor_name FROM Doctor) AS d
)
SELECT 'RA-2' AS query_no,
       (SELECT COUNT(*) FROM a) AS rows_sql,
       (SELECT COUNT(*) FROM b) AS rows_ra,
       (SELECT COUNT(*) FROM (SELECT * FROM a UNION SELECT * FROM b) u) AS rows_union,
       IF((SELECT COUNT(*) FROM a) = (SELECT COUNT(*) FROM b)
          AND (SELECT COUNT(*) FROM a) = (SELECT COUNT(*) FROM (SELECT * FROM a UNION SELECT * FROM b) u),
          'MATCH', 'DIFFERENT') AS result;

-- ---- RA-3 : union -------------------------------------------------------
-- RA : pi_{name}(Doctor)  U  pi_{name}(Patient)
WITH a AS (
    SELECT DISTINCT name FROM (SELECT name FROM Doctor UNION ALL SELECT name FROM Patient) t
),
b AS (
    SELECT name FROM Doctor UNION SELECT name FROM Patient
)
SELECT 'RA-3' AS query_no,
       (SELECT COUNT(*) FROM a) AS rows_sql,
       (SELECT COUNT(*) FROM b) AS rows_ra,
       (SELECT COUNT(*) FROM (SELECT * FROM a UNION SELECT * FROM b) u) AS rows_union,
       IF((SELECT COUNT(*) FROM a) = (SELECT COUNT(*) FROM b)
          AND (SELECT COUNT(*) FROM a) = (SELECT COUNT(*) FROM (SELECT * FROM a UNION SELECT * FROM b) u),
          'MATCH', 'DIFFERENT') AS result;

-- ---- RA-4 : set difference ----------------------------------------------
-- RA : pi_{doctor_id}(Doctor)  -  pi_{doctor_id}(Appointment)
--      (doctors who have never had an appointment)
-- SQL form uses LEFT JOIN ... IS NULL, RA form uses the difference operator
-- (NOT IN; on MySQL 8.0.31+ you can also write  SELECT .. EXCEPT SELECT ..)
WITH a AS (
    SELECT d.doctor_id
    FROM   Doctor d
    LEFT JOIN Appointment ap ON ap.doctor_id = d.doctor_id
    WHERE  ap.appointment_id IS NULL
),
b AS (
    SELECT doctor_id FROM Doctor
    WHERE  doctor_id NOT IN (SELECT doctor_id FROM Appointment)
)
SELECT 'RA-4' AS query_no,
       (SELECT COUNT(*) FROM a) AS rows_sql,
       (SELECT COUNT(*) FROM b) AS rows_ra,
       (SELECT COUNT(*) FROM (SELECT * FROM a UNION SELECT * FROM b) u) AS rows_union,
       IF((SELECT COUNT(*) FROM a) = (SELECT COUNT(*) FROM b)
          AND (SELECT COUNT(*) FROM a) = (SELECT COUNT(*) FROM (SELECT * FROM a UNION SELECT * FROM b) u),
          'MATCH', 'DIFFERENT') AS result;

-- ---- RA-5 : selection over a join ---------------------------------------
-- RA : pi_{doctor_name} ( rho(Doctor) |x| sigma_{name='Cardiology'}(Department) )
WITH a AS (
    SELECT DISTINCT d.name AS doctor_name
    FROM   Doctor d
    JOIN   Department dep ON dep.dept_id = d.dept_id
    WHERE  dep.name = 'Cardiology'
),
b AS (
    SELECT DISTINCT doctor_name
    FROM  (SELECT name AS doctor_name, dept_id FROM Doctor) AS d
    NATURAL JOIN (SELECT dept_id FROM Department WHERE name = 'Cardiology') AS dep
)
SELECT 'RA-5' AS query_no,
       (SELECT COUNT(*) FROM a) AS rows_sql,
       (SELECT COUNT(*) FROM b) AS rows_ra,
       (SELECT COUNT(*) FROM (SELECT * FROM a UNION SELECT * FROM b) u) AS rows_union,
       IF((SELECT COUNT(*) FROM a) = (SELECT COUNT(*) FROM b)
          AND (SELECT COUNT(*) FROM a) = (SELECT COUNT(*) FROM (SELECT * FROM a UNION SELECT * FROM b) u),
          'MATCH', 'DIFFERENT') AS result;

-- =====================================================================
-- (c) PREDICATE PUSHDOWN - 3-table join on the 100,000-row table
-- Version A : all filters in the WHERE clause after the joins
-- Version B : filters pushed into the inputs (selection before join)
-- Run EXPLAIN ANALYZE for both and compare the actual time.
-- (MySQL 8 often merges the derived tables and pushes predicates itself, so
--  the two plans may be close - record that observation too. To stop the
--  merge use the hint  /*+ NO_MERGE(a) NO_MERGE(dep) */  after SELECT.)
-- =====================================================================
-- Version A
EXPLAIN ANALYZE
SELECT dep.name AS department, COUNT(*) AS completed_last_180_days
FROM   appointment_big a
JOIN   Doctor      d   ON d.doctor_id = a.doctor_id
JOIN   Department  dep ON dep.dept_id = d.dept_id
WHERE  a.status = 'completed'
  AND  a.appt_date >= DATE_SUB(CURDATE(), INTERVAL 180 DAY)
  AND  dep.name = 'Cardiology'
GROUP BY dep.name;

-- Version B (predicate pushdown done manually)
EXPLAIN ANALYZE
SELECT dep.name AS department, COUNT(*) AS completed_last_180_days
FROM  (SELECT doctor_id
       FROM   appointment_big
       WHERE  status = 'completed'
         AND  appt_date >= DATE_SUB(CURDATE(), INTERVAL 180 DAY)) AS a
JOIN  (SELECT doctor_id, dept_id FROM Doctor) AS d      ON d.doctor_id = a.doctor_id
JOIN  (SELECT dept_id, name FROM Department WHERE name = 'Cardiology') AS dep
                                                        ON dep.dept_id = d.dept_id
GROUP BY dep.name;

-- Both versions must return the same count:
SELECT COUNT(*) AS check_count
FROM   appointment_big a
JOIN   Doctor d ON d.doctor_id = a.doctor_id
WHERE  a.status = 'completed'
  AND  a.appt_date >= DATE_SUB(CURDATE(), INTERVAL 180 DAY)
  AND  d.dept_id = 1;

-- =====================================================================
-- (d) TEXT-TO-SQL EVALUATION (ChatGPT output is pasted into this table)
-- Prompt to give ChatGPT (structured schema description):
--   "You are a MySQL 8 expert. Schema: Patient(patient_id PK, name, dob, blood_group,
--    phone, city, ...); Doctor(doctor_id PK, name, specialization, phone, dept_id FK);
--    Department(dept_id PK, name, location); Appointment(appointment_id PK, patient_id FK,
--    doctor_id FK, appt_date, appt_time, status, duration_min); appointment_big and
--    patient_big have the same columns as Appointment and Patient; Billing(bill_id PK,
--    patient_id FK, amount, bill_date, paid). Return ONLY one MySQL query for: <question>"
-- =====================================================================
DROP TABLE IF EXISTS text2sql_eval;
CREATE TABLE text2sql_eval (
    q_no         INT PRIMARY KEY,
    nl_question  VARCHAR(250) NOT NULL,
    manual_sql   TEXT         NOT NULL,      -- verified, hand-written correct query
    ai_sql       TEXT         NULL,          -- query generated by ChatGPT (paste here)
    error_class  ENUM('correct','schema hallucination','join error','aggregate error') NULL,
    notes        VARCHAR(250) NULL
);

INSERT INTO text2sql_eval (q_no, nl_question, manual_sql) VALUES
(1, 'List the names of all patients with blood group O+.',
    'SELECT name FROM Patient WHERE blood_group = ''O+'';'),
(2, 'How many completed appointments does each doctor have in the large appointment table?',
    'SELECT d.name, COUNT(*) AS completed FROM appointment_big a JOIN Doctor d ON d.doctor_id = a.doctor_id WHERE a.status = ''completed'' GROUP BY d.doctor_id, d.name;'),
(3, 'Which department has the highest average appointment duration?',
    'SELECT dep.name, AVG(a.duration_min) AS avg_dur FROM appointment_big a JOIN Doctor d ON d.doctor_id = a.doctor_id JOIN Department dep ON dep.dept_id = d.dept_id GROUP BY dep.dept_id, dep.name ORDER BY avg_dur DESC LIMIT 1;'),
(4, 'Show the number of appointments per patient city in the last 90 days.',
    'SELECT p.city, COUNT(*) AS appts FROM appointment_big a JOIN patient_big p ON p.patient_id = a.patient_id WHERE a.appt_date >= DATE_SUB(CURDATE(), INTERVAL 90 DAY) GROUP BY p.city;'),
(5, 'Which patients have an unpaid balance of more than 5000?',
    'SELECT p.name, SUM(b.amount - b.paid) AS balance FROM Billing b JOIN Patient p ON p.patient_id = b.patient_id GROUP BY p.patient_id, p.name HAVING SUM(b.amount - b.paid) > 5000;');

-- Run each manual query and compare with the AI query's output, e.g.
SELECT name FROM Patient WHERE blood_group = 'O+';
SELECT d.name, COUNT(*) AS completed FROM appointment_big a JOIN Doctor d ON d.doctor_id = a.doctor_id WHERE a.status = 'completed' GROUP BY d.doctor_id, d.name;
SELECT dep.name, AVG(a.duration_min) AS avg_dur FROM appointment_big a JOIN Doctor d ON d.doctor_id = a.doctor_id JOIN Department dep ON dep.dept_id = d.dept_id GROUP BY dep.dept_id, dep.name ORDER BY avg_dur DESC LIMIT 1;
SELECT p.city, COUNT(*) AS appts FROM appointment_big a JOIN patient_big p ON p.patient_id = a.patient_id WHERE a.appt_date >= DATE_SUB(CURDATE(), INTERVAL 90 DAY) GROUP BY p.city;
SELECT p.name, SUM(b.amount - b.paid) AS balance FROM Billing b JOIN Patient p ON p.patient_id = b.patient_id GROUP BY p.patient_id, p.name HAVING SUM(b.amount - b.paid) > 5000;   -- needs Exp05 (Billing)

-- Record the AI query and your classification (template - edit the text):
-- UPDATE text2sql_eval
-- SET ai_sql = '<paste ChatGPT SQL here>', error_class = 'correct', notes = 'matches manual output'
-- WHERE q_no = 1;

-- Summary after all 5 are classified
SELECT error_class, COUNT(*) AS queries
FROM   text2sql_eval
GROUP BY error_class;

SELECT ROUND(100 * SUM(error_class = 'correct') / COUNT(*), 1) AS accuracy_pct
FROM   text2sql_eval;
