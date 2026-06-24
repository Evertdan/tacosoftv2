/**
 * Phase 0 brand splash — the only screen.
 * Full-screen brand background, orange wordmark, subtitle, setup-OK confirmation.
 * No router, no state library, no API/Dexie/STOMP wiring (those land Fases 1-4).
 */
export function App() {
  return (
    <main className="min-h-screen bg-bg text-text flex flex-col items-center justify-center gap-4 px-6 text-center">
      <h1 className="text-brand-orange text-5xl font-extrabold tracking-tight">
        EL BUEN TACO
      </h1>
      <p className="text-xl text-text-muted">Tacos de Guisado</p>
      <small className="mt-8 text-sm text-text-muted">
        Fase 0 — setup OK
      </small>
    </main>
  );
}
