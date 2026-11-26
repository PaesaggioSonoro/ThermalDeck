# Project status

## Environment

Local development runs on an arm64 Mac16,7 with Apple M4 Pro, macOS 26.6.2 (25G83), Apple Swift 6.4, and Apple Git 2.54.0. The active Command Line Tools include macOS SDKs 26.5 and 27.0. Full Xcode is unavailable in the standard Applications locations and is required for xcodebuild verification. The local wrapper selects SDK 26.5 because the SDK 27 SwiftUI State macro plugin is absent from these tools. SwiftBuild emits missing optional developer search-path warnings. See [development setup](docs/development/setup.md).

## Readiness

| Area | Evidence and remaining work |
| --- | --- |
| Build | Debug and optimized app bundles built with SwiftPM/CLT and passed strict ad-hoc signature verification. The binary declares macOS 15 minimum. Xcode project, scheme and plists passed structural checks. Full Xcode and macOS 15 runtime testing are pending. |
| Temperatures | Mac16,7 presents 26 entries. Read-only AppleSMC and HID checks cover ten performance cores, four efficiency labels sharing two readings, five GPU clusters, and battery and system temperatures. Both performance-core banks returned parked placeholders in 18 of 120 further polls. Individual core displays retain the last valid value and its time during these gaps; calculations and history still require fresh readings. A further 120 samples through the updated source exercised 120 held core displays with no unexpected blanks after first measurement. Additional probes are available in the diagnostic catalog. |
| Battery power | The physical diagnostic probe reported 90% charge, external power, no active charging, and 0 W of battery flow. Tests cover signed current, zero, missing and invalid inputs. |
| Fan monitoring | Physical verification of both stopped fans at 0 RPM, firmware-reported 1,350–5,777 RPM bounds and mode 3. Live exports also captured both fans spinning during ordinary use. Other models are unverified. |
| Manual control | The installed helper reached Maximum on Mac16,7/M4 Pro. Restore Automatic returned both fans to 0 RPM. A second run quit from Maximum, then an independent probe confirmed both fan modes at 3 and the override flag at 0. See [fan control](docs/safety/fan-control.md). |
| Helper setup | Local builds open macOS Installer from Overview. The generated package reached the native install review, and its bundled app passed signature and helper checks. Administrator installation through the graphical flow remains unverified. |
| Curves | Quiet starts at 70 °C and reaches full speed at 95 °C; Balanced uses 65–90 °C and Performance uses 60–85 °C. All start at 25% and ramp linearly to 100%. The helper evaluates max(CPU Core Average, GPU Cluster Average) directly once a second and bounds each shared percentage target by its fan limits. Custom curves use the same source. Max Fans returns to the prior curve; Quit and sleep cancel it. Deterministic register, policy, Demo and app tests pass. Physical variable-speed verification requires installation of the updated helper. |
| Reliability | 62 Swift Testing tests passed, including curve endpoint retention through 100 °C, complete plotting ranges, real-sample inspection without bridging gaps, live curve handoff and failure restoration, and prior-profile restoration after Maximum. Native Demo QA exercised preset, custom, Overview, temperature-history and RPM inspection in Celsius and Fahrenheit. Physical variable-speed control and sleep/wake during an override, longer-duration profiling and battery impact remain unmeasured. |
| UI and privacy | The optimized app displayed live telemetry, charts, profiles, and Settings. Both native export dialogs saved parseable files with matching live samples. The Compatibility page previews a user-initiated report with model, app and OS version, and telemetry availability. Local history is opt-in. Monitoring remains unprivileged. |
| Notifications and login | Alert policy covers temperature, monitoring outages, loss of fan control, helper disconnect and unconfirmed restoration. End-to-end notification delivery remains unverified. The local app returned login-item unavailable. Installed registration needs verification. |
| Documentation and distribution | The README includes app branding, live CI and platform badges, an Overview screenshot, and source/helper setup instructions. Release, compatibility, safety and recovery documentation, CI configuration and local packaging are present. Passing hosted CI, Developer ID signing, notarization and public release remain pending. The name is provisional after finding another cooling project with the same name. |
| GitHub checks | Inspected all four failed hosted runs. Latest: actor-isolation error in SMC collection closures; earlier runs: non-Sendable notification settings crossing the main actor. Both paths were rewritten without disabling concurrency checking; 62 local tests pass. Hosted rerun and full Xcode verification remain pending. See [CI diagnosis](docs/development/ci.md). |
| Monitoring controls | Sensors supports sorting, grouping and visibility. Both menu bar pickers offer grouped readings, individual fans and Fastest fan, with a separate temperature decimal switch. Overview shows fan RPM and paired CPU and GPU peak and average values. History records up to four selected sensors. All charts have pointer guides and data readouts; both curve charts show flat outer sections through 100 °C and are over 50% taller. |

See [compatibility](docs/hardware/compatibility.md), [performance](docs/development/performance.md), and [distribution](docs/releases/distribution.md) for exact evidence and gates. Get the current committed checkpoint with `git log -1 --oneline`.

## Next verification

Install the matching updated helper and physically verify curve targets, temperature changes, Maximum-to-prior-curve restoration, and normal Quit. Variable-speed behavior has not yet been exercised with the root service on hardware.

With a compatible full Xcode installation, build the shared ThermalDeck scheme. Verify the minimum macOS runtime, notification delivery, physical sleep/wake and login behavior in an installed build.
