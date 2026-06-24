# El Buen Taco POS

Tacos de Guisado point-of-sale: Spring Boot 3.5.11 backend (Java 21), Vite + React 18 frontend, MariaDB 11.4, Capacitor 6 (Android).

This is the **Phase 0** foundation: the repo compiles, boots, persists the 21-product menu, exposes `/actuator/health`, and renders the brand splash. No business capabilities are delivered yet (auth, capture, billing, sync land in Fases 1-4).

## Pinned versions

| Layer        | Version                 | Notes                                            |
| ------------ | ----------------------- | ------------------------------------------------ |
| Spring Boot  | 3.5.11                  | Last 3.x with OSS support (D-12). 4.x forbidden. |
| Java         | 21 LTS                  | Virtual threads (D-10).                          |
| MariaDB      | 11.4 LTS                | `utf8mb4` / `utf8mb4_unicode_ci`.                |
| React        | 18.x                    |                                                  |
| Vite         | 5.x                     |                                                  |
| TypeScript   | 5.x                     |                                                  |
| Tailwind CSS | 3.x                     | §16 brand tokens in `tailwind.config.ts`.        |
| Capacitor    | 6.x                     | `capacitor.config.json` present.                 |
| jjwt         | 0.12.6                  | Latest 0.12 patch; Fase 1 use.                   |

## One-command dev startup

```bash
# 1. Start MariaDB
docker compose up -d mariadb

# 2. Backend (needs JDK 21 on PATH)
cd backend
./mvnw spring-boot:run          # Flyway applies V1, /actuator/health -> UP

# 3. Frontend (host HMR)
cd ../frontend
npm install
npm run dev                     # http://localhost:5173 -> brand splash
```

Smoke checks:

```bash
curl -s http://localhost:8080/actuator/health          # {"status":"UP"}
docker compose exec mariadb mariadb -uelbuentaco -pelbuentaco elbuentaco \
  -e "SELECT COUNT(*) FROM products;"                  # 21
```

## Brand

Brand identity lives in `frontend/tailwind.config.ts` and `frontend/src/shared/design/tokens.ts` (§16 of the spec). Primary orange `#FF741F`; full ramp, surface/border/text colors, and state colors are exposed as Tailwind utilities (e.g. `text-brand-orange`, `bg-bg`, `rounded-md`).

## Degradation notes

### Backend requires JDK 21

`backend/pom.xml` pins `<java.version>21</java.version>` (virtual threads, D-10). On a host with only JDK 17, `./mvnw compile` and `spring-boot:run` will fail with a Java-version error — that is an environment gap, not a scaffold defect. Install JDK 21 (e.g. `sdkman install java 21.0.x-tem` / `apt install openjdk-21-jdk`) and put it first on `PATH`. The DB (Docker) and frontend (Node 20) verify independently of Java.

### Spring Boot 3.5 OSS support window

Spring Boot 3.5.x is the last 3.x line under OSS support per the spec (D-12). Migration to Spring Boot 4.x is roadmap (§21) and explicitly out of Phase 0 scope. Pin is `3.5.11`; do not bump.

### Capacitor Android platform

`frontend/capacitor.config.json` is committed and valid, but the `frontend/android/` platform is **not** generated in this environment (no Android SDK / `ANDROID_HOME`). Generate it on a machine with the SDK:

```bash
cd frontend
npx cap add android             # requires Android SDK + ANDROID_HOME
npx cap sync
```

Then add the AndroidManifest permissions from §13.4 of the spec: `BLUETOOTH_SCAN` with `android:usesPermissionFlags="neverForLocation"`, `BLUETOOTH_CONNECT`, `INTERNET`; ensure `compileSdk`/`targetSdk >= 34`.

## Project layout

```
TacoSoft/
├── docker-compose.yml              # MariaDB 11.4 (dev-minimal)
├── backend/                        # Spring Boot 3.5.11, Maven single-module
│   └── src/main/
│       ├── java/ai/ccsoft/elbuentaco/
│       └── resources/
│           ├── application.yml
│           └── db/migration/V1__init_schema_and_seed.sql   # full §6.2 schema + §6.4 seed + §6.5 views
└── frontend/                       # Vite + React 18 + Tailwind 3 + Capacitor 6
    └── src/
        ├── app/App.tsx             # brand splash
        └── shared/design/tokens.ts # §16 palette
```

The sync subsystem (`/sync/batch`, Dexie queue, LWW, STOMP broker) is intentionally **untouched** in Phase 0 — it awaits a spec amendment before Fase 4.
