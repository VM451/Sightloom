import Foundation
import Testing
@testable import SightloomCore

@Test func imageInputAcceptsExactlyOneSource() throws {
    #expect(try ImageInput(path: " image.png ", base64: nil) == .path("image.png"))
    #expect(try ImageInput(path: nil, base64: "aGVsbG8=") == .base64("aGVsbG8="))

    do {
        _ = try ImageInput(path: nil, base64: nil)
        Issue.record("Expected missing input to throw")
    } catch SightloomError.missingImageInput {
    } catch {
        Issue.record("Unexpected error: \(error)")
    }

    do {
        _ = try ImageInput(path: "image.png", base64: "aGVsbG8=")
        Issue.record("Expected conflicting input to throw")
    } catch SightloomError.conflictingImageInput {
    } catch {
        Issue.record("Unexpected error: \(error)")
    }
}

@Test func partialConfigurationDecodesOverDefaults() throws {
    let json = #"{"defaultDetail":"brief","outputCharacterCap":1234,"ocrLanguages":["en-US"],"includeImageAttachments":false}"#
    let configuration = try JSONDecoder().decode(SightloomConfiguration.self, from: Data(json.utf8))
    #expect(configuration.defaultDetail == .brief)
    #expect(configuration.outputCharacterCap == 1_234)
    #expect(configuration.ocrLanguages == ["en-US"])
    #expect(configuration.includeImageAttachments == false)
    #expect(configuration.cacheEnabled == SightloomConfiguration.default.cacheEnabled)
    #expect(configuration.batchImageLimit == SightloomConfiguration.default.batchImageLimit)
}

@Test func detailLevelsHaveUsefulResponseBudgets() {
    #expect(DetailLevel.brief.maximumResponseTokens >= 300)
    #expect(DetailLevel.standard.maximumResponseTokens > DetailLevel.brief.maximumResponseTokens)
    #expect(DetailLevel.detailed.maximumResponseTokens > DetailLevel.standard.maximumResponseTokens)
    #expect(DetailLevel.brief.defaultCharacterCap < DetailLevel.detailed.defaultCharacterCap)
}
