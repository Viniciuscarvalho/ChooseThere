//
//  PhotoReducer.swift
//  ChooseThere V2
//
//  Shrinks a visit photo and drops its metadata, GPS position included (NFR1.5, NFR5.3).
//

import Foundation
import ImageIO
import UniformTypeIdentifiers

nonisolated enum PhotoReducer {
  static let maxPixelSize = 2_048

  /// A JPEG of at most `maxPixelSize` on its longer side, already upright and with none of
  /// the original metadata. `nil` when the data is not a readable image.
  @concurrent
  static func reduce(_ data: Data) async -> Data? {
    let options: [CFString: Any] = [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
    ]
    let output = NSMutableData()
    guard let source = CGImageSourceCreateWithData(data as CFData, nil),
      let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
      let destination = CGImageDestinationCreateWithData(
        output, UTType.jpeg.identifier as CFString, 1, nil)
    else { return nil }
    CGImageDestinationAddImage(
      destination, image, [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary)
    guard CGImageDestinationFinalize(destination) else { return nil }
    return output as Data
  }
}
