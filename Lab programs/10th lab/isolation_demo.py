"""
ACID properties and isolation levels on a Hospital BILLING table (MySQL / InnoDB).

Install : pip install pymysql cryptography
Run     : python isolation_demo.py
Settings: MYSQL_HOST, MYSQL_PORT, MYSQL_USER, MYSQL_PASSWORD (or edit CONFIG)
"""
import os
import pymysql

CONFIG = {
    "host": os.getenv("MYSQL_HOST", "localhost"),
    "port": int(os.getenv("MYSQL_PORT", "3306")),
    "user": os.getenv("MYSQL_USER", "root"),
    "password": os.getenv("MYSQL_PASSWORD", "Bhanu@1213"),
}
DB = "hospital_db"
results = []  # (level, phenomenon, prevented, default behaviour)


def connect(database=DB):
    return pymysql.connect(database=database, autocommit=False, **CONFIG)


def run(conn, sql, args=None):
    with conn.cursor() as cur:
        cur.execute(sql, args)


def value(conn, sql, args=None):
    with conn.cursor() as cur:
        cur.execute(sql, args)
        return cur.fetchone()[0]


def amount(conn):
    return value(conn, "SELECT amount FROM BILLING WHERE bill_id = 1")


def count(conn, suffix=""):
    return value(conn, "SELECT COUNT(*) FROM BILLING " + suffix)


def insert_bill(conn):
    run(conn, "INSERT INTO BILLING (patient_name, amount, status) "
              "VALUES ('New Patient', 999.00, 'UNPAID')")


def setup():
    conn = connect(database=None)
    run(conn, f"CREATE DATABASE IF NOT EXISTS {DB}")
    conn.select_db(DB)
    run(conn, "DROP TABLE IF EXISTS BILLING")
    run(conn, """
        CREATE TABLE BILLING (
            bill_id      INT AUTO_INCREMENT PRIMARY KEY,
            patient_name VARCHAR(50)   NOT NULL,
            amount       DECIMAL(10,2) NOT NULL CHECK (amount >= 0),
            status       VARCHAR(10)   NOT NULL
        ) ENGINE=InnoDB
    """)
    conn.commit()
    conn.close()


def reset():
    conn = connect()
    run(conn, "TRUNCATE TABLE BILLING")
    run(conn, """
        INSERT INTO BILLING (patient_name, amount, status) VALUES
        ('Asha', 5000.00, 'UNPAID'),
        ('Ravi', 7500.00, 'PAID'),
        ('Meena', 3200.00, 'UNPAID')
    """)
    conn.commit()
    conn.close()


def sessions(level):
    """Fresh data plus two independent connections at the given level."""
    reset()
    print(f"\n{'=' * 70}\n{level}\n{'=' * 70}")
    a, b = connect(), connect()
    for conn in (a, b):
        run(conn, f"SET SESSION TRANSACTION ISOLATION LEVEL {level}")
    return a, b


def close(*conns):
    for conn in conns:
        conn.rollback()
        conn.close()


def read_uncommitted():
    a, b = sessions("READ UNCOMMITTED")
    try:
        a.begin()
        b.begin()
        before = amount(b)
        print("B reads amount:", before)

        run(a, "UPDATE BILLING SET amount = 9999 WHERE bill_id = 1")
        print("A updates amount to 9999 (NOT committed)")

        dirty = amount(b)
        print("B reads amount:", dirty, "<- before A commits")

        a.rollback()
        print("A rolls back")
        print("B reads amount:", amount(b), "<- the value 9999 never really existed")

        results.append(("READ UNCOMMITTED", "Dirty read",
                        "N" if dirty != before else "Y",
                        "MySQL allows it; PostgreSQL treats this level as READ COMMITTED"))
    finally:
        close(a, b)


def read_committed():
    a, b = sessions("READ COMMITTED")
    try:
        a.begin()
        b.begin()
        first = amount(b)
        print("B first read:", first)

        run(a, "UPDATE BILLING SET amount = 8800 WHERE bill_id = 1")
        print("A updates amount to 8800 (NOT committed)")
        uncommitted = amount(b)
        print("B reads     :", uncommitted, "<- no dirty read")

        a.commit()
        print("A commits")
        second = amount(b)
        print("B reads     :", second, "<- same transaction, new value")
        print(f"Value change seen by B: {first} -> {second}")

        results.append(("READ COMMITTED", "Dirty read",
                        "Y" if uncommitted == first else "N",
                        "Default in PostgreSQL, not in MySQL"))
        results.append(("READ COMMITTED", "Non-repeatable read",
                        "Y" if first == second else "N",
                        "Both MySQL and PostgreSQL allow it at this level"))
    finally:
        close(a, b)


def repeatable_read():
    a, b = sessions("REPEATABLE READ")
    try:
        a.begin()
        first = count(a)
        print("A COUNT (plain SELECT)  :", first)

        b.begin()
        insert_bill(b)
        b.commit()
        print("B inserts a bill and commits")

        snapshot = count(a)
        print("A COUNT (plain SELECT)  :", snapshot, "<- snapshot read, no phantom")

        current = count(a, "FOR SHARE")
        print("A COUNT (... FOR SHARE) :", current, "<- locking read, phantom appears")

        results.append(("REPEATABLE READ", "Phantom read (plain SELECT)",
                        "Y" if snapshot == first else "N",
                        "MySQL default (snapshot); PostgreSQL also prevents it"))
        results.append(("REPEATABLE READ", "Phantom read (locking read)",
                        "Y" if current == first else "N",
                        "MySQL reads latest committed rows; PostgreSQL keeps its snapshot"))
    finally:
        close(a, b)


def serializable():
    a, b = sessions("SERIALIZABLE")
    try:
        run(b, "SET SESSION innodb_lock_wait_timeout = 3")
        a.begin()
        first = count(a)  # InnoDB turns this into a locking read
        print("A COUNT:", first)

        b.begin()
        print("B tries to insert (waits up to 3 seconds)...")
        try:
            insert_bill(b)
            b.commit()
            print("B inserted and committed")
        except pymysql.err.OperationalError as e:
            if e.args[0] != 1205:  # 1205 = lock wait timeout
                raise
            b.rollback()
            print("B is BLOCKED by A's locks:", e.args[1])

        second = count(a)
        print("A COUNT:", second, "<- unchanged")
        a.commit()
        print("A commits and releases its locks")

        b.begin()
        insert_bill(b)
        b.commit()
        print("B retries: insert succeeds. New COUNT:", count(a))

        results.append(("SERIALIZABLE", "Phantom read",
                        "Y" if first == second else "N",
                        "MySQL blocks the writer; PostgreSQL uses SSI and may abort one"))
    finally:
        close(a, b)


def print_summary():
    headers = ("Isolation level", "Phenomenon", "Prevented",
               "MySQL / PostgreSQL default behaviour")
    rows = [headers] + results
    widths = [max(len(row[i]) for row in rows) for i in range(4)]
    line = "+" + "+".join("-" * (w + 2) for w in widths) + "+"

    def fmt(row):
        return "| " + " | ".join(c.ljust(w) for c, w in zip(row, widths)) + " |"

    print("\n(e) SUMMARY")
    print(line, fmt(headers), line, sep="\n")
    for row in results:
        print(fmt(row))
    print(line)
    print("Default level: MySQL = REPEATABLE READ, PostgreSQL = READ COMMITTED")


if __name__ == "__main__":
    setup()
    read_uncommitted()
    read_committed()
    repeatable_read()
    serializable()
    print_summary()
