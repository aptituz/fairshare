
// Appended to a temporary copy of MerchantDetector.swift for benchmark access.
extension MerchantDetector {
    static func trainingGroups() -> [[String]] {
        var result = merchants.compactMap { name, aliases -> [String]? in
            guard let type = businessType(for: name) else { return nil }
            return [type, name] + aliases
        }
        for group in GermanMerchants.groups {
            for name in group.names.split(separator: "|") {
                result.append([group.type, String(name)])
            }
        }
        return result
    }
}

extension MerchantDetector {
    static func typeExamples() -> [[String]] {
        let context = [
            ["Bargeld", "Geldautomat"], ["Behörde", "Stadt Musterhausen"],
            ["Kita & Betreuung", "Kitagebühren"], ["Steuern", "Grundsteuer"],
            ["Versorgung", "Abwassergebühren"]
        ]
        return trainingGroups() + wordTypes.sorted { $0.key < $1.key }.map { [$0.value, $0.key] } + context
    }
}
