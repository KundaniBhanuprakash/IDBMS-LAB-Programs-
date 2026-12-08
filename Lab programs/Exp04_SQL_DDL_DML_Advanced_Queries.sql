-- =====================================================================
-- EXPERIMENT 4 : SQL - DDL, DML and Advanced Queries
-- Database     : hospital_db  (created by Exp02_ER_to_Relational_Schema.sql)
-- Requires     : MySQL 8.0.16+.  RUN Exp02 FIRST.
-- =====================================================================
USE hospital_db;

-- =====================================================================
-- (a) DDL
-- =====================================================================

-- (a1) Add emergency_contact column to Patient
ALTER TABLE Patient
    ADD COLUMN emergency_contact CHAR(10) NULL AFTER phone,
    ADD CONSTRAINT chk_patient_emergency
        CHECK (emergency_contact IS NULL OR emergency_contact REGEXP '^[0-9]{10}$');

UPDATE Patient SET emergency_contact = '9000000001' WHERE patient_id = 1;
UPDATE Patient SET emergency_contact = '9000000002' WHERE patient_id = 2;

-- (a2) Appointment date cannot be in the past.
-- NOTE: MySQL does NOT allow CURDATE()/NOW() inside a CHECK constraint
-- (non-deterministic function, error 3814), so the rule is enforced with
-- BEFORE INSERT / BEFORE UPDATE triggers.
DELIMITER $$
CREATE TRIGGER trg_appt_no_past_insert
BEFORE INSERT ON Appointment
FOR EACH ROW
BEGIN
    IF NEW.appt_date < CURDATE() THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Appointment date cannot be in the past';
    END IF;
END$$

CREATE TRIGGER trg_appt_no_past_update
BEFORE UPDATE ON Appointment
FOR EACH ROW
BEGIN
    -- only block when the DATE is being changed to a past date,
    -- so that status updates on old appointments still work
    IF NEW.appt_date <> OLD.appt_date AND NEW.appt_date < CURDATE() THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Appointment date cannot be moved to the past';
    END IF;
END$$
DELIMITER ;

-- (a3) Index on doctor_id of Appointment
CREATE INDEX idx_appt_doctor ON Appointment (doctor_id);

SHOW INDEX FROM Appointment;

-- Test (EXPECTED TO FAIL):
-- INSERT INTO Appointment (patient_id, doctor_id, appt_date, appt_time)
-- VALUES (1, 9, '2020-01-01', '10:00:00');
-- ERROR 1644 (45000): Appointment date cannot be in the past

-- =====================================================================
-- (b) DML
-- =====================================================================
SET SQL_SAFE_UPDATES = 0;     -- allow UPDATE/DELETE without a key column in WHERE

-- (b1) UPDATE: pending -> confirmed for a specific doctor (doctor_id = 1)
SELECT appointment_id, doctor_id, status FROM Appointment WHERE doctor_id = 1;   -- before
UPDATE Appointment
SET    status = 'confirmed'
WHERE  doctor_id = 1
  AND  status = 'pending';
SELECT appointment_id, doctor_id, status FROM Appointment WHERE doctor_id = 1;   -- after

-- (b2) DELETE: appointments older than 1 year
--      (their prescriptions are removed automatically by ON DELETE CASCADE)
SELECT COUNT(*) AS old_appointments
FROM   Appointment
WHERE  appt_date < DATE_SUB(CURDATE(), INTERVAL 1 YEAR);

DELETE FROM Appointment
WHERE  appt_date < DATE_SUB(CURDATE(), INTERVAL 1 YEAR);

SELECT COUNT(*) AS remaining_appointments FROM Appointment;

-- (b3) INSERT 5 new prescriptions; patient_id is fetched by name with a subquery.
--      Each patient's most recent COMPLETED appointment receives prescription_no = 3.
INSERT INTO Prescription (appointment_id, prescription_no, medicines, dosage)
SELECT a.appointment_id, 3, 'Vitamin D3', '60000 IU weekly'
FROM   Appointment a
WHERE  a.patient_id = (SELECT patient_id FROM Patient WHERE name = 'Lakshmi Devi')
  AND  a.status = 'completed'
ORDER BY a.appt_date DESC LIMIT 1;

INSERT INTO Prescription (appointment_id, prescription_no, medicines, dosage)
SELECT a.appointment_id, 3, 'Paracetamol', '500 mg SOS'
FROM   Appointment a
WHERE  a.patient_id = (SELECT patient_id FROM Patient WHERE name = 'Venkat Naidu')
  AND  a.status = 'completed'
ORDER BY a.appt_date DESC LIMIT 1;

INSERT INTO Prescription (appointment_id, prescription_no, medicines, dosage)
SELECT a.appointment_id, 3, 'Calcium', '500 mg once daily'
FROM   Appointment a
WHERE  a.patient_id = (SELECT patient_id FROM Patient WHERE name = 'Anitha Kumari')
  AND  a.status = 'completed'
