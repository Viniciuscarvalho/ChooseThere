//
//  RestaurantCard.swift
//  ChooseThere
//
//  Created by Vinicius Carvalho Marques on 12/30/25.
//

import SwiftUI

/// Card de restaurante estilo Deliverio com imagem, informações e ações rápidas.
/// Reutilizável em "Minha base" e "Perto de mim".
struct RestaurantCard: View {
  // MARK: - Properties
  
  let restaurant: Restaurant
  let distance: Double? // em km, opcional
  let onTap: () -> Void
  let onQuickAction: (QuickAction) -> Void

  /// CRUD actions surfaced through the ellipsis `Menu` (and, as a bonus, `.contextMenu`).
  /// `nil` hides the corresponding menu item entirely — callers that only display
  /// restaurants (no CRUD context) can simply omit them.
  var onEdit: (() -> Void)? = nil
  var onToggleFavorite: (() -> Void)? = nil
  var onDelete: (() -> Void)? = nil

  private var hasMenuActions: Bool {
    onEdit != nil || onToggleFavorite != nil || onDelete != nil
  }

  /// Drives the `.hero`/`.compact` layout split. A filename means a real cached photo
  /// (Look Around, today) is at least expected to exist on disk — worth the full 140pt
  /// image slot. No filename means `RestaurantImageView` would only ever show generated
  /// artwork here, which reads better as a dense row than as a big placeholder-shaped
  /// image, so `.compact` is used instead. Checked synchronously off the persisted
  /// model field rather than `RestaurantImageView`'s own async disk read, so the layout
  /// choice never flickers between rendering passes.
  private var hasRealPhoto: Bool {
    restaurant.localImageFilename != nil
  }

  // MARK: - Environment

  @Environment(\.openURL) private var openURL

  // MARK: - Constants
  
  private let imageHeight: CGFloat = 140
  private let cornerRadius: CGFloat = 20
  private let shadowRadius: CGFloat = 12
  
  // MARK: - Body
  
  var body: some View {
    cardBody
      .background(AppColors.surface)
      .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
      .shadow(color: Color.black.opacity(0.06), radius: shadowRadius, x: 0, y: 6)
      .overlay(
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
          .stroke(AppColors.divider.opacity(0.5), lineWidth: 1)
      )
      .contentShape(Rectangle())
      .onTapGesture {
        onTap()
      }
      .contextMenu {
        if hasMenuActions {
          menuItems
        }
      }
      .accessibilityElement(children: .contain)
      .accessibilityLabel("\(restaurant.name), \(restaurant.cuisine.displayName)")
      .accessibilityHint("Toque para ver detalhes")
  }

  /// `.hero` (a real photo exists — full 140pt image + rich content) or `.compact` (no
  /// photo — a dense row led by a small `CuisineArtworkView` tile). See `hasRealPhoto`.
  @ViewBuilder
  private var cardBody: some View {
    if hasRealPhoto {
      heroLayout
    } else {
      compactLayout
    }
  }

  // MARK: - Hero Layout

  private var heroLayout: some View {
    VStack(alignment: .leading, spacing: 0) {
      // Imagem com overlay
      imageSection

      // Conteúdo
      contentSection
    }
  }

  // MARK: - Compact Layout

  private var compactLayout: some View {
    HStack(alignment: .top, spacing: 12) {
      CuisineArtworkView(cuisine: restaurant.cuisine, seed: restaurant.id)
        .frame(width: 64, height: 64)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

      VStack(alignment: .leading, spacing: 6) {
        HStack(alignment: .top, spacing: 8) {
          Text(restaurant.name)
            .font(.subheadline.weight(.bold))
            .foregroundStyle(AppColors.textPrimary)
            .lineLimit(1)

          Spacer(minLength: 8)

          if hasMenuActions {
            actionsMenuButton
          }
        }

        HStack(spacing: 6) {
          HStack(spacing: 4) {
            Image(systemName: restaurant.cuisine.icon)
              .font(.system(size: 10, weight: .medium))
            Text(restaurant.cuisine.displayName)
              .font(.caption)
          }
          .foregroundStyle(AppColors.textSecondary)
          .lineLimit(1)

          if restaurant.isFavorite {
            Image(systemName: "heart.fill")
              .font(.system(size: 9, weight: .bold))
              .foregroundStyle(AppColors.secondary)
          }

          if restaurant.ratingCount > 0 {
            HStack(spacing: 2) {
              Image(systemName: "star.fill")
                .font(.system(size: 9, weight: .bold))
              Text(String(format: "%.1f", restaurant.ratingAverage))
                .font(.caption2.weight(.semibold))
            }
            .foregroundStyle(AppColors.textSecondary)
          }

          Spacer()

          if let distance {
            distanceBadge(distance)
          }
        }

        // Prato sugerido — sem foto, é o que mais transmite como é a comida.
        if let signatureDish = restaurant.signatureDish, !signatureDish.isEmpty {
          Text(signatureDish)
            .font(.caption)
            .foregroundStyle(AppColors.textSecondary)
            .lineLimit(1)
        }

        quickActionsSection
      }
    }
    .padding(12)
  }

