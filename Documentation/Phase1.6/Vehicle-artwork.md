# Prado artwork and sources

FuelTrax ships an original studio illustration of the Australian 2025 Toyota LandCruiser Prado 250 in eight paint finishes. Each finish has a transparent hero image and a separate thumbnail. The artwork works offline. The model name, grades and factory paint names come from Toyota Australia. The illustrated paint shades are approximate. The five grades share a body profile. Grade-specific artwork shows roof rails, rear privacy glass, wheel designs and roof details where applicable.

## Bundled assets and rights

| Asset | Source | Distribution and attribution |
| --- | --- | --- |
| Sixteen Prado WebP files | Created for FuelTrax using OpenAI image generation in this project. The original three-quarter master was generated from a written description. Each paint variant used that original master as its visual reference. | The applicable OpenAI terms assign rights in generated output to the user to the extent permitted by law. These project-created illustrations have no third-party stock-image or model attribution requirement. Toyota retains its trademarks. [OpenAI Terms of Use, Content](https://openai.com/policies/terms-of-use/#content) |
| Vehicle and finish names | Toyota Australia's Australian-market 250-series launch information and September 2025 specification sheet. | Names are used to identify the owner's vehicle. Toyota imagery was not copied into the app. [Australian launch press kit](https://pressroom.toyota.com.au/PressKit?pk-code=02957f18-2ebc-496e-90f9-043bcbf123ed) · [September 2025 specification table](https://www.toyota.com.au/-/media/toyota/main-site/vehicle-hubs/prado/files/20250924_landcruiser_prado_spec_table_gto009429.pdf) |

The tyre rubber, wheels, glass, lights, grille and lower cladding retain their own material colours. The Altitude-only two-tone previews have a pale grey roof. Paint changes select a different raster asset. FuelTrax does no whole-image tinting at runtime.

The [vehicle artwork directory](../../Sources/FuelIntegrations/Resources/VehicleArtwork) contains `prado-250-<paint>-hero.webp` at 1152 × 660 pixels and `prado-250-<paint>-thumb.webp` at 192 × 110 pixels. Both sizes use the same composition and transparent canvas. The source studio angle and neutral lighting are shared across all eight variants to keep the on-screen vehicle steady as a driver chooses a paint.

The sixteen files occupy 1,008,198 bytes in total. Each export has fully transparent canvas corners and soft edge alpha. The contact sheet uses the actual shipped hero files against light and charcoal backgrounds, showing shadow detail, glass, panel colour and the contrasting Altitude roof. [View all eight finishes](Vehicle-finishes.jpg)

## Australian 2025 grades and paints

| Factory finish | Bundled paint ID | Available grades |
| --- | --- | --- |
| Glacier White | `glacier-white` | GX, GXL, Altitude |
| Ebony | `ebony` | GX, GXL, Altitude |
| Midnight Alloy | `midnight-alloy` | GX, GXL, Altitude |
| Frosted White | `frosted-white` | GX, GXL, VX, Altitude, Kakadu |
| Eclipse Black | `eclipse-black` | GX, GXL, VX, Altitude, Kakadu |
| Dusty Bronze | `dusty-bronze` | GX, GXL, VX, Altitude, Kakadu |
| Tanami Taupe with light-grey roof | `tanami-taupe` | Altitude |
| Ningaloo Blue with light-grey roof | `ningaloo-blue` | Altitude |

Toyota's launch material identifies the single-tone, metallic and pearlescent finishes and pairs the two exclusive Altitude body colours with a light-grey roof. It lists three finishes on VX and Kakadu. A separate factory silver was absent from the Australian launch palette. The preview makes no claim to reproduce a manufacturer's physical colour sample or a particular vehicle's installed options. [Toyota Australia launch material](https://pressroom.toyota.com.au/PressRelease?pr-code=7efc4693-5bc0-4a98-a586-7fab2ac72328) · [Toyota Australia two-tone announcement](https://www.toyota.com.au/discover/news/aussie-favourite-landcruiser-prado-advances-performance)

## 3D model review

No Prado mesh ships in this release. The configurator uses the static renders. The following candidates were reviewed.

| Candidate | Finding |
| --- | --- |
| Nieve5677, *Toyota Land Cruiser 250* | The creator lists CC BY 4.0. The documented download endpoint required authenticated access. The listing gives 862,743 triangles and does not identify an Australian grade, paintable material assignments or the source of the geometry. No archive was acquired or placed in FuelTrax. [Artist listing](https://sketchfab.com/3d-models/toyota-land-cruiser-250-c7841b9472274e24b90f0737b87381f1) · [Publisher's model metadata](https://api.sketchfab.com/v3/models/c7841b9472274e24b90f0737b87381f1) |
| Ddiaz Design, *2025 Toyota Land Cruiser 250* | The creator credits the GameModels Community. Original geometry ownership and redistribution rights for a commercial app could not be verified. [Artist listing](https://sketchfab.com/3d-models/2025-toyota-land-cruiser-250-b53e78d5e3474474a788e7ef4deccda0) |
| ROH3D, *Toyota Land Cruiser 250 Prado 2024* | The preview directs buyers to a separate sale. The publisher metadata indicates no downloadable archive or licence on that listing. No licence was purchased. [Publisher's model metadata](https://api.sketchfab.com/v3/models/68b3609597d44eecbdb7dcded2af289f) |

Factory material matching, grade-specific wheel and grille geometry, and rotation of a production Prado mesh remain open for a later licensed model. FuelTrax continues to save the selected grade independently of the representative illustration.
