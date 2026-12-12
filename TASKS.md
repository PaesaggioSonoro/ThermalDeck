# Tasks

| ID | Work | State |
| --- | --- | --- |
| TD-00 | Environment, Git and recovery | Complete |
| TD-01 | Reference review, architecture and hardware boundary | Complete |
| TD-02 | Launchable native foundation | Complete |
| TD-03 | Temperature discovery, validation and polling | Complete, partial model mapping |
| TD-04 | Physical fan monitoring | Complete, stopped and spinning states observed |
| TD-05 | History, charts and notifications | Complete, policy tested |
| TD-06 | Control feasibility and simulation | Complete, simulated only |
| TD-07 | Validated hardware control and helper | Max Fans, Restore Automatic and normal-quit handoff physically verified on Mac16,7. Sleep/wake during an override remains unverified. |
| TD-08 | Profiles and curve editing | Three presets and the shared percentage editor implemented. Saved curves run in live or Demo sessions; physical variable-speed verification is pending. |
| TD-09 | UI and integration | Complete, local smoke tested |
| TD-10 | Reliability and performance | Complete, physical sleep/wake unverified |
| TD-11 | Optional advanced features | Export, display options, battery power, and local diagnostics complete. Update checking awaits a release endpoint. |
| TD-12 | Local release preparation | Complete, distribution gates pending |
| TD-13 | Sensor, menu bar, polling and shared percentage controls | Implemented and checked in the QA app |
| TD-14 | Maximum fan override and prior mode restoration | Verified in Demo and on the development Mac. Automatic is the only prior mode for live overrides. |
| TD-15 | Cooling shortcuts, selected sensor history and fan alerts | Implemented. Native notification delivery and the menu bar actions need installed testing. |
| TD-16 | Live curves and adjustable fan targets | Three temperature presets and custom shared curves implemented using max(CPU Core Average, GPU Cluster Average), with helper-side sampling and bounded targets. Tests pass; physical variable-speed verification requires the updated helper. Independent fan controls are deferred. |
| TD-17 | Discover and name more M4 Pro temperatures | AppleSMC and HID verified on Mac16,7. Additional probes are available in the diagnostic catalog. |
| TD-18 | Match the M4 Pro Sensors list to Macs Fan Control labels | 26 requested entries, with four efficiency-core labels sharing two sensor readings. |
| TD-19 | Match automatic menu bar temperatures to Sensors | Uses visible readings and the same precision. The dropdown identifies the source. |
| TD-20 | Group menu bar choices and revise Overview | Both slots support grouped sensor and fan readings. Overview prioritizes RPM and compares CPU and GPU peaks and averages. |
| TD-21 | Install the local fan helper from Overview | Package verified and native Installer review tested. Administrator installation through this flow remains to be verified. |
| TD-22 | Refresh the project README | App icon, platform and CI badges, Overview screenshot, feature summary, and source/helper setup instructions added. Links, assets, and rendered presentation checked. |
| TD-23 | Keep performance-core temperatures visible during parked sensor gaps | Retain each core's last valid measurement for Sensors and individual menu bar readouts. Preserve its measurement time, exclude held values from fresh telemetry, and clear the cache after sleep/restart. Regression tests cover gaps, bank recovery and expiry. |
| TD-24 | Enlarge and inspect charts | Curve charts extend through 100 °C with flat outer sections and larger plotting areas. Hover guides/readouts cover presets, Custom, Overview and both History charts. Custom control honors its last percentage instead of forcing 100% at 90 °C. |
| TD-25 | Revise default profile temperatures | Quiet 70–95 °C, Balanced 65–90 °C, Performance 60–85 °C. Each starts at 25% and ramps to 100%; profile labels, plots and documentation use the new thresholds. |
| TD-26 | Diagnose failing GitHub checks | All four runs failed compilation before tests. Fixed SMC actor-closure isolation and notification-settings transfer, and added toolchain version logging. Local tests pass; hosted rerun remains pending. |
| TD-27 | Show live profile chart position and selected mode | Both profile charts have a persistent current-temperature guide, curve intersection points and measured fan percentages. Quiet/Balanced/Performance icons match graph colors, active modes use checkmarks, and inactive Automatic uses a gray fan. |
| TD-28 | Keep running when the dashboard closes | Closing the red button or Command-W leaves the app and menu bar controller running. Native Demo checks preserve the process, monitoring history and Maximum mode across close/reopen; explicit Quit exits. |
| TD-29 | Configure Dock visibility and simplify the status menu | Show icon in dock is persisted and defaults on. Open or minimized app windows retain the Dock icon; closing all windows hides it when disabled. Opening the status menu raises an open app window. Menu commands are Show ThermalDeck, a five-profile submenu, a reversible Max Speed toggle and Quit. Settings migration and menu-state regression tests pass; native Demo checks cover Dock transitions and Quit. |
| TD-30 | Reliably foreground the dashboard after hidden-Dock reopening | Show ThermalDeck and Command-0 share a deferred window-focus handoff. It waits for the dashboard, unhides/activates the app, restores a minimized window and explicitly makes it key/front. Focus is checked during a bounded retry; closing the target cancels it. Regression tests cover delayed creation/activation, cancellation, replacement and timeout. |
