import Foundation

public struct BuiltInTaxPreset: Sendable, Hashable {
    public let name: String
    public let components: [TaxComponent]
}

/// Canadian sales tax combinations (verified Nov 2026: CRA GST/HST table, provincial rates).
/// Users can edit these in Settings; other countries use a custom preset.
public enum BuiltInTaxPresets {
    private static func rate(_ s: String) -> Decimal { Decimal(string: s)! }
    private static let gst = TaxComponent(label: "GST", rate: rate("0.05"))

    public static let all: [BuiltInTaxPreset] = [
        BuiltInTaxPreset(name: "No tax", components: []),
        BuiltInTaxPreset(name: "Alberta — GST 5%", components: [gst]),
        BuiltInTaxPreset(name: "British Columbia — GST 5% + PST 7%", components: [gst, TaxComponent(label: "PST", rate: rate("0.07"))]),
        BuiltInTaxPreset(name: "Manitoba — GST 5% + RST 7%", components: [gst, TaxComponent(label: "RST", rate: rate("0.07"))]),
        BuiltInTaxPreset(name: "New Brunswick — HST 15%", components: [TaxComponent(label: "HST", rate: rate("0.15"))]),
        BuiltInTaxPreset(name: "Newfoundland and Labrador — HST 15%", components: [TaxComponent(label: "HST", rate: rate("0.15"))]),
        BuiltInTaxPreset(name: "Northwest Territories — GST 5%", components: [gst]),
        BuiltInTaxPreset(name: "Nova Scotia — HST 14%", components: [TaxComponent(label: "HST", rate: rate("0.14"))]),
        BuiltInTaxPreset(name: "Nunavut — GST 5%", components: [gst]),
        BuiltInTaxPreset(name: "Ontario — HST 13%", components: [TaxComponent(label: "HST", rate: rate("0.13"))]),
        BuiltInTaxPreset(name: "Prince Edward Island — HST 15%", components: [TaxComponent(label: "HST", rate: rate("0.15"))]),
        BuiltInTaxPreset(name: "Québec — GST 5% + QST 9.975%", components: [gst, TaxComponent(label: "QST", rate: rate("0.09975"))]),
        BuiltInTaxPreset(name: "Saskatchewan — GST 5% + PST 6%", components: [gst, TaxComponent(label: "PST", rate: rate("0.06"))]),
        BuiltInTaxPreset(name: "Yukon — GST 5%", components: [gst]),
    ]
}