  // MARK: - CRUD Menu

  @ViewBuilder
  private var menuItems: some View {
    if let onEdit {
      Button {
        onEdit()
      } label: {
        Label("Editar", systemImage: "pencil")
      }
    }
    if let onToggleFavorite {
      Button {
        onToggleFavorite()
      } label: {
        Label(
          restaurant.isFavorite ? "Remover dos favoritos" : "Favoritar",
          systemImage: restaurant.isFavorite ? "heart.slash" : "heart"
        )
      }
    }
    if let onDelete {
      Button(role: .destructive) {
        onDelete()
      } label: {
        Label("Excluir", systemImage: "trash")
      }
    }
  }

  private var actionsMenuButton: some View {
    Menu {
      menuItems
    } label: {
      Image(systemName: "ellipsis")
        .font(.system(size: 13, weight: .semibold))
        .foregroundStyle(AppColors.textSecondary)
        .frame(width: 28, height: 28)
        .background(AppColors.divider.opacity(0.4), in: Circle())
    }
    .accessibilityLabel("Mais ações")
    .accessibilityHint("Editar, favoritar ou excluir este restaurante")
  }
  
  // MARK: - Image Section
  
  private var imageSection: some View {
    ZStack(alignment: .topLeading) {
      // Imagem ou placeholder
      imageContent
      
      // Overlay gradiente para legibilidade
      LinearGradient(
        colors: [
          Color.black.opacity(0.4),
          Color.black.opacity(0.1),
          Color.clear
        ],
        startPoint: .top,
        endPoint: .bottom
      )
      
      // Badges superiores
      topBadges
    }
    .frame(height: imageHeight)
    .clipShape(
      UnevenRoundedRectangle(
        topLeadingRadius: cornerRadius,
        bottomLeadingRadius: 0,
        bottomTrailingRadius: 0,
        topTrailingRadius: cornerRadius,
        style: .continuous
      )
    )
  }
  
  /// A real cached photo (Look Around) or generated cuisine artwork — never a network
  /// fetch. See `RestaurantImageView` for the resolution chain.
  private var imageContent: some View {
    RestaurantImageView(restaurant: restaurant)
      .frame(height: imageHeight)
  }
  
