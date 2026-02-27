# Module 10 -- Transactions and Concurrency

PostgreSQL uses **Multi-Version Concurrency Control (MVCC)** to let multiple
transactions work simultaneously without stepping on each other. Readers never
block writers, and writers never block readers.

> **Reference:** <https://www.postgresql.org/docs/18/mvcc.html>

---

## 1. MVCC in a Nutshell

Every SQL statement sees a **snapshot** of the database -- a frozen-in-time view
of committed data. Instead of locking rows while reading, PostgreSQL keeps
multiple versions of each row and shows each transaction only the versions it is
allowed to see.

Benefits:
- **No read/write conflicts:** `SELECT` never blocks `UPDATE`, and vice-versa
- **Consistent reads:** each query sees a coherent state, even during heavy writes
- **High concurrency:** far less lock contention than traditional lock-based systems

The trade-off is **dead tuples**: old row versions accumulate and must be cleaned
up by `VACUUM` (covered in Module 15).

---

## 2. Transaction Basics

```sql
-- Explicit transaction
BEGIN;
UPDATE accounts SET balance = balance - 100 WHERE id = 1;
UPDATE accounts SET balance = balance + 100 WHERE id = 2;
COMMIT;

-- Rollback on error
BEGIN;
INSERT INTO orders (...) VALUES (...);
-- something goes wrong
ROLLBACK;
```

Every statement outside an explicit `BEGIN`/`COMMIT` block runs in its own
implicit transaction (autocommit).

### Savepoints

Savepoints let you undo part of a transaction without aborting the whole thing:

```sql
BEGIN;
INSERT INTO orders (...) VALUES (...);

SAVEPOINT sp1;
UPDATE products SET stock = stock - 1 WHERE id = 99;
-- oops, wrong product
ROLLBACK TO sp1;

-- continue the transaction
UPDATE products SET stock = stock - 1 WHERE id = 42;
COMMIT;
```

---

## 3. Isolation Levels

The isolation level controls what a transaction can see when other transactions
are running concurrently.

### Phenomena the SQL standard defines

| Phenomenon | Description |
|---|---|
| Dirty read | See uncommitted data from another transaction |
| Nonrepeatable read | Re-read a row and find it changed (committed by another) |
| Phantom read | Re-run a query and get different rows (committed by another) |
| Serialization anomaly | Concurrent results impossible under any serial ordering |

### PostgreSQL isolation levels

| Level | Dirty Read | Nonrepeatable Read | Phantom Read | Serialization Anomaly |
|---|:---:|:---:|:---:|:---:|
| **Read Committed** (default) | No | Possible | Possible | Possible |
| **Repeatable Read** | No | No | No* | Possible |
| **Serializable** | No | No | No | No |

\* PostgreSQL's Repeatable Read also prevents phantoms -- stronger than the
SQL standard requires.

`READ UNCOMMITTED` is accepted syntactically but behaves identically to
Read Committed.

### Setting the isolation level

```sql
-- At transaction start
BEGIN TRANSACTION ISOLATION LEVEL REPEATABLE READ;

-- Or after BEGIN but before the first query
BEGIN;
SET TRANSACTION ISOLATION LEVEL SERIALIZABLE;
```

---

### 3.1 Read Committed (Default)

Each **statement** sees a fresh snapshot of all committed data:

```sql
BEGIN;
SELECT balance FROM accounts WHERE id = 1;  -- sees 1000
-- another session commits: UPDATE accounts SET balance = 500 WHERE id = 1;
SELECT balance FROM accounts WHERE id = 1;  -- sees 500 (new snapshot!)
COMMIT;
```

**UPDATE behaviour:** if a target row was modified by a concurrent transaction,
the current transaction **waits** for it to commit or roll back, then re-evaluates
the `WHERE` clause on the updated row.

Read Committed is safe and simple. It is the right choice for most applications.

---

### 3.2 Repeatable Read

The snapshot is taken at the **first query** of the transaction. All subsequent
queries see the same data:

```sql
BEGIN TRANSACTION ISOLATION LEVEL REPEATABLE READ;
SELECT balance FROM accounts WHERE id = 1;  -- sees 1000
-- another session commits: UPDATE accounts SET balance = 500 WHERE id = 1;
SELECT balance FROM accounts WHERE id = 1;  -- still sees 1000
COMMIT;
```

If another transaction modifies a row you try to update, PostgreSQL aborts your
transaction:

```
ERROR: could not serialize access due to concurrent update
```

Your application must **retry the entire transaction**.

---

