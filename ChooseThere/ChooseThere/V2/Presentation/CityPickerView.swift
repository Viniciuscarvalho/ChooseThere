//
//  CityPickerView.swift
//  ChooseThere V2
//
//  The capitals the v2 offers, one choice (BR24.2, BR24.13).
//

import SwiftUI

struct CityPickerView: View {
  @Binding var selection: String
  var onPick: (() -> Void)?

  var body: some View {
    ScrollView {
      LazyVStack(alignment: .leading, spacing: 0) {
        ForEach(CityList.capitals, id: \.self) { city in
          Button {
            selection = city
            onPick?()
          } label: {
            HStack {
              Text(city)
                .foregroundStyle(Theme.textPrimary)
              Spacer()
              if city == selection {
                Image(systemName: "checkmark")
                  .foregroundStyle(Theme.accent)
                  .accessibilityHidden(true)
              }
            }
            .frame(minHeight: Theme.target)
            .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
          .accessibilityAddTraits(city == selection ? .isSelected : [])
          .accessibilityIdentifier("city.\(city)")
          Divider().overlay(Theme.separator)
        }
      }
      .padding(.horizontal, Theme.Space.margin)
    }
    .background(Theme.background)
    .navigationTitle("Cidade")
    .navigationBarTitleDisplayMode(.inline)
  }
}
