// Offline benchmark. The caller captures results in memory.
import Foundation

if CommandLine.arguments.last == "--types" {
    FileHandle.standardOutput.write(try JSONEncoder().encode(MerchantDetector.typeExamples()))
    exit(0)
}

if CommandLine.arguments.dropFirst().first == "--teacher" {
    FileHandle.standardOutput.write(try JSONEncoder().encode(MerchantDetector.trainingGroups()))
    exit(0)
}

while let line = readLine() {
    let details = line.replacingOccurrences(of: "\\n", with: "\n")
    let booking = DKBBooking(date: "2025-01-01", details: details, cents: -100)
    if CommandLine.arguments.last == "--identity" {
        let detected = MerchantDetector.displayName(for: booking)
        print(detected ?? MerchantDetector.identityIndex.match(MerchantDetector.counterparty(details)) ?? "")
        continue
    }
    let name = MerchantDetector.displayName(for: booking) ?? MerchantDetector.extractedBusiness(in: details)
    print(MerchantDetector.businessType(for: booking, merchantName: name) ?? "")
}
