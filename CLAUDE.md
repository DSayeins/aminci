# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

> See [`README.md`](README.md) for the project overview and current feature
> status, and [`CONTRIBUTING.md`](CONTRIBUTING.md) for branch/commit
> conventions and the pre-PR checklist.

---

## Commands

```bash
# Run on Windows desktop
flutter run -d windows

# Build release
flutter build windows

# Analyze (lint)
flutter analyze

# Run tests (SQLite en mémoire via test/helpers/test_database.dart)
flutter test
```

---

## App startup flow

```
main() → setupServiceLocator() → LaunchScreen
  → LaunchBloc.add(LaunchStarted) → Initialize usecase
     → LaunchFirstTime        → /setup   (no admin account yet)
     → LaunchAuthenticated(user) → dispatches LoginSessionRestored(user)
                                    to LoginBloc; once LoginBloc emits
                                    LoginAuthenticated → /routers
     → LaunchUnauthenticated  → /login
```

`LaunchAuthenticated` carries the resumed `User` (read from the `active_session` +
`users` join). `LaunchScreen` must feed that user into `LoginBloc` via
`LoginSessionRestored` and navigate only from a `BlocListener<LoginBloc>` on
`LoginAuthenticated` — never right after dispatching, since the event is
processed asynchronously and the auth guard would still see the user as logged
out and redirect to `/login`. `AppShell` and the rest of the authenticated UI
read the current user from `LoginBloc`'s state (`LoginAuthenticated`), never by
querying the database themselves. The selected router is not persisted, so a
restored session always goes through `/routers` first.

Routing is declarative `go_router`, built by `createAppRouter(loginBloc)` in
`lib/core/router/app_router.dart`. Its `redirect` is the auth guard: any route
other than `/launch`, `/setup`, `/login` redirects to `/login` unless
`LoginBloc`'s state is `LoginAuthenticated`, and `refreshListenable` re-runs the
guard on every `LoginBloc` state change. On logout, `SidebarAccountFooter`
dispatches `LoginSessionCleared` (resets `LoginBloc` to `LoginInitial`) on
`LogoutSuccess` — without it the guard would still let the user through.
Pages under `/dashboard`, `/sessions`, `/profiles`, `/history` live inside a
`ShellRoute` wrapping `AppShell` (sidebar + topbar + page content); `/routers`
and `/hotspots` are guarded but outside the shell.

---

## Feature-first Clean Architecture

Each feature under `lib/features/<name>/` has `data/`, `domain/`, `presentation/`
layers (repository interface + impl, use cases, BLoC). `domain` never imports
Flutter, sqflite, or another feature — cross-feature coordination happens by one
feature's presentation layer dispatching an event on another feature's BLoC
(e.g. `LaunchScreen` → `LoginBloc.add(LoginSessionRestored(...))`), not by
importing the other feature's domain/data layers directly.

**Exception:** `lib/features/app/` (the authenticated shell — `app_shell.dart`,
`app_sidebar.dart`, `app_topbar.dart`) is presentation-only, no `domain`/`data`.
It reads the active user from `LoginBloc` and dispatches logout via `LogoutBloc`
directly; there is no `AppRepository`/`AppBloc`.

Shared models live in `lib/core/models/` (`User`, `MikroTikRouter`,
`HotspotProfile`, `Voucher`, `Preference`, `AppState`) with `toMap()`/`fromMap()`
for sqflite rows — `toMap()` never includes `id` (autoincrement columns) and
`User.toMap()` never includes `password` (hashing happens in the usecase layer;
datasources that need to persist a hashed password must add it to the map
explicitly before inserting). Shared enums live in `lib/core/enum/`
(`UserRole`, `RouterOsVersion`).

---

## Dependency injection

Registrations are split into per-feature modules under
[`lib/core/di/modules/`](lib/core/di/modules/), each wired into
[`lib/core/di/service_locator.dart`](lib/core/di/service_locator.dart).

