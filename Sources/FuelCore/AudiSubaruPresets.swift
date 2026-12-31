extension VehiclePresetRegistry {
    static let q5AndImpreza: [VehiclePreset] = {
        let launchPaints: [(String, UInt32)] = [
            ("Ibis White", 0xE7E6DF),
            ("Mythos Black Metallic", 0x303238),
            ("Florett Silver Metallic", 0xB4B9BB),
            ("Manhattan Grey Metallic", 0x656967),
            ("Navarra Blue Metallic", 0x294C75),
            ("Matador Red Metallic", 0x85343D),
            ("Azores Green Metallic", 0x657066),
            ("Brilliant Black", 0x232427),
            ("Monsoon Grey Metallic", 0x77797C),
            ("Moonlight Blue Metallic", 0x26354D)
        ]
        let laterPaints = launchPaints + [("Glacier White Metallic", 0xE5E9EB)]
        // The outgoing 8R and its FY successor were both sold in Australia as MY17.
        // The Sport Edition used 19-inch wheels on the fours and 20s on the sixes.
        let previousSeries = VehiclePreset.catalogue(
            id: "au.audi.q5.8r.2017", manufacturer: "Audi", model: "Q5", generation: "8R",
            year: 2017, artwork: "audi-q5-8r",
            variants: [
                VehicleVariant("2.0 TDI quattro", "Diesel", 6.0, city: 7.0, highway: 5.5, towKG: 2_000),
                VehicleVariant("2.0 TFSI quattro", "Petrol", 7.5, city: 9.2, highway: 6.5, towKG: 2_000),
                VehicleVariant("3.0 TDI quattro", "Diesel", 6.1, city: 7.2, highway: 5.5, towKG: 2_000),
                VehicleVariant("3.0 TFSI quattro", "Petrol", 8.5, city: 11.2, highway: 7.0, towKG: 2_000),
                VehicleVariant("2.0 TDI quattro Sport Edition", "Diesel", 6.1, city: 7.1, highway: 5.6, towKG: 2_000),
                VehicleVariant("2.0 TFSI quattro Sport Edition", "Petrol", 7.6, city: 9.3, highway: 6.6, towKG: 2_000),
                VehicleVariant("3.0 TDI quattro Sport Edition", "Diesel", 6.2, city: 7.3, highway: 5.6, towKG: 2_000),
                VehicleVariant("3.0 TFSI quattro Sport Edition", "Petrol", 8.5, city: 11.2, highway: 7.0, towKG: 2_000)
            ],
            paints: [
                ("Glacier White Metallic", 0xE5E9EB),
                ("Mythos Black Metallic", 0x303238),
                ("Florett Silver Metallic", 0xB4B9BB),
                ("Monsoon Grey Metallic", 0x77797C),
                ("Moonlight Blue Metallic", 0x26354D)
            ]
        )
        func q5(_ year: Int, _ variants: [VehicleVariant], _ paints: [(String, UInt32)],
                paintTrims: [String: Set<String>] = [:]) -> VehiclePreset {
            .catalogue(id: "au.audi.q5.fy." + String(year), manufacturer: "Audi", model: "Q5", generation: "FY",
                       year: year, artwork: "audi-q5", variants: variants, paints: paints, paintTrims: paintTrims)
        }

        // Audi Australia AUQ5SNC0317 and AUQ5SSNW0518, standard wheels for each grade.
        let launchGrades = [
            VehicleVariant("2.0 TDI quattro design", "Diesel", 5.3, city: 5.9, highway: 5.0, towKG: 2_000),
            VehicleVariant("2.0 TDI quattro sport", "Diesel", 5.5, city: 6.1, highway: 5.1, towKG: 2_000),
            VehicleVariant("2.0 TFSI quattro sport", "Petrol", 7.3, city: 8.8, highway: 6.4, towKG: 2_000)
        ]
        let v6 = VehicleVariant("3.0 TDI quattro sport", "Diesel", 6.3, city: 7.1, highway: 5.8, towKG: 2_000)
        let sportGrades = [
            VehicleVariant("40 TDI quattro sport", "Diesel", 5.5, city: 6.1, highway: 5.1, towKG: 2_000),
            VehicleVariant("45 TFSI quattro sport", "Petrol", 7.3, city: 8.8, highway: 6.4, towKG: 2_000),
            VehicleVariant("50 TDI quattro sport", "Diesel", 6.3, city: 7.1, highway: 5.8, towKG: 2_000)
        ]
        // AUQ5SNC1218 and AUQ5SSC0419 give different figures for the standard
        // wheel sizes before and after the MY20 equipment update.
        let design18 = [
            VehicleVariant("40 TDI quattro design (18-inch)", "Diesel", 5.3, city: 5.9, highway: 5.0, towKG: 2_000),
            VehicleVariant("45 TFSI quattro design (18-inch)", "Petrol", 7.1, city: 8.6, highway: 6.2, towKG: 2_000)
        ]
        let design19 = [
            VehicleVariant("40 TDI quattro design (19-inch)", "Diesel", 5.4, city: 6.0, highway: 5.0, towKG: 2_000),
            VehicleVariant("45 TFSI quattro design (19-inch)", "Petrol", 7.2, city: 8.7, highway: 6.3, towKG: 2_000)
        ]
        // Audi's April 2019 Black Edition release specifies 21-inch wheels. The
        // Australian Vehicle Emissions Star Rating lists both engines on those wheels.
        let blackEditions = [
            VehicleVariant("45 TFSI quattro Black Edition", "Petrol", 7.4, city: 8.9, highway: 6.5, towKG: 2_000),
            VehicleVariant("50 TDI quattro Black Edition", "Diesel", 6.5, city: 7.3, highway: 6.0, towKG: 2_000)
        ]
        let regular2019Grades = design18 + sportGrades
        let regular2019Trims = Set(regular2019Grades.map(\.name))
        // These two finishes are documented on Australian cars with either Black
        // Edition engine. The full standard-range palette is offered on regular grades.
        let blackEditionPaints = ["Mythos Black Metallic", "Glacier White Metallic"]
        var restricted2019Paints: [String: Set<String>] = [:]
        for (name, _) in laterPaints where !blackEditionPaints.contains(name) {
            restricted2019Paints[name] = regular2019Trims
        }

        let imprezaGrades = [
            VehicleVariant("2.0i-L AWD", "Petrol", 6.6, city: 8.4, highway: 5.5, towKG: 1_200),
            VehicleVariant("2.0i Premium AWD", "Petrol", 6.6, city: 8.4, highway: 5.5, towKG: 1_200),
            VehicleVariant("2.0i-S AWD", "Petrol", 7.2, city: 9.1, highway: 6.0, towKG: 1_200)
        ]
        let imprezaPaints: [(String, UInt32)] = [
            ("Crystal White Pearl", 0xE9E9E2),
            ("Sapphire Blue Pearl", 0x34577A),
            ("Ice Silver Metallic", 0xBCC4CA),
            ("Magnetite Grey Metallic", 0x576065),
            ("Pure Red", 0xBC373C),
            ("Crystal Black Silica", 0x303338)
        ]
        func impreza(_ body: String) -> VehiclePreset {
            .catalogue(id: "au.subaru.impreza." + body.lowercased() + ".2022",
                       manufacturer: "Subaru", model: "Impreza", generation: body,
                       year: 2022, artwork: "subaru-impreza-" + body.lowercased(),
                       variants: imprezaGrades, paints: imprezaPaints)
        }

        return [
            previousSeries,
            q5(2017, launchGrades, launchPaints),
            q5(2018, launchGrades + [v6], laterPaints),
            q5(2019, regular2019Grades + blackEditions, laterPaints, paintTrims: restricted2019Paints),
            q5(2020, design19 + sportGrades, laterPaints + [("Turbo Blue", 0x2479B4)],
               paintTrims: ["Turbo Blue": ["50 TDI quattro sport"]]),
            impreza("Hatch"),
            impreza("Sedan")
        ]
    }()
}
