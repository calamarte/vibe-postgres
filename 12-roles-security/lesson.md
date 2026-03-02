# Module 12 -- Roles and Security

PostgreSQL's security model rests on two pillars: **roles** (who can connect
and what attributes they have) and **privileges** (what each role is allowed to
do with each object). Row-Level Security (RLS) adds a third layer -- per-row
access control.

> **References:**
> - Roles: <https://www.postgresql.org/docs/18/user-manag.html>
> - Privileges: <https://www.postgresql.org/docs/18/ddl-priv.html>
> - RLS: <https://www.postgresql.org/docs/18/ddl-rowsecurity.html>

---

## 1. Roles -- The Single Identity Concept

PostgreSQL has no separate "users" and "groups". Everything is a **role**.
A role can act as a user (has `LOGIN`), a group (other roles are members),
or both.

```sql
-- A "user" (can log in)
CREATE ROLE alice LOGIN PASSWORD 'secret';

-- Equivalent shorthand (CREATE USER = CREATE ROLE + LOGIN)
CREATE USER alice PASSWORD 'secret';

-- A "group" (no login, used to group privileges)
CREATE ROLE analysts;
```

### 1.1 Role Attributes

Attributes control what a role is allowed to do cluster-wide (not per-database):

| Attribute | Default | Purpose |
|-----------|---------|---------|
| `LOGIN` / `NOLOGIN` | `NOLOGIN` | Can connect to the database |
| `SUPERUSER` / `NOSUPERUSER` | `NOSUPERUSER` | Bypass all permission checks |
| `CREATEDB` / `NOCREATEDB` | `NOCREATEDB` | Can create databases |
| `CREATEROLE` / `NOCREATEROLE` | `NOCREATEROLE` | Can create/alter/drop other roles |
| `INHERIT` / `NOINHERIT` | `INHERIT` | Auto-inherit privileges from member roles |
| `REPLICATION` / `NOREPLICATION` | `NOREPLICATION` | Can initiate streaming replication |
| `BYPASSRLS` / `NOBYPASSRLS` | `NOBYPASSRLS` | Skip row-level security policies |
| `CONNECTION LIMIT n` | `-1` (unlimited) | Max concurrent connections |
| `PASSWORD 'pw'` / `PASSWORD NULL` | `NULL` | Authentication password |
| `VALID UNTIL 'ts'` | No expiry | Password expiry (not role expiry) |

```sql
CREATE ROLE app_admin
    LOGIN
    CREATEDB
    CREATEROLE
    PASSWORD 'strongpassword'
    VALID UNTIL '2026-12-31'
    CONNECTION LIMIT 5;
```

### 1.2 Altering and Dropping Roles

```sql
ALTER ROLE alice PASSWORD 'new_secret';
ALTER ROLE alice NOCREATEDB;
ALTER ROLE alice VALID UNTIL '2027-01-01';

-- Cannot drop a role that owns objects or has granted privileges
DROP ROLE alice;
```

If a role owns objects, you must first reassign or drop them:

```sql
REASSIGN OWNED BY alice TO postgres;
DROP OWNED BY alice;          -- drops privileges granted TO alice
DROP ROLE alice;
```

---

## 2. Role Membership (Groups)

Grant membership to create group-like hierarchies:

```sql
CREATE ROLE dev_team;
CREATE ROLE alice LOGIN PASSWORD 'pw1';
CREATE ROLE bob   LOGIN PASSWORD 'pw2';

-- alice and bob become members of dev_team
GRANT dev_team TO alice, bob;
```

### 2.1 INHERIT vs SET ROLE

By default (`INHERIT`), members automatically gain all privileges of the
parent role:

```sql
-- dev_team has SELECT on reports
GRANT SELECT ON reports TO dev_team;

-- alice inherits it immediately (no SET ROLE needed)
SET ROLE alice;
SELECT * FROM reports;  -- works
```

With `NOINHERIT`, the member must explicitly assume the role:

