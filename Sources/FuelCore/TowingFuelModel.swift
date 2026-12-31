import Foundation

/// Extra road-load energy for a trailer. The aerodynamic area is an assumed
/// average trailer profile; actual shape, wind and hills require field calibration.
public enum TowingFuelModel {
    public static func extraLitres(weightKG: Double, segmentKM: Double, speedMPS: Double,
                            accelerationMPS2: Double, fuelType: String?) -> Double {
        guard weightKG.isFinite, weightKG > 0, segmentKM.isFinite, segmentKM > 0 else { return 0 }
        let mass = min(weightKG, 3_500)
        let speed = max(0, min(42, speedMPS))
        let acceleration = max(0, min(2.5, accelerationMPS2))
        let rollingForce = mass * 9.81 * 0.012
        let effectiveDragArea = 0.3 + mass * 0.00035
        let aerodynamicForce = 0.5 * 1.2 * effectiveDragArea * speed * speed
        let accelerationForce = mass * acceleration
        let workMJ = (rollingForce + aerodynamicForce + accelerationForce) * segmentKM / 1_000
        let diesel = fuelType?.localizedCaseInsensitiveContains("diesel") == true
        let energyMJPerLitre = diesel ? 35.8 : 34.2
        let efficiency = diesel ? 0.26 : 0.24
        return workMJ / (energyMJPerLitre * efficiency)
    }
}