ORDER BY a.appt_date DESC LIMIT 1;

INSERT INTO Prescription (appointment_id, prescription_no, medicines, dosage)
SELECT a.appointment_id, 3, 'Paracetamol', '650 mg twice daily'
FROM   Appointment a
WHERE  a.patient_id = (SELECT patient_id FROM Patient WHERE name = 'Sandhya Rani')
  AND  a.status = 'completed'
ORDER BY a.appt_date DESC LIMIT 1;

INSERT INTO Prescription (appointment_id, prescription_no, medicines, dosage)
SELECT a.appointment_id, 3, 'Pantoprazole', '40 mg before breakfast'
FROM   Appointment a
WHERE  a.patient_id = (SELECT patient_id FROM Patient WHERE name = 'Padmavathi')
  AND  a.status = 'completed'
ORDER BY a.appt_date DESC LIMIT 1;

SELECT * FROM Prescription WHERE prescription_no = 3;

-- =====================================================================
-- (c) DQL - 8 queries
-- =====================================================================

-- Q1. All patients with their assigned doctor and department
--     (INNER JOIN across 4 tables)
SELECT DISTINCT p.patient_id, p.name AS patient, d.name AS doctor, dep.name AS department
FROM   Patient     p
JOIN   Appointment a   ON a.patient_id = p.patient_id
JOIN   Doctor      d   ON d.doctor_id  = a.doctor_id
JOIN   Department  dep ON dep.dept_id  = d.dept_id
ORDER BY p.patient_id;

-- Q2. Doctors with NO appointments this month (LEFT JOIN + IS NULL)
SELECT d.doctor_id, d.name, d.specialization
FROM   Doctor d
LEFT JOIN Appointment a
       ON  a.doctor_id = d.doctor_id
       AND a.appt_date >= DATE_FORMAT(CURDATE(), '%Y-%m-01')
       AND a.appt_date <  DATE_ADD(DATE_FORMAT(CURDATE(), '%Y-%m-01'), INTERVAL 1 MONTH)
WHERE  a.appointment_id IS NULL;

-- Q3. Appointments per doctor sorted by count (GROUP BY, HAVING, ORDER BY)
SELECT d.doctor_id, d.name, COUNT(*) AS total_appointments
FROM   Doctor d
JOIN   Appointment a ON a.doctor_id = d.doctor_id
GROUP BY d.doctor_id, d.name
HAVING COUNT(*) >= 2
ORDER BY total_appointments DESC, d.name;

-- Q4. Most prescribed medicine (GROUP BY + MAX)
SELECT t.medicines, t.times_prescribed
FROM  (SELECT medicines, COUNT(*) AS times_prescribed
       FROM   Prescription
       GROUP BY medicines) t
WHERE t.times_prescribed = (SELECT MAX(c.cnt)
                            FROM  (SELECT COUNT(*) AS cnt
                                   FROM   Prescription
                                   GROUP BY medicines) c);

-- Q5. Average appointment duration per department
SELECT dep.name AS department,
       ROUND(AVG(a.duration_min), 2) AS avg_duration_min,
       COUNT(*)                      AS appointments
FROM   Appointment a
JOIN   Doctor      d   ON d.doctor_id = a.doctor_id
JOIN   Department  dep ON dep.dept_id = d.dept_id
GROUP BY dep.dept_id, dep.name
ORDER BY avg_duration_min DESC;

-- Q6. Patients who visited more than one department
SELECT p.patient_id, p.name,
       COUNT(DISTINCT d.dept_id) AS departments_visited
FROM   Patient p
JOIN   Appointment a ON a.patient_id = p.patient_id
JOIN   Doctor      d ON d.doctor_id  = a.doctor_id
GROUP BY p.patient_id, p.name
HAVING COUNT(DISTINCT d.dept_id) > 1;

-- Q7. Duplicate phone numbers in Patient
SELECT phone, COUNT(*) AS patients_sharing,
       GROUP_CONCAT(name ORDER BY name SEPARATOR ', ') AS patient_names
FROM   Patient
GROUP BY phone
HAVING COUNT(*) > 1;

-- Q8. Top 3 wards by occupancy percentage (current admissions / capacity)
SELECT w.ward_no, w.type, w.capacity,
       COUNT(a.admission_id)                                  AS occupied,
       ROUND(COUNT(a.admission_id) * 100.0 / w.capacity, 2)   AS occupancy_pct
FROM   Ward w
LEFT JOIN Admission a
       ON a.ward_no = w.ward_no AND a.discharge_date IS NULL
GROUP BY w.ward_no, w.type, w.capacity
ORDER BY occupancy_pct DESC
LIMIT 3;

SET SQL_SAFE_UPDATES = 1;
