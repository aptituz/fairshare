// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import Foundation

enum CompactTab: String, CaseIterable, Identifiable, Hashable {
    case overview
    case costSharing
    case dataEntry
    case wealth
    case more

    var id: String { rawValue }

    var tabTitle: String {
        switch self {
        case .overview: return "Übersicht"
        case .costSharing: return "Aufteilung"
        case .dataEntry: return "Posten"
        case .wealth: return "Vermögen"
        case .more: return "Mehr"
        }
    }

    var systemImage: String {
        switch self {
        case .overview: return "house"
        case .costSharing: return "person.2"
        case .dataEntry: return "list.bullet.rectangle"
        case .wealth: return "chart.line.uptrend.xyaxis"
        case .more: return "ellipsis.circle"
        }
    }
}

enum SidebarDestination: String, CaseIterable, Identifiable, Hashable {
    case overview
    case yearlyOverview
    case wealth
    case costSharing
    case dataEntry
    case categories
    case persons
    case bankAccounts
    case transactions
    case dataTransfer

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: return "Übersicht"
        case .yearlyOverview: return "Jahresübersicht"
        case .wealth: return "Vermögen"
        case .costSharing: return "Kostenverteilung"
        case .dataEntry: return "Datenerfassung"
        case .categories: return "Kategorien"
        case .persons: return "Personen"
        case .bankAccounts: return "Bankkonten"
        case .transactions: return "Umsätze"
        case .dataTransfer: return "Import / Export"
        }
    }

    var systemImage: String {
        switch self {
        case .overview: return "house"
        case .yearlyOverview: return "chart.bar"
        case .wealth: return "chart.line.uptrend.xyaxis"
        case .costSharing: return "person.2"
        case .dataEntry: return "list.bullet.rectangle"
        case .categories: return "tag"
        case .persons: return "person.3"
        case .bankAccounts: return "building.columns"
        case .transactions: return "list.bullet.rectangle"
        case .dataTransfer: return "arrow.up.arrow.down.circle"
        }
    }
}
