//
//  V2SystemEdgeTests.swift
//  ChooseThereTests
//
//  The edges with the system: location, travel time, Maps and the visit photo.
//

import ImageIO
import UniformTypeIdentifiers
import XCTest

@testable import ChooseThere

@MainActor
final class V2SystemEdgeTests: XCTestCase {
  private let home = Coordinate(latitude: -23.55, longitude: -46.63)

  // MARK: - Location

  func testWithoutPermissionThereIsNoPositionAndTheSystemIsNotAsked() async {
    let source = FakeLocationSource(authorization: .denied)
    let service = makeService(source)

    let position = await service.position()

    XCTAssertNil(position)
    XCTAssertEqual(source.positionRequests, 0)
  }

  func testOneSystemAnswerResumesEveryWaiter() async {
    let source = FakeLocationSource(authorization: .authorized)
    let service = makeService(source)

    let first = Task { await service.position() }
    let second = Task { await service.position() }
    while service.waiterCount < 2 { await Task.yield() }
    source.onPosition?(home)

    let answers = await [first.value, second.value]
    XCTAssertEqual(answers, [home, home])
    XCTAssertEqual(source.positionRequests, 1)
    XCTAssertEqual(service.lastKnownPosition, home)
  }

  func testASystemFailureGivesNoPosition() async {
    let source = FakeLocationSource(authorization: .authorized)
    let service = makeService(source)

    let waiting = Task { await service.position() }
    while service.waiterCount < 1 { await Task.yield() }
    source.onPosition?(nil)

    let answer = await waiting.value
    XCTAssertNil(answer)
    XCTAssertNil(service.lastKnownPosition)
  }

  func testLosingPermissionForgetsThePosition() {
    let source = FakeLocationSource(authorization: .authorized)
    let service = makeService(source)
    source.onPosition?(home)

    source.authorization = .denied
    source.onAuthorizationChange?()

    XCTAssertEqual(service.authorization, .denied)
    XCTAssertNil(service.lastKnownPosition)
  }

  func testTravelTimeIsOnFootUpTo2KilometersAndByCarAbove() async {
    let source = FakeLocationSource(authorization: .authorized)
    let service = makeService(source) { _, _, _ in 425 }
    source.onPosition?(home)

    let near = await service.travelTime(to: Coordinate(latitude: -23.56, longitude: -46.63))
    let far = await service.travelTime(to: Coordinate(latitude: -23.60, longitude: -46.63))

    XCTAssertEqual(near, TravelTime(minutes: 7, mode: .walking))
    XCTAssertEqual(far, TravelTime(minutes: 7, mode: .driving))
  }

  func testNoTravelTimeWithoutPositionOrRoute() async {
    struct NoRoute: Error {}
    let source = FakeLocationSource(authorization: .authorized)
    let service = makeService(source) { _, _, _ in throw NoRoute() }

    let withoutPosition = await service.travelTime(to: home)
    source.onPosition?(home)
    let withoutRoute = await service.travelTime(to: home)

    XCTAssertNil(withoutPosition)
    XCTAssertNil(withoutRoute)
  }

  // MARK: - Maps

  func testMapsReceivesARouteToTheCoordinateOrElseToTheAddress() async throws {
    var urls: [URL] = []
    let opener = MapsOpener { url in
      urls.append(url)
      return true
    }
    var place = PlaceSnapshot(
      restaurantId: "a", name: "Casa & Cia", latitude: -23.5, longitude: -46.6,
      address: "Rua A, 1", cuisine: .bar)

    let opened = await opener.open(place)
    place.latitude = nil
    place.longitude = nil
    _ = await opener.open(place)

    XCTAssertTrue(opened)
    XCTAssertEqual(urls.map(\.scheme), ["maps", "maps"])
    XCTAssertEqual(destination(of: urls[0]), "-23.5,-46.6")
    XCTAssertEqual(destination(of: urls[1]), "Casa & Cia, Rua A, 1")
  }

  func testMapsThatDoNotOpenAreReported() async {
    let opener = MapsOpener { _ in false }

    let opened = await opener.open(
      PlaceSnapshot(restaurantId: "a", name: "Casa", cuisine: .bar))

    XCTAssertFalse(opened)
  }

  // MARK: - Photo

  func testThePhotoIsReducedTurnedUprightAndStrippedOfItsPosition() async throws {
    // Orientation 6: stored lying down, shown standing up.
    let original = try photo(width: 3_000, height: 1_500, orientation: 6)
    XCTAssertNotNil(properties(of: original)[kCGImagePropertyGPSDictionary])

    let reducedData = await PhotoReducer.reduce(original)
    let reduced = try XCTUnwrap(reducedData)

    let result = properties(of: reduced)
    XCTAssertEqual(result[kCGImagePropertyPixelWidth] as? Int, 1_024)
    XCTAssertEqual(result[kCGImagePropertyPixelHeight] as? Int, 2_048)
    XCTAssertNil(result[kCGImagePropertyGPSDictionary])
    XCTAssertEqual(result[kCGImagePropertyOrientation] as? Int ?? 1, 1)
    let source = try XCTUnwrap(CGImageSourceCreateWithData(reduced as CFData, nil))
    XCTAssertEqual(CGImageSourceGetType(source) as String?, UTType.jpeg.identifier)
  }

  func testASmallPhotoIsNotEnlargedAndUnreadableDataGivesNothing() async throws {
    let small = try photo(width: 300, height: 200, orientation: 1)

    let reducedData = await PhotoReducer.reduce(small)
    let unreadable = await PhotoReducer.reduce(Data("not an image".utf8))

    let reduced = try XCTUnwrap(reducedData)
    XCTAssertEqual(properties(of: reduced)[kCGImagePropertyPixelWidth] as? Int, 300)
    XCTAssertNil(unreadable)
  }

  // MARK: - Fixtures

  private func makeService(
    _ source: FakeLocationSource,
    estimate: @escaping LocationService.Estimate = { _, _, _ in 60 }
  ) -> LocationService {
    LocationService(source: source, estimate: estimate)
  }

  private func destination(of url: URL) -> String? {
    URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?
      .first { $0.name == "daddr" }?.value
  }

  private func properties(of data: Data) -> [CFString: Any] {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return [:] }
    return CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] ?? [:]
  }

  private func photo(width: Int, height: Int, orientation: Int) throws -> Data {
    let context = try XCTUnwrap(
      CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
    context.setFillColor(CGColor(red: 1, green: 0.4, blue: 0.2, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    let image = try XCTUnwrap(context.makeImage())
    let data = NSMutableData()
    let destination = try XCTUnwrap(
      CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil))
    let metadata: [CFString: Any] = [
      kCGImagePropertyOrientation: orientation,
      kCGImagePropertyGPSDictionary: [
        kCGImagePropertyGPSLatitude: 23.55, kCGImagePropertyGPSLatitudeRef: "S",
      ],
    ]
    CGImageDestinationAddImage(destination, image, metadata as CFDictionary)
    XCTAssertTrue(CGImageDestinationFinalize(destination))
    return data as Data
  }
}

@MainActor
final class FakeLocationSource: LocationSource {
  var authorization: LocationAuthorization
  var onAuthorizationChange: (() -> Void)?
  var onPosition: ((Coordinate?) -> Void)?
  private(set) var permissionRequests = 0
  private(set) var positionRequests = 0

  init(authorization: LocationAuthorization) {
    self.authorization = authorization
  }

  func requestPermission() {
    permissionRequests += 1
  }

  func requestPosition() {
    positionRequests += 1
  }
}
