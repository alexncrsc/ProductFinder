import SwiftUI
import ProductFinderCore

struct ResultCarousel: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            if let current = model.current {
                ProductCard(ranked: current, rank: model.selectedIndex + 1, model: model)
                    .id(current.id)
                    .transition(.asymmetric(insertion: .opacity.combined(with: .offset(x: 14)), removal: .opacity))
                    .padding(.horizontal, 12)
            }
            Spacer(minLength: 6)
            navigation
            thumbnails
        }
        .animation(.easeOut(duration: 0.18), value: model.selectedIndex)
    }

    private var navigation: some View {
        HStack {
            Button(action: model.previous) {
                Image(systemName: "chevron.left").frame(width: 30, height: 16)
            }
            .buttonStyle(SoftButtonStyle(padding: 6))
            .help("Previous (←)")
            Spacer()
            HStack(spacing: 4) {
                ForEach(0..<min(model.products.count, 20), id: \.self) { i in
                    Capsule()
                        .fill(i == model.selectedIndex ? AnyShapeStyle(Theme.brand) : AnyShapeStyle(Color.primary.opacity(0.15)))
                        .frame(width: i == model.selectedIndex ? 16 : 6, height: 6)
                        .onTapGesture { model.select(i) }
                }
            }
            .animation(.spring(duration: 0.25), value: model.selectedIndex)
            Spacer()
            Button(action: model.next) {
                Image(systemName: "chevron.right").frame(width: 30, height: 16)
            }
            .buttonStyle(SoftButtonStyle(padding: 6))
            .help("Next (→)")
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
    }

    private var thumbnails: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Array(model.products.enumerated()), id: \.element.id) { i, r in
                        Button { model.select(i) } label: {
                            RemoteImage(url: r.product.imageURL)
                                .frame(width: 42, height: 42)
                                .padding(4)
                                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(.white))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .strokeBorder(i == model.selectedIndex ? AnyShapeStyle(Theme.brand) : AnyShapeStyle(Color.primary.opacity(0.08)),
                                                      lineWidth: i == model.selectedIndex ? 2 : 1)
                                )
                                .opacity(i == model.selectedIndex ? 1 : 0.8)
                        }
                        .buttonStyle(.plain)
                        .id(i)
                        .help(r.product.title)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 2)
                .padding(.bottom, 10)
            }
            .onChange(of: model.selectedIndex) { _, i in
                withAnimation { proxy.scrollTo(i, anchor: .center) }
            }
        }
    }
}

struct ProductCard: View {
    let ranked: RankedProduct
    let rank: Int
    let model: AppModel
    @State private var copied = false
    @State private var hoverImage = false

    private var p: Product { ranked.product }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            ZStack(alignment: .topLeading) {
                RemoteImage(url: p.imageURL)
                    .frame(maxWidth: .infinity)
                    .frame(height: 178)
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white))
                    .scaleEffect(hoverImage ? 1.015 : 1)
                    .animation(.easeOut(duration: 0.2), value: hoverImage)
                    .onHover { hoverImage = $0 }
                    .onTapGesture { model.open(p) }
                    .help("Open on \(p.store)")
                HStack(spacing: 4) {
                    if rank == 1 { Image(systemName: "crown.fill").font(.system(size: 9, weight: .bold)) }
                    Text(rank == 1 ? "Best match" : "#\(rank)")
                }
                .font(.caption.weight(.bold))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Capsule().fill(rank == 1 ? AnyShapeStyle(Theme.brand) : AnyShapeStyle(Color.black.opacity(0.45))))
                .foregroundStyle(.white)
                .padding(8)
            }

            Text(p.title)
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
                .help(p.title)

            HStack(alignment: .center, spacing: 8) {
                if let price = p.formattedPrice {
                    Text(price)
                        .font(.system(size: 19, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.brand)
                    if let lei = p.approxLeiLabel {
                        Text(lei)
                            .font(.callout.weight(.medium))
                            .foregroundStyle(.secondary)
                            .help("At today's National Bank of Romania rate")
                    }
                } else {
                    Text("See price on site").font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                StoreBadge(store: p.store, alsoAt: ranked.alsoAt)
            }

            HStack(spacing: 6) {
                if let r = p.rating {
                    StarRating(value: r)
                    Text(String(format: "%.1f", r)).font(.caption.bold())
                    if let n = p.reviewCount, n > 0 {
                        Text("· \(n.formatted()) review\(n == 1 ? "" : "s")").font(.caption).foregroundStyle(.secondary)
                    }
                } else {
                    Image(systemName: "star").font(.caption2).foregroundStyle(.tertiary)
                    Text("No ratings published by this shop").font(.caption).foregroundStyle(.tertiary)
                }
                Spacer()
            }

            if !ranked.matchedTerms.isEmpty {
                FlowChips(items: Array(ranked.matchedTerms.prefix(5)))
            }

            HStack(spacing: 8) {
                Button {
                    model.open(p)
                } label: {
                    HStack(spacing: 6) {
                        Text("Open on \(p.store)").lineLimit(1)
                        Image(systemName: "arrow.up.right")
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(BrandButtonStyle())
                .help(p.url.absoluteString)

                Button {
                    model.copyLink(p)
                    withAnimation { copied = true }
                    Task { try? await Task.sleep(for: .seconds(1.4)); withAnimation { copied = false } }
                } label: {
                    Image(systemName: copied ? "checkmark" : "link")
                        .frame(width: 18, height: 18)
                        .foregroundStyle(copied ? Theme.good : .primary)
                }
                .buttonStyle(SoftButtonStyle(padding: 7))
                .help("Copy link")
            }
        }
        .padding(12)
        .card()
    }
}

/// Store name with a small storefront icon; lists other stores selling the same product.
struct StoreBadge: View {
    let store: String
    let alsoAt: [String]
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "storefront")
            Text(store).fontWeight(.medium)
            if !alsoAt.isEmpty {
                Text("+\(alsoAt.count)")
                    .font(.caption2.weight(.bold))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(Color.primary.opacity(0.08)))
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .help(alsoAt.isEmpty ? store : "Also sold at: " + alsoAt.joined(separator: ", "))
    }
}

struct StarRating: View {
    let value: Double
    var body: some View {
        HStack(spacing: 1) {
            ForEach(0..<5, id: \.self) { i in
                let fill = value - Double(i)
                Image(systemName: fill >= 0.75 ? "star.fill" : (fill >= 0.25 ? "star.leadinghalf.filled" : "star"))
                    .foregroundStyle(Theme.star)
            }
        }
        .font(.caption2)
    }
}

struct FlowChips: View {
    let items: [String]
    var body: some View {
        HStack(spacing: 4) {
            ForEach(items, id: \.self) { t in
                HStack(spacing: 3) {
                    Image(systemName: "checkmark").font(.system(size: 8, weight: .heavy))
                    Text(t).lineLimit(1)
                }
                .font(.caption2.weight(.medium))
                .foregroundStyle(Theme.good)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(Capsule().fill(Theme.good.opacity(0.12)))
            }
            Spacer(minLength: 0)
        }
        .help("Matches these parts of your description")
    }
}
