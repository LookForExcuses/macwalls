import AppKit
import MacWallsCore
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }
}

@main
struct MacWallsNativeApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var vm = MacWallsViewModel()
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        WindowGroup("MacWalls", id: "main") {
            ContentView(vm: vm)
                .onAppear {
                    if vm.presets.isEmpty {
                        vm.bootstrap()
                    }
                }
        }
        .defaultSize(width: 1020, height: 660)

        MenuBarExtra("MacWalls", systemImage: "sparkles.rectangle.stack") {
            VStack(alignment: .leading, spacing: 10) {
                Text("MacWalls • Apple MLX")
                    .font(.headline)

                Text(vm.statusText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)

                if vm.isGenerating {
                    ProgressView(value: vm.progress, total: 1.0)
                }

                Divider()

                Picker("Пресет", selection: $vm.selectedPresetSlug) {
                    ForEach(vm.presets) { preset in
                        Text(preset.name).tag(preset.slug)
                    }
                }

                Button {
                    vm.generate(applyAfter: true)
                } label: {
                    Label("Новая обоина и применить", systemImage: "sparkles")
                }
                .disabled(vm.isGenerating)

                Button {
                    vm.applyCurrentWallpaper()
                } label: {
                    Label("Применить текущую", systemImage: "desktopcomputer")
                }
                .disabled(vm.latestOutputURL == nil || vm.isGenerating)

                Divider()

                Button("Открыть окно MacWalls") {
                    NSApp.activate(ignoringOtherApps: true)
                    openWindow(id: "main")
                }

                Button("Выход") {
                    NSApp.terminate(nil)
                }
            }
            .padding(12)
            .frame(width: 260)
        }
        .menuBarExtraStyle(.window)
    }
}
