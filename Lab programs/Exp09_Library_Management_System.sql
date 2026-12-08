-- =====================================================================
-- EXPERIMENT 9 : Schema Design Mini-Project - Library Management System
-- Database     : MySQL 8.0.16+   (database: library_db)
-- Contents     : (a) ER notes   (b) ER-to-relational mapping   (c) BCNF verification
--                (d) implementation with constraints + 20 or more rows per table
--                (e) 5 analytical queries
-- Sample ISBNs are fictitious (sequential) - replace with real ones if required.
-- =====================================================================

-- =====================================================================
-- (a) ER DIAGRAM NOTES  (draw in draw.io with exactly these relationships)
--   Entities : Member, Book, LibraryBranch, BookCopy, Loan
--   LibraryBranch  1 ---- N  BookCopy   HOLDS        BookCopy : TOTAL,   Branch : PARTIAL
--   Book           1 ---- N  BookCopy   HAS_COPY     BookCopy : TOTAL,   Book   : TOTAL (>= 1 copy)
--   BookCopy       1 ---- N  Loan       LENT_IN      Loan     : TOTAL,   Copy   : PARTIAL
--   Member         1 ---- N  Loan       BORROWS      Loan     : TOTAL,   Member : PARTIAL
--   (Member - BookCopy is M:N and is resolved by the Loan relation.)
--
-- (b) ER-TO-RELATIONAL MAPPING
--   Strong entities  -> Member, Book, LibraryBranch, BookCopy, Loan (own primary keys)
--   1:N relationships -> foreign key on the N side:
--        BookCopy.isbn -> Book,  BookCopy.branch_id -> LibraryBranch,
--        Loan.copy_id -> BookCopy,  Loan.member_id -> Member
--   M:N Member-BookCopy -> relation Loan (with attributes issue_date, due_date,
--        return_date, fine)
--   No multivalued attributes, no weak entities, no n-ary relationships.
--
-- (c) NORMALIZATION CHECK (every determinant must be a superkey -> BCNF)
--   Member        : member_id -> name, email, phone, membership_type, join_date
--                   email     -> member_id (email is UNIQUE = candidate key)
--                   determinants: member_id, email  (both keys)                 BCNF
--   Book          : isbn -> title, author, publisher, pub_year, genre, total_copies
--                   determinant: isbn (key)                                      BCNF
--   LibraryBranch : branch_id -> name, address, city ;  (name, city) -> branch_id
--                   determinants: branch_id, (name, city)  (both keys)           BCNF
--   BookCopy      : copy_id -> isbn, branch_id, book_condition
--                   determinant: copy_id (key)                                   BCNF
--   Loan          : loan_id -> copy_id, member_id, issue_date, due_date,
--                              return_date, fine
--                   determinant: loan_id (key)                                   BCNF
--   total_copies in Book is a count of BookCopy rows; it is kept in step by the
--   triggers below (controlled redundancy for fast lookup).
-- =====================================================================

DROP DATABASE IF EXISTS library_db;
CREATE DATABASE library_db CHARACTER SET utf8mb4;
USE library_db;

-- =====================================================================
-- (d) IMPLEMENTATION
-- =====================================================================
CREATE TABLE Member (
    member_id        INT          NOT NULL AUTO_INCREMENT,
    name             VARCHAR(60)  NOT NULL,
    email            VARCHAR(80)  NOT NULL,
    phone            CHAR(10)     NOT NULL,
    membership_type  VARCHAR(10)  NOT NULL DEFAULT 'Public',
    join_date        DATE         NOT NULL,
    CONSTRAINT pk_member PRIMARY KEY (member_id),
    CONSTRAINT uq_member_email UNIQUE (email),
    CONSTRAINT chk_member_type CHECK (membership_type IN ('Student','Faculty','Public','Senior')),
    CONSTRAINT chk_member_phone CHECK (phone REGEXP '^[0-9]{10}$')
) ENGINE=InnoDB;

CREATE TABLE Book (
    isbn          CHAR(13)     NOT NULL,
    title         VARCHAR(120) NOT NULL,
    author        VARCHAR(80)  NOT NULL,
    publisher     VARCHAR(60)  NOT NULL,
    pub_year      SMALLINT     NOT NULL,
    genre         VARCHAR(20)  NOT NULL,
    total_copies  INT          NOT NULL DEFAULT 0,
    CONSTRAINT pk_book PRIMARY KEY (isbn),
    CONSTRAINT chk_book_year   CHECK (pub_year BETWEEN 1000 AND 2100),
    CONSTRAINT chk_book_copies CHECK (total_copies >= 0),
    CONSTRAINT chk_book_isbn   CHECK (isbn REGEXP '^[0-9]{13}$')
) ENGINE=InnoDB;

