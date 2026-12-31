# FuelTrax first launch

A fresh, empty real garage opens with five setup steps. Someone with saved vehicles, trips or fill-ups goes straight to the regular app. An unfinished setup resumes on its saved step, including when the owner has already added cars. The first real drive begins when the driver deliberately uses **Start Driving**.

![Welcome screen with the FuelTrax pump mark, Track every trip headline and yellow Let’s get started button.](Design-audit/after/01-Welcome.webp)

## 1. Welcome

The welcome screen pairs the FuelTrax pump mark and wordmark on charcoal. Under **Track every trip**, the driver reads “Start a drive when you leave. See your fuel cost when you park.” **Let’s get started** works immediately. The welcome screen stays still. The remaining screens follow the iPhone’s appearance setting and show the current step. FuelTrax requests permissions when the driver uses the related feature.

## 2. Set up your car

Tap **Add Car**. The grid offers the Australian **2025 Toyota LandCruiser Prado 250** and **Add Another Car**. The Prado opens a studio preview with grade, exterior colour and nickname controls. Diesel and Toyota’s published combined estimate of **7.6 L/100 km** are prefilled. The custom editor opens with Diesel and Fuel Average selected. Either vehicle can use a personal photograph. A nickname is required. Make, model, year and fuel average are optional. [Toyota Australia](https://www.toyota.com.au/discover/news/all-new-landcruiser-prado-improves-off-road-capability)

**Add to My Garage** saves the car and its appearance to the real garage. Tap its name to edit it or **Add Car** to add another. **Continue** opens **Fuel average**. For the preset Prado, the row shows **7.6 L/100 km**. Choose **Use this estimate** to accept it or **Edit average** to use the figure from the dash. With multiple cars, **Fuel averages** lists them together with a separate edit action for each. A blank average displays **Not set**. The driver can continue and supply it later.

**Set up later** moves directly to the tour. Any cars already saved remain in the garage. If the driver leaves the garage empty, they can record unassigned after setup.

## 3. What’s the cost of fuel?

Each car has a price field beneath its name and fuel type. The field starts blank unless there is a saved price or an in-progress entry. Typing **195** shows **195 c/L = A$1.95/L**. The driver can fill in just some of the cars and tap **Continue**, or defer entry with **I’ll add it later**. An empty garage skips this screen.

The first saved price for a car takes effect at the start of the local day. A changed existing price applies from the time of the change. Returning to the step and submitting an unchanged price leaves its history intact. A receipt captures the price applicable at the start of its drive. **Add historical price** and **Correct trip price** in a receipt allow an explicit correction later.

## 4. Guided tour

| Stop | What the driver sees |
| --- | --- |
| **Today** | A callout highlights **Start Driving** and explains “Tap Start when you leave. Tap Stop when you park.” Recording stays idle. |
| **Trips** | **Example trip** previews the receipt and highlights the independently editable kilometre and litre fields. The example stays outside the real trip history. |
| **Garage** | A callout shows where to add a car and find its fuel average and pump price. |

Each stop uses a yellow outline to identify the relevant controls. The instruction appears beside the highlight. At accessibility text sizes it appears first, with the screen preview below it in the same scrollable area. Use **Next** or **Back** to move between stops. **Skip Tour** opens the Pro introduction. The tour stays read-only and requires no location access.

## 5. Try Pro

**You’ve unlocked 3 days of Pro.** introduces the two levels of access. Free includes manual drives, multiple cars, unlimited trip history, independent distance and fuel corrections, fill-ups and daily totals. Pro adds detailed reports, CSV export, receipt scanning, custom sensor profiles and tools such as the drive planner, fuel budgets and Learn My Car.

Expand **What if I buy Pro?** to read about optional paid coverage. Tap **Start Using FuelTrax** to open Today and begin **72 hours** of Pro. The app records the original start and expiration locally. There is no checkout, subscription, payment requirement or auto-renewal. After expiry, Free remains available and the owner keeps their cars, trips, fill-ups and edits. A verified purchase continues to provide its covered features. The optional Australian offer is **A$19.99** once for the current major version and the next five. An optional **A$5.99** extension adds two major versions.

## The first real drive

![Today with an empty garage, showing Start Driving, Add Vehicle and Try Demo.](Phase1.5/Screens/light/after/EmptyToday.webp)

1. **Choose the driving vehicle.** FuelTrax preselects a sole active car. In a multi-car garage, use **Driving vehicle** to remember a car or choose **Assign after drive**. The separate **All Cars** filter changes the dashboard totals.
2. **Tap Start Driving before leaving.** With GPS enabled and permission undecided, iOS asks for location access while using the app. Grant access for measured distance, or enter kilometres later. Driving Mode shows the selected car, or **Assign after drive**, along with duration, cost, fuel and distance as measurements become available. Minimise the screen to use the other tabs while recording.
3. **Tap Stop Driving when parked.** FuelTrax saves the drive and opens **Trip receipt** when the iPhone app is in the foreground. A trip can also be entered from **Today → Log a Trip**.
4. **Review the cost.** A 24 km drive at 9 L/100 km and 195 c/L uses 2.16 L and displays **A$4.21**. Entering 2.40 L changes the cost to **A$4.68**. A subsequent correction to 24.1 km preserves that cost. Each override has its own undo action. **Price needed** indicates a missing applicable price. **Fuel needed** appears when a price is known but litres cannot be calculated.

An unassigned drive can be completed later. Add a vehicle in Garage, reopen the receipt, choose **Assign vehicle**, review the proposed cost and tap **Confirm assignment**. The receipt preserves manual distance and fuel entries.

## Returning to FuelTrax

| Where to go | What is available |
| --- | --- |
| **Garage → Add Vehicle** or **Garage → [car] → Edit** | The regular car editor includes pump price and an effective date. An existing car can receive a new price or fuel average for future estimates. |
| **Garage → Tracking & route privacy** | Manage GPS access and the optional **Save route map** switch. GPS can measure distance while route storage is off. |
| **Garage → [car] → Pairing & sensor diagnostics** | Available for **Pair Dongle**. Choose **Scan for adapters** to begin Bluetooth pairing. Sensor support depends on the car and adapter. |
| **Log Fill-Up** | Choose a car and enter litres. Pump price and receipt total are optional. A dated pump price can supply the price for subsequent drives. |
| **Garage → Notifications** | Enable trip alerts or a scheduled evening summary and request notification access when needed. |
| **Garage → Try Demo** | Explore a separate garage with a Prado, City hatch, five sample drives, six fill-ups and a simulated adapter. Between drives, **Exit demo** in the toolbar of each main tab returns to the real garage. A fresh, empty Today dashboard also offers **Try Demo**. [Demo screenshot](Phase1.5/Screens/light/after/Today.webp) |
| **Garage → FuelTrax Pro & restore** | View the trial expiration, purchase coverage or restore a purchase. The demo garage uses its own simulated purchases. |

A completed first launch returns to the regular app on subsequent visits. Opening mid-recording recovers the active drive. **Stop Driving** remains the deliberate action that ends it.

## Project evidence

| Behaviour | Source |
| --- | --- |
| First-launch eligibility, navigation and progress | [App entry](../App/FuelTraxApp.swift) · [Flow](../App/Onboarding/OnboardingFlow.swift) · [Guided tour](../App/Onboarding/GuidedTour.swift) · [Saved progress](../App/Onboarding/OnboardingState.swift) |
| Car and price setup, driving selection and storage | [Car and price steps](../App/Onboarding/CarAndPriceSetup.swift) · [Garage screens](../App/Garage/GarageView.swift) · [Garage storage](../App/Garage/GarageStore.swift) · [Runtime](../App/FuelRuntime.swift) |
| Pro introduction and access | [Pro step](../App/Onboarding/OnboardingProStep.swift) · [Trial and access rules](../Sources/FuelIntegrations/OnboardingTrial.swift) · [Purchase store](../App/Integrations/PurchaseStore.swift) |
| GPS, route privacy and optional pairing | [Today](../App/Journal/TodayView.swift) · [Tracking settings](../App/Tracking/TrackingViews.swift) · [Recording controller](../App/Tracking/TrackingController.swift) · [Bluetooth adapter](../App/Tracking/BluetoothAdapter.swift) |
| Receipts, corrections and backdated entries | [Trip model](../Sources/FuelCore/Models.swift) · [Trip receipt](../App/Journal/TripDetail.swift) · [Missed trip](../App/Journal/TripsView.swift) · [Fill-up form](../App/Reports/FillUpForm.swift) |
| Test journeys | [Onboarding UI tests](../UITests/OnboardingUITests.swift) · [Tracking UI tests](../UITests/TrackingUITests.swift) · [Journal UI tests](../UITests/JournalUITests.swift) · [Receipt management UI tests](../UITests/ReceiptManagementUITests.swift) |

The [project README](../README.md) records build and test results. Hardware verification remains outstanding for fuel readings on the physical Prado, locked-phone recording on the road and the CarPlay head unit.
