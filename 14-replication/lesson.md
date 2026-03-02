# Module 14 -- Replication

Replication keeps copies of your data on multiple servers for **high
availability** (failover) and **read scaling** (offload SELECT queries).
PostgreSQL offers two replication families: **physical (streaming)** and
**logical**.

> **References:**
> - Streaming replication: <https://www.postgresql.org/docs/18/warm-standby.html>
> - Logical replication: <https://www.postgresql.org/docs/18/logical-replication.html>

---

## 1. Physical vs Logical Replication

| Feature | Physical (Streaming) | Logical |
|---------|---------------------|---------|
| Unit of replication | WAL bytes (byte-for-byte copy) | Row changes (INSERT/UPDATE/DELETE) |
| Granularity | Entire cluster | Per-table, per-schema, or per-database |
| Replica is writable? | No (read-only hot standby) | Yes (subscriber is a normal database) |
| Cross-version? | Same major version only | Different major versions OK |
| Cross-platform? | Same platform | Any platform |
| Use case | HA / failover / read replicas | Selective replication, migration, consolidation |

---

## 2. Streaming Replication (Physical)

The primary continuously streams WAL records to one or more standbys over a
TCP connection. The standby replays the WAL to maintain an identical copy.

### 2.1 Architecture

```
Primary                        Standby
┌──────────┐    WAL stream    ┌──────────┐
│ walsender │ ──────────────▶ │walreceiver│
│           │                 │           │
│  writes   │                 │  replays  │
└──────────┘                  └──────────┘
```

- **walsender** (primary): sends WAL records over the network.
- **walreceiver** (standby): receives and writes them to local WAL, then
  replays them.
- Default latency: ~1 second (asynchronous).

### 2.2 Setting Up the Primary

```ini
# postgresql.conf
wal_level = replica               # minimum for streaming replication
max_wal_senders = 10              # max concurrent replication connections
max_replication_slots = 10        # retain WAL for slow standbys
wal_keep_size = 1GB               # alternative: retain WAL segments
listen_addresses = '*'
```

Authentication for replication connections:

```
# pg_hba.conf
host    replication     replicator    192.168.1.0/24    scram-sha-256
```

Create a dedicated replication role:

```sql
CREATE ROLE replicator LOGIN REPLICATION PASSWORD 'strongpw';
```

Create a replication slot (prevents WAL from being recycled before the
standby consumes it):

```sql
SELECT pg_create_physical_replication_slot('standby1_slot');
```

### 2.3 Bootstrapping the Standby with pg_basebackup

`pg_basebackup` takes a consistent snapshot of the primary:

```bash
pg_basebackup \
  -h primary_host \
  -U replicator \
  -D /var/lib/postgresql/data \
  -Fp \            # plain format
  -Xs \            # stream WAL during backup
  -R               # automatically create standby.signal + primary_conninfo
```

The `-R` flag creates:
- `standby.signal` -- tells PostgreSQL to start in standby mode.
- Appends `primary_conninfo` to `postgresql.auto.conf`.

### 2.4 Standby Configuration

If you didn't use `-R`, configure manually:

```bash
touch /path/to/data/standby.signal
```

```ini
# postgresql.conf on standby
primary_conninfo = 'host=primary_host port=5432 user=replicator password=strongpw'
primary_slot_name = 'standby1_slot'
hot_standby = on              # allow read-only queries (default)
```

Start the standby and it will connect to the primary and begin streaming.

### 2.5 Hot Standby (Read-Only Queries)

With `hot_standby = on` (default), clients can connect to the standby and
run read-only queries:

```sql
-- On standby: reads work
SELECT count(*) FROM orders;

-- On standby: writes fail
INSERT INTO orders (...) VALUES (...);
-- ERROR: cannot execute INSERT in a read-only transaction
```

Parameters that control conflict handling on the standby:

| Parameter | Default | Purpose |
|-----------|---------|---------|
| `max_standby_streaming_delay` | 30s | Cancel standby queries that block replay |
| `hot_standby_feedback` | off | Tell primary not to vacuum rows needed by standby queries |

