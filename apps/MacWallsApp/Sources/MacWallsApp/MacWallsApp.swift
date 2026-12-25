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

        MenuBarExtra("MacWalls", systemImage: "rectangle.inset.filled") {
            VStack(alignment: .leading, spacing: 10) {
                Text("MacWalls Studio")
                    .font(.headline)

                Text(vm.isGenerating ? "\(vm.currentStageLabel) (\(vm.formattedElapsed))" : vm.statusText)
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

                if vm.isGenerating {
                    Button(role: .destructive) {
                        vm.cancelGeneration()
                    } label: {
                        Label("Остановить генерацию", systemImage: "stop.fill")
                    }
                } else {
                    Button {
                        vm.generate(applyAfter: true)
                    } label: {
                        Label("Создать и поставить на экран", systemImage: "photo.on.rectangle")
                    }
                }

                Button {
                    vm.applyCurrentWallpaper()
                } label: {
                    Label("Поставить текущие обои", systemImage: "desktopcomputer")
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