### 3.3 Serializable

The strictest level. PostgreSQL uses **Serializable Snapshot Isolation (SSI)** to
detect when concurrent transactions would produce results impossible under any
serial ordering.

```sql
-- Transaction A
BEGIN ISOLATION LEVEL SERIALIZABLE;
SELECT SUM(value) FROM mytab WHERE class = 1;  -- 30
INSERT INTO mytab VALUES (2, 30);
COMMIT;

-- Transaction B (concurrent)
BEGIN ISOLATION LEVEL SERIALIZABLE;
SELECT SUM(value) FROM mytab WHERE class = 2;  -- 300
INSERT INTO mytab VALUES (1, 300);
COMMIT;  -- ERROR: could not serialize access
```

No serial ordering of A and B could produce both results, so PostgreSQL aborts
one of them.

**Tips for Serializable:**
- Declare read-only transactions as `READ ONLY`
- Use `READ ONLY DEFERRABLE` for long-running reports (waits briefly, then runs
  with no risk of serialization failure)
- Always implement retry logic
- Keep transactions short

---

## 4. Explicit Locking

MVCC handles most concurrency automatically. Explicit locks let you take manual
control when needed.

### 4.1 Table-Level Locks

PostgreSQL has 8 table-level lock modes. The most important ones:

| Lock Mode | Acquired By | Blocks |
|---|---|---|
| `ACCESS SHARE` | `SELECT` | Only `ACCESS EXCLUSIVE` |
| `ROW SHARE` | `SELECT FOR UPDATE/SHARE` | `EXCLUSIVE`, `ACCESS EXCLUSIVE` |
| `ROW EXCLUSIVE` | `INSERT`, `UPDATE`, `DELETE` | `SHARE` and above |
| `SHARE` | `CREATE INDEX` (non-concurrent) | `ROW EXCLUSIVE` and above |
| `ACCESS EXCLUSIVE` | `DROP`, `TRUNCATE`, `VACUUM FULL`, `ALTER TABLE` | Everything |

Key insight: `ACCESS EXCLUSIVE` is the **only** lock that blocks `SELECT`.

```sql
-- Explicitly lock a table (defaults to ACCESS EXCLUSIVE)
LOCK TABLE products IN SHARE MODE;

-- With NOWAIT (fail immediately instead of waiting)
LOCK TABLE products IN SHARE MODE NOWAIT;
```

### 4.2 Row-Level Locks

Row-level locks do not block readers -- only other writers and lockers.

| Mode | Acquired By | Blocks |
|---|---|---|
| `FOR UPDATE` | `DELETE`, `UPDATE` on key columns | All other row locks |
| `FOR NO KEY UPDATE` | `UPDATE` on non-key columns | Everything except `FOR KEY SHARE` |
| `FOR SHARE` | Manual | `FOR UPDATE`, `FOR NO KEY UPDATE` |
| `FOR KEY SHARE` | Manual | `FOR UPDATE` only |

```sql
-- Lock specific rows
SELECT * FROM products WHERE id = 1 FOR UPDATE;

-- Skip already-locked rows (useful for job queues)
SELECT * FROM tasks WHERE status = 'pending'
ORDER BY created_at
LIMIT 1
FOR UPDATE SKIP LOCKED;

-- Fail immediately if the row is locked
SELECT * FROM products WHERE id = 1 FOR UPDATE NOWAIT;
```

`SKIP LOCKED` is extremely useful for work queues -- multiple workers can claim
tasks without blocking each other.

---

## 5. Deadlocks

A deadlock occurs when two transactions each hold a lock the other needs:

```sql
-- Transaction 1                   -- Transaction 2
BEGIN;                              BEGIN;
UPDATE accounts SET ...             UPDATE accounts SET ...
  WHERE id = 1;                       WHERE id = 2;
-- holds lock on row 1              -- holds lock on row 2

UPDATE accounts SET ...             UPDATE accounts SET ...
  WHERE id = 2;                       WHERE id = 1;
-- WAITS for Tx2                    -- WAITS for Tx1 → DEADLOCK!
```

PostgreSQL automatically detects deadlocks and aborts one of the transactions.

### Prevention strategies

1. **Consistent ordering:** always lock objects in the same order (e.g., by ID)
2. **Keep transactions short:** less time holding locks = fewer conflicts
3. **Retry logic:** handle deadlock errors and retry the transaction
4. **Acquire strictest lock first:** if you need both SHARE and EXCLUSIVE on
   different tables, take EXCLUSIVE first

---

