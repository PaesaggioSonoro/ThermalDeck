# ADR 0005 — Shared curves driven by CPU and GPU averages

Status: Accepted. Supersedes the live-curve deferral in ADR 0003 for the supported Mac16,7/M4 Pro/26.6.2 build 25G83 configuration.

## Context and research

The user requested three presets that cool earlier and more aggressively than macOS, with independently specified activation and full-speed temperatures. The control input must be the higher of CPU Core Average and GPU Cluster Average, rather than a hotspot.

Apple explains that fans respond to internal sensors and that higher ambient temperatures make them start sooner. It publishes no fixed CPU-average or GPU-average fan-start threshold. A first-hand review of the 16-inch M4 Pro found long silent periods and a first observed speed around 1,400 RPM. Its 14-inch M4 Pro testing also describes a preference for low fan noise despite high internal temperatures. These observations support earlier cooling as a design goal, but cannot establish one universal macOS switch-on temperature or guarantee that every preset always exceeds system demand. [Apple fan behavior](https://support.apple.com/en-ug/101576) · [16-inch M4 Pro measurements](https://www.notebookcheck.net/Apple-MacBook-Pro-16-2024-review-Enormous-battery-life-and-better-performance-of-the-M4-Pro.917793.0.html) · [14-inch M4 Pro measurements](https://www.notebookcheck.net/Apple-MacBook-Pro-14-2024-M4-Pro-base-SKU-laptop-review-Who-needs-the-M4-Pro.932642.0.html)

## Decision

The user revised the preset thresholds on 2026-11-26: Quiet starts at 70 °C and reaches full speed at 95 °C; Balanced uses 65–90 °C; Performance uses 60–85 °C. Each starts at 25% of each fan's declared maximum and ramps linearly to 100% over 25 °C. The curves have the same slope and are shifted by 5 °C. All other response rules are identical.

The authenticated helper reads the same curated SMC banks, excludes parked placeholders, duplicates the two paired efficiency-core readings as in Sensors, and computes both averages. Both must be available on each control step. Held display values never enter control. Neither the hotspot nor client-supplied telemetry is used. The app sends a bounded, validated percentage curve, and the helper derives fan targets independently once a second. Re-sample throughout firmware handoff so an old temperature cannot set the post-handoff target.

Positive targets are percentage × each fan's maximum, clamped to its declared minimum and maximum. Zero demand releases the override to macOS while leaving the curve armed. It does not force a stopped fan against system demand. Small downward changes below 2 °C are held; decreases are limited to 10 percentage points per second. Rises take effect immediately. Custom curves retain their final requested percentage above the final point. The original 90 °C full-speed override was removed on 2026-11-26 after the user explicitly chose endpoint retention, so the plotted tail and controller agree. The built-in presets reach full speed at their specified endpoints.

Retain the existing model/build restriction, authenticated XPC owner, mode/target readback, bounded spin-up retries, and confirmed Automatic restoration. Missing averages, changed fan capabilities, divergence, stalled measured RPM, high macOS thermal pressure, or owner loss end control. The helper cannot observe a reliable system cooling-demand floor during an override; no claim of preserving that hidden floor is made.

Max Fans temporarily interrupts a curve and can return to it. Explicit Automatic, normal Quit, and sleep cancel curve selection. Wake and launch start in Automatic. No curve is persisted as an active override. Independent fan controls and crash recovery remain deferred.

## Verification and consequences

Tests use the real controller with deterministic register and temperature providers, covering startup delays, temperature changes during handoff, identical percentages across unequal fans, missing inputs, partial writes, measured-speed timeout, thermal pressure, and restoration. Shared policy, Demo and app tests cover source selection, preset slopes, maximum override restoration and sleep behavior. A release bundle and installer preflight are required before handoff. Physical variable-speed testing needs an administrator to install the matching updated helper and remains a separate verification step.