```sql
ALTER ROLE alice NOINHERIT;

SET ROLE alice;
SELECT * FROM reports;  -- fails (no inherited privileges)

SET ROLE dev_team;       -- now acting as dev_team
SELECT * FROM reports;  -- works
RESET ROLE;              -- back to alice
```

### 2.2 Membership Options

```sql
GRANT dev_team TO alice
    WITH ADMIN OPTION;   -- alice can add/remove members of dev_team

GRANT dev_team TO bob
    WITH INHERIT TRUE    -- bob inherits privileges (default)
    WITH SET TRUE;       -- bob can SET ROLE dev_team (default)
```

### 2.3 Revoking Membership

```sql
REVOKE dev_team FROM bob;
REVOKE ADMIN OPTION FOR dev_team FROM alice;
```

---

## 3. Privileges (GRANT / REVOKE)

Privileges are per-object permissions. The object **owner** has all
privileges by default and can grant them to others.

### 3.1 Table Privileges

| Privilege | Allows |
|-----------|--------|
| `SELECT` | Read rows |
| `INSERT` | Add rows |
| `UPDATE` | Modify rows (usually requires `SELECT` too) |
| `DELETE` | Remove rows (usually requires `SELECT` too) |
| `TRUNCATE` | Empty the table |
| `REFERENCES` | Create foreign keys referencing this table |
| `TRIGGER` | Create triggers |
| `MAINTAIN` | Run `VACUUM`, `ANALYZE`, etc. |

```sql
-- Grant specific privileges
GRANT SELECT, INSERT ON orders TO app_read;
GRANT ALL PRIVILEGES ON orders TO app_admin;

-- Revoke
REVOKE INSERT ON orders FROM app_read;
```

### 3.2 Column-Level Privileges

Grant access to specific columns only:

```sql
-- Analysts can see name and email but not salary
GRANT SELECT (id, name, email) ON employees TO analysts;

-- Update only the email column
GRANT UPDATE (email) ON employees TO analysts;
```

### 3.3 Schema Privileges

```sql
-- USAGE: can see objects in schema. CREATE: can create objects.
GRANT USAGE ON SCHEMA public TO app_read;
GRANT CREATE, USAGE ON SCHEMA public TO app_admin;
```

### 3.4 Database Privileges

```sql
GRANT CONNECT ON DATABASE course TO app_read;
GRANT CREATE ON DATABASE course TO app_admin;
```

### 3.5 Sequence Privileges

Granting table privileges does **not** auto-grant sequence privileges.
SERIAL columns need explicit grants:

```sql
GRANT USAGE, SELECT ON SEQUENCE orders_id_seq TO app_write;

-- Or grant on all sequences in a schema
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO app_write;
```

### 3.6 WITH GRANT OPTION

Allow the grantee to pass the privilege to others:

```sql
GRANT SELECT ON orders TO team_lead WITH GRANT OPTION;
-- team_lead can now: GRANT SELECT ON orders TO junior_dev;
```

### 3.7 PUBLIC

`PUBLIC` is a pseudo-role representing all current and future roles:

```sql
GRANT SELECT ON products TO PUBLIC;  -- everyone can read products

-- Revoke default CONNECT from new databases
REVOKE CONNECT ON DATABASE sensitive_db FROM PUBLIC;
```

### 3.8 Default Privileges

Set privileges that are automatically granted on future objects:

```sql
-- All tables created by app_admin in public schema
-- will be readable by app_read
ALTER DEFAULT PRIVILEGES FOR ROLE app_admin IN SCHEMA public
    GRANT SELECT ON TABLES TO app_read;

-- Same for sequences
ALTER DEFAULT PRIVILEGES FOR ROLE app_admin IN SCHEMA public
    GRANT USAGE ON SEQUENCES TO app_read;
```

### 3.9 Checking Current Privileges

```sql
-- psql shortcut: shows table privileges
\dp orders

-- Or query information_schema
SELECT grantee, privilege_type
FROM information_schema.role_table_grants
WHERE table_name = 'orders';
```

---

## 4. Row-Level Security (RLS)

Standard privileges control access to **entire tables**. RLS adds per-row
filtering using SQL expressions (policies).

