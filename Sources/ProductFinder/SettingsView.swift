import SwiftUI
import ProductFinderCore

struct SettingsView: View {
    @Bindable var model: AppModel

    var body: some View {
        Form {
            sourceSection("Shops in Romania", names: SearchEngine.allSourceNames.filter { region($0) == "RO" })
            sourceSection("International", names: SearchEngine.allSourceNames.filter { region($0) == "INTL" })
            sourceSection("The rest of the web", names: [WebShopsProvider.sourceName],
                          footer: "At least one source stays on. Specialist shops are asked only about what they sell.")

            Section("Understanding long descriptions") {
                Toggle(isOn: $model.useAppleModel) {
                    HStack(spacing: 10) {
                        Image(systemName: "apple.intelligence")
                            .foregroundStyle(Theme.brand)
                            .frame(width: 20)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Apple Intelligence")
                            Text(model.appleModelAvailable
                                 ? "On-device and free. Used only for long, conversational descriptions."
                                 : model.appleModelStatus)
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                .toggleStyle(.switch)
                .tint(Theme.blue)
                .disabled(!model.appleModelAvailable)
            }

            Section("Results") {
                Stepper(value: $model.maxResults, in: 5...20) {
                    HStack(spacing: 10) {
                        Image(systemName: "square.stack.3d.up").foregroundStyle(Theme.brand).frame(width: 20)
                        Text("Show up to \(model.maxResults) products")
                    }
                }
            }

            Section("General") {
                Toggle(isOn: Binding(get: { model.launchAtLogin }, set: { model.setLaunchAtLogin($0) })) {
                    HStack(spacing: 10) {
                        Image(systemName: "power").foregroundStyle(Theme.brand).frame(width: 20)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Open at login")
                            Text("Starts automatically when your Mac starts.").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                .toggleStyle(.switch)
                .tint(Theme.blue)
                if let err = model.launchAtLoginError {
                    Text(err).font(.caption).foregroundStyle(.red)
                }
                LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev")
                    .font(.callout)
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
    }

    private func sourceSection(_ title: String, names: [String], footer: String? = nil) -> some View {
        Section {
            ForEach(names, id: \.self) { name in
                Toggle(isOn: Binding(
                    get: { model.enabledSources.contains(name) },
                    set: { on in
                        if on { model.enabledSources.insert(name) }
                        else if model.enabledSources.count > 1 { model.enabledSources.remove(name) }
                    })) {
                    HStack(spacing: 10) {
                        Image(systemName: icon(name))
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Theme.brand)
                            .frame(width: 20)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(name == WebShopsProvider.sourceName ? "Shops on the web" : name)
                            Text(subtitle(name)).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                .toggleStyle(.switch)
                .tint(Theme.blue)
            }
        } header: {
            Text(title)
        } footer: {
            if let footer { Text(footer).font(.caption).foregroundStyle(.tertiary) }
        }
    }

    private func region(_ name: String) -> String {
        if name == WebShopsProvider.sourceName { return "WEB" }
        if name == "Amazon" { return "INTL" }
        return SiteSearchProvider.sites.first { $0.name == name }?.region ?? "RO"
    }

    private func icon(_ name: String) -> String {
        switch name {
        case WebShopsProvider.sourceName: return "globe"
        case "Amazon": return "shippingbox"
        case "Auchan", "Carrefour": return "cart"
        case "Dedeman": return "hammer"
        case "Noriel": return "teddybear"
        case "ITGalaxy": return "desktopcomputer"
        default: return "storefront"
        }
    }

    private func subtitle(_ name: String) -> String {
        switch name {
        case WebShopsProvider.sourceName: return "Any online shop a web search finds, big or small"
        case "eMAG": return "Romania · ratings and reviews"
        case "CEL.ro": return "Romania · electronics and home"
        case "Auchan": return "Romania · hypermarket, home and food"
        case "Amazon": return "Amazon.de (ships to Romania), .com as fallback"
        default: return SiteSearchProvider.sites.first { $0.name == name }?.about ?? ""
        }
    }
}
