# Architecture

```mermaid
flowchart LR
    S[AppleSMC read selectors] --> C[Checked C ABI]
    C --> H[Serial Swift hardware reader]
    H --> M[Validated monitoring snapshots]
    M --> U[SwiftUI dashboard and menu bar]
    M --> B[Bounded history and alert policy]
    P[Versioned preferences] --> U
    P --> B
    Q[Curve and control policy] --> X[Simulated backend only]
    U -->|Authenticated XPC| F[Fan helper with average-driven curves]
    F -->|Bounded writes and readback| SMC[AppleSMC fan registers]
```

ThermalCore defines snapshots, readings, freshness, trust, history, configuration, alert policy and curve arithmetic. HardwareAccess serializes hardware access and owns connection lifetime. The presentation owns sampling demand, UI state and notifications on the main actor. Monitoring uses an unprivileged AppleSMC connection. The helper accepts four commands over authenticated XPC and limits its writes to maximum speed, bounded percentage-curve targets, and restoration on the supported Mac. The helper samples both curated averages directly once a second; the control temperature is their maximum. The app supplies curve points but never temperatures or RPM targets. Curve selection is session-only. See [ADR 0005](decisions/0005-average-driven-curves.md).

Dates support presentation and history. Use a monotonic clock for sampling deadlines and simulated lease expiry. Resample after sleep and reject expired telemetry in calculations, alerts and history. Parkable temperature probes have a session-only last-valid display fallback with the original measurement time; it never becomes a fresh reading. Individual sensor displays may use that fallback while polling continues, but hide it when the current sample expires. Hardware reset clears the cache. Bound sample count independently of retention duration.

The in-memory ControlSimulation module models authorization, trusted inputs, leases, bounded targets and restoration in tests and explicit Demo sessions. It never connects to hardware. See [fan control feasibility](../safety/fan-control.md) for the state diagram and release gate.