### 4.1 Enabling RLS

```sql
ALTER TABLE orders ENABLE ROW LEVEL SECURITY;
```

Once enabled, all queries return **zero rows** unless a policy allows access.
The table owner bypasses RLS by default -- use `FORCE` to include the owner:

```sql
ALTER TABLE orders FORCE ROW LEVEL SECURITY;
```

### 4.2 Creating Policies

```sql
CREATE POLICY policy_name ON table_name
    [ AS { PERMISSIVE | RESTRICTIVE } ]
    [ FOR { ALL | SELECT | INSERT | UPDATE | DELETE } ]
    [ TO { role_name | PUBLIC } ]
    USING ( condition_for_existing_rows )
    [ WITH CHECK ( condition_for_new_rows ) ];
```

#### USING vs WITH CHECK

| Clause | Used by | Purpose |
|--------|---------|---------|
| `USING` | SELECT, UPDATE (old row), DELETE | Filter which existing rows are visible |
| `WITH CHECK` | INSERT, UPDATE (new row) | Validate new/modified rows are allowed |

If `WITH CHECK` is omitted, it defaults to the `USING` expression.

### 4.3 Example: Users See Only Their Own Data

```sql
-- Assume we add a role column to track ownership
ALTER TABLE orders ADD COLUMN owner_role TEXT DEFAULT current_user;

ALTER TABLE orders ENABLE ROW LEVEL SECURITY;

-- Each user sees only their own orders
CREATE POLICY orders_isolation ON orders
    USING (owner_role = current_user);

-- Users can only insert rows with their own owner_role
CREATE POLICY orders_insert ON orders
    FOR INSERT
    WITH CHECK (owner_role = current_user);
```

### 4.4 PERMISSIVE vs RESTRICTIVE Policies

**Permissive** policies (default) are combined with `OR` -- a row is visible
if **any** permissive policy allows it.

**Restrictive** policies are combined with `AND` -- a row must pass **all**
restrictive policies.

The final check is:

```
(permissive_1 OR permissive_2 OR ...) AND restrictive_1 AND restrictive_2 AND ...
```

```sql
-- Everyone can view all orders (permissive)
CREATE POLICY view_all ON orders
    FOR SELECT
    USING (true);

-- But only during business hours (restrictive)
CREATE POLICY business_hours ON orders
    AS RESTRICTIVE
    FOR SELECT
    USING (extract(hour FROM now()) BETWEEN 8 AND 18);
```

### 4.5 Multi-Tenant Example

A common pattern for SaaS applications:

```sql
CREATE TABLE tenant_data (
    id          SERIAL PRIMARY KEY,
    tenant_id   INT NOT NULL,
    data        TEXT
);

ALTER TABLE tenant_data ENABLE ROW LEVEL SECURITY;

-- Use a session variable to identify the current tenant
-- SET app.current_tenant = '42';

CREATE POLICY tenant_isolation ON tenant_data
    USING (tenant_id = current_setting('app.current_tenant')::int)
    WITH CHECK (tenant_id = current_setting('app.current_tenant')::int);
```

### 4.6 Bypassing RLS

These always bypass row-level security:
- **Superusers**
- Roles with `BYPASSRLS` attribute
- **Table owners** (unless `FORCE ROW LEVEL SECURITY` is set)

### 4.7 Debugging RLS

```sql
-- Throw an error instead of silently filtering rows
SET row_security = off;
SELECT * FROM orders;  -- ERROR if any rows would be filtered

-- Test as another role
SET ROLE alice;
SELECT * FROM orders;  -- see what alice sees
RESET ROLE;
```

### 4.8 Dropping and Disabling

```sql
DROP POLICY orders_isolation ON orders;

-- Disable RLS (policies remain but are ignored)
ALTER TABLE orders DISABLE ROW LEVEL SECURITY;
```

---

## 5. Predefined Roles

PostgreSQL ships with built-in roles for administrative tasks:

