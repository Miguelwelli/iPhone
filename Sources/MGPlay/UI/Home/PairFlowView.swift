//  PairFlowView.swift
//  Mg Play
//
//  Discovery + manual IP + PIN pairing flow.
//

import SwiftUI

struct PairFlowView: View {
    @EnvironmentObject var consoleStore: ConsoleStore
    @EnvironmentObject var settings: SettingsStore
    @EnvironmentObject var toast: ToastCenter
    @Environment(\.dismiss) private var dismiss

    @State private var discovered: [DiscoveredConsole] = []
    @State private var scanning = false
    @State private var manualHost = ""
    @State private var showManualEntry = false
    @State private var selected: DiscoveredConsole?

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background.ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(settings.t(.pairHint))
                            .font(.system(size: 14))
                            .foregroundColor(Theme.textSecondary)
                            .padding(.horizontal, 24)
                            .padding(.top, 10)

                        SectionTitle(text: settings.t(.pairTitle))

                        if scanning && discovered.isEmpty {
                            HStack(spacing: 12) {
                                ProgressView()
                                Text(settings.t(.scanning))
                                    .font(.system(size: 15))
                                    .foregroundColor(Theme.textSecondary)
                            }
                            .padding(24)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        } else if discovered.isEmpty {
                            CardBox {
                                VStack(spacing: 10) {
                                    Image(systemName: "wifi.slash")
                                        .font(.system(size: 28))
                                        .foregroundColor(Theme.textSecondary)
                                    Text(settings.t(.scanEmpty))
                                        .font(.system(size: 18, weight: .bold))
                                        .foregroundColor(Theme.textPrimary)
                                    Text(settings.t(.scanEmptyHint))
                                        .font(.system(size: 13.5))
                                        .foregroundColor(Theme.textSecondary)
                                        .multilineTextAlignment(.center)
                                }
                                .padding(22)
                            }
                        } else {
                            CardBox {
                                ForEach(discovered.indices, id: \.self) { index in
                                    if index > 0 { RowDivider() }
                                    let console = discovered[index]
                                    Button {
                                        Haptics.tap()
                                        selected = console
                                    } label: {
                                        SettingRow(icon: "playstation.logo",
                                                   title: console.hostName,
                                                   subtitle: "\(console.host) · \(console.state)")
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        ActionButton(title: settings.t(.scanAgain), icon: "arrow.clockwise",
                                     style: .secondary, busy: scanning) {
                            scan()
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 16)

                        SectionTitle(text: settings.t(.manualIP))
                        CardBox {
                            Button {
                                Haptics.tap()
                                showManualEntry = true
                            } label: {
                                SettingRow(icon: "network",
                                           title: settings.t(.manualIP),
                                           subtitle: settings.t(.manualIPHint))
                            }
                            .buttonStyle(.plain)
                        }

                        Spacer(minLength: 60)
                    }
                }
            }
            .navigationTitle(settings.t(.pairTitle))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(settings.t(.cancel)) { dismiss() }
                        .foregroundColor(Theme.accent)
                }
            }
        }
        .onAppear { scan() }
        .alert(settings.t(.manualIP), isPresented: $showManualEntry) {
            TextField(settings.t(.ipPlaceholder), text: $manualHost)
                .textInputAutocapitalization(.never)
                .keyboardType(.decimalPad)
            Button(settings.t(.continueBtn)) {
                let host = manualHost.trimmingCharacters(in: .whitespaces)
                guard !host.isEmpty else { return }
                selected = DiscoveredConsole(id: "manual-\(host)", host: host,
                                             hostName: "PlayStation 4", hostType: "PS4",
                                             systemVersion: "8000000", requestPort: 9295,
                                             runningAppName: "", runningAppTitleId: "", state: "ready")
            }
            Button(settings.t(.cancel), role: .cancel) {}
        }
        .sheet(item: $selected) { console in
            PairFormView(console: console) { paired in
                consoleStore.add(paired)
                toast.show(paired.nickname)
                dismiss()
            }
            .environmentObject(settings)
        }
    }

    private func scan() {
        scanning = true
        discovered = []
        DispatchQueue.global(qos: .userInitiated).async {
            let found = PSDiscovery.discover(durationMs: 2500)
            DispatchQueue.main.async {
                discovered = found.filter { !$0.hostType.uppercased().contains("PS5") }
                scanning = false
            }
        }
    }
}

// MARK: - Pairing form (PIN + PSN account)

