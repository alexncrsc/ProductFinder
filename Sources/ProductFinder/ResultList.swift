import SwiftUI
import ProductFinderCore

/// Card / list switch, sort order and filters, above the results.
struct ResultsToolbar: View {
    @Bindable var model: AppModel
    @State private var showFilter = false

    var body: some View {
        HStack(spacing: 6) {
            Picker("View", selection: $model.viewMode) {
                Image(systemName: "rectangle.portrait").tag(AppModel.ViewMode.carousel).help("One at a time")
                Image(systemName: "list.bullet").tag(AppModel.ViewMode.list).help("All results in a list")
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 76)

            Menu {
                Picker("Sort", selection: $model.sortOrder) {
                    ForEach(ResultSort.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                .pickerStyle(.inline)
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: "arrow.up.arrow.down")
                    Text(model.sortOrder.label)
                }
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("Sort")

            Button { showFilter.toggle() } label: {
                HStack(spacing: 3) {
                    Image(systemName: model.filter.isActive ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                    Text(model.filter.isActive ? "Filters (\(model.filter.activeCount))" : "Filter")
                }
                .foregroundStyle(model.filter.isActive ? AnyShapeStyle(Theme.blue) : AnyShapeStyle(.primary))
            }
            .buttonStyle(.borderless)
            .popover(isPresented: $showFilter, arrowEdge: .bottom) { FilterPopover(model: model) }
            .help("Filter by shop, price or ratings")

            Spacer(minLength: 4)
            Text(countLabel)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .font(.caption)
        .controlSize(.small)
        .padding(.horizontal, 12)
        .padding(.bottom, 6)
    }

    private var countLabel: String {
        let shown = model.products.count, all = model.totalMatches
        if model.sortOrder == .best && !model.filter.isActive && all > shown { return "best \(shown) of \(all)" }
        return "\(shown) result\(shown == 1 ? "" : "s")"
    }
}

struct FilterPopover: View {
    @Bindable var model: AppModel
    @State private var minText = ""
    @State private var maxText = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Filter results").font(.headline)

            Toggle("Only shops in Romania", isOn: $model.filter.onlyRomania)
            Toggle("Only products with ratings", isOn: $model.filter.onlyRated)

            VStack(alignment: .leading, spacing: 4) {
                Text("Price in lei").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                HStack {
                    TextField("min", text: $minText).frame(width: 80)
                        .onSubmit(applyPrices)
                    Text("–")
                    TextField("max", text: $maxText).frame(width: 80)
                        .onSubmit(applyPrices)
                    Button("Apply", action: applyPrices)
                }
                .textFieldStyle(.roundedBorder)
            }

            let stores = model.storesInResults
            if stores.count > 1 {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Shops").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    ScrollView {
                        VStack(alignment: .leading, spacing: 3) {
                            ForEach(stores, id: \.self) { s in
                                Toggle(s, isOn: Binding(
                                    get: { model.filter.stores.contains(s) },
                                    set: { on in if on { model.filter.stores.insert(s) } else { model.filter.stores.remove(s) } }))
                                    .toggleStyle(.checkbox)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 150)
                    Text("None ticked = every shop").font(.caption2).foregroundStyle(.tertiary)
                }
            }

            HStack {
                Spacer()
                Button("Clear all") {
                    model.filter = ResultFilter()
                    minText = ""; maxText = ""
                }
                .disabled(!model.filter.isActive)
            }
        }
        .toggleStyle(.switch)
        .controlSize(.small)
        .padding(14)
        .frame(width: 280)
        .onAppear {
            minText = model.filter.minLei.map { String(Int($0)) } ?? ""
            maxText = model.filter.maxLei.map { String(Int($0)) } ?? ""
        }
    }

    private func applyPrices() {
        model.filter.minLei = Double(minText.replacingOccurrences(of: ",", with: ".").filter { $0.isNumber || $0 == "." })
        model.filter.maxLei = Double(maxText.replacingOccurrences(of: ",", with: ".").filter { $0.isNumber || $0 == "." })
    }
}

/// Every result at once: thumbnail, title, price, rating, shop.
struct ResultList: View {
    @Bindable var model: AppModel

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 6) {
                    ForEach(Array(model.products.enumerated()), id: \.element.id) { i, r in
                        ResultRow(ranked: r, rank: i + 1, selected: i == model.selectedIndex, model: model)
                            .id(i)
                            .onTapGesture {
                                model.select(i)
                                if NSEvent.modifierFlags.contains(.command) { model.open(r.product) }
                                else { withAnimation(.easeOut(duration: 0.15)) { model.viewMode = .carousel } }
                            }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 10)
            }
            .scrollIndicators(.automatic)
            .onChange(of: model.selectedIndex) { _, i in
                withAnimation { proxy.scrollTo(i, anchor: .center) }
            }
        }
    }
}

struct ResultRow: View {
    /// Groceries and drinks, where the price per kg / litre is what you compare.
    static func foodLike(_ type: String) -> Bool {
        ["coffee beans", "ground coffee", "coffee", "tea", "wine", "chocolate", "honey", "olive oil", "protein powder",
         "dog food", "cat food", "beer", "whisky", "gin", "pasta", "rice", "flour", "nuts", "cookies", "syrup", "matcha",
         "energy drink", "shampoo", "shower gel", "detergent", "motor oil", "paint", "cat litter"].contains(type)
    }

    let ranked: RankedProduct
    let rank: Int
    let selected: Bool
    let model: AppModel
    @State private var hover = false
    private var p: Product { ranked.product }

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            RemoteImage(url: p.imageURL)
                .frame(width: 48, height: 48)
                .padding(4)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(.white))

            VStack(alignment: .leading, spacing: 3) {
                Text(p.title)
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 6) {
                    if let price = p.formattedPrice {
                        Text(price).font(.system(size: 12, weight: .bold, design: .rounded)).foregroundStyle(Theme.blue)
                    }
                    if let lei = p.approxLeiLabel { Text(lei).font(.caption2).foregroundStyle(.secondary) }
                    if model.sortOrder == .unitPrice || model.result?.query.productType.map({ Self.foodLike($0.en) }) == true,
                       let unit = p.unitPriceLabel {
                        Text(unit).font(.caption2).foregroundStyle(.secondary).help("Price per kg or litre")
                    }
                    if let cheaper = ranked.cheaper, let price = cheaper.formattedPrice {
                        Text("from \(price)").font(.caption2.weight(.semibold)).foregroundStyle(Theme.good)
                            .help("Cheaper at \(cheaper.store)")
                    }
                    if let r = p.rating {
                        HStack(spacing: 2) {
                            Image(systemName: "star.fill").foregroundStyle(Theme.star)
                            Text(String(format: "%.1f", r))
                            if let n = p.reviewCount, n > 0 { Text("(\(n.formatted()))").foregroundStyle(.secondary) }
                        }
                        .font(.caption2)
                    }
                    Spacer(minLength: 0)
                }
                HStack(spacing: 4) {
                    Text(p.store)
                    if ranked.shopCount > 1 { Text("· \(ranked.shopCount) shops").foregroundStyle(Theme.blue) }
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }

            Button { model.open(p) } label: { Image(systemName: "arrow.up.right") }
                .buttonStyle(SoftButtonStyle(padding: 6))
                .help("Open on \(p.store) (⌘-click the row)")
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(selected ? AnyShapeStyle(Theme.brandSoft) : AnyShapeStyle(Color.primary.opacity(hover ? 0.06 : 0.035)))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(selected ? AnyShapeStyle(Theme.blue.opacity(0.6)) : AnyShapeStyle(Color.clear), lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .help(p.title)
    }
}
