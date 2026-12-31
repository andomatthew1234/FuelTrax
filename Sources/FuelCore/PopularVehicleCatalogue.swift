extension VehiclePresetRegistry {
    // Market-specific configurations. Each consumption value belongs to the listed
    // body, powertrain and transmission, in combined-cycle litres per 100 km.
    static let popularCars: [VehiclePreset] = [
        .catalogue(
            id: "au.isuzu-dmax.2023", manufacturer: "Isuzu", model: "D-MAX",
            generation: "Dual Cab", year: 2023, artwork: "isuzu-dmax",
            variants: [
                VehicleVariant("LS-U 3.0 4×4 Auto", "Diesel", 8.0, city: 9.8, highway: 6.9, towKG: 3_500),
                VehicleVariant("X-Terrain 3.0 4×4 Auto", "Diesel", 8.0, city: 9.8, highway: 6.9, towKG: 3_500)
            ],
            paints: [("Mineral White", 0xEEEEEB), ("Magnetic Red", 0x902E32),
                     ("Obsidian Grey", 0x545759), ("Mercury Silver", 0xB4B8BC),
                     ("Basalt Black", 0x26282A), ("Cobalt Blue", 0x26528C)]
        ),
        .catalogue(
            id: "au.mitsubishi-triton.2024", manufacturer: "Mitsubishi", model: "Triton",
            generation: "MV Double Cab", year: 2024, artwork: "mitsubishi-triton",
            variants: [
                VehicleVariant("GSR 2.4 4WD Auto", "Diesel", 7.7, city: 9.0, highway: 6.9, towKG: 3_500),
                VehicleVariant("GLS 2.4 4WD Auto", "Diesel", 7.7, city: 9.0, highway: 6.9, towKG: 3_500)
            ],
            paints: [("White Diamond", 0xEEEEEB), ("Graphite Grey", 0x545757),
                     ("Yamabuki Orange", 0xC85C28), ("Blade Silver", 0xB8BCBE), ("Jet Black", 0x262729)]
        ),
        .catalogue(
            id: "au.kia-carnival.2023", manufacturer: "Kia", model: "Carnival",
            generation: "KA4", year: 2023, artwork: "kia-carnival",
            variants: [
                VehicleVariant("SLi 2.2 Diesel Auto", "Diesel", 6.5, city: 8.1, highway: 5.5, towKG: 2_000),
                VehicleVariant("GT-Line 2.2 Diesel Auto", "Diesel", 6.5, city: 8.1, highway: 5.5, towKG: 2_000)
            ],
            paints: [("Snow White Pearl", 0xEEEEEB), ("Deep Chroma Blue", 0x273952),
                     ("Panthera Metal", 0x585C60), ("Silky Silver", 0xB7BCBF), ("Aurora Black", 0x26282B)]
        ),
        .catalogue(
            id: "au.hyundai-i30.2023", manufacturer: "Hyundai", model: "i30",
            generation: "PD Hatch", year: 2023, artwork: "hyundai-i30",
            variants: [
                VehicleVariant("2.0 Petrol Auto", "Petrol", 7.4, city: 10.1, highway: 5.8, towKG: 1_300),
                VehicleVariant("N Line 1.6 Turbo DCT", "Petrol", 7.1, city: 9.2, highway: 5.9, towKG: 1_300)
            ],
            paints: [("Atlas White", 0xEEEEEB), ("Intense Blue", 0x315B8A),
                     ("Fluid Metal", 0x7A7E82), ("Fiery Red", 0xA52831), ("Phantom Black", 0x27292C)]
        ),
        .catalogue(
            id: "au.mini-cooper.2022", manufacturer: "MINI", model: "Cooper S",
            generation: "3-Door F56", year: 2022, artwork: "mini-cooper",
            variants: [VehicleVariant("2.0 Turbo Auto", "Petrol", 6.3, city: 8.0, highway: 5.3)],
            paints: [("Nanuq White", 0xEEEEEB), ("British Racing Green", 0x254D3B),
                     ("Chili Red", 0xB0242B), ("Island Blue", 0x2E6590), ("Midnight Black", 0x25272A)]
        ),
        .catalogue(
            id: "au.jimny-3d.2023", manufacturer: "Suzuki", model: "Jimny",
            generation: "3-Door", year: 2023, artwork: "jimny-3d",
            variants: [
                VehicleVariant("1.5 4×4 Auto", "Petrol", 6.9, city: 7.9, highway: 6.3, towKG: 1_300),
                VehicleVariant("1.5 4×4 Manual", "Petrol", 6.4, city: 7.3, highway: 5.9, towKG: 1_300)
            ],
            paints: [("Superior White", 0xEEEEEB), ("Jungle Green", 0x4A5845),
                     ("Chiffon Ivory", 0xD5CBB5), ("Kinetic Yellow", 0xC9D138), ("Bluish Black", 0x26292E)]
        ),
        .catalogue(
            id: "au.commodore-vf-sedan.2017", manufacturer: "Holden", model: "Commodore",
            generation: "VF Series II Sedan", year: 2017, artwork: "commodore-vf-sedan",
            variants: [VehicleVariant("SS V Redline 6.2 V8 Auto", "Petrol", 12.6, city: 18.3, highway: 9.2, towKG: 2_100)],
            paints: [("Heron White", 0xEEEEEB), ("Red Hot", 0xAD2931),
                     ("Phantom Black", 0x26282B), ("Nitrate Silver", 0xB6BABD), ("Slipstream Blue", 0x2B578C)]
        ),
        .catalogue(
            id: "au.commodore-vf-wagon.2017", manufacturer: "Holden", model: "Commodore",
            generation: "VF Series II Sportwagon", year: 2017, artwork: "commodore-vf-wagon",
            variants: [VehicleVariant("SS V Redline 6.2 V8 Auto", "Petrol", 12.9, city: 18.7, highway: 9.5, towKG: 2_100)],
            paints: [("Heron White", 0xEEEEEB), ("Red Hot", 0xAD2931),
                     ("Phantom Black", 0x26282B), ("Nitrate Silver", 0xB6BABD), ("Son of a Gun Grey", 0x5B6064)]
        ),
        .catalogue(
            id: "au.landcruiser-79.2024", manufacturer: "Toyota", model: "LandCruiser 79",
            generation: "Double Cab", year: 2024, artwork: "landcruiser-79",
            variants: [
                VehicleVariant("GXL 2.8 Diesel Auto", "Diesel", 9.6, city: 10.9, highway: 8.8, towKG: 3_500),
                VehicleVariant("WorkMate 2.8 Diesel Auto", "Diesel", 9.6, city: 10.9, highway: 8.8, towKG: 3_500)
            ],
            paints: [("French Vanilla", 0xEEEEEB), ("Sandy Taupe", 0xA59170),
                     ("Graphite", 0x55595B), ("Silver Pearl", 0xB5B7B5), ("Merlot Red", 0x7A2B32)]
        ),
        .catalogue(
            id: "au.subaru-outback.2023", manufacturer: "Subaru", model: "Outback",
            generation: "", year: 2023, artwork: "subaru-outback",
            variants: [
                VehicleVariant("AWD Touring 2.5 CVT", "Petrol", 7.3, city: 9.3, highway: 6.2, towKG: 2_000),
                VehicleVariant("AWD Touring XT 2.4 Turbo", "Petrol", 9.0, city: 11.5, highway: 7.5, towKG: 2_400)
            ],
            paints: [("Crystal White Pearl", 0xEEEEEB), ("Autumn Green", 0x596447),
                     ("Magnetite Grey", 0x576065), ("Sapphire Blue", 0x34577A), ("Crystal Black", 0x2A2D31)]
        ),
        .catalogue(
            id: "au.golf-gti-75.2019", manufacturer: "Volkswagen", model: "Golf GTI",
            generation: "Mk7.5", year: 2019, artwork: "golf-gti-75",
            variants: [VehicleVariant("2.0 TSI DSG", "Petrol", 6.6, city: 8.4, highway: 5.6, towKG: 1_600)],
            paints: [("Pure White", 0xEEEEEB), ("Tornado Red", 0xA91F33),
                     ("Indium Grey", 0x5C6063), ("Dark Iron Blue", 0x384B61), ("Deep Black Pearl", 0x26282B)]
        ),
        .catalogue(
            id: "au.ford-everest.2023", manufacturer: "Ford", model: "Everest",
            generation: "Next-Gen", year: 2023, artwork: "ford-everest",
            variants: [
                VehicleVariant("Trend 2.0 Bi-Turbo 4WD", "Diesel", 7.2, city: 8.7, highway: 6.3, towKG: 3_500),
                VehicleVariant("Sport 3.0 V6 4WD", "Diesel", 8.5, city: 10.2, highway: 7.5, towKG: 3_500),
                VehicleVariant("Platinum 3.0 V6 4WD", "Diesel", 8.5, city: 10.2, highway: 7.5, towKG: 3_500)
            ],
            paints: [("Arctic White", 0xEEEEEB), ("Meteor Grey", 0x676B6D),
                     ("Aluminium", 0xB9BEC0), ("Equinox Bronze", 0x6E6458),
                     ("Blue Lightning", 0x285998), ("Shadow Black", 0x28292B)]
        ),
        .catalogue(
            id: "au.landcruiser-300.2023", manufacturer: "Toyota", model: "LandCruiser 300",
            generation: "", year: 2023, artwork: "landcruiser-300",
            variants: [
                VehicleVariant("VX 3.3 Twin-Turbo Diesel", "Diesel", 8.9, city: 10.7, highway: 7.9, towKG: 3_500),
                VehicleVariant("GXL 3.3 Twin-Turbo Diesel", "Diesel", 8.9, city: 10.7, highway: 7.9, towKG: 3_500),
                VehicleVariant("Sahara 3.3 Twin-Turbo Diesel", "Diesel", 8.9, city: 10.7, highway: 7.9, towKG: 3_500)
            ],
            paints: [("Glacier White", 0xEEEEEB), ("Graphite", 0x55595B),
                     ("Silver Pearl", 0xB5B7B5), ("Dusty Bronze", 0x797166), ("Eclipse Black", 0x282A2C)]
        ),
        .catalogue(
            id: "au.byd.shark-6.2025", manufacturer: "BYD", model: "Shark 6",
            year: 2025, artwork: "byd-shark",
            variants: [VehicleVariant("Premium AWD", "Petrol hybrid", 2.0, city: 2.0, highway: 7.9, towKG: 2_500, isHybrid: true)],
            paints: [("Great White", 0xECEDE9), ("Deep Sea Blue", 0x304D64),
                     ("Atlantis Grey", 0x676E73), ("Cosmos Black", 0x26282B)]
        ),
        .catalogue(
            id: "au.ford.ranger.px-mkiii.2020", manufacturer: "Ford", model: "Ranger",
            generation: "PX MkIII Double Cab", year: 2020, artwork: "ranger-px",
            variants: [
                VehicleVariant("XLT 3.2 4×4 Auto", "Diesel", 8.9, city: 11.2, highway: 7.6, towKG: 3_500),
                VehicleVariant("Wildtrak 2.0 Bi-Turbo 4×4", "Diesel", 7.4, city: 8.5, highway: 6.8, towKG: 3_500)
            ],
            paints: [("Arctic White", 0xEEEEEB), ("Meteor Grey", 0x676B6D), ("Blue Lightning", 0x285998),
                     ("Aluminium", 0xB9BEC0), ("Shadow Black", 0x28292B)]
        ),
        .catalogue(
            id: "au.toyota.hilux.double-cab.2022", manufacturer: "Toyota", model: "HiLux",
            generation: "Double Cab", year: 2022, artwork: "toyota-hilux",
            variants: [
                VehicleVariant("SR5 2.8 4×4 Auto", "Diesel", 7.9, city: 9.2, highway: 7.1, towKG: 3_500),
                VehicleVariant("SR 2.8 4×4 Auto", "Diesel", 7.9, city: 9.2, highway: 7.1, towKG: 3_500),
                VehicleVariant("SR 2.8 4×4 Manual", "Diesel", 7.4, city: 8.6, highway: 6.7, towKG: 3_500),
                VehicleVariant("WorkMate 2.7 4×2 Auto", "Petrol", 10.4, city: 12.7, highway: 9.0, towKG: 2_500),
                VehicleVariant("WorkMate 2.7 4×2 Manual", "Petrol", 10.7, city: 13.0, highway: 9.4, towKG: 2_500)
            ],
            paints: [("Glacier White", 0xECEDE9), ("Nebula Blue", 0x2657A4), ("Silver Sky", 0xACAEB0),
                     ("Graphite", 0x55595B), ("Eclipse Black", 0x282A2C)]
        ),
        .catalogue(
            id: "au.ford.ranger.next-gen-double-cab.2022", manufacturer: "Ford", model: "Ranger",
            generation: "Next-Gen Double Cab", year: 2022, artwork: "ford-ranger",
            variants: [
                VehicleVariant("XLT 2.0 Bi-Turbo 4×4", "Diesel", 7.6, city: 9.1, highway: 6.7, towKG: 3_500),
                VehicleVariant("XLT 3.0 V6 4×4", "Diesel", 8.4, city: 10.1, highway: 7.4, towKG: 3_500),
                VehicleVariant("XLS 2.0 Bi-Turbo 4×4", "Diesel", 7.6, city: 9.1, highway: 6.7, towKG: 3_500),
                VehicleVariant("Sport 2.0 Bi-Turbo 4×4", "Diesel", 7.6, city: 9.1, highway: 6.7, towKG: 3_500),
                VehicleVariant("Sport 3.0 V6 4×4", "Diesel", 8.4, city: 10.1, highway: 7.4, towKG: 3_500),
                VehicleVariant("Wildtrak 2.0 Bi-Turbo 4×4", "Diesel", 7.6, city: 9.1, highway: 6.7, towKG: 3_500),
                VehicleVariant("Wildtrak 3.0 V6 4×4", "Diesel", 8.4, city: 10.1, highway: 7.4, towKG: 3_500)
            ],
            paints: [("Sedona Orange", 0xAD533F), ("Arctic White", 0xEEEEEB),
                     ("Aluminium", 0xB9BEC0), ("Meteor Grey", 0x676B6D),
                     ("Shadow Black", 0x28292B)]
        ),
        .catalogue(
            id: "au.toyota.rav4.2022", manufacturer: "Toyota", model: "RAV4",
            year: 2022, artwork: "toyota-rav4",
            variants: [
                VehicleVariant("GX 2.5 Hybrid 2WD", "Petrol", 4.7, city: 4.8, highway: 4.7, towKG: 480, isHybrid: true),
                VehicleVariant("GX 2.5 Hybrid AWD", "Petrol", 4.8, city: 4.8, highway: 4.9, towKG: 1_500, isHybrid: true),
                VehicleVariant("GX 2.0 Petrol 2WD", "Petrol", 6.0, city: 7.4, highway: 5.2, towKG: 800),
                VehicleVariant("GXL 2.5 Hybrid 2WD", "Petrol", 4.7, city: 4.8, highway: 4.7, towKG: 480, isHybrid: true),
                VehicleVariant("GXL 2.5 Hybrid AWD", "Petrol", 4.8, city: 4.8, highway: 4.9, towKG: 1_500, isHybrid: true),
                VehicleVariant("GXL 2.0 Petrol 2WD", "Petrol", 6.0, city: 7.4, highway: 5.2, towKG: 800),
                VehicleVariant("Cruiser 2.5 Hybrid 2WD", "Petrol", 4.7, city: 4.8, highway: 4.7, towKG: 480, isHybrid: true),
                VehicleVariant("Cruiser 2.5 Hybrid AWD", "Petrol", 4.8, city: 4.8, highway: 4.9, towKG: 1_500, isHybrid: true),
                VehicleVariant("Cruiser 2.0 Petrol 2WD", "Petrol", 6.0, city: 7.4, highway: 5.2, towKG: 800)
            ],
            paints: [("Mineral Blue", 0x236B93), ("Glacier White", 0xECEDE9),
                     ("Silver Sky", 0xACAEB0), ("Graphite", 0x55595B),
                     ("Eclipse Black", 0x282A2C), ("Atomic Rush", 0xA82E36),
                     ("Saturn Blue", 0x242B41)]
        ),
        .catalogue(
            id: "au.mazda.cx-5.2022", manufacturer: "Mazda", model: "CX-5",
            year: 2022, artwork: "mazda-cx5",
            variants: [
                VehicleVariant("Maxx 2.0 FWD Auto", "Petrol", 6.9, city: 8.6, highway: 5.9, towKG: 1_800),
                VehicleVariant("Maxx 2.0 FWD Manual", "Petrol", 6.9, city: 8.6, highway: 5.9, towKG: 1_800),
                VehicleVariant("Maxx Sport 2.5 FWD", "Petrol", 7.2, city: 9.0, highway: 6.2, towKG: 1_800),
                VehicleVariant("Maxx Sport 2.5 AWD", "Petrol", 7.4, city: 9.3, highway: 6.3, towKG: 1_800),
                VehicleVariant("Touring 2.5 AWD", "Petrol", 7.4, city: 9.3, highway: 6.3, towKG: 1_800),
                VehicleVariant("Touring Active 2.5 AWD", "Petrol", 7.4, city: 9.3, highway: 6.3, towKG: 1_800),
                VehicleVariant("Touring Active 2.2 Diesel AWD", "Diesel", 5.7, city: 6.7, highway: 5.2, towKG: 2_000),
                VehicleVariant("GT SP 2.5 AWD", "Petrol", 7.4, city: 9.3, highway: 6.3, towKG: 1_800),
                VehicleVariant("GT SP 2.5 Turbo AWD", "Petrol", 8.2, city: 10.4, highway: 6.9, towKG: 1_800),
                VehicleVariant("Akera 2.5 AWD", "Petrol", 7.4, city: 9.3, highway: 6.3, towKG: 1_800),
                VehicleVariant("Akera 2.5 Turbo AWD", "Petrol", 8.2, city: 10.4, highway: 6.9, towKG: 1_800),
                VehicleVariant("Akera 2.2 Diesel AWD", "Diesel", 5.7, city: 6.7, highway: 5.2, towKG: 2_000)
            ],
            paints: [("Soul Red Crystal Metallic", 0xA02030), ("Machine Grey Metallic", 0x616261),
                     ("Deep Crystal Blue Mica", 0x283E53), ("Zircon Sand Metallic", 0x999584),
                     ("Jet Black Mica", 0x28292B)]
        ),
        .catalogue(
            id: "au.toyota.corolla.hatch.2023", manufacturer: "Toyota", model: "Corolla",
            generation: "Hatch", year: 2023, artwork: "toyota-corolla",
            variants: [
                VehicleVariant("Ascent Sport 1.8 Hybrid", "Petrol", 4.0, city: 3.7, highway: 4.1, towKG: 750, isHybrid: true),
                VehicleVariant("Ascent Sport 2.0 Petrol", "Petrol", 6.0, city: 7.5, highway: 5.1, towKG: 1_300),
                VehicleVariant("SX 1.8 Hybrid", "Petrol", 4.0, city: 3.7, highway: 4.1, towKG: 750, isHybrid: true),
                VehicleVariant("SX 2.0 Petrol", "Petrol", 6.0, city: 7.5, highway: 5.1, towKG: 1_300),
                VehicleVariant("ZR 1.8 Hybrid", "Petrol", 4.0, city: 3.7, highway: 4.1, towKG: 750, isHybrid: true),
                VehicleVariant("ZR 2.0 Petrol", "Petrol", 6.0, city: 7.5, highway: 5.1, towKG: 1_300)
            ],
            paints: [("Lunar Blue", 0x213C78), ("Glacier White", 0xECEDE9), ("Frosted White", 0xDADFD9),
                     ("Silver Pearl", 0xB5B7B5), ("Graphite", 0x55595B),
                     ("Eclipse Black", 0x282A2C), ("Jasper Red", 0xAF3C41),
                     ("Sunstone Orange", 0xD15C26)]
        )
    ]

    // Retained so existing garages and historical trips can resolve their original presets.
    static let archivedPresets: [VehiclePreset] = [
        .catalogue(
            id: "au.model-y-juniper.2026", manufacturer: "Tesla", model: "Model Y",
            generation: "Juniper", year: 2026, artwork: "model-y-juniper",
            variants: [VehicleVariant("Premium Rear-Wheel Drive", "Electric"), VehicleVariant("Premium Long Range AWD", "Electric")],
            paints: [("White", 0xEEEEEB), ("Stealth Grey", 0x51565D)]
        ),
        .catalogue(
            id: "au.tesla.model-3.highland.2026", manufacturer: "Tesla", model: "Model 3",
            generation: "Highland", year: 2026, artwork: "model3-highland",
            variants: [VehicleVariant("Premium Rear-Wheel Drive", "Electric"),
                       VehicleVariant("Premium Long Range Rear-Wheel Drive", "Electric"),
                       VehicleVariant("Performance All-Wheel Drive", "Electric")],
            paints: [("Pearl White Multi-Coat", 0xEEEEEB), ("Ultra Red", 0x9C2231), ("Stealth Grey", 0x53585D)]
        ),
        .catalogue(
            id: "us.tesla.cybertruck.2025", manufacturer: "Tesla", model: "Cybertruck",
            year: 2025, artwork: "cybertruck",
            variants: [VehicleVariant("All-Wheel Drive", "Electric"), VehicleVariant("Cyberbeast", "Electric")],
            paints: [("Stainless Steel", 0xA5A6A4)]
        ),
    ]
}
