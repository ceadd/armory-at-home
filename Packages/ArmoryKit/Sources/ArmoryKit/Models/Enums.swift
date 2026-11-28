import Foundation

public enum FirearmType: String, CaseIterable, Codable, Sendable, Identifiable {
    case rifle, shotgun, handgun, other
    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .rifle: "Rifle"
        case .shotgun: "Shotgun"
        case .handgun: "Handgun"
        case .other: "Other"
        }
    }
}

public enum FirearmAction: String, CaseIterable, Codable, Sendable, Identifiable {
    case boltAction, semiAuto, pump, lever, breakAction, revolver, singleShot, other
    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .boltAction: "Bolt action"
        case .semiAuto: "Semi-auto"
        case .pump: "Pump"
        case .lever: "Lever"
        case .breakAction: "Break action"
        case .revolver: "Revolver"
        case .singleShot: "Single shot"
        case .other: "Other"
        }
    }
}

public enum Classification: String, CaseIterable, Codable, Sendable, Identifiable {
    case nonRestricted, restricted, prohibited, notApplicable
    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .nonRestricted: "Non-restricted"
        case .restricted: "Restricted"
        case .prohibited: "Prohibited"
        case .notApplicable: "Not applicable"
        }
    }
}

public enum FirearmStatus: String, CaseIterable, Codable, Sendable {
    case owned, sold
}

public enum AmmoType: String, CaseIterable, Codable, Sendable, Identifiable {
    case fmj, lead, copperPlated, hollowPoint, softPoint, polymerTip, slug, buckshot, birdshot, other
    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .fmj: "FMJ"
        case .lead: "Lead"
        case .copperPlated: "Copper plated"
        case .polymerTip: "Polymer tip"
        case .softPoint: "Soft point"
        case .hollowPoint: "Hollow point"
        case .slug: "Slug"
        case .buckshot: "Buckshot"
        case .birdshot: "Birdshot"
        case .other: "Other"
        }
    }
}

public enum AttachmentKind: String, CaseIterable, Codable, Sendable {
    case photo, document
}

public enum WishlistKind: String, CaseIterable, Codable, Sendable, Identifiable {
    case ammo, firearm, gear
    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .ammo: "Ammunition"
        case .firearm: "Firearm"
        case .gear: "Gear"
        }
    }
}

public enum ModelError: Error, Equatable {
    case quantityBelowUsed(used: Int)
    case invalidRemaining(max: Int)
}
