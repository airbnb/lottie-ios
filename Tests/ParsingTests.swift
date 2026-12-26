//
//  ParsingTests.swift
//  Lottie
//
//  Created by Marcelo Fabri on 5/5/22.
//

import Difference
import Foundation
import XCTest
@testable import Lottie

// MARK: - ParsingTests

final class ParsingTests: XCTestCase {

  func testParsingIsTheSameForBothImplementations() throws {
    for url in Samples.sampleAnimationURLs {
      guard url.pathExtension == "json" else { continue }

      do {
        let data = try Data(contentsOf: url)
        let codableAnimation = try LottieAnimation.from(data: data, strategy: .legacyCodable)
        let dictAnimation = try LottieAnimation.from(data: data, strategy: .dictionaryBased)

        XCTAssertNoDiff(codableAnimation, dictAnimation)
      } catch {
        XCTFail("Error for \(url.lastPathComponent): \(error)")
      }
    }
  }

  func testAssetsAfterUnsupportedAssetAreParsed() throws {
    let json = """
      {
        "v": "5.7.0", "fr": 30, "ip": 0, "op": 30, "w": 100, "h": 100, "layers": [],
        "assets": [
          { "id": "image_0", "w": 10, "h": 10, "u": "images/", "p": "img_0.png", "e": 0 },
          { "id": "audio_0", "u": "sounds/", "p": "aud_0.mp3", "e": 0, "t": 2 },
          { "id": "image_1", "w": 10, "h": 10, "u": "images/", "p": "img_1.png", "e": 0 },
          { "id": "comp_0", "layers": [] }
        ]
      }
      """

    for strategy in [DecodingStrategy.legacyCodable, .dictionaryBased] {
      let animation = try LottieAnimation.from(data: Data(json.utf8), strategy: strategy)
      let assetLibrary = try XCTUnwrap(animation.assetLibrary)

      XCTAssertEqual(Set(assetLibrary.imageAssets.keys), ["image_0", "image_1"], "\(strategy)")
      XCTAssertEqual(Set(assetLibrary.precompAssets.keys), ["comp_0"], "\(strategy)")
    }
  }
}

func XCTAssertNoDiff<T>(
  _ expected: @autoclosure () throws -> T,
  _ received: @autoclosure () throws -> T,
  file: StaticString = #filePath,
  line: UInt = #line
) rethrows {
  let expected = try expected()
  let received = try received()
  let diff = diff(expected, received)
  let isEqual = diff.isEmpty || diff.allSatisfy(\.isEmpty)
  XCTAssertTrue(isEqual, "Found difference for \n" + diff.joined(separator: ", "), file: file, line: line)
}
