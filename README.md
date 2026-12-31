# FuelTrax app

When I took a drive down to the local supermarket, I was left wondering: "what did that drive cost me in fuel?". We found out that our car tells us excactly how much fuel we used in L. We went through a series of calculations to find one drive to a supermarket cost us A$2.74. This eye-opening experience truly showed us how much our trips costed.

So I thought *why can't we automate this?* I developed the app called FuelTrax. The idea is that an algorithm will find out how many L of fuel you used in the car and did those calculations for us to find how much we spent on that drive. You click Start Driving when you leave and Stop driving when you come back! We eventually added History, Feed, a Fuel map to see nearby fuel stations using an API, and veichle customisation along the way.

**Overview**
FuelTrax answers the real question of: “What did that drive cost me?” for a household of cars. In **Today**, tap **Start Driving** before leaving and **Stop Driving** when parked. The live trip shows the travelled route, current cost, distance, fuel used during that car and elapsed time. Swipe down anywhere outside the map to minimise it, then tap or swipe up on the player above the tabs to return. Stopping opens an editable receipt, which you can share as an image. 

**Onboarding**
The Onboarding guides you through how to use the app, how it works, and adding cars. 
To read if you want to learn more:
[First-launch guide](Documentation/Current-onboarding-experience.md) · [Welcome screen](Documentation/Design-audit/after/01-Welcome.webp) · [Empty garage](Documentation/Phase1.5/Screens/light/after/EmptyToday.webp) · [Demo dashboard](Documentation/Phase1.5/Screens/light/after/Today.webp)

[Vehicle identity and verification](Documentation/Phase1.6/Verification.md) · [Vehicle screenshot gallery](Documentation/Phase1.6/Gallery.html) · [Prado finishes and asset sources](Documentation/Phase1.6/Vehicle-artwork.md)

## Garage and veichles

### Veichle support
You can add **any car you like** to FuelTrax by simply entering the name and the quoted full efficency for highway, average, and city driving. You can add some personlisation by adding a photo.

We also support a list of optimised veichles. These veichles:
* Have a **3D model** so you can see the car in an overview
* **Support for customisation** (changing the color/finish, wheels, accessories, gear, numberplate, accent finish, ect) to truly personlise your car (or your dream car).
* **Autofill** the values of fuel efficency so you don't have to go searching for it on every car
* Are **preset** with your car options for the best experience

We continually grow this car list overtime. If you have any cars you'd like on the list, let us know by contacting us!

### Fully supported + additional feature cars from the optimised/preset car list 

Some cars like the Toyota Prado 250 are fully supported with additional features and testing. Not all cars are like this as this takes significant time.
Perks of this include:
* Reviewed designs and options
* More accurate fuel efficency from real-world testing
* More customisation options

The Prado 250:
* Adds ten selectable accessories: bull bar, roof rack, snorkel, side steps, roof basket, LED light bar, side awning, rear ladder, rear spare wheel and tow hitch. 
* Prado owners can also choose ride height look, headlight tint, trim finish, rim design, wheel size and road or all-terrain tyre look. 
* The factory Prado artwork shows paint changes, stronger animated accessory silhouettes, and illustrative changes for windows, lamps, trim, wheels, tyres, ride height and bonnet stripe. 
* Tapping gear highlights its position on the car and names it under the preview; rear equipment is marked at the tailgate edge in this front-angle view. 
* Reduced-motion settings shorten the accessory transition. 
* The towing preview offers a caravan or box trailer; the selected style appears in the illustrative 3D sketch and as a lightweight convoy mark during a Towing drive. 

### Optimised/preset car list

<details>
<summary><strong>Toyota</strong> (6 models)</summary>

* Toyota Prado 250 (2025) (**fully supported + tested**)
* Toyota HiLux Double Cab (2022)
* Toyota LandCruiser 79 Double Cab (2024)
* Toyota Corolla Hatch (2023)
* Toyota LandCruiser 300 (2023)
* Toyota RAV4 (2022)

</details>

<details>
<summary><strong>Audi</strong> (1 model)</summary>

* Audi Q5 (2017, 2018, 2019, 2020 models) (**partial support**)

</details>

<details>
<summary><strong>Subaru</strong> (2 models)</summary>

* Subaru Impreza (2022) (Hatch + Sedan models)
* Subaru Outback (2023)

</details>

<details>
<summary><strong>Ford</strong> (2 models)</summary>

* Ford Ranger (2020, 2022 models)
* Ford Everest Next-Gen (2023)

