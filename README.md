<p align="center">
  <img src="docs/assets/app-icon.png" width="112" height="112" alt="ThermalDeck app icon">
</p>

<h1 align="center">ThermalDeck</h1>

<p align="center">
  <strong>Temperatures, fan speeds, and cooling controls for your Mac.</strong><br>
  A native macOS app with live charts and a customizable menu bar.
</p>

<p align="center">
  <a href="#requirements"><img src="https://img.shields.io/badge/macOS-15%2B-19363C?logo=apple&amp;logoColor=white" alt="macOS 15 or later"></a>
  <a href="#compatibility"><img src="https://img.shields.io/badge/Apple_Silicon-arm64-19363C" alt="Apple Silicon arm64"></a>
  <a href="Package.swift"><img src="https://img.shields.io/badge/Swift-6-F05138?logo=swift&amp;logoColor=white" alt="Swift 6"></a>
  <a href="https://github.com/PaesaggioSonoro/ThermalDeck/actions/workflows/check.yml"><img src="https://github.com/PaesaggioSonoro/ThermalDeck/actions/workflows/check.yml/badge.svg" alt="macOS checks"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-68BFB5" alt="MIT license"></a>
</p>

<p align="center">
  <a href="#features">Features</a> ·
  <a href="#getting-started">Getting started</a> ·
  <a href="#fan-control">Fan control</a> ·
  <a href="docs/user/monitoring.md">User guide</a>
</p>

<p align="center">
  <img src="docs/assets/overview.png" width="900" alt="ThermalDeck Overview in dark mode, showing both fans running near maximum speed, CPU and GPU peaks and averages, and a live temperature chart">
</p>

<p align="center"><sub>Overview on a 16-inch MacBook Pro with Apple M4 Pro.</sub></p>

## Features

| Feature | Details |
| --- | --- |
| **Live overview** | Prominent fan RPM readings, CPU and GPU peaks and averages, and a rolling temperature chart. |
| **Focused sensor list** | 26 temperature entries on the tested M4 Pro Mac. Sort by name or temperature, group by zone, and choose which sensors to show. |
| **Your menu bar** | Show up to two values alongside the app icon. Choose a sensor, the highest temperature, an individual fan, or the fastest fan. Toggle decimal temperatures. |
| **Cooling controls** | Choose Quiet, Balanced, Performance, or a custom percentage curve. Temporarily use Max Fans and return to the previous curve. Install the local helper inside the app. |
| **History and alerts** | Track up to four individual sensors, export CSV or JSON, and enable local notifications. Saved history is opt-in. |
| **Native preferences** | Light, dark, and system appearance, Celsius or Fahrenheit, and dashboard polling down to 0.5 seconds. Background polling uses at least 1 second. |

Both fans follow one shared percentage curve using the higher of CPU Core Average and GPU Cluster Average. Quiet starts at 70 °C and reaches full speed at 95 °C; Balanced uses 65–90 °C, and Performance uses 60–85 °C. Each starts at 25% and ramps linearly to 100%. Custom curves use the same temperature source.

## Getting started

ThermalDeck is currently available as a development build from source.

### Requirements

| Requirement | Details |
| --- | --- |
| System | macOS 15 or later on Apple Silicon |
| Toolchain | Swift 6 with compatible Xcode or Apple Command Line Tools |
| Hardware verification | 16-inch MacBook Pro with M4 Pro, model Mac16,7 |

### Build and open

```sh
git clone https://github.com/PaesaggioSonoro/ThermalDeck.git
cd ThermalDeck
Scripts/test.sh
CONFIGURATION=release Scripts/build-app.sh
open dist/ThermalDeck.app
```

The build script packages the app and its helper and applies an ad-hoc signature. The local build works without an Apple Developer membership. For SDK configuration or Xcode development, see the setup guide. [Development setup](docs/development/setup.md)

### Try Demo mode

Explore the interface, fan overrides, and saved curves with simulated telemetry.

```sh
open -n dist/ThermalDeck.app --args --demo
```

## Fan control

1. Open **Overview** and choose **Install Fan Helper**.
2. Complete the setup in macOS Installer and authorize it as an administrator.
3. Return to ThermalDeck and select a curve in **Profiles**, or choose **Max Fans** in Overview. Use **Use Automatic** to return cooling to macOS.

After a rebuild changes the app's signature, **Update Fan Helper** installs the matching helper. Normal Quit requests a verified return to Automatic.

<details>
<summary>Remove the fan helper</summary>

Restore Automatic, quit ThermalDeck, then run this command from the repository.

```sh
sudo /bin/bash Scripts/install-local-fan-helper.sh remove
```

</details>

Manual fan control changes the Mac's cooling behavior. ThermalDeck is provided as is, and its undocumented hardware interfaces can vary by device and macOS version. Review the recorded behavior and limitations before using fan control. [Fan control and safety](docs/safety/fan-control.md)

## Compatibility

Monitoring and Maximum-to-Automatic fan control have been physically tested on **Mac16,7 with Apple M4 Pro**, running **macOS 26.6.2 (25G83)**. The macOS 15 deployment target defines the minimum OS version. Additional Mac models and macOS versions need hardware validation.

The four efficiency-core labels share two physical sensor readings. CPU and GPU averages use the available core and cluster temperatures. Full hardware evidence and remaining checks are documented in the compatibility matrix. [Hardware compatibility](docs/hardware/compatibility.md)

## Privacy

Monitoring data, preferences, and alerts stay on your Mac. Disk history is opt-in, and you choose where to save exports. Compatibility reports can be previewed before copying. The app operates offline.

## Development

The project uses Swift 6, SwiftUI, AppKit, and Swift Charts. Swift Package Manager builds the app and its modules, with an Xcode project included for IDE use.

The current build is ad-hoc signed. Graphical helper installation has been checked through the Installer review screen. The variable-speed curve path is covered by register-level and app tests; physical variable-speed verification with the updated helper remains pending. End-to-end administrator installation, physical sleep/wake during an override, notification delivery, and login registration remain integration checks. The project status and release checklist track these items. [Project status](STATUS.md) · [Release checklist](docs/releases/distribution.md)

Bug reports, hardware compatibility reports, and focused pull requests are welcome. See the contribution guide for build instructions and the information to include in a report. [Contributing](CONTRIBUTING.md) · [Security policy](SECURITY.md)

## License

MIT, © 2026 ThermalDeck contributors. ThermalDeck is an independent project. The project name and bundle identifier are provisional. [License](LICENSE) · [Naming notes](docs/releases/naming.md)