### 2.6 Replication Slots

Slots prevent the primary from removing WAL segments before the standby has
consumed them:

```sql
-- Create
SELECT pg_create_physical_replication_slot('standby1_slot');

-- List
SELECT slot_name, slot_type, active FROM pg_replication_slots;

-- Drop (when standby is decommissioned)
SELECT pg_drop_replication_slot('standby1_slot');
```

> **Warning:** a slot for a dead standby will cause `pg_wal` to grow
> indefinitely. Use `max_slot_wal_keep_size` to cap it:
>
> ```ini
> max_slot_wal_keep_size = 10GB
> ```

---

## 3. Synchronous Replication

By default, streaming replication is **asynchronous** -- the primary commits
without waiting for the standby. For zero data loss, enable **synchronous
replication**.

### 3.1 Configuration

On the primary:

```ini
synchronous_commit = on                         # wait for standby ACK
synchronous_standby_names = 'FIRST 1 (standby1, standby2)'
```

The standby identifies itself via `application_name` in `primary_conninfo`:

```ini
# On standby
primary_conninfo = '... application_name=standby1'
```

### 3.2 Quorum Mode

Wait for **any N** of the listed standbys instead of the first N:

```ini
synchronous_standby_names = 'ANY 2 (standby1, standby2, standby3)'
```

### 3.3 synchronous_commit Levels

| Level | Primary durable | Standby durable | Standby queryable |
|-------|:-:|:-:|:-:|
| `off` | | | |
| `local` | Yes | | |
| `remote_write` | Yes | OS-level | |
| `on` | Yes | Disk | |
| `remote_apply` | Yes | Disk | Yes |

You can set this per-transaction:

```sql
BEGIN;
SET LOCAL synchronous_commit = off;  -- fast, less safe
INSERT INTO logs ...;
COMMIT;
```

---

## 4. Monitoring Replication

### 4.1 On the Primary

```sql
SELECT
    client_addr,
    application_name,
    state,                -- 'streaming', 'catchup', 'backup'
    sync_state,           -- 'sync', 'async', 'potential', 'quorum'
    pg_wal_lsn_diff(pg_current_wal_lsn(), replay_lsn) AS lag_bytes
FROM pg_stat_replication;
```

### 4.2 On the Standby

```sql
SELECT
    status,
    sender_host,
    pg_wal_lsn_diff(
        pg_last_wal_receive_lsn(),
        pg_last_wal_replay_lsn()
    ) AS replay_lag_bytes,
    pg_last_xact_replay_timestamp() AS last_replayed_at
FROM pg_stat_wal_receiver;
```

---

## 5. Failover

When the primary fails, promote a standby to become the new primary.

### 5.1 Promote

```bash
# Option 1: CLI
pg_ctl promote -D /path/to/standby/data

# Option 2: SQL (from a connection to the standby)
SELECT pg_promote();
```

The standby removes `standby.signal` and begins accepting writes.

### 5.2 After Failover

1. Redirect application connections to the new primary.
2. Remaining standbys need to follow the new primary (set `recovery_target_timeline = 'latest'`).
3. The old primary cannot rejoin without a fresh `pg_basebackup` (or use `pg_rewind` if possible).

> PostgreSQL does **not** include automatic failover. Use external tools like
> Patroni, pg_auto_failover, or repmgr for automated HA.

---

## 6. Logical Replication

Logical replication uses a **publish/subscribe** model. The publisher sends
row-level changes; the subscriber applies them.

### 6.1 Requirements

```ini
# On publisher
wal_level = logical       # requires restart
max_replication_slots = 10
max_wal_senders = 10
```

Tables that replicate `UPDATE`/`DELETE` need a **replica identity** (usually
the primary key):

```sql
-- Default: use primary key (works automatically if PK exists)
ALTER TABLE orders REPLICA IDENTITY DEFAULT;

-- Full row comparison (slower, for tables without PK)
ALTER TABLE orders REPLICA IDENTITY FULL;

-- Custom unique index
ALTER TABLE orders REPLICA IDENTITY USING INDEX orders_email_idx;
```