Pattern for a new feature module:
1. Register the datasource as `registerLazySingleton`
2. Register the repository as `registerLazySingleton<XRepository>`
3. Register each use case as `registerFactory`
4. Register the BLoC as `registerFactory` (injecting use cases via `sl()`)
5. Call `register<X>Module(sl)` from `setupServiceLocator()`

**`Database` is injected directly, not `DatabaseHelper`.** `core_module.dart`
registers it with `registerSingletonAsync<Database>`, and
`setupServiceLocator()` awaits `sl.isReady<Database>()` right after
`registerCoreModule` before registering anything else. Every datasource takes a
`Database` constructor param and calls `_db.query(...)` /
`_db.insert(...)` / `_db.transaction(...)` directly — no
`await _db.database` indirection.

Every BLoC must also be added to the `MultiBlocProvider` in
[`lib/main.dart`](lib/main.dart) to be reachable via `context.read<>()` /
`context.watch<>()`. A BLoC registered only in `service_locator.dart` but
absent from `main.dart` throws `ProviderNotFoundException` at first use.
`LoginBloc` is the exception to `create: (_) => sl<X>()`: `main()` resolves a
single instance, passes it to `createAppRouter` and provides it with
`BlocProvider.value`, so the router guard and the widget tree share the same
instance.

---

## Database migrations

`DatabaseHelper` is in
[`lib/core/database/database_helper.dart`](lib/core/database/database_helper.dart).
Current version: **16**.

To add columns or tables:
1. Bump `_dbVersion`
2. Add an `if (oldVersion < N)` block in `upgradeSchema` with the `ALTER
   TABLE`/`CREATE TABLE` statements
3. Update `createSchema` to match (fresh installs skip `upgradeSchema` entirely)
4. Cover the step in `test/core/database/database_helper_test.dart`: run
   `DatabaseHelper.upgradeSchema(db, N - 1, N)` on the old table and compare
   its columns with a fresh `createSchema` database. Tests that need tables
   should open an in-memory database with `onCreate: DatabaseHelper.createSchema`
   rather than copying DDL.

Single-row config tables (`active_session`, `app_state`, `preferences`) use
`id INTEGER PRIMARY KEY CHECK(id = 1)` and are seeded with one row at creation
time.

---

## MikroTik client

`MikroTikRestClient` ([`lib/core/mikrotik/mikrotik_rest_client.dart`](lib/core/mikrotik/mikrotik_rest_client.dart))
is a thin Dio wrapper over the RouterOS v7+ REST API (`http://{ip}:{port}/rest`,
Basic Auth). GET/PUT/PATCH/DELETE map to RouterOS list/create/modify/remove;
errors are translated to `MikroTikException` (`core/mikrotik/mikrotik_exception.dart`).
A router is validated by `GET /system/identity` on `connect()`. Each
`MikroTikRouter` gets its own client instance — never share one across routers.

---

## Error handling

Every repository method returns `Either<Failure, T>` (`dartz`). Datasources
throw typed `Exception`s (`core/error/exceptions.dart`:
`StorageException`, `NetworkException`, `MikroTikException`, `AuthException`,
`ExportException`); repositories catch and map them to `Failure`
(`core/error/failures.dart`).

Prefer `ErrorMapper.guard(() => ...)` (`core/error/error_mapper.dart`) over a
manual try/catch in repository implementations — it runs the action and maps
any thrown exception to the right `Failure` in one call, falling back to
`UnexpectedFailure` for anything unrecognized.

---

## Shared utilities

- `PasswordHasher` (`core/utils/password_hasher.dart`) — SHA-256 + random
  salt, format `"<salt_b64>:<sha256_hex>"`. Hash in the usecase layer (e.g.
  `CreateSetup`), never in a datasource — datasources persist an
  already-hashed `user.password` as-is.
- `CurrencyFormatter` (`core/utils/currency_formatter.dart`) — thousands
  grouping via `intl`'s `NumberFormat.currency`, defaults to `FCFA`.
