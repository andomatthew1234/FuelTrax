import XCTest
@testable import FuelTracking

final class AdapterProtocolTests: XCTestCase {
    func testReadOnlyQueriesAndExactReplies() {
        XCTAssertEqual(OBDResponse.rpm("010C\r41 0C 1A F8\r>"), 1726)
        XCTAssertEqual(OBDResponse.rate("41 5E 00 C8\r>"), 10)
        XCTAssertNil(OBDResponse.rate("41 0C 00 C8\r>"))
        XCTAssertNil(OBDResponse.rate("41 5E 00 C8 FF\r>"))
        XCTAssertNil(OBDResponse.rate("41 5E 0G C8\r>"))
        XCTAssertNil(OBDResponse.rate("41 5E FF FF\r>"))
        XCTAssertNil(OBDResponse.rate("41 5E 00 C8\r41 5E 00 C9\r>"))
        XCTAssertNil(OBDResponse.rate("NO DATA\r>"))
        XCTAssertNil(OBDResponse.rate("7F 01 11\r>"))
    }

    func testSharedDeviceRequiresVehicleForManufacturerSpecificUnits() throws {
        let van = UUID(), car = UUID()
        let vanProfile = AdapterProfile(name: "Van", dataIdentifier: "ABCD", scale: 0.01)
        let carProfile = AdapterProfile(name: "Car", dataIdentifier: "7123", scale: 0.1)
        var binding = AdapterBinding(name: "Shared adapter", vehicles: [van], profile: vanProfile)
        XCTAssertEqual(binding.sensorProfile(for: nil), vanProfile)
        binding.associate(car, profile: carProfile)
        XCTAssertNil(binding.sensorProfile(for: nil))
        XCTAssertNil(binding.sensorProfile(for: UUID()))
        XCTAssertEqual(binding.sensorProfile(for: van), vanProfile)
        XCTAssertEqual(binding.sensorProfile(for: car), carProfile)
        var restored = try JSONDecoder().decode(AdapterBinding.self, from: JSONEncoder().encode(binding))
        restored.forget(car)
        XCTAssertEqual(restored.sensorProfile(for: nil), vanProfile)
    }

    func testSupportedBitmapAndCounterProfile() {
        let mask = OBDResponse.bytes("41 40 00 00 00 04\r>", command: "0140", count: 4)!
        XCTAssertTrue(OBDResponse.supports(pid: 0x5E, base: 0x40, mask: mask))
        XCTAssertFalse(OBDResponse.supports(pid: 0x5D, base: 0x40, mask: mask))
        XCTAssertEqual(OBDResponse.supportedMask("41 00 00 10 00 00\r41 00 00 00 00 01\r>", command: "0100"), [0, 16, 0, 1])
        XCTAssertNil(OBDResponse.supportedMask("41 00 00 10 00 00\r7F 01 11\r>", command: "0100"))
        let profile = AdapterProfile(name: "Test counter", dataIdentifier: "A1EF", byteCount: 4, scale: 0.001, kind: .counter)
        XCTAssertEqual(profile.customQuery, "22A1EF")
        XCTAssertEqual(OBDResponse.custom("62 A1 EF 00 00 03 E8\r>", profile: profile), 1)
        XCTAssertNil(AdapterProfile(dataIdentifier: "00\r04").customQuery)
        XCTAssertFalse(AdapterProfile(serviceUUID: "bad").isValid)
        XCTAssertFalse(AdapterProfile(byteCount: 10).isValid)
        XCTAssertFalse(AdapterProfile(scale: .infinity).isValid)
    }

    func testMAFParsingAndFuelRateFallback() {
        // 0x03E8 = 1000 -> 10.00 g/s
        let maf = OBDResponse.mafGramsPerSecond("41 10 03 E8\r>")
        XCTAssertEqual(maf, 10.0)
        XCTAssertNil(OBDResponse.mafGramsPerSecond("NO DATA\r>"))
        XCTAssertNil(OBDResponse.mafGramsPerSecond("41 0C 03 E8\r>"))

        let petrol = OBDResponse.fuelRateFromMAF(gramsPerSecond: 10.0, fuelType: "Petrol")!
        XCTAssertEqual(petrol, (10.0 * 3600) / (14.7 * 745.0), accuracy: 0.001)

        let diesel = OBDResponse.fuelRateFromMAF(gramsPerSecond: 10.0, fuelType: "Diesel")!
        XCTAssertEqual(diesel, (10.0 * 3600) / (18.0 * 835.0), accuracy: 0.001)
        XCTAssertLessThan(diesel, petrol)

        XCTAssertNil(OBDResponse.fuelRateFromMAF(gramsPerSecond: -1, fuelType: "Petrol"))
        XCTAssertNil(OBDResponse.fuelRateFromMAF(gramsPerSecond: 700, fuelType: "Petrol"))
    }
}
