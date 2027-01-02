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

  func testTextDocumentWithoutTrackingIsParsed() throws {
    let json = Data(#"{ "t": "Hello", "f": "Helvetica", "s": 80, "fc": [0, 0, 0], "j": 2 }"#.utf8)
    let dictionary = try XCTUnwrap(JSONSerialization.jsonObject(with: json) as? [String: Any])

    XCTAssertEqual(try JSONDecoder().decode(TextDocument.self, from: json).tracking, 0)
    XCTAssertEqual(try TextDocument(dictionary: dictionary).tracking, 0)
  }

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

  func testEncodingPreservesKeyframes() throws {
    // `Watermelon` also includes position keyframes with spatial tangents,
    // and `issue_2594` includes keyframes with a different easing curve for each dimension
    for sampleAnimationName in ["HamburgerArrow", "Watermelon", "Issues/issue_2594"] {
      let animation = try XCTUnwrap(Samples.animation(named: sampleAnimationName))
      let decodedAnimation = try LottieAnimation.from(data: JSONEncoder().encode(animation))

      XCTAssertNoDiff(animation, decodedAnimation)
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
