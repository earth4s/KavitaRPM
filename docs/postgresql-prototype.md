# PostgreSQL prototype

This branch is an opt-in experiment based on `develop`. SQLite remains the
default and uses its original migrations. PostgreSQL uses a separate EF Core
context, model snapshot, and baseline migration; SQLite history is never replayed
against PostgreSQL.

## Try it on a disposable instance

1. Prepare a separate Kavita working directory. Do not copy a live
   `config/kavita.db` into it.
2. Create a **new, empty, dedicated** PostgreSQL database owned by a dedicated
   non-superuser role. Do not point this build at an existing application database.
3. In that working directory's `config/appsettings.json`, add
   `"Database": { "Provider": "PostgreSQL" }`. Keep the other settings from the
   normal configuration. Set `KAVITA_POSTGRES_CONNECTION_STRING` in the service's
   protected environment, not in a committed file. Example connection string shape:

   ```text
   Host=127.0.0.1;Port=5432;Database=kavita_prototype;Username=kavita_test;Password=<secret>
   ```

   Keep the experiment on a local test network. For a remote database, configure
   certificate-validated TLS (`SSL Mode=VerifyFull` and a trusted CA).
4. Start Kavita from the isolated working directory. It applies the PostgreSQL
   baseline and subsequent migrations, then seeds a fresh instance. Register a test account and verify login
   again after a restart. Confirm that no `config/kavita.db` is created; the
   separate SQLite-backed `config/cache.db` is still expected.
5. To test SQLite, use a different working directory and omit the provider setting.
   Changing the setting does not copy data between the two engines.

## Limitations

- This does not import users, library metadata, reading progress, or other data
  from SQLite. It does not support MariaDB or cover the Comic Vine/GCD schema on
  `Metadate_dev`.
- SQLite-specific startup snapshots and manual migrations are skipped on PostgreSQL.
  The built-in database backup and scrubbed debug export are disabled for this
  provider. Use PostgreSQL-native backup tools for test data.
- Search case sensitivity, collation, full library scans, timestamp/query
  semantics, and concurrent use still need broader verification. Do not replace a
  production installation or infer a performance improvement from this prototype.

## Upgrading a prototype database to 0.9.2.0

Back up the isolated test database with PostgreSQL tools before starting the
updated server. The PostgreSQL migration after the original baseline adds Kobo
device profiles, sync tracking, the scrobble error provider and scan outcome
defaults. It fills missing sync lists with empty arrays and preserves existing
values. Rolling back drops the new columns and profiles.

## Migration maintenance

With .NET 10 and the EF CLI matching the repository's EF Core version, run:

```sh
dotnet ef migrations add <Name> --project Kavita.Database --startup-project Kavita.Server --context PostgreSqlDataContext --output-dir Migrations/PostgreSql
```

Keep PostgreSQL and SQLite migrations separate. The design-time PostgreSQL
factory uses a nonfunctional loopback placeholder; schema scaffolding does not
need a database connection.