### 6.2 Create a Publication (Publisher Side)

```sql
-- Publish specific tables
CREATE PUBLICATION my_pub FOR TABLE orders, products;

-- Publish all tables in a schema
CREATE PUBLICATION schema_pub FOR TABLES IN SCHEMA public;

-- Publish all tables in the database
CREATE PUBLICATION all_pub FOR ALL TABLES;

-- Publish only INSERT (no UPDATE/DELETE/TRUNCATE)
CREATE PUBLICATION insert_only FOR TABLE logs
    WITH (publish = 'insert');
```

### 6.3 Create a Subscription (Subscriber Side)

The subscriber database must already have the tables with matching schemas:

```sql
CREATE SUBSCRIPTION my_sub
    CONNECTION 'host=publisher_host port=5432 dbname=mydb user=replicator password=pw'
    PUBLICATION my_pub;
```

This:
1. Creates a replication slot on the publisher.
2. Copies existing data from published tables.
3. Starts streaming changes.

### 6.4 Managing Subscriptions

```sql
-- Pause
ALTER SUBSCRIPTION my_sub DISABLE;

-- Resume
ALTER SUBSCRIPTION my_sub ENABLE;

-- Refresh after adding tables to publication
ALTER SUBSCRIPTION my_sub REFRESH PUBLICATION;

-- Drop (also drops the replication slot on publisher)
DROP SUBSCRIPTION my_sub;
```

### 6.5 Monitoring Logical Replication

On the **publisher**:

```sql
SELECT * FROM pg_stat_replication;  -- same view as streaming
SELECT * FROM pg_replication_slots WHERE slot_type = 'logical';
```

On the **subscriber**:

```sql
SELECT * FROM pg_stat_subscription;
SELECT * FROM pg_subscription_rel;   -- per-table sync status
```

### 6.6 Key Differences and Limitations

| Aspect | Detail |
|--------|--------|
| Schema | **Not replicated.** Tables must exist on subscriber before subscribing. |
| Sequences | Not replicated. Manage separately. |
| DDL | Not replicated. Run `ALTER TABLE` on both sides manually. |
| Large objects | Not replicated. |
| Conflicts | If subscriber has conflicting data, replication stops. Resolve manually. |
| Unique constraint violations | Most common conflict type. |

---

## 7. Cascading Replication

A standby can feed WAL to downstream standbys:

```
Primary → Standby A → Standby B → Standby C
```

Configure Standby B to point to Standby A as its upstream:

```ini
# Standby B
primary_conninfo = 'host=standby_a ...'
```

This reduces load on the primary for clusters with many standbys.

---

## 8. When to Use Which

| Scenario | Method |
|----------|--------|
| HA / automatic failover | Streaming replication + Patroni |
| Read replicas (same schema) | Streaming replication (hot standby) |
| Replicate subset of tables | Logical replication |
| Cross-version migration | Logical replication |
| Data consolidation (many → one) | Logical replication |
| Disaster recovery | Streaming replication + WAL archiving |

---

## Summary

| Concept | Key Detail |
|---------|-----------|
| Enable streaming replication | `wal_level = replica`, `max_wal_senders`, `pg_basebackup -R` |
| Standby mode | `standby.signal` file + `primary_conninfo` |
| Hot standby | `hot_standby = on` (default) -- read-only queries on replica |
| Synchronous | `synchronous_standby_names`, `synchronous_commit` |
| Monitor lag | `pg_stat_replication` (primary), `pg_stat_wal_receiver` (standby) |
| Failover | `pg_promote()` or `pg_ctl promote` |
| Logical replication | `CREATE PUBLICATION` + `CREATE SUBSCRIPTION` |
| Replica identity | `ALTER TABLE ... REPLICA IDENTITY` for UPDATE/DELETE |
| Replication slots | Prevent WAL recycling; cap with `max_slot_wal_keep_size` |