</details>

<details>
<summary><strong>Isuzu</strong> (1 model)</summary>

* Isuzu D-MAX Dual Cab (2023)

</details>

<details>
<summary><strong>Mitsubishi</strong> (1 model)</summary>

* Mitsubishi Triton MV Double Cab (2024)

</details>

<details>
<summary><strong>Kia</strong> (1 model)</summary>

* Kia Carnival KA4 (2023)

</details>

<details>
<summary><strong>Hyundai</strong> (1 model)</summary>

* Hyundai i30 PD Hatch (2023)

</details>

<details>
<summary><strong>MINI</strong> (1 model)</summary>

* MINI Cooper S 3-Door F56 (2022)

</details>

<details>
<summary><strong>Suzuki</strong> (1 model)</summary>

* Suzuki Jimny 3-Door (2023)

</details>

<details>
<summary><strong>Holden</strong> (1 model)</summary>

* Holden Commodore (2017)

</details>

<details>
<summary><strong>Volkswagen</strong> (1 model)</summary>

* Volkswagen Golf GTI MK7.5 (2019)

</details>

<details>
<summary><strong>BYD</strong> (1 model)</summary>

* BYD Shark 6 (2025)

</details>

<details>
<summary><strong>Mazda</strong> (1 model)</summary>

* Mazda CX-5 (2022)

</details>

 [Models and specification sources](Documentation/Vehicle-catalogue.md)

 ### Adding cars
 You can add a car:
 * **On the onboarding:** select "Add Car" and choose your car.
 * **After the onvoarding:** on the Garage page, scroll across the Veichle carosel and select Add Car. Choose your car, cick "Add to my garage", and enjoy!

### Customising your car

If you have added a car from the optimised/preset car list, there are a variety of customisation options to personlise your car. 
Head to Garage and select your car. Then, select Apearance and Customisation.
Here, you can edit your car! Here are some options to choose from (this gets updated frequently):

* Customise your **exterior color** from the colors that were included stock with the car. 
* **Window Tint**, **Bonnet stripe**, and **Accent Finish** options availible on the Finish tab.
* **Wheel color**
* **Wheel style** on supported car models
* **Accessories** like roof racks, side steps, roof basket, LED light bar, side awning, and tow hitch. This varies by car.
* **Towing** customisation to change and customise the trailer that shows when you are driving with TOWING mode on. Choose your caravan from Touring Caravan, Pop-top caravan, Teardrop camper, Off-road caravan, and family tandem caravan. Choose your trailer from Box Trailer, Cage trailer, and Enclosed cargo trailer. On each of these you can also customise the Body color and Wheel Rims.
* Customised **number plate** that shows on the car
* **Veichle photo** to show in the garage.

### Archived veichles
Archived veichles appear under your main veichles in an Archived tab. You can restore the veichle if you wish.

## Tools

### About tools
Tools are features to improve your day and life with FuelTrax. You can access these tools in the Garage tab. 

### Trip Planner
Choose a car and enter the distance you plan to drive. You'll get an estimate of how much it will cost you in fuel based on your saved fuel average and pump price.
### Fuel Budgets
Choose a car (or the whold garage) and set a monthly fuel limit to follow your spenidng.
### Commutes
Compare the price of fuel commutes and repeated routes easily. To use this feature, give repeated journeys the same trip tag. Your commutes will show in a comparsion view on this page!
### Learn my car
Learn My Car measures fuel usage more accurately over time.
It calculates your car's real-world fuel economy (L/100 km) between your actual fill-ups instead of relying on the manufacturer's quoted figure. To use this tool, we reccomend you turn on FuelTrax on every time for accurate readings.

### Scan Reciept
Scan your fuel reciet to auto-fill the pump price, L filled up, and total price.

### OBD-II Dongle
Pair your OBD-II Dongle for your car if you wish to use one.






Every other catalogue car also has a Gear page. HiLux and Ranger offer eight options; Q5, RAV4 and CX-5 offer six; Impreza and Corolla offer five. Choices appear on the side-profile illustration and in the optional studio model, with the same short addition animation. The saved accessory IDs continue to use the original garage encoding so existing Prado selections remain intact. Check real-world fitment and towing limits separately.

Choose your Home Screen icon in **Me → Settings → App theme**. All six icons have previews. Alternate icons require FuelTrax Pro or its active trial; Classic remains available for everyone, and a previously selected icon is preserved if Pro access ends. [See the icon picker](Documentation/App-theme.webp)

