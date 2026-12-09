import SwiftUI
import ProductFinderCore

struct SettingsView: View {
    @Bindable var model: AppModel

    var body: some View {
        Form {
            Section {
                ForEach(SearchEngine.allSourceNames, id: \.self) { name in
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
                Text("Where to search")
            } footer: {
                Text("At least one source stays on.").font(.caption).foregroundStyle(.tertiary)
            }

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

    private func icon(_ name: String) -> String {
        switch name {
        case WebShopsProvider.sourceName: return "globe"
        case "Amazon": return "shippingbox"
        case "Auchan": return "cart"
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
        default: return ""
        }
    }
}
