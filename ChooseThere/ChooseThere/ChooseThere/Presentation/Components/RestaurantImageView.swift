//
//  RestaurantImageView.swift
//  ChooseThere
//
//  Resolves a restaurant's image: a locally-cached real photo, or generated artwork.
//

import SwiftUI

/// Resolves what to show for a restaurant's image: a locally-cached real photo (e.g. an
/// Apple Look Around snapshot) if one exists, otherwise generated `CuisineArtworkView`.
///
/// Deliberately does **no networking of any kind**. Fetching a photo (Look Around, or
/// in the future something else) happens elsewhere — the restaurant detail screen or
/// the explicit batch tool in Ajustes — and just writes a filename via
/// `RestaurantRepository.updateImage`. This view only ever reads what's already on disk,
/// which is what makes scrolling the list network-free.
struct RestaurantImageView: View {
  let restaurant: Restaurant

  @State private var photo: UIImage?

  /// `true` once a real photo has resolved — Phase 6 uses this to decide between the
  /// `.hero` and `.compact` card layouts.
  var hasRealPhoto: Bool { photo != nil }

  var body: some View {
    Group {
      if let photo {
        Image(uiImage: photo)
          .resizable()
          .aspectRatio(contentMode: .fill)
      } else {
        CuisineArtworkView(cuisine: restaurant.cuisine, seed: restaurant.id)
      }
    }
    .task(id: restaurant.localImageFilename) {
      await loadPhotoIfNeeded()
    }
  }

  private func loadPhotoIfNeeded() async {
    guard let filename = restaurant.localImageFilename else {
      photo = nil
      return
    }
    guard let data = await RestaurantImageStore.shared.read(filename: filename),
          let image = UIImage(data: data) else {
      photo = nil
      return
    }
    photo = image
  }
}
