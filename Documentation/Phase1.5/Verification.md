# FuelTrax Phase 1.5

[Open the visual comparison](Gallery.html)

## From the car to the receipt

Today opens with the date and dashboard vehicle filter. The charcoal summary shows the day’s known fuel spend, distance, fuel and trip count. An empty period shows a known zero. A drive with missing measurements shows what is missing. The yellow **Start Driving** button is the recording action. In a multi-car garage, the steering-wheel menu selects the car for the next drive independently of the dashboard filter.

Once a drive starts, its vehicle, running cost, distance and elapsed time replace the button. The expanded player shows a live map and measurements. Use the chevron or drag the vehicle header down to minimise it. The compact player sits above the native tabs and reopens with a tap or upward drag. **Stop Driving** saves the current drive and opens its receipt. The editable distance and fuel, historical price tools, calculation details, undo and image sharing remain available.

## Reading the map

The same recorder that measures the drive supplies the map’s accepted GPS fixes. The start flag and vehicle marker bound the recorded path. Lines break at signal gaps. Pan or zoom to inspect the map, then tap the recenter control to follow the car again. The interface distinguishes a last known position from current GPS and explains unavailable readings.

With **Save route map** off, the live coordinates exist in memory for the open drive and clear when it ends. Closing and relaunching the process also clears unsaved positions. Turning saving on mid-drive applies to subsequent fixes. A saved route can be reopened from its receipt. Widgets, Live Activities and CarPlay continue to receive their existing summaries.

## Reports and Tools

Today includes a compact seven-day spending chart and its total. Reports uses hourly, daily or monthly buckets appropriate to the selected period. Day remains available in Free. Week, Month, Year and Custom reports respect the existing Pro access check. Detailed Breakdown contains measurement sources, weighted consumption, cost per 100 km, missing-data explanations and vehicle comparisons. CSV export uses the selected report’s trips.

The five tabs are Today, Trips, Reports, Tools and Garage. The Tools grid opens Trip Planner, Fuel Budgets, Commute Comparison, Learn My Car, Receipt Scanner and Dongle Tools. The scanner uses the existing receipt capture, OCR, review and fill-up workflow. Dongle Tools opens the selected car’s adapter configuration or sensor readings. The original feature-specific purchase and trial checks apply at these entry points.

## Visual design

FuelTrax uses the charcoal instrument panel as a recurring surface for spend, the active drive and the completed receipt. Yellow emphasises the amount or primary driving action. Orange identifies secondary actions and light-map routes. System text styles, rounded monospaced readings and accessible layouts carry across tabs. A native launch storyboard and the first SwiftUI frame share the same centred pump mark and charcoal background. The reveal waits for the first interface update, with no artificial loading timer.

## What changed after the simulator review

- The first spending chart rendered a short mark at each amount. The revised chart draws each column from zero to its actual cost. The same weekly fixture shows A$5.68 in both builds. Its two trips account for 36.8 km and 2.95 L.
- The first version of the expanded map could crop the start flag early in a drive. It now keeps the flag and car in view during the first stretch. Increasing the privacy caption contrast gave 18.82:1 in the shipping light screenshot and 17.01:1 in dark.
- In the original transition the cost and Stop button faded over Today without moving. The first replacement briefly collapsed into a floating capsule and reloaded the map. The revised player keeps the map mounted and moves the vehicle and cost into the native accessory. Seven frames per direction are available for each appearance. [Original frames](Frames-Before.jpg) · [Light frames](Frames-Light.jpg) · [Dark frames](Frames-Dark.jpg)
- With system Reduce Motion enabled, the map, amount and Stop button hold their positions through a short fade. Starting, minimising, expanding and stopping the same trip reached the saved receipt. [Reduced-motion recording](Player-Reduced-Motion.mp4)
- Saving a manual receipt correction now brings the updated amount back into view after the keyboard closes.

## How to read the comparisons

The gallery pairs the original build with the revised app on the same iPhone 17e simulator. The former Tools links and report breakdown lived inside Reports, so their before images show those sections. The previous scanner entry was inside Log Fill-Up. The previous dongle entry was inside the selected vehicle in Garage. Year and the live map in the ordinary garage have a single image per appearance because they were introduced in this phase.

The regular driving examples use FuelTrax’s separate demo garage. A second route uses simulated Core Location updates in a fresh ordinary garage, permanent route saving disabled and a manually started Prado drive. Its bends follow the supplied positions. Start, pan, recenter and Stop all run through the same app controls a driver uses.
## Regression results

| Check | Result |
| --- | --- |
| Swift package tests | 49 passed across FuelCore, FuelTracking, FuelReports and FuelIntegrations. Coverage included calendar and daylight-saving boundaries, partial costs, route gaps and temporary coordinate privacy. |
| App-hosted tests | All 16 passed, including local StoreKit purchase, entitlement revocation, the three-day trial, garage isolation, OCR, receipt image export, widget summary updates and CarPlay connection during manual recording. |
| Simulator UI tests | All 17 cases passed across the full suite and focused reruns. Three cases were rerun after correcting their automation for a combined accessibility label, a system share popover and the simulated starting location. |
| Accessibility and layout | The largest accessibility text size kept Start and Stop reachable. The Tools grid showed six entries in two columns at 830 points and in one column at 314 points or the largest accessibility text size. Descriptions and Pro captions measured 7.00:1 contrast in the final light capture and 7.85:1 in dark. |
| Builds | The normal app, embedded widget and UI test targets built for iOS Simulator. The CarPlay configuration compiled for a generic iOS device with signing disabled. |

All screenshots and recordings came from an isolated iPhone 17e running iOS 27.2 in Simulator. The media gallery contains 68 full-resolution screenshots and 32 before-and-after pairs. The other four screenshots cover additions across the two appearances.

The original and revised builds both emitted an intermittent SwiftUI frame-dimension warning. The final full run logged it in nine UI flows. XCTest provided no symbolicated source location. The affected screen captures and interaction checks completed.

The session exercised simulated GPS, adapter data, local StoreKit and synthetic receipt OCR. Physical GPS and Bluetooth adapter behaviour, an actual camera capture, a vehicle head unit, and a live App Store purchase still require hardware or store testing.