CREATE TABLE LibraryBranch (
    branch_id  INT          NOT NULL AUTO_INCREMENT,
    name       VARCHAR(60)  NOT NULL,
    address    VARCHAR(100) NOT NULL,
    city       VARCHAR(40)  NOT NULL,
    CONSTRAINT pk_branch PRIMARY KEY (branch_id),
    CONSTRAINT uq_branch_name_city UNIQUE (name, city)
) ENGINE=InnoDB;

CREATE TABLE BookCopy (
    copy_id         INT         NOT NULL AUTO_INCREMENT,
    isbn            CHAR(13)    NOT NULL,
    branch_id       INT         NOT NULL,
    book_condition  VARCHAR(10) NOT NULL DEFAULT 'Good',
    CONSTRAINT pk_bookcopy PRIMARY KEY (copy_id),
    CONSTRAINT chk_copy_condition CHECK (book_condition IN ('New','Good','Fair','Poor')),
    CONSTRAINT fk_copy_book   FOREIGN KEY (isbn)      REFERENCES Book (isbn)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT fk_copy_branch FOREIGN KEY (branch_id) REFERENCES LibraryBranch (branch_id)
        ON DELETE RESTRICT ON UPDATE CASCADE
) ENGINE=InnoDB;

CREATE TABLE Loan (
    loan_id      INT           NOT NULL AUTO_INCREMENT,
    copy_id      INT           NOT NULL,
    member_id    INT           NOT NULL,
    issue_date   DATE          NOT NULL,
    due_date     DATE          NOT NULL,
    return_date  DATE          NULL,                 -- NULL = not yet returned
    fine         DECIMAL(8,2)  NOT NULL DEFAULT 0,
    CONSTRAINT pk_loan PRIMARY KEY (loan_id),
    CONSTRAINT chk_loan_due    CHECK (due_date >= issue_date),
    CONSTRAINT chk_loan_return CHECK (return_date IS NULL OR return_date >= issue_date),
    CONSTRAINT chk_loan_fine   CHECK (fine >= 0),
    CONSTRAINT fk_loan_copy   FOREIGN KEY (copy_id)   REFERENCES BookCopy (copy_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT fk_loan_member FOREIGN KEY (member_id) REFERENCES Member (member_id)
        ON DELETE RESTRICT ON UPDATE CASCADE
) ENGINE=InnoDB;

CREATE INDEX idx_loan_copy   ON Loan (copy_id);
CREATE INDEX idx_loan_member ON Loan (member_id, issue_date);

-- ---------------------------------------------------------------------
-- Sample data : 22 members, 22 books, 20 branches, 45 copies, 40 loans
-- ---------------------------------------------------------------------
INSERT INTO LibraryBranch (branch_id, name, address, city) VALUES
 (1 ,'Central Library'            ,'1 MG Road'              ,'Anantapur'),
 (2 ,'Gandhi Nagar Branch'        ,'5 Gandhi Nagar'         ,'Anantapur'),
 (3 ,'Hindupur Public Library'    ,'12 Main Road'           ,'Hindupur'),
 (4 ,'Dharmavaram Branch'         ,'7 Silk Market Road'     ,'Dharmavaram'),
 (5 ,'Tadipatri Branch'           ,'3 Temple Street'        ,'Tadipatri'),
 (6 ,'Kadiri Branch'              ,'9 Bus Stand Road'       ,'Kadiri'),
 (7 ,'Guntakal Railway Library'   ,'2 Station Road'         ,'Guntakal'),
 (8 ,'Kalyandurg Branch'          ,'4 Fort Road'            ,'Kalyandurg'),
 (9 ,'Penukonda Heritage Library' ,'6 Fort Street'          ,'Penukonda'),
 (10,'Rayadurg Branch'            ,'8 Market Road'          ,'Rayadurg'),
 (11,'Gooty Branch'               ,'11 Fort Road'           ,'Gooty'),
 (12,'Uravakonda Branch'          ,'14 Hill Road'           ,'Uravakonda'),
 (13,'Madakasira Branch'          ,'3 Church Street'        ,'Madakasira'),
 (14,'Puttaparthi Branch'         ,'1 Ashram Road'          ,'Puttaparthi'),
 (15,'Kurnool City Library'       ,'20 Gandhi Road'         ,'Kurnool'),
 (16,'Kadapa City Library'        ,'18 RTC Road'            ,'Kadapa'),
 (17,'Tirupati Branch'            ,'25 Temple Road'         ,'Tirupati'),
 (18,'Nellore Branch'             ,'30 Trunk Road'          ,'Nellore'),
 (19,'Vijayawada Branch'          ,'44 Benz Circle'         ,'Vijayawada'),
 (20,'Visakhapatnam Branch'       ,'52 Beach Road'          ,'Visakhapatnam');

INSERT INTO Member (member_id, name, email, phone, membership_type, join_date) VALUES
 (1 ,'Lakshmi Devi'     ,'lakshmi.devi@example.com'   ,'9848010001','Faculty','2022-06-15'),
 (2 ,'Suresh Babu'      ,'suresh.babu@example.com'    ,'9848010002','Public' ,'2022-08-01'),
 (3 ,'Fatima Begum'     ,'fatima.begum@example.com'   ,'9848010003','Student','2023-01-10'),
 (4 ,'Venkat Naidu'     ,'venkat.naidu@example.com'   ,'9848010004','Senior' ,'2021-11-20'),
 (5 ,'Anitha Kumari'    ,'anitha.kumari@example.com'  ,'9848010005','Student','2023-07-05'),
 (6 ,'Ramana Murthy'    ,'ramana.murthy@example.com'  ,'9848010006','Senior' ,'2020-03-18'),
 (7 ,'Sandhya Rani'     ,'sandhya.rani@example.com'   ,'9848010007','Student','2024-02-14'),
 (8 ,'Mohammed Irfan'   ,'mohammed.irfan@example.com' ,'9848010008','Public' ,'2023-09-09'),
 (9 ,'Padmavathi'       ,'padmavathi@example.com'     ,'9848010009','Faculty','2021-05-30'),
 (10,'Harsha Vardhan'   ,'harsha.vardhan@example.com' ,'9848010010','Student','2024-06-01'),
 (11,'Kiran Kumar'      ,'kiran.kumar@example.com'    ,'9848010011','Public' ,'2022-12-12'),
 (12,'Swathi Reddy'     ,'swathi.reddy@example.com'   ,'9848010012','Faculty','2023-03-25'),
 (13,'Gopal Krishna'    ,'gopal.krishna@example.com'  ,'9848010013','Senior' ,'2019-10-02'),
 (14,'Meena Kumari'     ,'meena.kumari@example.com'   ,'9848010014','Student','2024-08-19'),
 (15,'Narasimha Rao'    ,'narasimha.rao@example.com'  ,'9848010015','Senior' ,'2020-07-07'),
 (16,'Divya Teja'       ,'divya.teja@example.com'     ,'9848010016','Student','2025-01-20'),
 (17,'Prakash Raj'      ,'prakash.raj@example.com'    ,'9848010017','Public' ,'2022-04-04'),
 (18,'Bhavana Sri'      ,'bhavana.sri@example.com'    ,'9848010018','Student','2025-03-11'),
 (19,'Chaitanya Varma'  ,'chaitanya.varma@example.com','9848010019','Faculty','2021-09-15'),
 (20,'Usha Rani'        ,'usha.rani@example.com'      ,'9848010020','Public' ,'2023-11-23'),
 (21,'Imran Basha'      ,'imran.basha@example.com'    ,'9848010021','Student','2025-06-02'),
 (22,'Jyothi Lakshmi'   ,'jyothi.lakshmi@example.com' ,'9848010022','Senior' ,'2020-12-28');

INSERT INTO Book (isbn, title, author, publisher, pub_year, genre) VALUES
 ('9781000000001','Database System Concepts','Abraham Silberschatz','McGraw-Hill',2019,'Technology'),
 ('9781000000002','Fundamentals of Database Systems','Ramez Elmasri','Pearson',2016,'Technology'),
 ('9781000000003','Designing Data-Intensive Applications','Martin Kleppmann','O''Reilly',2017,'Technology'),
 ('9781000000004','Wings of Fire','A. P. J. Abdul Kalam','Universities Press',1999,'Biography'),
 ('9781000000005','The Guide','R. K. Narayan','Indian Thought',1958,'Fiction'),
 ('9781000000006','Malgudi Days','R. K. Narayan','Indian Thought',1943,'Fiction'),
 ('9781000000007','A Brief History of Time','Stephen Hawking','Bantam',1988,'Science'),
 ('9781000000008','Cosmos','Carl Sagan','Random House',1980,'Science'),
 ('9781000000009','Sapiens','Yuval Noah Harari','Harper',2011,'History'),
 ('9781000000010','India After Gandhi','Ramachandra Guha','Picador',2007,'History'),
 ('9781000000011','The Discovery of India','Jawaharlal Nehru','Oxford University Press',1946,'History'),
 ('9781000000012','Atomic Habits','James Clear','Avery',2018,'Self-Help'),
 ('9781000000013','The Power of Now','Eckhart Tolle','Namaste Publishing',1997,'Self-Help'),
 ('9781000000014','Harry Potter and the Philosopher''s Stone','J. K. Rowling','Bloomsbury',1997,'Fantasy'),
 ('9781000000015','The Hobbit','J. R. R. Tolkien','Allen and Unwin',1937,'Fantasy'),
 ('9781000000016','And Then There Were None','Agatha Christie','Collins',1939,'Mystery'),
 ('9781000000017','The Hound of the Baskervilles','Arthur Conan Doyle','George Newnes',1902,'Mystery'),
 ('9781000000018','Clean Code','Robert C. Martin','Prentice Hall',2008,'Technology'),
 ('9781000000019','Introduction to Algorithms','Thomas H. Cormen','MIT Press',2009,'Technology'),
 ('9781000000020','Autobiography of a Yogi','Paramahansa Yogananda','Self-Realization Fellowship',1946,'Biography'),
 ('9781000000021','The God of Small Things','Arundhati Roy','IndiaInk',1997,'Fiction'),
 ('9781000000022','Gitanjali','Rabindranath Tagore','Macmillan',1912,'Fiction');

-- helper number table (1..100)
DROP TABLE IF EXISTS lib_seq;
CREATE TABLE lib_seq (n INT NOT NULL PRIMARY KEY);
INSERT INTO lib_seq
WITH RECURSIVE s AS (
    SELECT 1 AS n
    UNION ALL
    SELECT n + 1 FROM s WHERE n < 100
)
SELECT n FROM s;

-- 45 copies : copy n belongs to book ((n-1) mod 22)+1 and branch ((n-1) mod 20)+1
INSERT INTO BookCopy (copy_id, isbn, branch_id, book_condition)
SELECT s.n,
       bk.isbn,
       1 + MOD(s.n - 1, 20),
       ELT(1 + MOD(s.n, 4), 'New', 'Good', 'Fair', 'Poor')
FROM   lib_seq s
JOIN  (SELECT isbn, ROW_NUMBER() OVER (ORDER BY isbn) AS rn FROM Book) bk
       ON bk.rn = 1 + MOD(s.n - 1, 22)
WHERE  s.n <= 45;

-- keep Book.total_copies in step with BookCopy
UPDATE Book b
SET    b.total_copies = (SELECT COUNT(*) FROM BookCopy c WHERE c.isbn = b.isbn);

DELIMITER $$
CREATE TRIGGER trg_copy_added AFTER INSERT ON BookCopy
FOR EACH ROW
BEGIN
    UPDATE Book SET total_copies = total_copies + 1 WHERE isbn = NEW.isbn;
END$$
CREATE TRIGGER trg_copy_removed AFTER DELETE ON BookCopy
FOR EACH ROW
BEGIN
    UPDATE Book SET total_copies = total_copies - 1 WHERE isbn = OLD.isbn;
END$$
DELIMITER ;

-- 40 loans. Only copies 1..30 are ever borrowed, so copies 31..45 are "never borrowed".
-- Every 4th loan is still out (return_date NULL); returned loans are sometimes late
-- (fine = Rs 2 per late day).
INSERT INTO Loan (copy_id, member_id, issue_date, due_date, return_date, fine)
SELECT t.copy_id,
       t.member_id,
       t.issue_date,
       DATE_ADD(t.issue_date, INTERVAL 14 DAY),
       IF(MOD(t.n, 4) = 0, NULL, DATE_ADD(t.issue_date, INTERVAL (8 + MOD(t.n, 12)) DAY)),
       IF(MOD(t.n, 4) = 0, 0, GREATEST(8 + MOD(t.n, 12) - 14, 0) * 2.00)
FROM  (SELECT n,
              1 + MOD(n * 7, 30)  AS copy_id,
              1 + MOD(n * n, 17)  AS member_id,
              DATE_SUB(CURDATE(), INTERVAL (MOD(n * 9, 300) + 5) DAY) AS issue_date
       FROM   lib_seq
       WHERE  n <= 40) t;

DROP TABLE lib_seq;

-- row counts
SELECT 'Member' AS tbl, COUNT(*) AS total_rows FROM Member UNION ALL
SELECT 'Book', COUNT(*) FROM Book UNION ALL
SELECT 'LibraryBranch', COUNT(*) FROM LibraryBranch UNION ALL
SELECT 'BookCopy', COUNT(*) FROM BookCopy UNION ALL
SELECT 'Loan', COUNT(*) FROM Loan;

-- consistency check of the controlled redundancy (must return 0 rows)
SELECT b.isbn, b.total_copies, COUNT(c.copy_id) AS actual_copies
FROM   Book b LEFT JOIN BookCopy c ON c.isbn = b.isbn
GROUP BY b.isbn, b.total_copies
HAVING b.total_copies <> COUNT(c.copy_id);

-- =====================================================================
-- (e) 5 ANALYTICAL QUERIES
-- =====================================================================

-- Q1. Books currently overdue, per branch
SELECT br.branch_id,
       br.name                                 AS branch,
       COUNT(*)                                AS overdue_books,
       MAX(DATEDIFF(CURDATE(), l.due_date))    AS max_days_overdue
FROM   Loan l
JOIN   BookCopy      c  ON c.copy_id   = l.copy_id
JOIN   LibraryBranch br ON br.branch_id = c.branch_id
WHERE  l.return_date IS NULL
  AND  l.due_date < CURDATE()
GROUP BY br.branch_id, br.name
ORDER BY overdue_books DESC, br.name;

-- Q2. Members with the most loans this year (ties share the same rank)
SELECT m.member_id,
       m.name,
       COUNT(*)                                  AS loans_this_year,
       RANK() OVER (ORDER BY COUNT(*) DESC)      AS loan_rank
FROM   Loan l
JOIN   Member m ON m.member_id = l.member_id
WHERE  l.issue_date >= MAKEDATE(YEAR(CURDATE()), 1)
GROUP BY m.member_id, m.name
ORDER BY loans_this_year DESC, m.name
LIMIT 5;

-- Q3. Most borrowed genre (all genres tied for first place are returned)
SELECT t.genre, t.times_borrowed
FROM  (SELECT b.genre,
              COUNT(*)                              AS times_borrowed,
              RANK() OVER (ORDER BY COUNT(*) DESC)  AS genre_rank
       FROM   Loan l
       JOIN   BookCopy c ON c.copy_id = l.copy_id
       JOIN   Book     b ON b.isbn    = c.isbn
       GROUP BY b.genre) t
WHERE t.genre_rank = 1;

-- Q4. Branches with the highest fine revenue
SELECT br.branch_id,
       br.name                 AS branch,
       SUM(l.fine)             AS fine_revenue,
       COUNT(CASE WHEN l.fine > 0 THEN 1 END) AS late_returns
FROM   Loan l
JOIN   BookCopy      c  ON c.copy_id    = l.copy_id
JOIN   LibraryBranch br ON br.branch_id = c.branch_id
GROUP BY br.branch_id, br.name
HAVING SUM(l.fine) > 0
ORDER BY fine_revenue DESC
LIMIT 5;

-- Q5. Copies that have never been borrowed
SELECT c.copy_id, b.title, br.name AS branch, c.book_condition
FROM   BookCopy c
JOIN   Book          b  ON b.isbn       = c.isbn
JOIN   LibraryBranch br ON br.branch_id = c.branch_id
LEFT JOIN Loan l        ON l.copy_id    = c.copy_id
WHERE  l.loan_id IS NULL
ORDER BY c.copy_id;

-- =====================================================================
-- Constraint tests (each EXPECTED TO FAIL - run one by one)
-- =====================================================================
-- invalid membership type  -> ERROR 3819 chk_member_type
-- INSERT INTO Member (name,email,phone,membership_type,join_date)
--   VALUES ('X','x@example.com','9999999999','Gold',CURDATE());
-- duplicate e-mail         -> ERROR 1062 Duplicate entry ... for key 'member.uq_member_email'
-- INSERT INTO Member (name,email,phone,membership_type,join_date)
--   VALUES ('Y','lakshmi.devi@example.com','9999999998','Public',CURDATE());
-- return date before issue -> ERROR 3819 chk_loan_return
-- INSERT INTO Loan (copy_id,member_id,issue_date,due_date,return_date)
--   VALUES (1,1,CURDATE(),DATE_ADD(CURDATE(),INTERVAL 14 DAY),DATE_SUB(CURDATE(),INTERVAL 1 DAY));
-- orphan foreign key       -> ERROR 1452
-- INSERT INTO BookCopy (isbn,branch_id) VALUES ('9789999999999',1);