Open a drive in **Trips** to see its FuelTrax receipt. The total leads, followed by the car, date, distance, litres and duration. The short receipt reference stays with the trip after corrections. **Share receipt** exports the same design as an image and keeps the route and private tag out of the export. [See a sample receipt](Documentation/Signature-receipt.png)

[Phase 1.5 overview and verification](Documentation/Phase1.5/Verification.md) · [Light and dark comparisons](Documentation/Phase1.5/Gallery.html) · [Earlier design audit](Documentation/Design-audit/Audit.md)

## Launch on an iPhone simulator

1. Open **FuelTrax.xcodeproj** in Xcode. Select **FuelTrax**, choose an iPhone running iOS 26 or later, and press **⌘R**. The checked-in project uses local Swift packages and includes its widget extension.
2. On a fresh installation, tap **Let’s get started → Add Car → LandCruiser Prado 250**. Choose a trim and exterior colour, then tap **Add to My Garage**. Tap **Continue** to review Toyota’s published **7.6 L/100 km** estimate or enter your dash average. **Add Another Car** opens the custom vehicle editor. [Toyota Australia](https://www.toyota.com.au/discover/news/all-new-landcruiser-prado-improves-off-road-capability)
3. Enter the pump price in **c/L** on the next screen. **195 c/L** displays as **A$1.95/L**. Each car has its own optional price. Follow or skip the Today, Trips and Garage tour, then tap **Start Using FuelTrax** to reach Today and begin 72 hours of Pro. To defer car setup, choose **Set up later**. Existing garages with saved data open the regular app.
4. To check a receipt, enter **9 L/100 km** when creating the car and **195 c/L** on the price screen. Choose **Log a Trip** and enter **24 km** for a drive after the price took effect. The receipt shows **2.16 L** and **A$4.21**. Save **2.40 L** and then change the distance to **24.1 km**. The cost stays **A$4.68**. Undo either correction independently.
5. Choose **Garage → Try Demo**, or run the **FuelTrax Demo** scheme, for a separate sample garage. Select a driving vehicle on Today and tap **Start Driving** to watch simulated measurements arrive while you explore. Open **Garage → Prado → Pairing & sensor diagnostics** to replay a supported, unsupported or interrupted drive. **Garage → FuelTrax Pro & restore** simulates purchases in demo mode. **Reset sample garage** restores the examples with dates relative to today.

Run the tests from this directory. Substitute an installed simulator name from the device list.

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
swift test
xcrun simctl list devices available
xcodebuild -project FuelTrax.xcodeproj -scheme FuelTrax \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=latest' \
  -parallel-testing-enabled NO test
```

XcodeGen is optional. Maintainers can regenerate the project with `xcodegen generate` after changing `project.yml`.

## Sign and set up an iPhone

Under **Signing & Capabilities**, select your team for **FuelTrax** and **FuelTraxWidget**. Choose unique bundle IDs, keeping the widget ID prefixed with the app ID. Register a shared App Group, enable it for both identifiers, and set the project's **FUELTRAX_APP_GROUP** build setting to its name. Use matching profiles. Enable Developer Mode on the iPhone, select it in Xcode and run **FuelTrax**.

On the first **Start Driving**, FuelTrax asks for **While Using the App** location access to measure kilometres. You can manage GPS under **Garage → Tracking & route privacy**. With **Save route map** off, the app draws the active route in memory and clears those coordinates when the drive ends. Measured distance stays on the receipt. You can also enter kilometres and litres directly on the trip receipt or use **Log a Trip** afterward.

FuelTrax preselects your car if there is only one active vehicle. In a multi-car garage, choose **Driving vehicle** on Today. FuelTrax remembers that choice across drives. If the car is uncertain, you can start unassigned and choose it on the receipt. The vehicle filter on Today controls the totals you see. Use **Start Driving** and **Stop Driving** for each journey, including journeys with CarPlay or a paired adapter.

Before tapping **Start Driving**, choose a mode from the dropdown on Today. **Average accuracy** uses the car’s combined average. **City** and **Freeway** use the car’s city and highway averages where entered under **Garage → vehicle → Edit Vehicle**, falling back to its combined average. **Dynamic** blends those rates using the observed speed and acceleration of each GPS segment and estimates fuel at stops. The selected mode and drive estimate are saved with the trip. Direct fuel readings take priority. **Manual input** waits for litres on the trip receipt. **Pair a dongle** appears as a disabled coming-soon choice in the dropdown.

**Learn My Car** measures a combined average from full-tank fill-ups. Choosing **Use for future trips** updates that baseline and scales any saved city and freeway averages by the same proportion, so future Dynamic drives use the measured result. Existing trips retain their recorded inputs. Dynamic remains an estimate rather than a direct fuel reading; the receipt identifies its source and flags location gaps that may leave distance and fuel incomplete.

**Towing** starts from Dynamic and asks for a loaded trailer weight before the drive. The Prado 250 pre-fills Toyota Australia's published 3,500 kg braked tow limit; other cars need their exact rated limit entered first. Light, Medium and Heavy presets use 20%, 45% and 85% of that limit, rounded to 25 kg. The selected weight is saved on the trip. Extra estimated fuel comes from rolling resistance, positive acceleration and an assumed trailer aerodynamic profile at the observed speed. A direct vehicle fuel reading still takes priority. Trailer shape, wind, gradients and drivetrain behaviour cannot be inferred from weight and GPS alone, so this remains an unvalidated estimate. Check the vehicle, towbar and trailer limits independently. [Toyota Australia Prado specification table](https://www.toyota.com.au/-/media/toyota/main-site/vehicle-hubs/prado/files/20250924_landcruiser_prado_spec_table_gto009429.pdf)

### Fuel at a stop

During a recorded drive, FuelTrax uses stationary GPS fixes to estimate idling, including stops before the car travels its first kilometre. The petrol estimate is 0.87 L/h and the diesel estimate is 0.64 L/h. These are general light-duty vehicle rates. Engine size, air conditioning and temperature affect actual consumption. A combined-cycle or dash average can already include some idling. [U.S. Department of Energy assumptions, Table 5](https://afdc.energy.gov/prep/prep_methodology.html)

Without engine data, FuelTrax assumes a conventional petrol or diesel engine stays on during an observed stop. Direct fuel readings take priority, and a paired adapter reporting zero RPM indicates the engine has stopped. For a known hybrid, FuelTrax needs evidence that the engine is running to estimate idling. The trip receipt shows estimated idling separately in its calculation details. [Stationary drive in Simulator](Documentation/Idling-drive.webp)

## Verify the Veepeak and Prado

1. Park, plug in the **Veepeak OBDCheck BLE**, turn on the ignition and close competing adapter apps. Choose **Pair Dongle** in the Prado's fuel settings. Open **Pairing & sensor diagnostics → Scan for adapters**, grant Bluetooth access and select the adapter inside FuelTrax. [Veepeak instructions](https://veepeak.com/pages/obdcheck-ble-user-instructions)
2. With the engine running, check the advertised sensors and live data. RPM confirms connectivity. Direct fuel-rate support on the Australian 2025 Prado still needs verification. A custom cumulative counter requires a documented vehicle-specific read-only sensor and adequate resolution.
3. Tap **Start Driving** while parked. With a passenger monitoring the phone, follow a known route that includes idling, a brief adapter disconnect and a locked-screen interval. After parking, verify that the drive is still open, then tap **Stop Driving**. Compare the saved distance and litres with independent readings and check the receipt for gaps. Use the saved dash average or enter trip litres when fuel readings are unavailable.

## CarPlay and purchases

In **Me → Settings** or during car setup, enable automatic starting to record with the last driven available vehicle in Automatic mode. Drivers with one car can use it from their first trip. With multiple cars and no previous trip, FuelTrax asks which car to use. The preference starts off.

For **Start Recommendations** or automatic starting in the standard build, create an iPhone Shortcuts personal automation for **CarPlay → Connects → Run Immediately** and choose FuelTrax’s **Show Start Recommendation** action. Pair it with **CarPlay → Disconnects → End Start Recommendation** to remove the card when leaving the car. Allow Live Activities for FuelTrax. The CarPlay-enabled app also requests the reminder when its CarPlay scene connects. Tap the vehicle name on iPhone to cycle through three recent cars, **More** to choose from the garage, **Play** to start recording or **Dismiss** to clear the card.

To add **Fuel Today** to a vehicle’s CarPlay widget stack, open **Settings → General → CarPlay → your car → Widgets → Add Widgets** on the iPhone and choose FuelTrax’s **Fuel Today**. Select a vehicle or leave the selection empty for all cars. When parked, the widget shows today’s spend and distance. During a drive, it shows the active car and cost with **Stop Driving**. The button works on touchscreen CarPlay displays; the system disables widget controls on displays without touch. [Preview the parked widget layout](Documentation/Fuel-Today-glance.png) · [Apple’s CarPlay widget guide](https://support.apple.com/guide/iphone/iphb4d6a0bbb/ios)

During a drive, **Show Active Trip** can activate its Live Activity. The CarPlay Dashboard tile shows the vehicle, trip cost and elapsed time. It labels estimates and stale readings, and shows the car’s artwork when there is room. Apple disables buttons in CarPlay Live Activities, so the Stop control lives in the separate **Fuel Today** widget and the entitlement-enabled CarPlay app screen. [Compare the previous and updated Dashboard tile](Documentation/CarPlay-active-drive-comparison.webp)

The Lock Screen and expanded Dynamic Island show the latest available readings and a **Stop Driving** button. Tap the activity body to reopen Driving Mode. iOS can defer measurement updates while the app is suspended. Both displays use coordinate-free summaries.

For the full CarPlay icon, request Apple's **Driving Task** approval for your app ID. Enable the approved capability and generate a development provisioning profile containing **com.apple.developer.carplay-driving-task** and the shared App Group. Assign that profile to the app's **CarPlay** configuration and an App Group profile to the widget. Install with the **FuelTrax CarPlay** scheme and check **Start Driving**, **Stop Driving** and the saved trip on the parked Prado. Approval is required for personal device testing. [Apple entitlement request](https://developer.apple.com/contact/carplay/)

The onboarding trial is an app-granted 72-hour preview. Finishing setup records its original dates locally. Paid entitlements take priority, and trial expiry keeps the garage and history intact. A purchase is a separate, optional action under **Garage → FuelTrax Pro & restore**.

The **FuelTrax** Run action selects **Configuration/StoreKit/FuelTrax.storekit**. Use the real garage for Xcode's local StoreKit purchase sheet and **Debug → StoreKit → Manage Transactions** for refunds. AU Pro is **A$19.99** for v1–v6, with an optional **A$5.99** extension for v7–v8. A new v4 buyer owns through v9. **Sources/FuelIntegrations/ProCoverage.swift** defines release numbers, feature introductions and immutable product windows. Existing unlocked features continue in later binaries. [Apple StoreKit testing](https://developer.apple.com/documentation/xcode/setting-up-storekit-testing-in-xcode)

Before release, the owner must configure the matching non-consumables, storefront prices and agreements in App Store Connect, verify sandbox purchases and restore, and submit the app and products. Add new coverage windows for future major releases and retain the original product IDs.

## Verification

The [Phase 1 verification report and simulator screenshots](Documentation/Phase1/Verification.md) cover Driving Mode, the native Live Activity and the shareable receipt. The earlier onboarding release passed 36 Swift package tests and 21 distinct iPhone simulator tests.

| Environment | Result |
| --- | --- |
| Swift package tests on this Mac | Covered the exact 72-hour boundary, repeat grants, paid access, pricing, trip corrections, sensor and GPS handling, reports and OCR. |
| iPhone 17 and iPhone 17e simulators, iOS 27.2 | Exercised the five steps, the Prado preset, independent averages and prices for two cars, deferred setup, the read-only example, large accessibility text, resuming setup and returning after completion. Manual Start/Stop, GPS acceptance and denial, editable receipts, trial expiry while open and on foreground wake, StoreKit purchase and restore, and CSV export were also checked. |
| Upgrade from an earlier simulator garage | Opened Today without a trial. The existing vehicle, fill-up and trip records matched their pre-upgrade contents. |
| Device SDK, deployment target iOS 26 | Built the normal Release app and the optional CarPlay configuration, including the widget extension, with signing disabled. |
| Physical iPhone and Prado | Field verification is outstanding for Veepeak sensors, locked/background tracking, camera capture and the CarPlay head unit. Actual storefront purchases require owner configuration. |

# AI usage declaration
I used Google Antigravity as a coding assistant to build some parts of the FuelTrax app, including some app sections, features, text, and code throughout the app. Most of the main features (eg. the algorithm) were partly generated by AI agents.

This is a continuation of an existing project, and only new tracked hours are submitted. I personally designed the app features, tested and debugged the code on device/simulator, and made manual edits to the UI layout, readme, text, and changes to the app (eg. the fuel map and APIs). I am unable to have an entire list of the things that were partly generated by AI, but I can guarentee that I understand how the app works, I brainstormed, understood, planned, and partly implemented the changes (it was not autonomous AI or vibecoding), and the design and text are almost entirely my own. Use of AI did **not** change the output of what was made in the app, and AI text and features are gradually being replaced by me and rolled out.