| Role | Purpose |
|------|---------|
| `pg_read_all_data` | SELECT on all tables, views, sequences in all schemas |
| `pg_write_all_data` | INSERT, UPDATE, DELETE on all tables; USAGE on sequences |
| `pg_read_all_settings` | Read all config parameters (including superuser-only) |
| `pg_read_all_stats` | Read all pg_stat_* views |
| `pg_monitor` | Combines read_all_settings + read_all_stats + other monitoring |
| `pg_signal_backend` | Send signals to other backends (cancel, terminate) |
| `pg_checkpoint` | Run CHECKPOINT |
| `pg_maintain` | Run VACUUM, ANALYZE, REINDEX, CLUSTER, REFRESH MATERIALIZED VIEW |

```sql
-- Give alice monitoring access without superuser
GRANT pg_monitor TO alice;

-- Give the app role read-only access to everything
GRANT pg_read_all_data TO app_readonly;
```

---

## 6. Practical Security Patterns

### 6.1 Least-Privilege Application Role

```sql
-- Create separate roles for read and write
CREATE ROLE app_read  NOLOGIN;
CREATE ROLE app_write NOLOGIN;
CREATE ROLE app_user  LOGIN PASSWORD 'secret';

-- Read role: SELECT on all current and future tables
GRANT USAGE ON SCHEMA public TO app_read;
ALTER DEFAULT PRIVILEGES IN SCHEMA public
    GRANT SELECT ON TABLES TO app_read;

-- Write role: inherits read, adds INSERT/UPDATE/DELETE
GRANT app_read TO app_write;
GRANT INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO app_write;
ALTER DEFAULT PRIVILEGES IN SCHEMA public
    GRANT INSERT, UPDATE, DELETE ON TABLES TO app_write;

-- Don't forget sequences
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO app_write;
ALTER DEFAULT PRIVILEGES IN SCHEMA public
    GRANT USAGE, SELECT ON SEQUENCES TO app_write;

-- Application connects as app_user with write privileges
GRANT app_write TO app_user;
```

### 6.2 Schema-Based Isolation

```sql
CREATE SCHEMA team_a;
CREATE SCHEMA team_b;

GRANT USAGE, CREATE ON SCHEMA team_a TO team_a_role;
GRANT USAGE, CREATE ON SCHEMA team_b TO team_b_role;

-- team_a cannot see team_b's objects and vice versa
```

---

## Summary

| Concept | Key Command |
|---------|------------|
| Create login role | `CREATE ROLE name LOGIN PASSWORD 'pw'` |
| Create group role | `CREATE ROLE name NOLOGIN` |
| Add to group | `GRANT group_role TO member_role` |
| Grant table access | `GRANT SELECT, INSERT ON table TO role` |
| Column-level grant | `GRANT SELECT (col1, col2) ON table TO role` |
| Default privileges | `ALTER DEFAULT PRIVILEGES ... GRANT ... TO role` |
| Enable RLS | `ALTER TABLE t ENABLE ROW LEVEL SECURITY` |
| Create policy | `CREATE POLICY name ON table USING (expr)` |
| Check privileges | `\dp table_name` |
| Switch role | `SET ROLE role_name` / `RESET ROLE` |
| Inspect roles | `\du` |

---

## Further Reading

- [PostgreSQL 18 -- Database Roles](https://www.postgresql.org/docs/18/user-manag.html)
- [PostgreSQL 18 -- Role Attributes](https://www.postgresql.org/docs/18/role-attributes.html)
- [PostgreSQL 18 -- Privileges](https://www.postgresql.org/docs/18/ddl-priv.html)
- [PostgreSQL 18 -- GRANT](https://www.postgresql.org/docs/18/sql-grant.html)
- [PostgreSQL 18 -- Row Security Policies](https://www.postgresql.org/docs/18/ddl-rowsecurity.html)
- [PostgreSQL 18 -- CREATE POLICY](https://www.postgresql.org/docs/18/sql-createpolicy.html)
- [PostgreSQL 18 -- Default Privileges](https://www.postgresql.org/docs/18/sql-alterdefaultprivileges.html)
