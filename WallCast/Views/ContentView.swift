//  ContentView.swift
//  WallCast
//  MIT License

import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var controller: CastController
    @State private var navigationPath: [DLNADevice] = []
    @State private var manualAddress = ""
    @State private var showManualAdd = false
    @State private var didApplyLaunchFixtures = false
    @State private var showDiagnostics = false

    var body: some View {
        NavigationStack(path: $navigationPath) {
            DeviceListView(
                navigationPath: $navigationPath,
                onRequestManualAdd: { showManualAdd = true }
            )
                .navigationDestination(for: DLNADevice.self) { device in
                    if device.kind == .server {
                        ServerBrowserView(server: device, objectID: "0", title: device.friendlyName)
                    } else {
                        NowPlayingView(renderer: device)
                    }
                }
        }
        .onAppear {
            guard !didApplyLaunchFixtures else { return }
            didApplyLaunchFixtures = true
            if WallCastLaunchArguments.contains(WallCastLaunchArguments.showDiagnostics) {
                DispatchQueue.main.async {
                    showDiagnostics = true
                }
            } else if WallCastLaunchArguments.contains(WallCastLaunchArguments.discoveryErrorFixture) {
                DispatchQueue.main.async {
                    controller.lastError = "Could not start network discovery: permission denied"
                }
            } else if WallCastLaunchArguments.contains(WallCastLaunchArguments.controlErrorFixture) {
                DispatchQueue.main.async {
                    controller.lastError = "Device rejected the command: 701 Transition not available"
                }
            } else if WallCastLaunchArguments.contains(WallCastLaunchArguments.subtitlesFixture),
                      let renderer = controller.renderers.first {
                DispatchQueue.main.async {
                    navigationPath = [renderer]
                }
            } else if WallCastLaunchArguments.contains(WallCastLaunchArguments.showManualAdd) {
                DispatchQueue.main.async {
                    showManualAdd = true
                }
            }
        }
        .safeAreaInset(edge: .top) {
            if let suggestion = recoverySuggestion {
                RecoveryNotice(
                    suggestion: suggestion,
                    onAction: perform,
                    onDismiss: { controller.lastError = nil }
                )
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .frame(maxWidth: 720, alignment: .leading)
                .background(.regularMaterial)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .padding(.horizontal)
                .padding(.top, 8)
            }
        }
        .alert(ManualAddCopy.title, isPresented: $showManualAdd) {
            TextField(ManualAddCopy.placeholder, text: $manualAddress)
            Button("Add") {
                let address = manualAddress
                Task { await controller.addManually(address: address) }
                manualAddress = ""
            }
            Button("Cancel", role: .cancel) { manualAddress = "" }
        } message: {
            Text(ManualAddCopy.message)
        }
        .sheet(isPresented: $showDiagnostics) {
            DiagnosticsView(report: controller.diagnostics)
        }
    }

    private var recoverySuggestion: RecoverySuggestion? {
        guard let lastError = controller.lastError else { return nil }
        return RecoverySuggestion.make(from: lastError, context: .global)
    }

    private func perform(_ action: RecoverySuggestion.Action) {
        controller.lastError = nil
        recoveryRouter(action)
    }

    private var recoveryRouter: RecoveryActionRouter {
        RecoveryActionRouter(
            fallback: { showDiagnostics = true },
            handlers: [
                .searchAgain: { controller.refresh() },
                .addByIP: { showManualAdd = true },
                .openDiagnostics: { showDiagnostics = true },
                .resumePlayback: { Task { await controller.resumePlayback() } },
            ]
        )
    }
}

#Preview {
    ContentView().environmentObject(CastController())
}
