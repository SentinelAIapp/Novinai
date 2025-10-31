import Foundation

// MARK: - Context Enrichment Types

struct QuirkContext: Codable {
    let hour: Int?
    let windSpeed: Double?
}

struct QuirkMatch: Codable {
    let description: String
    let confidence: Double
    let suppressionFactor: Double
}

struct RoutineMatch: Codable {
    let description: String
    let confidence: Double
    let dampeningFactor: Double
}

struct EnvironmentalMatch: Codable {
    let reasons: [String]
    let confidence: Double
    let suppressionFactor: Double
}

struct ContextEnrichment: Codable {
    let routine: RoutineMatch?
    let quirk: QuirkMatch?
    let environmental: EnvironmentalMatch?
    let spatialInsights: String?
}


