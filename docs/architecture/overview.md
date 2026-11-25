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
    U -->|Authenticated XPC| F[Maximum-only fan helper]
    F -->|Bounded writes and readback| SMC[AppleSMC fan registers]
```

ThermalCore defines snapshots, readings, freshness, trust, history, configuration, alert policy and curve arithmetic. HardwareAccess serializes hardware access and owns connection lifetime. The presentation owns sampling demand, UI state and notifications on the main actor. Monitoring uses an unprivileged AppleSMC connection. The helper accepts three commands over authenticated XPC and limits its writes to maximum-speed control and restoration on the supported Mac.

Dates support presentation and history. Use a monotonic clock for sampling deadlines and simulated lease expiry. Resample after sleep and reject expired telemetry in calculations, alerts and history. Parkable temperature probes have a session-only last-valid display fallback with the original measurement time; it never becomes a fresh reading. Individual sensor displays may use that fallback while polling continues, but hide it when the current sample expires. Hardware reset clears the cache. Bound sample count independently of retention duration.

The in-memory ControlSimulation module models authorization, trusted inputs, leases, bounded targets and restoration in tests and explicit Demo sessions. It never connects to hardware. See [fan control feasibility](../safety/fan-control.md) for the state diagram and release gate.
