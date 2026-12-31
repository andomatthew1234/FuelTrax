# Vehicle identity in FuelTrax

The Australian 2025 Toyota LandCruiser Prado 250 is the first vehicle with studio artwork. Add it from onboarding or Garage, pick a grade and paint, enter a nickname and save it with **Add to My Garage**. An owner can change its appearance later from the vehicle profile. **Add Another Car** supports a custom name and photograph. These controls are available on the Free tier.

[Simulator gallery](Gallery.html) · [Compare all eight finishes](Vehicle-finishes.jpg) · [Artwork sources, rights and grade availability](Vehicle-artwork.md)

## What a driver sees

The preset picker and configurator share the same model and defaults in onboarding and Garage. Changing grade narrows the available paints. When the currently selected paint is unavailable on the new grade, the preview and selected swatch move to an available finish. On a Prado with a personal photo, the owner can switch between **My photo** and **Studio preview** before saving. Removing the photo brings back the studio finish. A custom car without a photo uses a neutral silhouette.

Today, vehicle menus, the recording screen, the minimised player, Trips, receipts and share images read the appearance of the assigned vehicle. Reports and tools use compact images for vehicle comparisons and selection. WidgetKit and the Live Activity use a local thumbnail in layouts with enough space. The compact Dynamic Island keeps its measurement legible. Swipe down from the header, black background, measurements, map caption or Stop Driving button to minimise an active drive. Dragging inside the live map pans it. Tapping Stop Driving saves the trip. [Watch the swipe from the trip cost](Swipe-to-minimise.mp4)

## Storage and performance

Vehicle identity has a stable preset ID and optional grade, paint and photo IDs. The registry describes the Australian model and the grade-to-finish mapping. Its initial fuel settings are separate. Older matching Prados retain their original vehicle ID, nickname and mechanical settings. Their previously unrecorded grade and finish stay unspecified until the owner selects them.

All sixteen Prado images ship in the local package resource bundle. The 192-pixel thumbnails serve lists, menus and extensions. Larger images load away from the main thread in the app. Appearance and requested size identify cache entries, and the decoded image cache has a 14 MiB cost limit.

Library import and camera capture feed the same crop editor. The owner can adjust position and zoom, request on-device foreground isolation, and keep the original crop if isolation fails. Saving creates a private image up to 1080 pixels wide and a 192-pixel thumbnail. A fresh bitmap discards source camera metadata, including location. The app group makes the thumbnail available to supported extensions. A cancelled editor releases new imports, and replaced photos are released after the garage commits and checks other vehicle references.

## Verification on 1 December 2026

| Check | Result |
| --- | --- |
| Swift package | All 54 cases passed across FuelCore, FuelTracking, FuelReports and FuelIntegrations. ImageIO decoded both transparent sizes of every registered finish. |
| Simulator app-hosted tests | 26 passed and one conditional Vision inference test skipped on iPhone 17e, iOS 27.2. Covered SwiftData migration, historical price and calculations, StoreKit, receipt sharing, WidgetKit snapshots and local photo storage. |
| Legacy garage | A SwiftData garage with a renamed Prado, two dated averages, a fill-up and a saved trip was reopened and edited. Vehicle, trip and fill-up IDs were preserved. Its A$1.95/L price and A$3.56 historical receipt survived the appearance edit and relaunch. |
| Onboarding, Garage and persistence | Passed in light and dark mode. Added a VX in Dusty Bronze through onboarding and a separate GX in Ebony through Garage. Changed the VX to Eclipse Black and reopened both profiles after relaunch. |
| Manual recording | The simulator recorded a demo drive, minimised and expanded the same active trip, and saved its receipt. The light and dark gallery videos show the original-speed transitions. |
| Anywhere-to-minimise gesture | The iPhone 17e UI tests dragged from the top inset, map caption, trip cost and Stop Driving button. Each minimised the same Prado trip. A drag inside MapKit exposed Recenter and kept Stop Driving available. A tap on Stop then opened the receipt. The header-to-mini and mini-to-expanded drag regression also passed. |
| Local photos | Used the native Photos picker to import the vehicle into a custom car, reframed the crop and saved it. Reopened the profile, removed its image and verified the silhouette returned. Automated checks cover both render sizes, image orientation, metadata removal, draft cleanup and the Prado paint fallback. |
| Foreground isolation | The simulator could not create a Vision inference context. The editor offered the original crop, which saved successfully. The same foreground request ran on the Mac and produced a transparent subject mask. [Original and extracted subject](Vision-background.jpg) |
| Offline identity | With in-process Foundation HTTP(S) requests intercepted, all eight studio images loaded in both sizes. A local photo and its garage entry reopened from disk after cache eviction. No vehicle artwork request reached the interceptor. This check covers local images. iCloud-only originals may require Photos to download them. |
| Additional UI regressions | All three passed on the final simulator build. Two vehicles kept separate averages and pump prices after relaunch. Editing a historical receipt kept its manual litres and tag. Reports, tools and fill-up entry completed with vehicle selection available. |
| Builds | The app and widget compiled for Simulator. Both the standard Release configuration and the CarPlay configuration built for a generic iPhone with signing disabled. |

The gallery contains actual simulator captures of the picker, configurator, Garage, profile, Today, expanded trip, minimised trip and receipt in both appearances. Reviewing the photo flow led to moving the custom-car photo control directly below its preview. The revised Prado configurator keeps paint and grade together above the fuel settings. The garage captures distinguish the separate vehicles while the recording captures leave the measurements and map legible. [Open the gallery](Gallery.html)

## Full-speed trip player taps

The chevron and mini player use a 0.39-second transition. The expanded and compact layouts stay in place while their layers move and fade. A finger-driven swipe still tracks its position directly and settles with the existing spring. Reduce Motion uses a stationary fade.

On the same iPhone 17e simulator, three ordinary minimise-and-expand cycles were recorded before and after the change. Measuring how far the top of the panel moved between consecutive video frames, the median of the six largest steps fell from about 78 to 54 points. The original recording also had one 256-point jump. These are observations from simulator recordings. The comparison uses the first complete cycle from each build, plays at the original speed, and excludes that outlier. [Watch the tap comparison](Player-taps.mp4)

## Asset and hardware boundaries

Eight original transparent studio illustrations represent the available finishes, including the two Altitude two-tone schemes. All five grades share one exterior shape and wheel design. The interface identifies these visual approximations. The source register records Toyota Australia's references, the distribution basis for the generated illustrations and the 3D candidates reviewed. [Asset register](Vehicle-artwork.md)

A future licensed USDZ can declare its paintable material names in the registry. The RealityKit configurator supports horizontal drag, bounded pinch zoom, reset, lighting, inertia and accessibility actions. No reviewed Prado mesh met the requirements for this release. The shipping Prado uses the studio images and exposes no rotate or zoom controls. Live 3D never runs on lists, widgets or the trip player. Physical iPhone camera capture, a live CarPlay head unit and an interactive Prado mesh were outside this simulator verification.