## 6. Advisory Locks

Advisory locks are application-defined -- PostgreSQL does not enforce them.
They are useful for coordinating outside-of-table logic.

### Session-level vs. Transaction-level

| Property | Session-level | Transaction-level |
|---|---|---|
| Released | Explicitly or at session end | At transaction end |
| Survives rollback | Yes | No |
| Functions | `pg_advisory_lock()` | `pg_advisory_xact_lock()` |

```sql
-- Session-level: blocks until acquired
SELECT pg_advisory_lock(12345);
-- ... do exclusive work ...
SELECT pg_advisory_unlock(12345);

-- Transaction-level: auto-released at COMMIT/ROLLBACK
BEGIN;
SELECT pg_advisory_xact_lock(12345);
-- ... do exclusive work ...
COMMIT;  -- lock released automatically

-- Non-blocking: returns true/false
SELECT pg_try_advisory_lock(12345);
```

### Two-key variant

```sql
-- Use two INT keys for more structured locking
-- e.g., (table_oid, row_id)
SELECT pg_advisory_lock(42, 100);
```

### Common use cases

- **Singleton jobs:** ensure only one instance of a cron job runs
- **Distributed locking:** coordinate between application servers
- **Rate limiting:** control concurrent access to an external resource

**Performance advantage:** advisory locks live in shared memory, produce no
table bloat, and need no `VACUUM`.

---

## 7. Monitoring Locks

```sql
-- See all current locks
SELECT
    pid,
    locktype,
    relation::regclass,
    mode,
    granted,
    waitstart
FROM pg_locks
WHERE NOT pid = pg_backend_pid()
ORDER BY pid;

-- Find blocked queries
SELECT
    blocked.pid     AS blocked_pid,
    blocked.query   AS blocked_query,
    blocking.pid    AS blocking_pid,
    blocking.query  AS blocking_query
FROM pg_stat_activity blocked
JOIN pg_locks bl ON bl.pid = blocked.pid AND NOT bl.granted
JOIN pg_locks kl ON kl.locktype = bl.locktype
    AND kl.database IS NOT DISTINCT FROM bl.database
    AND kl.relation IS NOT DISTINCT FROM bl.relation
    AND kl.page IS NOT DISTINCT FROM bl.page
    AND kl.tuple IS NOT DISTINCT FROM bl.tuple
    AND kl.transactionid IS NOT DISTINCT FROM bl.transactionid
    AND kl.pid != bl.pid
    AND kl.granted
JOIN pg_stat_activity blocking ON blocking.pid = kl.pid
WHERE blocked.wait_event_type = 'Lock';
```

### Useful GUCs

| Parameter | Default | Purpose |
|---|---|---|
| `lock_timeout` | `0` (off) | Max time to wait for a lock |
| `deadlock_timeout` | `1s` | How long before checking for deadlocks |
| `idle_in_transaction_session_timeout` | `0` (off) | Kill idle-in-transaction sessions |
| `statement_timeout` | `0` (off) | Max time for any statement |

```sql
-- Set a lock timeout for the current session
SET lock_timeout = '5s';

-- Set statement timeout
SET statement_timeout = '30s';
```

---

## Summary

| Concept | Key takeaway |
|---------|-------------|
| MVCC | Readers never block writers; old versions cleaned by VACUUM |
| Read Committed | Default; each statement sees latest committed data |
| Repeatable Read | Snapshot at first query; retry on concurrent update |
| Serializable | SSI detects anomalies; always implement retry logic |
| Table locks | 8 modes; only ACCESS EXCLUSIVE blocks SELECT |
| Row locks | 4 modes; `SKIP LOCKED` great for queues |
| Deadlocks | Auto-detected; prevent by consistent lock ordering |
| Advisory locks | App-defined; session or transaction scoped; in-memory |
| `pg_locks` | Monitor all current locks in the system |

---

## Further Reading

- [PostgreSQL 18 -- MVCC Introduction](https://www.postgresql.org/docs/18/mvcc-intro.html)
- [PostgreSQL 18 -- Transaction Isolation](https://www.postgresql.org/docs/18/transaction-iso.html)
- [PostgreSQL 18 -- Explicit Locking](https://www.postgresql.org/docs/18/explicit-locking.html)
- [PostgreSQL 18 -- Advisory Lock Functions](https://www.postgresql.org/docs/18/functions-admin.html#FUNCTIONS-ADVISORY-LOCKS)
- [PostgreSQL 18 -- LOCK](https://www.postgresql.org/docs/18/sql-lock.html)