private struct PairFormView: View {
    let console: DiscoveredConsole
    let onPaired: (PairedConsole) -> Void
    @EnvironmentObject var settings: SettingsStore
    @Environment(\.dismiss) private var dismiss

    @State private var pin = ""
    @State private var accountId = ""
    @State private var onlineId = ""
    @State private var pairing = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background.ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        CardBox {
                            SettingRow(icon: "playstation.logo",
                                       title: console.hostName,
                                       subtitle: console.host,
                                       showChevron: false)
                        }
                        .padding(.top, 14)

                        SectionTitle(text: settings.t(.pairingCode))
                        CardBox {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(settings.t(.pinHint))
                                    .font(.system(size: 13))
                                    .foregroundColor(Theme.textSecondary)
                                TextField(settings.t(.pinPlaceholder), text: $pin)
                                    .keyboardType(.numberPad)
                                    .font(.system(size: 30, weight: .heavy, design: .monospaced))
                                    .foregroundColor(.white)
                                    .multilineTextAlignment(.center)
                                    .padding(.vertical, 10)
                                    .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.07)))
                                    .onChange(of: pin) { newValue in
                                        pin = String(newValue.filter { $0.isNumber }.prefix(8))
                                    }
                            }
                            .padding(16)
                        }

                        SectionTitle(text: settings.t(.psnAccount))
                        CardBox {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(settings.t(.accountIdLabel))
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(Theme.textSecondary)
                                TextField("0123456789abcdef", text: $accountId)
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled()
                                    .font(.system(size: 16, design: .monospaced))
                                    .foregroundColor(.white)
                                    .padding(12)
                                    .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.07)))
                                Text(settings.t(.accountIdHint))
                                    .font(.system(size: 12))
                                    .foregroundColor(Theme.textSecondary)

                                Text(settings.t(.onlineIdLabel))
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(Theme.textSecondary)
                                    .padding(.top, 10)
                                TextField("PSN ID", text: $onlineId)
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled()
                                    .font(.system(size: 16))
                                    .foregroundColor(.white)
                                    .padding(12)
                                    .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.07)))
                                Text(settings.t(.onlineIdHint))
                                    .font(.system(size: 12))
                                    .foregroundColor(Theme.textSecondary)
                            }
                            .padding(16)
                        }

                        if let error = errorMessage {
                            Text(error)
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(Theme.danger)
                                .padding(.horizontal, 24)
                                .padding(.top, 14)
                        }

                        ActionButton(title: pairing ? settings.t(.pairing) : settings.t(.pairNow),
                                     icon: "link",
                                     busy: pairing) {
                            pair()
                        }
                        .disabled(pin.count != 8)
                        .padding(.horizontal, 20)
                        .padding(.top, 22)

                        Spacer(minLength: 60)
                    }
                }
            }
            .navigationTitle(settings.t(.pairNow))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(settings.t(.cancel)) { dismiss() }
                        .foregroundColor(Theme.accent)
                }
            }
            .onAppear {
                accountId = settings.psnAccountId
                onlineId = settings.psnOnlineId
            }
        }
    }

    private func pair() {
        errorMessage = nil

        // Validate PSN input up front so failures are visible immediately.
        let temp = SettingsStore()
        temp.psnAccountId = accountId.trimmingCharacters(in: .whitespaces)
        temp.psnOnlineId = onlineId.trimmingCharacters(in: .whitespaces)
        let accountBytes: [UInt8]?
        if let bytes = temp.psnAccountIdBytes, !bytes.isEmpty {
            accountBytes = bytes
        } else if !temp.psnOnlineId.isEmpty {
            accountBytes = []
        } else {
            accountBytes = nil
        }
        guard let accountBytes = accountBytes else {
            errorMessage = settings.t(.missingAccount)
            return
        }

        settings.psnAccountId = temp.psnAccountId
        settings.psnOnlineId = temp.psnOnlineId

        let target = PS4Target.from(systemVersion: console.systemVersion)
        let pinValue = UInt32(pin) ?? 0
        let host = console.host
        let online = temp.psnOnlineId

        pairing = true
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                let registered = try PSRegist.regist(host: host,
                                                     target: target,
                                                     psnAccountId: accountBytes.isEmpty ? nil : accountBytes,
                                                     psnOnlineId: online.isEmpty ? nil : online,
                                                     pin: pinValue)
                let paired = PairedConsole(host: host, registered: registered)
                DispatchQueue.main.async {
                    pairing = false
                    onPaired(paired)
                }
            } catch {
                DispatchQueue.main.async {
                    pairing = false
                    errorMessage = error.localizedDescription
                }
            }
        }
    }
}
