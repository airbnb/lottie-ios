// Created by Nicholas Mata on 2/23/22.
// Copyright © 2022 Airbnb Inc. All rights reserved.

import Foundation
import XCTest

@testable import Lottie

// MARK: - DataURLTests

/// Tests are based on implementation found here
/// https://developer.mozilla.org/en-US/docs/Web/HTTP/Basics_of_HTTP/Data_URIs
final class DataURLTests: XCTestCase {

  let red5x5 =
    "%89%50%4e%47%0d%0a%1a%0a%00%00%00%0d%49%48%44%52%00%00%00%05%00%00%00%05%08%06%00%00%00%8d%6f%26%e5%00%00%00%12%49%44%41%54%78%da%63%fc%cf%c0%00%44%a8%80%91%06%82%00%5c%65%09%fc%86%fe%00%b0%00%00%00%00%49%45%4e%44%ae%42%60%82"

  let red5x5Base64 = "iVBORw0KGgoAAAANSUhEUgAAAAUAAAAFCAYAAACNbyblAAAAEklEQVR42mP8z8AARKiAkQaCAFxlCfyG/gCwAAAAAElFTkSuQmCC"

  func testValidDataURL() throws {
    let dataString = "data:image/png;base64,\(red5x5Base64)"

    let data = Data(dataString: dataString)
    XCTAssertNotNil(data, "Data should not be nil if valid base64 string")
    let image = UIImage(data: try XCTUnwrap(data))
    XCTAssertNotNil(image, "Should be valid image")

    // Since legacy options will print nil host logs
    let legacyData = Data(dataString: dataString, options: .legacy)
    XCTAssertNotNil(legacyData, "Data should not be nil if valid base64 string")
    let legacyImage = UIImage(data: try XCTUnwrap(legacyData))
    XCTAssertNotNil(legacyImage, "Should be valid image")

    XCTAssertEqual(data, legacyData)
  }

  func testDataURLWithSurroundingWhitespace() throws {
    let dataString = " \n\tdata:image/png;base64,\(red5x5Base64)\r\n "
    let expected = try XCTUnwrap(Data(base64Encoded: red5x5Base64))
    XCTAssertEqual(Data(dataString: dataString), expected)
    XCTAssertEqual(Data(dataString: dataString, options: .legacy), expected)
  }

  func testFilepathImageProviderLoadsPaddedDataURL() throws {
    let provider = FilepathImageProvider(filepath: FileManager.default.temporaryDirectory)
    // Filepath providers also support percent escapes in the payload.
    let escaped = red5x5Base64.replacingOccurrences(of: "i", with: "%69")
    for payload in [red5x5Base64, escaped] {
      let asset = try ImageAsset(dictionary: [
        "id": "embedded",
        "p": "  data:image/png;base64,\(payload)\n",
        "u": "",
        "w": 5.0,
        "h": 5.0,
      ])
      let image = try XCTUnwrap(provider.imageForAsset(asset: asset))
      XCTAssertEqual(image.width, 5)
      XCTAssertEqual(image.height, 5)
    }
  }

  func testValidDataURLWithoutBase64() throws {
    let dataString = "data:image/png,\(red5x5)"
    // Since ;base64 is missing still prints nil host warnings.
    // If we can figure out how to turn red5x5 into Data properly
    // like Data(contentsOf:) does then we can avoid the warning.
    let data = Data(dataString: dataString)
    XCTAssertNotNil(data, "Data should not be nil since format is valid data URL")

    let image = UIImage(data: try XCTUnwrap(data))
    XCTAssertNotNil(image, "Should be valid image. Since missing ';base64' the data is valid just not base64 encoded")
  }

  func testInvalidDataURLWithBadBase64() {
    let dataString = "data:image/png;base64,INVALIDBASE64"

    let data = Data(dataString: dataString)
    let legacyData = Data(dataString: dataString, options: .legacy)
    XCTAssertNil(data, "Data should be nil because 'INVALIDBASE64' is not valid base64 string.")
    XCTAssertNil(legacyData, "Data should be nil because 'INVALIDBASE64' is not valid base64 string.")
  }

  func testInvalidDataURL() {
    let dataString = "ImageAssetName"

    let data = Data(dataString: dataString)
    XCTAssertNil(data, "Data should be nil as valid Data URL starts with 'data:'")
  }

  func testEstimatedDecodedByteCount() {
    XCTAssertEqual(Base64DataURLDecoder.estimatedDecodedByteCount(for: red5x5Base64), 75)
    XCTAssertEqual(Base64DataURLDecoder.estimatedDecodedByteCount(for: ""), 0)
  }

  func testBase64DecodeSkipsWhenEstimatedSizeExceedsAvailableMemory() {
    let decoder = Base64DataURLDecoder(availableMemoryByteCount: { 10 })

    XCTAssertNil(decoder.decode(red5x5Base64))
  }

  func testBase64DecodeSucceedsWhenMemoryIsAvailable() {
    let decoder = Base64DataURLDecoder(availableMemoryByteCount: { 1024 * 1024 })

    XCTAssertNotNil(decoder.decode(red5x5Base64))
  }

  func testBase64DecodeSkipsWhenAvailableMemoryIsZero() {
    let decoder = Base64DataURLDecoder(availableMemoryByteCount: { 0 })

    XCTAssertNil(decoder.decode(red5x5Base64))
  }

  func testBase64DecodeProceedsWhenAvailableMemoryIsUnavailable() {
    let decoder = Base64DataURLDecoder(availableMemoryByteCount: { nil })

    XCTAssertNotNil(decoder.decode(red5x5Base64))
  }
}
