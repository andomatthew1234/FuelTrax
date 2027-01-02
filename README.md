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

## App Customisation/icon
Choose your Home Screen icon in **Me → Settings → App theme**. All six icons have previews. [See the icon picker](Documentation/App-theme.webp)

## Let's use FuelTrax!

### App Store app
We will release an App Store app for everyone to use with price TBC. It will be paid to support development, and this is the easiest route but not currently availible.

### Compile it yourself!
You can compile and run FuelTrax yourself.
Download the project and open **FuelTrax.xcodeproj** in Xcode.

#### Launch on an iPhone simulator
**Compile and run**
1. Open **FuelTrax.xcodeproj** in Xcode. Select **FuelTrax**, choose an iPhone running iOS 26 or later, and press **⌘R**. The checked-in project uses local Swift packages and includes its widget extension.
**Use the app**
2. On a fresh installation, tap **Let’s get started → Add Car → LandCruiser Prado 250**. Choose a trim and exterior colour, then tap **Add to My Garage**. Tap **Continue** to review the fuel estimate or enter your dash average. **Add Another Car**  allows you to add another.
3. Enter the pump price in **c/L** on the next screen. **195 c/L** displays as **A$1.95/L**. Each car has its own optional price. Follow or skip the Today, Trips and Garage tour, then tap **Start Using FuelTrax** to reach Today. To defer car setup, choose **Set up later**. Existing garages with saved data open the regular app.
4. To check a receipt, enter **9 L/100 km** when creating the car and **195 c/L** on the price screen. Choose **Log a Trip** and enter **24 km** for a drive after the price took effect. The receipt shows **2.16 L** and **A$4.21**. Save **2.40 L** and then change the distance to **24.1 km**. The cost stays **A$4.68**. Undo either correction independently.
5. Choose **Garage → Try Demo**, or run the **FuelTrax Demo** scheme, for a separate sample garage. Select a driving vehicle on Today and tap **Start Driving** to watch simulated measurements arrive while you explore. Open **Garage → Prado → Pairing & sensor diagnostics** to replay a supported, unsupported or interrupted drive. **Reset sample garage** restores the examples with dates relative to today.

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

#### Sign and install to your own iPhone!

Under **Signing & Capabilities**, select your team for **FuelTrax** and **FuelTraxWidget**. Choose unique bundle IDs, keeping the widget ID prefixed with the app ID. Register a shared App Group, enable it for both identifiers, and set the project's **FUELTRAX_APP_GROUP** build setting to its name. Use matching profiles. Enable Developer Mode on the iPhone, select it in Xcode and run **FuelTrax**.

On the first **Start Driving**, FuelTrax asks for **While Using the App** location access to measure kilometres. You can manage GPS under **Garage → Tracking & route privacy**. With **Save route map** off, the app draws the active route in memory and clears those coordinates when the drive ends. Measured distance stays on the receipt. You can also enter kilometres and litres directly on the trip receipt or use **Log a Trip** afterward.


## Fuel usage documentation

 ### Towing mode
 Towing starts from Dynamic and asks for a loaded trailer weight before the drive. The Prado 250 pre-fills Toyota Australia's published 3,500 kg braked tow limit; other cars need their exact rated limit entered first. Light, Medium and Heavy presets use 20%, 45% and 85% of that limit, rounded to 25 kg. The selected weight is saved on the trip. Extra estimated fuel comes from rolling resistance, positive acceleration and an assumed trailer aerodynamic profile at the observed speed. A direct vehicle fuel reading still takes priority. Trailer shape, wind, gradients and drivetrain behaviour cannot be inferred from weight and GPS alone, so this remains an unvalidated estimate. Check the vehicle, towbar and trailer limits independently.

### Fuel at a stop

During a recorded drive, FuelTrax uses stationary GPS fixes to estimate idling, including stops before the car travels its first kilometre. The petrol estimate is 0.87 L/h and the diesel estimate is 0.64 L/h. These are general light-duty vehicle rates. Engine size, air conditioning and temperature affect actual consumption. A combined-cycle or dash average can already include some idling. [U.S. Department of Energy assumptions, Table 5](https://afdc.energy.gov/prep/prep_methodology.html)

Without engine data, FuelTrax assumes a conventional petrol or diesel engine stays on during an observed stop. Direct fuel readings take priority, and a paired adapter reporting zero RPM indicates the engine has stopped. For a known hybrid, FuelTrax needs evidence that the engine is running to estimate idling. The trip receipt shows estimated idling separately in its calculation details. [Stationary drive in Simulator](Documentation/Idling-drive.webp)

## OBD-II direct access fuel readings
For the most accurate fuel readings, you can purchase an OBD-II device that gets the readings from the engine directly and reports it to the app. Every car (usally when made in 2001 or later) is required to have this port. 

### Setup OBD-II
1. Park, plug in the **Veepeak OBDCheck BLE** (or other supported OBD-II adaptors) to your car (with the ignition on). Make sure you haven't got any other apps using OBD-II sensors (close them if you have any).

On the Today page of FuelTrax, switch from **Dynamic** or any other modes you are on to "Pair Dongle" mode. Simply select "Scan for adaptor", select your aaptor, and you're done! Select "Start Driving" and use the adaptor as normal.

###
[Veepeak instructions](https://veepeak.com/pages/obdcheck-ble-user-instructions)

### Compatiblity and support

We suport most OBD-II adaptors that you can buy from anywhere! It must, however:
* Support Bluetooth-LE connection
* Support connection to iOS and direct access to apps
* Support your car

If you wish to use our optimised adaptor that we know works, you can buy it from Amazon.
[Get it from Amazon](https://www.amazon.com.au/s?k=Veepeak+OBDCheck+BLE+OBD2+Scanner)

# Pricing, objectives, advertising, and App Store release

- The app will cost between $1.99 and $9.99 on the App Store (excact price TBC).
- A LITE version will release free with only the main Home page, missing out on Fuel Map, Feed, Splits, History, garage customisation, and more.
- There will be **no sponsorships or advertising** whatsoever in the app as a goodwill guesture.
- Community feedback is appreciated.
- In later releases, diagnostics about the app **may be collected** to improve the app.


# AI usage declaration for Hackatime
I used Google Antigravity as a coding assistant to build some parts of the FuelTrax app, including some app sections, features, text, and code throughout the app. Most of the main features (eg. the algorithm) were partly generated by AI agents.

This is a continuation of an existing project, and only new tracked hours are submitted. I personally designed the app features, tested and debugged the code on device/simulator, and made manual edits to the UI layout, readme, text, and changes to the app (eg. the fuel map and APIs). I am unable to have an entire list of the things that were partly generated by AI, but I can guarentee that I understand how the app works, I brainstormed, understood, planned, and partly implemented the changes (it was not autonomous AI or vibecoding), and the design and text are almost entirely my own. Use of AI did **not** change the output of what was made in the app, and AI text and features are gradually being replaced by me and rolled out.