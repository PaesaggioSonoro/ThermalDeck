# GitHub checks

The macOS workflow runs Swift tests, verifies a packaged app, and builds the shared Xcode scheme. It records the selected Xcode, Swift and SDK versions so toolchain differences are visible in each run.

## Investigated failures

The [2026-11-26 run](https://github.com/PaesaggioSonoro/ThermalDeck/actions/runs/45793282116) failed during compilation in the Swift tests step, before any test could run. Its diagnostic was `sending 'connection' risks causing data races` in AppleSMCSource. The non-Sendable SMC connection was captured by a collection closure that also accessed actor state, then used again afterward. The reader now uses ordinary loops for discovery, temperatures and fans, keeping those accesses in the hardware actor without asserting unchecked Sendable conformance.

The [2026-11-15 run](https://github.com/PaesaggioSonoro/ThermalDeck/actions/runs/43737154612) and both [November 12 runs](https://github.com/PaesaggioSonoro/ThermalDeck/actions/runs/43282361346) failed when notification settings crossed the main-actor boundary. Older SDKs do not declare UNNotificationSettings Sendable. LocalAlerts now extracts the authorization-status integer inside the completion callback and resumes its continuation with that scalar only.

The runner image for the latest failed run lists Xcode 16.4 as its default; local development uses a newer Swift 6.4 toolchain. Strict concurrency checking remains enabled. These fixes need a new hosted run after the commits reach GitHub; a locally passing test suite does not establish a passing Xcode build or hosted status.
