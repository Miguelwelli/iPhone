//  PairConsoleView.swift
//  MGPlay
//
//  Discovery list + pairing flow (PIN + PSN account id).
//

import SwiftUI

struct PairConsoleView: View {
    @EnvironmentObject var consoleStore: ConsoleStore
    @EnvironmentObject var settings: SettingsStore
    @Environment(\.dismiss) private var dismiss

    @State private var discovered: [DiscoveredConsole] = []
    @State private var scanning = false
    @State private var manualHost = ""
    @State private var selected: DiscoveredConsole?
    @State private var showManualEntry = false

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Make sure your PS4 shows the “Add Device” screen with an 8-digit code.")
                            .font(.system(size: 15))
                            .foregroundColor(Theme.secondaryText)
                            .padding(.horizontal, 24)
                            .padding(.top, 8)

                        SectionHeader(title: "Discovered")

                        if scanning && discovered.isEmpty {
                            HStack(spacing: 12) {
                                ProgressView()
                                Text("Scanning your network…")
                                    .font(.system(size: 16))
                                    .foregroundColor(Theme.secondaryText)
                            }
                            .padding(24)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        } else if discovered.isEmpty {
                            Card {
                                VStack(spacing: 10) {
                                    Text("No console found")
                                        .font(.system(size: 19, weight: .bold))
                                        .foregroundColor(.white)
                                    Text("Open Settings › Remote Play Connection Settings › Add Device on your PS4, then scan again.")
                                        .font(.system(size: 14))
                                        .foregroundColor(Theme.secondaryText)
                                        .multilineTextAlignment(.center)
                                }
                                .padding(22)
                            }
                        } else {
                            Card {
                                ForEach(discovered.indices, id: \.self) { index in
                                    if index > 0 { RowDivider() }
                                    let console = discovered[index]
                                    Button {
                                        selected = console
                                    } label: {
                                        HStack(spacing: 16) {
                                            IconBadge(systemName: "playstation.logo")
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(console.hostName)
                                                    .font(.system(size: 20, weight: .bold))
                                                    .foregroundColor(.white)
                                                Text("\(console.host) · \(console.state)")
                                                    .font(.system(size: 14, weight: .medium))
                                                    .foregroundColor(Theme.secondaryText)
                                            }
                                            Spacer()
                                            Image(systemName: "chevron.right")
                                                .foregroundColor(Theme.secondaryText)
                                        }
                                        .padding(.horizontal, 18)
                                        .padding(.vertical, 14)
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        Button {
                            scan()
                        } label: {
                            Label(scanning ? "Scanning…" : "Scan again", systemImage: "arrow.clockwise")
                                .font(.system(size: 17, weight: .bold))
                                .foregroundColor(Theme.accent)
                                .padding(.horizontal, 24)
                                .padding(.top, 16)
                        }
                        .buttonStyle(.plain)
                        .disabled(scanning)

                        SectionHeader(title: "Manual")
                        Card {
                            Button {
                                showManualEntry = true
                            } label: {
                                SettingsRow(icon: "network", title: "Enter IP address",
                                            subtitle: "If discovery doesn't find your PS4",
                                            showChevron: true)
                            }
                            .buttonStyle(.plain)
                        }

                        Spacer(minLength: 60)
                    }
                }
            }
            .navigationTitle("Pair PS4")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .foregroundColor(Theme.accent)
                }
            }
        }
        .onAppear { scan() }
        .sheet(item: $selected) { console in
            PairDetailsView(console: console) { paired in
                consoleStore.add(paired)
                dismiss()
            }
            .environmentObject(settings)
        }
        .alert("Enter console IP", isPresented: $showManualEntry) {
            TextField("192.168.0.10", text: $manualHost)
                .textInputAutocapitalization(.never)
                .keyboardType(.decimalPad)
            Button("Continue") {
                let host = manualHost.trimmingCharacters(in: .whitespaces)
                if !host.isEmpty {
                    selected = DiscoveredConsole(id: "manual-\(host)", host: host,
                                                 hostName: "PlayStation 4", hostType: "PS4",
                                                 systemVersion: "8000000", requestPort: 9295,
                                                 runningAppName: "", runningAppTitleId: "", state: "ready")
                }
            }
            Button("Cancel", role: .cancel) {}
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

// MARK: - Pair details (PIN + account)

struct PairDetailsView: View {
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
                        Card {
                            HStack(spacing: 16) {
                                IconBadge(systemName: "playstation.logo")
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(console.hostName)
                                        .font(.system(size: 21, weight: .bold))
                                        .foregroundColor(.white)
                                    Text(console.host)
                                        .font(.system(size: 15))
                                        .foregroundColor(Theme.secondaryText)
                                }
                                Spacer()
                            }
                            .padding(18)
                        }

                        SectionHeader(title: "Pairing code")
                        Card {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("8-digit code from your PS4")
                                    .font(.system(size: 15, weight: .medium))
                                    .foregroundColor(Theme.secondaryText)
                                TextField("00000000", text: $pin)
                                    .keyboardType(.numberPad)
                                    .font(.system(size: 30, weight: .heavy, design: .monospaced))
                                    .foregroundColor(.white)
                                    .multilineTextAlignment(.center)
                                    .padding(.vertical, 10)
                                    .background(RoundedRectangle(cornerRadius: 14).fill(Theme.iconBackground))
                                    .onChange(of: pin) { newValue in
                                        pin = String(newValue.filter { $0.isNumber }.prefix(8))
                                    }
                            }
                            .padding(18)
                        }

                        SectionHeader(title: "PSN account")
                        Card {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Account ID (8 bytes)")
                                    .font(.system(size: 15, weight: .medium))
                                    .foregroundColor(Theme.secondaryText)
                                TextField("decimal, hex or base64", text: $accountId)
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled()
                                    .font(.system(size: 17, design: .monospaced))
                                    .foregroundColor(.white)
                                    .padding(12)
                                    .background(RoundedRectangle(cornerRadius: 12).fill(Theme.iconBackground))

                                Text("Online ID (only for very old firmware)")
                                    .font(.system(size: 15, weight: .medium))
                                    .foregroundColor(Theme.secondaryText)
                                    .padding(.top, 8)
                                TextField("PSN name", text: $onlineId)
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled()
                                    .font(.system(size: 17))
                                    .foregroundColor(.white)
                                    .padding(12)
                                    .background(RoundedRectangle(cornerRadius: 12).fill(Theme.iconBackground))

                                Text("Find your Account ID with a PSN account lookup tool (8 bytes). It is stored only on this device.")
                                    .font(.system(size: 13))
                                    .foregroundColor(Theme.secondaryText)
                                    .padding(.top, 6)
                            }
                            .padding(18)
                        }

                        if let error = errorMessage {
                            Text(error)
                                .font(.system(size: 15, weight: .medium))
                                .foregroundColor(Theme.danger)
                                .padding(.horizontal, 24)
                                .padding(.top, 16)
                        }

                        Button(action: pair) {
                            HStack {
                                if pairing { ProgressView().tint(.black) }
                                Text(pairing ? "Pairing…" : "Pair now")
                                    .font(.system(size: 19, weight: .bold))
                            }
                            .foregroundColor(.black)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .background(Capsule().fill(Theme.accent))
                        }
                        .buttonStyle(.plain)
                        .padding(.horizontal, 24)
                        .padding(.top, 26)
                        .disabled(pairing || pin.count != 8)

                        Spacer(minLength: 60)
                    }
                }
            }
            .navigationTitle("Pair \(console.hostName)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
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
        let tempSettings = SettingsStore()
        tempSettings.psnAccountId = accountId
        tempSettings.psnOnlineId = onlineId
        let accountBytes: [UInt8]?
        if let bytes = tempSettings.psnAccountIdBytes, !bytes.isEmpty {
            accountBytes = bytes
        } else if !onlineId.isEmpty {
            accountBytes = []
        } else {
            accountBytes = nil
        }
        guard let accountBytes = accountBytes else {
            errorMessage = "Enter your PSN Account ID (or Online ID for old firmware)."
            return
        }
        settings.psnAccountId = accountId
        settings.psnOnlineId = onlineId

        let target = PS4Target.from(systemVersion: console.systemVersion)
        let pinValue = UInt32(pin) ?? 0
        let host = console.host
        let online = onlineId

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
