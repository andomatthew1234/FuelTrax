# FuelTrax driving experience

## What a driver sees

Tap **Start Driving** on Today. The dark Driving Mode opens with the selected vehicle, current cost, measurement source, distance, fuel, elapsed time and average consumption. If kilometres, fuel or price are missing, the screen identifies the missing input. A vehicle can be assigned after driving.

**Minimise** returns to the tabs while the same recording continues. Tap the banner above the tabs to return. **Stop Driving** saves the trip and opens its receipt. A stop from the Lock Screen saves the same trip and queues its receipt for the next foreground visit.

The demo garage uses the same screens and persistence path, with its own data store and simulated inputs. Select Prado on Today for a priced drive with simulated fuel-rate readings. Select the hatch to explore estimates from its saved average.

## Simulator captures

| Presentation | Image |
| --- | --- |
| Full-screen Driving Mode | [Driving Mode](Driving-Mode.png) |
| Minimized drive above the tab bar | [Active-trip banner](Active-Trip-Banner.png) |
| ActivityKit on the awake Lock Screen | [Lock Screen](Lock-Screen-Live-Activity.png) |
| Expanded Dynamic Island after a long press | [Expanded Dynamic Island](Dynamic-Island-Expanded.png) |
| Editable trip receipt | [Trip Receipt](Trip-Receipt.png) |
| PNG produced by the native sharing renderer | [Shareable receipt](Shareable-Receipt.png) |

The Lock Screen and Dynamic Island images show the iOS Simulator’s native ActivityKit presentations. The expanded capture preceded a five-point increase to the trailing inset. The editable receipt shows the demo garage’s 26-minute Prado trip. The shareable PNG uses the 28-minute acceptance fixture and the app’s production renderer. Sharing excludes coordinates, route maps and private trip tags.

## Verification on 1 December 2026

All 44 Swift package tests and all 29 distinct simulator tests passed across the final verification runs. The simulator total comprises 16 hosted tests and 13 interface tests. The simulator app and unsigned CarPlay configuration both built successfully.

- Swift package tests exercised live-to-receipt parity, missing prices, partial sensor coverage, stale GPS, disconnects, route privacy, recovery and progressive demo sampling. A 24 km drive at 9 L/100 km and 195 c/L yielded 2.16 L and A$4.21. Entering 2.40 L yielded A$4.68, including after changing the distance to 24.1 km.
- iPhone 17 and 17e simulator tests exercised manual start and stop, GPS acceptance and denial, unassigned recovery, Dynamic Type, all four tabs, dashboard vehicle filtering, route expansion, onboarding, purchases, trial expiry and reporting. The iPhone 17 hosted suite passed the local StoreKit purchase, extension, restore and revocation case. The 17e had presented an Apple Account prompt during its earlier run.
- Activity and CarPlay tests sent current, stale, duplicate and wrong-garage stop requests. The CarPlay test connected and disconnected the production template observer both parked and during a drive, injecting the system presentation callback. A live system activity on the iPhone 17 Pro simulator reopened the corresponding drive.
- Debug app and widget builds targeted iOS Simulator. An unsigned CarPlay build targeted the iOS device SDK.

## Physical validation

Real GPS accuracy, haptic feel, long-drive battery consumption, Prado sensor support, BLE disconnect recovery and actual CarPlay head-unit behavior still need a vehicle and physical hardware. Background measurement delivery depends on iOS scheduling and permissions. The time display runs natively while measured values reflect the latest available sample.

## Usage checkpoint

At 1% remaining, the working tree contained the Driving Mode, banner, frozen measurement inputs and progressive demo implementation. Receipt and Live Activity integration, simulator tests and image inspection were in progress. One banked reset was redeemed before verification continued.
