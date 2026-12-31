# FuelTrax design audit

[Open the before-and-after gallery](Gallery.html) · [Today comparison](Today-comparison.jpg) · [Driving Mode comparison](Driving-comparison.jpg) · [Widget comparison](Widget-comparison.jpg)

## The drive begins on Today

The original dashboard gave the demo banner, vehicle selector, two logging shortcuts and start button almost equal visual weight. On the revised dashboard, the driver sees the selected car immediately above a full-width yellow **Start Driving** button. Fuel spend and recent trips follow in a native list. **Log Fill-Up** and **Log Missed Trip** remain within reach. **Exit demo** sits in the navigation toolbar.

During a drive, the amount has the largest type on a charcoal surface. The cost source appears immediately below it, so a driver can tell whether an amount is estimated. The other readings have stable positions and explicit units. **Stop Driving** stays pinned to the bottom, including when the readings scroll. Minimising a drive leaves its timer and cost above the tabs. Stopping opens the receipt.

## Findings and changes

| Surface | What the original screens showed | What changed |
| --- | --- | --- |
| First launch | A decorative gauge competed with the first instruction. Cards, outlined car choices and step decorations changed shape from screen to screen. | The welcome pairs the pump mark with the wordmark. One sentence explains the drive. Car choice, averages, prices and trial details follow the same heading and button hierarchy. Price conversion and deferral remain visible. |
| Guided tour | The callout, spotlight and live-looking sample controls competed for attention. Large type left too little height for the explanation. | Each stop has one instruction and a highlighted target. At accessibility sizes or short heights the instruction and preview share a scroll area while tour controls stay available. The preview cannot start a recording. |
| Today and Driving Mode | A full-width demo strip and multiple card backgrounds diluted the primary action. The recording screen repeated small icons, rules and a continuously pulsing status mark. | The manual action and amount carry the brand colour. Native list sections, a single rule and quieter measurement labels establish the hierarchy. Recording has an explicit text label. |
| Trips and empty states | Repeated vehicle and date treatments made similar drives hard to tell apart. Empty layouts left little direction about how a trip gets there. | Trip history groups entries by day. Tag or vehicle, amount and distance make each row identifiable. The empty state explains when a drive will appear and exposes the existing missed-trip action. |
| Receipts and sharing | Separate visual treatments for cost, source and actions made it harder to find the total and the few values a driver can correct. | The amount, route-independent totals, vehicle and measurement source read together. Corrections use native form controls and sheets. A dedicated share layout keeps the amount prominent and excludes notes and location details. |
| Fuel and reports | Dense summary sections and secondary tools competed with the spend total. Entry screens used “Optional” in required fields. The planner showed a result before it had enough inputs. | Reports lead with spend. Fuel history pairs dates with amounts, required fields use appropriate prompts, and the planner shows its estimate when inputs support one. Learn My Car puts the measured and current averages above their evidence. |
| Garage, diagnostics and purchases | Decorative icons, repeated captions and lengthy explanatory copy made settings and purchases harder to scan. | Standard settings rows, toolbar editing and contextual footers give each control one place. Trial, coverage, purchase and restore actions retain their separate meanings. |
| Widget and Live Activity | Branding and status competed with the amounts inside the narrow system layouts. | The same charcoal, yellow and orange palette carries onto the widget, Lock Screen and Dynamic Island. Cost leads, distance stays readable and recording status has a text equivalent. |

## Typography, interaction and accessibility

System text styles provide the scale for labels, values, navigation and forms. Monospaced digits keep changing measurements steady. Orange identifies interactive text, while charcoal on yellow distinguishes the main driving action. The fixed brand token pairs have calculated contrast ratios of approximately 11.5:1 for charcoal on yellow, 6.2:1 for action orange on white and 7.8:1 for dark-mode action orange on charcoal.

The app keeps its existing start and stop feedback. Numeric transitions and short presentation fades respect Reduce Motion. Removing the decorative sweep and recording pulse also removes recurring presentation work. The native tab bar, menus, navigation stacks, form sheets, share sheet and system accessory retain familiar dismissal and focus behaviour.

## Review method

The comparison uses builds of the original and revised source on the same iPhone 17 Pro simulator. Screens were visited through their normal controls. Separate test garages supplied sample data for onboarding, driving, reporting, receipt correction and test purchases. The clock, changing driving readings, and system share suggestions can differ between captures. The paired widget renders use the actual SwiftUI views with the same size, timestamp and data.

## What the second review caught

- The largest text size clipped the tour instructions. The updated layout scrolls the instruction and its preview together. Back, Skip Tour and Next stay available.
- A rounded Reports section clipped the edge of “Fuel spend” and its date. The final summary restores the native row insets and adds vertical clearance. The comparison chart places vehicle names beside the bars and labels its currency ticks. [Final report and receipt components rendered with SwiftUI](Report-components.png)
- A single saved car occupied half a row in setup, and the welcome logo sat far from its heading. The updated setup gives a single car a full-width row and keeps the wordmark with the headline. [Final welcome layout in an offscreen macOS SwiftUI host](Welcome-component.png)
- The native expanded Dynamic Island wrapped its demo status. The final layout puts the demo qualifier beside the vehicle name. The on-screen sample receipt also identifies its demo garage when opened directly.
- The dashboard links had extra layout space outside their buttons. Their labels now own the touch area. The empty trip history has one missed-trip action, and the toolbar takes over once the list has entries.

## Verification and evidence

| Check | Result |
| --- | --- |
| Visual inventory | 53 before-and-after pairs and four additional single captures. The gallery identifies early revisions, transitions and matched widget renders. |
| Swift package regression tests | 44 passed. Coverage includes cost arithmetic, prices, trip recording, recovery, reports and purchase coverage rules. |
| Revised-build iPhone simulator tests | 10 passed. The journeys exercised manual driving and stopping, minimising, large text, setup, Garage, simulated adapters, reports, native sharing, the capture of a saved route and the exported receipt. The share test verified the same PNG after private trip-tag and route changes. |
| Simulator and CarPlay compilation | The final app, widget and test bundles built for arm64 iOS Simulator. The CarPlay configuration built for an unsigned iPhone device destination. |
| Source boundaries | The calculation, tracking and integration packages, garage storage, purchase store, configuration and onboarding persistence files match the original source. |
| System surfaces | The Lock Screen activity and both native Island presentations were captured. The gallery includes a real widget-gallery capture and a matched pair of production widget renders. The final chart and receipt component render uses a macOS SwiftUI host. |

The 17 Pro was returned to its owner during the final review. The full 29-test Xcode regression run, automated accessibility scan, dedicated dark-mode and landscape captures, and final iPhone screenshots for the labelled revisions remain pending. A supplementary original-build run also missed the onboarding start button and a chart heading. Its earlier complete baseline and the additional single images are identified in the gallery. The handoff build includes the revised tour, chart and receipt. The latest button hit-area and empty-journal adjustments were compiled after handoff.

CarPlay uses the existing system information template. A physical head unit, Bluetooth adapter, on-road measurement, physical haptics, VoiceOver listening session and production purchase were outside this simulator run. The report's purchase checks refer to the coverage rules and the isolated demo purchase flow. [Apple’s CarPlay testing documentation](https://developer.apple.com/documentation/carplay/testing-your-app-in-carplay-simulator)
