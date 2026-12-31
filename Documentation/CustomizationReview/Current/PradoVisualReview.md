# Prado customisation visual review

Captured 3 December 2026 on the FuelTrax iPhone 17 Pro Simulator. Each image comes from the same isolated demo Prado (2025 GX, Glacier White) in the `Customise car` screen. No saved garage vehicle or physical iPhone was changed. The focused UI test passed.

## Matched comparisons

| Factory | Five accessories selected |
| --- | --- |
| ![Factory Prado](PradoReview-01-Factory-Preview.png) | ![Prado with bull bar, roof rack, snorkel, side steps and LED light bar](PradoReview-02-ProminentGear-Preview.png) |

| Light tint | Dark tint |
| --- | --- |
| ![Prado with light tint](PradoReview-04-LightTint-Preview.png) | ![Prado with dark tint](PradoReview-05-DarkTint-Preview.png) |

| Factory wheels | Off-road rim | Off-road rim with dark wheel colour |
| --- | --- | --- |
| ![Prado factory wheels](PradoReview-06-FactoryWheels-Preview.png) | ![Prado off-road rims](PradoReview-07-OffRoadRims-Preview.png) | ![Prado off-road rims in dark](PradoReview-08-DarkOffRoadRims-Preview.png) |

Full-screen images for each state are in this directory with the `-Screen.png` suffix.

## Evaluation

1. **The base image is strong.** The vehicle has realistic lighting, perspective and detail. It should remain the visual foundation.
2. **Accessories are visible but look superimposed.** The bull bar is a thick flat outline over the original bumper, the roof rack is a thin line along the roof edge, and the side steps resemble a brush stroke. The snorkel is more recognisable, but its edges and lighting differ from the car. Their size helps visibility, while their style reduces realism.
3. **The yellow focus ring obscures the roof accessory.** The Gear capture shows a large circle over the selected LED light bar. This is useful feedback during a tap, but it should not remain over the vehicle when inspecting the finished build.
4. **The wheel choice does not replace the wheel.** `Off-road look` draws circular rings and shapes on top of the original alloy spokes; both designs remain visible. Dark wheel colour makes the overlay darker, but the factory rim still shows beneath it.
5. **Tint changes are real but unevenly apparent.** The windshield and front side window darken clearly. Rear glass is already dark in the artwork, so changing the setting has less visible effect there. The tint polygon also has a sharper edge than the photographed glass.
6. **The build summary is incomplete.** With five accessories selected, the subtitle names only the last focused item, `LED light bar`, rather than indicating the whole build. The selected controls below do show all five.

## Suggested order for the visual pass

1. Replace the rim overlay with complete wheel variants aligned to the existing perspective.
2. Redraw the bull bar, rack, snorkel and side steps with proper depth, mounting points, shadows and edge highlights matched to the photo.
3. Remove the persistent focus ring after its brief selection animation and show the full accessory count in the summary.
4. Refine the glass masks and tint strength so each window reads consistently without an obvious polygon edge.

The screenshots establish the current appearance in Simulator. They do not establish how every accessory combination looks or how the artwork appears on a physical device.