  private var topBadges: some View {
    HStack {
      // Favorito badge
      if restaurant.isFavorite {
        HStack(spacing: 4) {
          Image(systemName: "heart.fill")
            .font(.system(size: 10, weight: .bold))
          Text("Favorito")
            .font(.caption2.weight(.semibold))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(AppColors.secondary.opacity(0.9))
        .clipShape(Capsule())
      }
      
      Spacer()
      
      // Rating badge (se tiver)
      if restaurant.ratingCount > 0 {
        HStack(spacing: 3) {
          Image(systemName: "star.fill")
            .font(.system(size: 10, weight: .bold))
          Text(String(format: "%.1f", restaurant.ratingAverage))
            .font(.caption.weight(.bold))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color.black.opacity(0.6))
        .clipShape(Capsule())
      }
    }
    .padding(12)
  }
  
  // MARK: - Content Section
  
  private var contentSection: some View {
    VStack(alignment: .leading, spacing: 14) {
      // Header: Nome e categoria
      VStack(alignment: .leading, spacing: 6) {
        HStack(alignment: .top, spacing: 8) {
          Text(restaurant.name)
            .font(.headline.weight(.bold))
            .foregroundStyle(AppColors.textPrimary)
            .lineLimit(1)

          Spacer(minLength: 8)

          if hasMenuActions {
            actionsMenuButton
          }
        }

        HStack(spacing: 6) {
          // Cuisine com ícone
          HStack(spacing: 4) {
            Image(systemName: restaurant.cuisine.icon)
              .font(.system(size: 11, weight: .medium))
            Text(restaurant.cuisine.displayName)
              .font(.subheadline)
          }
          .foregroundStyle(AppColors.textSecondary)
          .lineLimit(1)

          // Separador
          if distance != nil {
            Circle()
              .fill(AppColors.textSecondary.opacity(0.4))
              .frame(width: 3, height: 3)
          }

          // Distância (se disponível)
          if let distance {
            distanceBadge(distance)
          }

          Spacer()
        }

        // Prato sugerido, quando disponível — transmite o que a comida é sem precisar
        // de foto.
        if let signatureDish = restaurant.signatureDish, !signatureDish.isEmpty {
          Text(signatureDish)
            .font(.caption)
            .foregroundStyle(AppColors.textSecondary)
            .lineLimit(1)
        }
      }

      // Divider sutil
      Rectangle()
        .fill(AppColors.divider.opacity(0.6))
        .frame(height: 1)

      // Ações rápidas
      quickActionsSection
    }
    .padding(14)
  }
  
  // MARK: - Distance Badge
  
  private func distanceBadge(_ km: Double) -> some View {
    HStack(spacing: 3) {
      Image(systemName: "location.fill")
        .font(.system(size: 9, weight: .semibold))
      
      Text(formatDistance(km))
        .font(.caption.weight(.medium))
    }
    .foregroundStyle(AppColors.primary)
    .accessibilityLabel("Distância: \(formatDistance(km))")
  }
  
  private func formatDistance(_ km: Double) -> String {
    if km < 1 {
      return "\(Int(km * 1000))m"
    } else {
      return String(format: "%.1f km", km)
    }
  }
  
  // MARK: - Quick Actions Section
  
  private var quickActionsSection: some View {
    HStack(spacing: 6) {
      ForEach(restaurant.availableQuickActions) { action in
        quickActionButton(action: action)
      }
      
      Spacer()
    }
  }
  
  // MARK: - Quick Action Button
  
  private func quickActionButton(action: QuickAction) -> some View {
    Button {
      onQuickAction(action)
    } label: {
      HStack(spacing: 4) {
        Image(systemName: action.icon)
          .font(.system(size: 10, weight: .semibold))
        
        Text(action.shortLabel)
          .font(.caption2.weight(.semibold))
      }
      .foregroundStyle(action.color)
      .padding(.horizontal, 10)
      .padding(.vertical, 6)
      .background(action.color.opacity(action.isSearchAction ? 0.08 : 0.12))
      .clipShape(Capsule())
      .overlay(
        // Borda tracejada para ações de busca (indica que não é link direto)
        Capsule()
          .strokeBorder(
            action.isSearchAction ? action.color.opacity(0.3) : Color.clear,
            style: StrokeStyle(lineWidth: 1, dash: [3, 2])
          )
      )
    }
    .buttonStyle(.plain)
    .frame(minHeight: 32)
    .accessibilityLabel(action.label)
    .accessibilityHint(action.accessibilityHint)
  }
  
}

// MARK: - Preview

#Preview("Compact — sem foto") {
  ScrollView {
    VStack(spacing: 16) {
      // Card com todos os links (localImageFilename nil → layout .compact)
      RestaurantCard(
        restaurant: Restaurant(
          id: "1",
          name: "Izakaya Matsu",
          category: "Japonês",
          address: "Rua Augusta, 123",
          city: "São Paulo",
          state: "SP",
          tags: ["sushi", "japanese"],
          notes: "",
          externalLink: URL(string: "https://izakayamatsu.com.br"),
          lat: -23.5632,
          lng: -46.6541,
          isFavorite: true,
          ratingAverage: 4.5,
          ratingCount: 12,
          tripAdvisorURL: URL(string: "https://tripadvisor.com/izakaya"),
          iFoodURL: URL(string: "https://ifood.com.br/izakaya"),
          ride99URL: nil,
          imageURL: nil,
          cuisine: .japonesa,
          signatureDish: "Combinado de sashimi"
        ),
        distance: 1.2,
        onTap: { print("Tapped") },
        onQuickAction: { action in print("Action: \(action)") },
        onEdit: { print("Edit") },
        onToggleFavorite: { print("Toggle favorite") },
        onDelete: { print("Delete") }
      )

      // Card sem links
      RestaurantCard(
        restaurant: Restaurant(
          id: "2",
          name: "Pizzaria Bella Napoli",
          category: "Italiano",
          address: "Rua Oscar Freire, 456",
          city: "São Paulo",
          state: "SP",
          tags: ["pizza", "italian"],
          notes: "",
          externalLink: nil,
          lat: -23.5650,
          lng: -46.6550,
          isFavorite: false,
          ratingAverage: 0,
          ratingCount: 0,
          tripAdvisorURL: nil,
          iFoodURL: nil,
          ride99URL: nil,
          imageURL: nil,
          cuisine: .italiana
        ),
        distance: 0.5,
        onTap: { print("Tapped") },
        onQuickAction: { action in print("Action: \(action)") }
      )
    }
    .padding()
  }
  .background(AppColors.background)
}

#Preview("Hero — com foto") {
  // localImageFilename apontando para um arquivo inexistente no disco do preview —
  // RestaurantImageView cai de volta para o artwork gerado, mas já dentro do slot de
  // 140pt do layout .hero, o que basta para validar as proporções/cromo desse modo.
  ScrollView {
    RestaurantCard(
      restaurant: Restaurant(
        id: "3",
        name: "Fazenda Grill Steakhouse",
        category: "Contemporâneo",
        address: "Av. Brigadeiro Faria Lima, 2000",
        city: "São Paulo",
        state: "SP",
        tags: ["grill", "contemporary"],
        notes: "",
        lat: -23.5700,
        lng: -46.6900,
        isFavorite: true,
        ratingAverage: 4.8,
        ratingCount: 34,
        cuisine: .contemporanea,
        localImageFilename: "preview-fake.jpg",
        signatureDish: "Picanha na brasa"
      ),
      distance: 2.1,
      onTap: { print("Tapped") },
      onQuickAction: { action in print("Action: \(action)") },
      onEdit: { print("Edit") },
      onToggleFavorite: { print("Toggle favorite") },
      onDelete: { print("Delete") }
    )
    .padding()
  }
  .background(AppColors.background)
}

