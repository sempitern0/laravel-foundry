# Local backups and restore rehearsal

`make backup` writes a PostgreSQL dump to `backups/postgres-YYYYMMDD-HHMMSS.dump` (custom
format, without owners or grants). A file with content is not proof that it restores, so check it:

```sh
make backup
make backup-verify                                   # newest dated dump from make backup
make backup-verify FILE=backups/postgres-20261128-101500.dump
```

`backup-verify` mounts the dump **read-only** into a throwaway PostgreSQL started from the same
image as the project (`docker compose --profile postgres config --images`, so the same major
version), with no network and its data in tmpfs. It restores with `--exit-on-error`, prints the
number of restored tables and removes the container whether it succeeds or fails. Without `FILE`
it takes the newest `postgres-YYYYMMDD-HHMMSS.dump`; copies you renamed by hand are only checked
when passed explicitly. It fails on an
empty, truncated or non-dump file. It never touches the project database or its volume.

Run it before `make reset-project`, before moving the project to another machine and after
changing the database image. Windows without Make:
`powershell -NoProfile -File scripts/backup-verify.ps1 [-Path backups\postgres-….dump]`.

## Limits

- PostgreSQL only, the engine Foundry documents for production. MariaDB/MySQL/SQLite projects need
  their own procedure.
- Local only. Offsite storage, encryption and retention remain project decisions: a rehearsed
  local dump is a starting point, not a backup strategy. Uploaded files (`storage/`) are not
  included.
- Production restores follow [DEPLOYMENT.md](DEPLOYMENT.md) and need explicit authorization.

CI restores a real dump, a truncated copy and a non-dump file (`tests/backup-verify.sh`); the
PowerShell twin is exercised with a stand-in for Docker (`tests/backup-verify.ps1`).
