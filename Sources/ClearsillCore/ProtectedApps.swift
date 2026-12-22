// SPDX-License-Identifier: GPL-3.0-only
// Part of Clearsill.
//
// The security vendor identifiers are taken from Mole's
// lib/core/app_protection_data.sh (https://github.com/tw93/Mole), GPL-3.0.
// Modified for Clearsill in December 2026: translated from shell to Swift and
// reduced to the prefixes Clearsill needs.

import Foundation

/// Apps whose files Clearsill leaves alone.
public enum ProtectedApps {
    /// Security and device management agents. Touching their files can trigger
    /// tamper alerts, and removing them needs the vendor's own uninstaller.
    static let securityVendorPrefixes = [
        "com.crowdstrike.", "com.sentinelone.", "com.sentinel-labs.", "com.eset.", "com.jamf.",
        "com.jamfsoftware.", "com.paloaltonetworks.", "com.cisco.anyconnect", "com.cisco.secureclient",
        "com.alibaba.security.", "com.avast.", "com.avg.", "com.malwarebytes.", "com.bitdefender.",
        "com.intego.", "com.kaspersky.", "com.symantec.", "com.trendmicro.", "com.teamviewer.",
        "com.adobe.gcclient",
    ]

    /// Password managers and authenticators.
    static let credentialPrefixes = [
        "com.1password.", "com.agilebits.", "com.lastpass.", "com.dashlane.", "com.bitwarden.",
        "com.keepassx.", "org.keepassx", "com.authy.", "com.yubico.",
    ]

    /// Apple apps that people install themselves, and so may remove.
    static let removableApplePrefixes = [
        "com.apple.dt.", "com.apple.finalcut", "com.apple.motion", "com.apple.compressor", "com.apple.logic",
        "com.apple.garageband", "com.apple.imovie", "com.apple.iwork.", "com.apple.mainstage",
        "com.apple.playgrounds",
    ]

    /// Whether files belonging to this identifier must not be cleaned.
    ///
    /// Apple identifiers are included because several `com.apple.*` caches back
    /// iCloud, sign-in and other system services.
    public static func isDataProtected(_ identifier: String) -> Bool {
        let id = identifier.lowercased()
        return isApple(id) || hasPrefix(id, in: securityVendorPrefixes) || hasPrefix(id, in: credentialPrefixes)
            || id.hasPrefix(ownIdentifier)
    }

    /// Whether the uninstaller must refuse this app.
    public static func isUninstallProtected(_ identifier: String) -> Bool {
        let id = identifier.lowercased()
        if isApple(id) { return !hasPrefix(id, in: removableApplePrefixes) }
        return hasPrefix(id, in: securityVendorPrefixes) || id.hasPrefix(ownIdentifier)
    }

    static let ownIdentifier = "io.github.dalexen.clearsill"

    /// Whether the identifier belongs to Apple, including grouped containers
    /// such as `group.com.apple.notes` and `243LU875E5.groups.com.apple.podcasts`.
    static func isApple(_ id: String) -> Bool {
        id.hasPrefix("com.apple.") || id.hasPrefix("apple.") || id.contains(".com.apple.")
            || id.hasPrefix("systemgroup.") || id == "com.apple"
    }

    private static func hasPrefix(_ id: String, in prefixes: [String]) -> Bool {
        prefixes.contains { id.hasPrefix($0) }
    }
}
