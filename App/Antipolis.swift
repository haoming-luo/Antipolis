import SwiftUI
import WebKit
import CoreBluetooth
import UIKit

@main struct AntipolisApp: App {
    @UIApplicationDelegateAdaptor(OrientationDelegate.self) private var orientationDelegate
    var body: some Scene {
        WindowGroup { DriverView().ignoresSafeArea().preferredColorScheme(.light) }
    }
}

@MainActor final class OrientationDelegate: NSObject, UIApplicationDelegate {
    static let drivingWindows = NSHashTable<UIWindow>.weakObjects()

    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        if let window, Self.drivingWindows.contains(window) { return .landscape }
        return UIDevice.current.userInterfaceIdiom == .pad ? .all : .allButUpsideDown
    }

    static func setManual(_ manual: Bool, window: UIWindow?) {
        guard let window, let scene = window.windowScene else { return }
        if manual { drivingWindows.add(window) } else { drivingWindows.remove(window) }
        window.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
        let allowed: UIInterfaceOrientationMask = UIDevice.current.userInterfaceIdiom == .pad ? .all : .allButUpsideDown
        // The web view presents a rotate prompt when the system can't resize this scene.
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: manual ? .landscape : allowed)) { error in
            NSLog("Antipolis orientation: %@", error.localizedDescription)
        }
    }
}

struct DriverView: UIViewRepresentable {
    func makeCoordinator() -> Radio { Radio() }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.ignoresViewportScaleLimits = false
        config.userContentController.add(context.coordinator, name: "radio")
        let view = WKWebView(frame: .zero, configuration: config)
        view.scrollView.contentInsetAdjustmentBehavior = .never
        view.scrollView.bounces = false
        view.scrollView.bouncesZoom = false
        view.scrollView.pinchGestureRecognizer?.isEnabled = false
        context.coordinator.view = view
        view.navigationDelegate = context.coordinator
        NotificationCenter.default.addObserver(context.coordinator, selector: #selector(Radio.cancel),
            name: UIApplication.willResignActiveNotification, object: nil)
        if let url = Bundle.main.url(forResource: "index", withExtension: "html") {
            view.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        }
        return view
    }
    func updateUIView(_ view: WKWebView, context: Context) {}
    static func dismantleUIView(_ view: WKWebView, coordinator: Radio) {
        OrientationDelegate.setManual(false, window: view.window)
        coordinator.cancel()
        view.configuration.userContentController.removeScriptMessageHandler(forName: "radio")
    }
}
