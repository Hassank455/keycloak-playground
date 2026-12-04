# Stage 1: Run Keycloak with PostgreSQL

## What you will learn
- How to run Keycloak with Docker, and the difference between `start-dev` and `start`.
- Why Keycloak needs its own database, and how to connect it to PostgreSQL.
- The **master realm** and the bootstrap admin.
- How to **import** and **export** a realm as a JSON file.
- Health checks and metrics.

## New concepts

### 1. Keycloak is a standalone Java server
Keycloak is not a library you add to your app. It is its own server (built on Java and Quarkus) listening on port 8080, and your applications talk to it over HTTP. That is why we run it with Docker next to our apps.

### 2. `start-dev` vs `start`
| | `start-dev` | `start` |
| --- | --- | --- |
| Use for | learning and development | production |
| Plain HTTP (no TLS) | allowed | not allowed by default |
| Hostname | optional | required |
| Theme caching | off (you see your changes immediately) | on |
| Default database | `dev-file` (H2, a local file) | you must configure one |

In this stage we use `start-dev`, but with a real PostgreSQL. Production mode comes in stage 13.

### 3. Keycloak needs its own database
Keycloak stores **everything** in its database: realms, users, (hashed) passwords, roles, clients, sessions, and all settings. On its first start it creates about **100 tables** by itself (using Liquibase).

⚠️ This is not your application's database. Your app keeps its own database for orders, products, and so on. The users move to Keycloak.

Without configuration, Keycloak uses `dev-file`: an H2 file inside the container. Delete the container and the data is gone, and it cannot handle more than one Keycloak instance. That is why we use PostgreSQL from day one.

The settings (from [keycloak.org/server/db](https://www.keycloak.org/server/db)):

| Environment variable | Meaning |
| --- | --- |
| `KC_DB` | Database vendor: `postgres`, `mysql`, `mariadb`, `mssql`, `oracle` |
| `KC_DB_URL` | Full JDBC URL, for example `jdbc:postgresql://postgres:5432/keycloak` |
| `KC_DB_USERNAME` / `KC_DB_PASSWORD` | Credentials |

Every Keycloak option has three equivalent spellings: `--db-url` on the command line, `KC_DB_URL` as an environment variable, or `db-url` in `conf/keycloak.conf`.

### 4. The master realm and the bootstrap admin
When Keycloak starts on an empty database, it creates a realm called **master**. This realm is for administering Keycloak itself, **not for your applications' users**. You create a separate realm per project (here, `playground`).

`KC_BOOTSTRAP_ADMIN_USERNAME` and `KC_BOOTSTRAP_ADMIN_PASSWORD` create the first admin in the master realm. This happens **only on the first start with an empty database**. Changing the password in `.env` later does nothing, because the admin already exists. (If you lose the password while experimenting: `docker compose down -v` and start over.)

### 5. Realm import and export
A whole realm (settings, clients, roles, users) can be saved as a JSON file. This is useful to:
- Share the same setup with your team or keep it in git.
- Move a realm between environments (dev to staging).
- Make a simple backup.

**Import:** `--import-realm` reads every `*.json` file in `/opt/keycloak/data/import` (our `./realm` folder). If the realm already exists, it is **skipped, not overwritten**. To re-import, run `docker compose down -v` first.

**Export:** `scripts/export-realm.sh` starts a second, short-lived container with the `export` command. It reads from the same PostgreSQL, writes the file to `./export`, and the main Keycloak keeps running.

### 6. Health and metrics (port 9000)
| Endpoint | Purpose |
| --- | --- |
| `http://localhost:9000/health/ready` | Is Keycloak ready to accept requests? (used by Docker and Kubernetes) |
| `http://localhost:9000/health/live` | Is the process still alive? |
| `http://localhost:9000/metrics` | Prometheus metrics (logins, memory, DB pool, and more) |

Port 9000 is separate from 8080 so you can keep it private in production.

## Files

| File | Contents |
| --- | --- |
| `docker-compose.yml` | The `postgres` and `keycloak` containers. Every line has a comment |
| `.env.example` | Settings (image version, passwords). Copy it to `.env` |
| `realm/playground-realm.json` | A small realm called `playground` with one user, imported on first start |
| `scripts/check.sh` | Checks that everything works and shows the tables and users in the database |
| `scripts/export-realm.sh` | Exports any realm to a JSON file |
| `export/` | Where exported files go (not in git, because they can contain secrets) |

## Run it
```bash
cd 01-keycloak-postgres
cp .env.example .env
chmod +x scripts/*.sh
docker compose up -d
docker compose logs -f keycloak
```
Wait until you see these lines (about a minute the first time):
```
Realm 'playground' imported
Created temporary admin user with username admin
Keycloak 26.8.2 ... started in ...
```
Then:
```bash
./scripts/check.sh
```

Open http://localhost:8080/admin and log in with `admin` / `admin`. Use the realm dropdown at the top left to switch between `master` and `playground`.

Also try logging in as a normal user on the account page: http://localhost:8080/realms/playground/account (`student` / `student`).

## Tested
Every step was tested on Keycloak 26.8.2 with PostgreSQL: the import, the admin user, the health endpoint, exporting while Keycloak is running, and the queries in `check.sh`. Docker itself was not part of the test, so if you hit an error, send it over.

Two things came up during testing:
- The realm file may only contain fields Keycloak knows. Adding a `"_comment"` field made it reject the whole import and stop the server. That is why the explanations live in this README and not inside the JSON.
- If the first start fails halfway, the master realm is created without an admin, and restarting does not create one because the database is no longer empty. The fix: `docker compose down -v` and start again.

## Exercises
1. **Does the data survive?** Create a new user in `playground` from the Admin Console, then run `docker compose down` and `docker compose up -d`. Is the user still there? Now try `docker compose down -v`. What is the difference?
2. **Look at the tables:** run `./scripts/check.sh`, then look at the `credential` table. What does a stored password look like? (`docker compose exec postgres psql -U keycloak -c "select type, left(secret_data, 60) from credential"`)
3. **Export:** change something in the `playground` realm (for example, its Display name), run `./scripts/export-realm.sh`, and find your change in the file.
4. **A new realm from a file:** copy the exported file into `realm/`, change `"realm"` to a new name (and delete the top-level `"id"` field). Restart and look for the new realm.
5. **dev-file:** comment out the `KC_DB*` lines and run `docker compose up -d`. What happened to your data? Why is this dangerous in production?

## Next
In stage 2 we open the Admin Console and build a real realm step by step: users, roles, groups, and clients, and what each one is for.
