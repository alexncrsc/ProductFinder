import SwiftUI
import ProductFinderCore

struct SearchView: View {
    @Bindable var model: AppModel
    @FocusState private var focus: Field?
    @State private var showSettings: Bool

    init(model: AppModel, initiallyShowSettings: Bool = false) {
        self.model = model
        _showSettings = State(initialValue: initiallyShowSettings)
    }

    enum Field: Hashable { case search, results }

    var body: some View {
        VStack(spacing: 0) {
            header
            if !showSettings && model.clipboardHasLink && model.readingLink == nil && model.linkedProduct == nil {
                ClipboardChip(model: model)
            }
            ZStack {
                if showSettings {
                    SettingsView(model: model)
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                } else {
                    content
                        .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            footer
        }
        .frame(width: 440, height: 660)
        .background(.regularMaterial)
        .onAppear { focus = .search; model.checkClipboard() }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
            model.checkClipboard()
        }
        .onChange(of: model.isSearching) { _, searching in
            if !searching, !model.products.isEmpty { focus = .results }
        }
        .onExitCommand {
            if showSettings { withAnimation { showSettings = false } }
            else if !model.queryText.isEmpty { model.queryText = ""; focus = .search }
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(focus == .search ? AnyShapeStyle(Theme.brand) : AnyShapeStyle(.secondary))
                TextField("Describe what you want to buy…", text: $model.queryText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14))
                    .focused($focus, equals: .search)
                    .onSubmit { model.search() }
                if !model.queryText.isEmpty {
                    Button { model.queryText = ""; focus = .search } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                    .help("Clear (Esc)")
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(Color(nsColor: .textBackgroundColor).opacity(0.9))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(focus == .search ? AnyShapeStyle(Theme.brand) : AnyShapeStyle(Color.primary.opacity(0.1)),
                                  lineWidth: focus == .search ? 1.5 : 1)
            )
            .animation(.easeOut(duration: 0.15), value: focus)

            Button {
                model.search()
            } label: {
                ZStack {
                    Text("Search").opacity(model.isSearching ? 0 : 1)
                    if model.isSearching { ProgressView().controlSize(.small).tint(.white) }
                }
            }
            .buttonStyle(BrandButtonStyle())
            .disabled(model.queryText.trimmingCharacters(in: .whitespaces).isEmpty)
            .help("Search (Return)")

            Button {
                withAnimation(.spring(duration: 0.3)) { showSettings.toggle() }
            } label: {
                Image(systemName: showSettings ? "xmark" : "slider.horizontal.3")
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: 18, height: 18)
            }
            .buttonStyle(SoftButtonStyle(padding: 7))
            .help(showSettings ? "Close settings (Esc)" : "Settings (⌘,)")
            .keyboardShortcut(",", modifiers: .command)
        }
        .padding(.horizontal, 12)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }

    // MARK: Content

    @ViewBuilder
    private var content: some View {
        if let url = model.readingLink {
            SearchingView(sources: [], message: "Reading the product on \(LinkLookup.storeName(url))…")
        } else if let error = model.linkError, model.result == nil {
            linkErrorView(error)
        } else if model.isSearching && model.result == nil {
            SearchingView(sources: SearchEngine.allSourceNames.filter(model.enabledSources.contains),
                          message: model.linkedProduct.map { "Looking for \($0.title.prefix(40))… in every shop" })
        } else if let r = model.result {
            VStack(spacing: 0) {
                StatusBar(result: r, isSearching: model.isSearching, retry: model.retry)
                if model.linkedProduct != nil { LinkBanner(model: model) }
                if r.products.isEmpty {
                    emptyState(r)
                } else {
                    ResultsToolbar(model: model)
                    if model.products.isEmpty {
                        filteredOut
                    } else if model.viewMode == .list {
                        ResultList(model: model)
                            .focusable()
                            .focusEffectDisabled()
                            .focused($focus, equals: .results)
                            .onKeyPress(.upArrow) { model.previous(); return .handled }
                            .onKeyPress(.downArrow) { model.next(); return .handled }
                            .onKeyPress(.return) { model.viewMode = .carousel; return .handled }
                    } else {
                        ResultCarousel(model: model)
                            .focusable()
                            .focusEffectDisabled()
                            .focused($focus, equals: .results)
                            .onKeyPress(.leftArrow) { model.previous(); return .handled }
                            .onKeyPress(.rightArrow) { model.next(); return .handled }
                            .onKeyPress(.return) {
                                if let p = model.current?.product { model.open(p) }
                                return .handled
                            }
                    }
                }
            }
        } else {
            welcome
        }
    }

    private var welcome: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.brand)
                        Image(systemName: "sparkle.magnifyingglass")
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                    .frame(width: 46, height: 46)
                    .shadow(color: Theme.violet.opacity(0.35), radius: 8, y: 4)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("The best products, not the ads")
                            .font(.system(size: 16, weight: .bold))
                        Text("Search every online shop at once.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }

                VStack(alignment: .leading, spacing: 10) {
                    feature("globe", "Every shop", "Big stores plus the small shops a normal web search finds.")
                    feature("eye.slash", "No ads", "Sponsored and promoted listings are removed.")
                    feature("star.leadinghalf.filled", "Real reviews", "Ranked by how well they match and by honest ratings.")
                    feature("arrow.down.circle", "Find it cheaper", "Paste a product link from any shop to see who sells it for less.")
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .card()

                Text("TRY")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .tracking(1)
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(["noise cancelling headphones under 500 lei",
                             "cafea boabe arabica",
                             "tastatura mecanica tkl",
                             "quiet coffee machine for the office, not expensive"], id: \.self) { ex in
                        Button {
                            model.queryText = ex
                            model.search()
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "arrow.up.forward")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(Theme.brand)
                                Text(ex).foregroundStyle(.primary)
                                Spacer()
                            }
                            .font(.callout)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .frame(maxWidth: .infinity)
                            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.05)))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                Text("English or Romanian · ←/→ to browse · Return opens the shop")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            .padding(18)
        }
        .scrollIndicators(.never)
    }

    private func feature(_ icon: String, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.brand)
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.callout.weight(.semibold))
                Text(text).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func linkErrorView(_ message: String) -> some View {
        VStack(spacing: 10) {
            Spacer()
            Image(systemName: "link.badge.plus")
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(Theme.brand)
            Text("Couldn't read that link").font(.headline)
            Text(message).font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Button("OK") { model.clearLink(); model.queryText = ""; focus = .search }
                .buttonStyle(BrandButtonStyle())
            Spacer()
        }
        .padding(.horizontal, 30)
        .frame(maxWidth: .infinity)
    }

    private var filteredOut: some View {
        VStack(spacing: 10) {
            Spacer()
            Image(systemName: "line.3.horizontal.decrease.circle")
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(Theme.brand)
            Text("Nothing matches these filters").font(.headline)
            Button("Clear filters") { model.filter = ResultFilter() }
                .buttonStyle(BrandButtonStyle())
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    private func emptyState(_ r: SearchResult) -> some View {
        let offline = r.sources.filter { !$0.state.isHidden }.allSatisfy { !$0.state.isSuccess && $0.state != .loading }
        return VStack(spacing: 12) {
            Spacer()
            ZStack {
                Circle().fill(Theme.brandSoft).frame(width: 72, height: 72)
                Image(systemName: offline ? "wifi.exclamationmark" : "magnifyingglass")
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(Theme.brand)
            }
            if offline {
                Text("Couldn't reach the shops").font(.headline)
                Text("Check your internet connection and try again.")
                    .foregroundStyle(.secondary)
                Button("Try again", action: model.retry).buttonStyle(BrandButtonStyle())
            } else {
                Text("No good matches").font(.headline)
                Text(r.query.budgetLabel != nil
                     ? "Nothing matched well enough. Try fewer words or a higher budget."
                     : "Nothing matched well enough. Try fewer or more general words.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(24)
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: 6) {
            if let r = model.result, r.usedAppleModel {
                Image(systemName: "apple.intelligence")
                    .foregroundStyle(Theme.brand)
                Text("Understood as: " + r.query.groups.prefix(4).map(\.display).joined(separator: ", "))
                    .lineLimit(1)
                    .foregroundStyle(.secondary)
                    .help("Apple Intelligence interpreted your description on this Mac")
            } else {
                Image(systemName: "checkmark.shield")
                    .foregroundStyle(Theme.good)
                Text("No ads · ranked by match and real reviews")
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Quit") { NSApplication.shared.terminate(nil) }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .keyboardShortcut("q")
                .help("Quit ProductFinder (⌘Q)")
        }
        .font(.caption)
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(Color.primary.opacity(0.03))
        .overlay(alignment: .top) { Divider().opacity(0.6) }
    }
}

// MARK: - Searching

struct SearchingView: View {
    let sources: [String]
    var message: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Shimmer(corner: Theme.corner).frame(height: 230)
            Shimmer().frame(height: 16)
            Shimmer().frame(width: 260, height: 16)
            Shimmer().frame(width: 120, height: 22)
            Spacer()
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(message ?? (sources.count > 4
                     ? "Searching \(sources.filter { $0 != WebShopsProvider.sourceName }.count) shops and the web…"
                     : "Searching \(sources.map { $0 == WebShopsProvider.sourceName ? "shops on the web" : $0 }.joined(separator: ", "))…"))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Text("Ads and sponsored listings are removed automatically.")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(16)
    }
}

// MARK: - Status bar

struct StatusBar: View {
    let result: SearchResult
    let isSearching: Bool
    let retry: () -> Void

    var body: some View {
        HStack(spacing: 5) {
            let shown = result.sources.filter { !$0.state.isHidden }
            if shown.count > 4 {
                // Many sources: the ones that answered fit in one chip; problems and stragglers keep their own.
                let fine = shown.filter { $0.state.isSuccess }
                if !fine.isEmpty { summaryChip(fine) }
                ForEach(shown.filter { !$0.state.isSuccess }) { s in chip(s) }
            } else {
                ForEach(shown) { s in chip(s) }
            }
            Spacer(minLength: 2)
            if result.sponsoredRemoved > 0 {
                HStack(spacing: 3) {
                    Image(systemName: "eye.slash")
                    Text("\(result.sponsoredRemoved)")
                }
                .font(.caption2.weight(.medium))
                .foregroundStyle(.secondary)
                .help("\(result.sponsoredRemoved) ads and sponsored listings were removed")
            }
            if !isSearching, result.sources.contains(where: { !$0.state.isSuccess && !$0.state.isHidden && $0.state != .loading }) {
                Button(action: retry) { Image(systemName: "arrow.clockwise") }
                    .buttonStyle(.borderless)
                    .font(.caption)
                    .help("Search again")
            }
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 6)
    }

    private func summaryChip(_ fine: [SourceStatus]) -> some View {
        let products = fine.reduce(0) { n, s in if case .ok(let c) = s.state { return n + c } else { return n } }
        let lines = fine.map { s -> String in
            let name = s.name == WebShopsProvider.sourceName ? "Web shops" : s.name
            if case .ok(let c) = s.state { return "\(name): \(c) products" }
            return "\(name): nothing found"
        }
        return HStack(spacing: 3) {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.good)
            Text("\(fine.count) sources")
        }
        .font(.caption2.weight(.medium))
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(Capsule().fill(Color.primary.opacity(0.06)))
        .help("\(products) products checked\n" + lines.joined(separator: "\n"))
    }

    private func chip(_ s: SourceStatus) -> some View {
        let (icon, color, help): (String?, Color, String) = {
            switch s.state {
            case .ok(let n):
                return ("checkmark.circle.fill", Theme.good,
                        s.name == WebShopsProvider.sourceName ? "\(n) products from shops found on the web" : "\(n) products checked")
            case .empty: return ("circle", .secondary, "No products found")
            case .blocked: return ("exclamationmark.triangle.fill", .orange, "Temporarily limiting requests; results come from the other sources")
            case .failed(let m): return ("xmark.circle.fill", .red, m)
            case .disabled: return ("minus.circle", .secondary, "Turned off")
            case .skipped: return ("minus.circle", .secondary, "Doesn't sell this kind of product")
            case .loading: return (nil, .secondary, "Still searching…")
            }
        }()
        return HStack(spacing: 3) {
            if let icon { Image(systemName: icon).foregroundStyle(color) }
            else { ProgressView().controlSize(.mini) }
            Text(s.name == WebShopsProvider.sourceName ? "Web shops" : s.name)
        }
        .font(.caption2.weight(.medium))
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(Capsule().fill(Color.primary.opacity(0.06)))
        .help(help)
    }
}

// MARK: - Find it cheaper

/// "Link copied — find it cheaper": the clipboard is read only when this is clicked.
struct ClipboardChip: View {
    let model: AppModel
    var body: some View {
        HStack(spacing: 6) {
            Button { model.findCheaperFromClipboard() } label: {
                HStack(spacing: 6) {
                    Image(systemName: "doc.on.clipboard")
                    Text("Link copied").fontWeight(.semibold)
                    Text("Find it cheaper").foregroundStyle(Theme.blue)
                    Image(systemName: "arrow.right").font(.caption2.weight(.bold)).foregroundStyle(Theme.blue)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Compare the product in the copied link with every shop")
            Spacer()
            Button { model.clipboardHasLink = false } label: { Image(systemName: "xmark").font(.caption2.weight(.bold)) }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Dismiss")
        }
        .font(.caption)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.brandSoft))
        .padding(.horizontal, 12)
        .padding(.bottom, 6)
    }
}

/// The pasted link compared with every shop: "Cheaper at kfea.ro: 102,99 lei · save 17 lei".
struct LinkBanner: View {
    let model: AppModel
    var body: some View {
        if let link = model.linkedProduct {
            HStack(spacing: 10) {
                RemoteImage(url: link.imageURL)
                    .frame(width: 34, height: 34)
                    .padding(3)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.white))
                VStack(alignment: .leading, spacing: 3) {
                    Text("Your link: \(link.store) · \(link.formattedPrice ?? "no price shown")" + (link.inStock ? "" : " · out of stock"))
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                    verdict(link)
                }
                Spacer(minLength: 4)
                if let c = model.linkComparison?.cheaper, let cheap = c.priceRON, let mine = Offer(link).priceRON {
                    Text("−\(Product.lei((mine - cheap).rounded()))")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7).padding(.vertical, 3)
                        .background(Capsule().fill(Theme.good))
                        .help("You save this much")
                        .fixedSize()
                }
                Button { model.clearLink() } label: { Image(systemName: "xmark").font(.caption2.weight(.bold)) }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .help("Stop comparing with this link")
            }
            .padding(8)
            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Theme.brandSoft))
            .padding(.horizontal, 12)
            .padding(.bottom, 6)
            .help(link.title)
        }
    }

    @ViewBuilder
    private func verdict(_ link: Product) -> some View {
        if let cmp = model.linkComparison {
            if let c = cmp.cheaper {
                Button { model.open(c.url) } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.down.circle.fill")
                        Text("Cheaper at \(c.store): \(c.formattedPrice ?? "")").fontWeight(.bold)
                        Image(systemName: "arrow.up.right").font(.caption2.weight(.bold))
                    }
                    .font(.caption)
                    .foregroundStyle(Theme.good)
                    .lineLimit(1)
                }
                .buttonStyle(.plain)
                .help("Open on \(c.store)")
            } else if cmp.offers > 1 {
                Label("Your link has the best price of \(cmp.offers) shops", systemImage: "checkmark.seal.fill")
                    .foregroundStyle(Theme.good)
            } else {
                Label(model.isSearching ? "Comparing with every shop…" : "No other shop found with this exact product", systemImage: "info.circle")
                    .foregroundStyle(.secondary)
            }
        } else {
            Label(model.isSearching ? "Comparing with every shop…" : "Not found in the other shops", systemImage: "info.circle")
                .foregroundStyle(.secondary)
        }
    }
}
