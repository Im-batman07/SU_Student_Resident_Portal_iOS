import SwiftUI
import WebKit
import UIKit
import AVFoundation
import CoreLocation

private enum PortalSettings {
    static let host = "hostelattendance.swaminarayanuniversity.ac.in"
    static let startURL = URL(string: "https://hostelattendance.swaminarayanuniversity.ac.in/student/login")!
}

struct StudentPortalWebView: UIViewRepresentable {
    let reloadToken: Int
    @Binding var isLoading: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(onLoadingChange: { value in
            DispatchQueue.main.async { self.isLoading = value }
        })
    }

    func makeUIView(context: Context) -> WKWebView {
        let contentController = WKUserContentController()
        contentController.add(context.coordinator, name: "suLocation")

        let bridgeScript = WKUserScript(
            source: Self.portalBridgeScript,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: false
        )
        contentController.addUserScript(bridgeScript)

        let configuration = WKWebViewConfiguration()
        configuration.userContentController = contentController
        configuration.websiteDataStore = .default()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.backgroundColor = .white
        webView.isOpaque = true
        context.coordinator.webView = webView
        webView.load(URLRequest(url: PortalSettings.startURL, cachePolicy: .useProtocolCachePolicy, timeoutInterval: 30))
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        if context.coordinator.lastReloadToken != reloadToken {
            context.coordinator.lastReloadToken = reloadToken
            webView.reload()
        }
    }

    private static let portalBridgeScript = #"""
    (() => {
      const allowed = (value) => {
        try {
          const u = new URL(value, location.href);
          return u.protocol === 'https:' &&
            u.hostname === 'hostelattendance.swaminarayanuniversity.ac.in' &&
            (u.pathname === '/student' || u.pathname.startsWith('/student/'));
        } catch (_) { return false; }
      };

      // Require the student to enter credentials on every fresh app launch.
      // This runs only for the initial login document, not on SPA route changes.
      if (location.pathname === '/student/login') {
        try {
          ['su_hostel_auth_student','su_hostel_student_token','su_hostel_student_status','su_student_auth']
            .forEach(k => { localStorage.removeItem(k); sessionStorage.removeItem(k); });
        } catch (_) {}
      }

      // Keep web navigation inside the student module; block links to staff/admin portals.
      document.addEventListener('click', (event) => {
        const link = event.target && event.target.closest ? event.target.closest('a[href]') : null;
        if (link && !allowed(link.href)) {
          event.preventDefault();
          event.stopImmediatePropagation();
        }
      }, true);

      const originalPush = history.pushState.bind(history);
      const originalReplace = history.replaceState.bind(history);
      history.pushState = (state, title, url) => {
        if (url && !allowed(url)) return;
        return originalPush(state, title, url);
      };
      history.replaceState = (state, title, url) => {
        if (url && !allowed(url)) return;
        return originalReplace(state, title, url);
      };

      // WKWebView geolocation is backed by native Core Location for reliable GPS prompts.
      if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.suLocation) {
        let nextId = 1;
        const callbacks = new Map();
        const sendError = (id, error) => {
          const item = callbacks.get(String(id));
          if (!item) return;
          try { item.error && item.error(error); } catch (_) {}
          if (!item.watch) callbacks.delete(String(id));
        };
        window.__suLocationSuccess = (id, payload) => {
          const item = callbacks.get(String(id));
          if (!item) return;
          try { item.success(payload); } catch (_) {}
          if (!item.watch) callbacks.delete(String(id));
        };
        window.__suLocationError = sendError;
        const nativeGeo = {
          getCurrentPosition(success, error, options) {
            const id = String(nextId++);
            callbacks.set(id, { success, error, watch: false });
            window.webkit.messageHandlers.suLocation.postMessage({ command: 'get', id, options: options || {} });
          },
          watchPosition(success, error, options) {
            const id = String(nextId++);
            callbacks.set(id, { success, error, watch: true });
            window.webkit.messageHandlers.suLocation.postMessage({ command: 'watch', id, options: options || {} });
            return Number(id);
          },
          clearWatch(id) {
            const key = String(id);
            callbacks.delete(key);
            window.webkit.messageHandlers.suLocation.postMessage({ command: 'clear', id: key });
          }
        };
        try { Object.defineProperty(navigator, 'geolocation', { configurable: true, value: nativeGeo }); }
        catch (_) { navigator.geolocation = nativeGeo; }
      }
    })();
    """#

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler, CLLocationManagerDelegate {
        weak var webView: WKWebView?
        var lastReloadToken = 0
        private let onLoadingChange: (Bool) -> Void
        private let locationManager = CLLocationManager()
        private var pendingOneShotIDs = Set<String>()
        private var activeWatchIDs = Set<String>()

        init(onLoadingChange: @escaping (Bool) -> Void) {
            self.onLoadingChange = onLoadingChange
            super.init()
            locationManager.delegate = self
            locationManager.desiredAccuracy = kCLLocationAccuracyBest
            locationManager.distanceFilter = kCLDistanceFilterNone
        }

        private func isStudentPortalURL(_ url: URL) -> Bool {
            guard url.scheme?.lowercased() == "https",
                  url.host?.lowercased() == PortalSettings.host,
                  url.port == nil || url.port == 443 else { return false }
            return url.path == "/student" || url.path.hasPrefix("/student/")
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let url = navigationAction.request.url else {
                decisionHandler(.cancel); return
            }
            let isMainFrame = navigationAction.targetFrame?.isMainFrame ?? true
            if !isMainFrame {
                decisionHandler(.allow); return
            }
            if isStudentPortalURL(url) || url.absoluteString == "about:blank" {
                decisionHandler(.allow); return
            }
            if let scheme = url.scheme?.lowercased(), ["tel", "mailto", "sms"].contains(scheme) {
                UIApplication.shared.open(url)
                decisionHandler(.cancel); return
            }
            // Block landing, employee, warden, admin and all non-student routes.
            decisionHandler(.cancel)
        }

        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            guard let url = navigationAction.request.url, isStudentPortalURL(url) else { return nil }
            webView.load(URLRequest(url: url))
            return nil
        }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            onLoadingChange(true)
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            onLoadingChange(false)
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            onLoadingChange(false)
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            onLoadingChange(false)
        }

        @available(iOS 15.0, *)
        func webView(_ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin, initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType, decisionHandler: @escaping (WKPermissionDecision) -> Void) {
            // The portal uses a front-camera selfie and does not need microphone access.
            guard origin.host.lowercased() == PortalSettings.host else {
                decisionHandler(.deny); return
            }
            switch type {
            case .camera:
                AVCaptureDevice.requestAccess(for: .video) { granted in
                    DispatchQueue.main.async { decisionHandler(granted ? .grant : .deny) }
                }
            case .microphone:
                requestMicrophoneAccess { granted in
                    DispatchQueue.main.async { decisionHandler(granted ? .grant : .deny) }
                }
            case .cameraAndMicrophone:
                AVCaptureDevice.requestAccess(for: .video) { cameraGranted in
                    guard cameraGranted else {
                        DispatchQueue.main.async { decisionHandler(.deny) }
                        return
                    }
                    self.requestMicrophoneAccess { micGranted in
                        DispatchQueue.main.async { decisionHandler(micGranted ? .grant : .deny) }
                    }
                }
            @unknown default:
                decisionHandler(.deny)
            }
        }

        private func requestMicrophoneAccess(completion: @escaping (Bool) -> Void) {
            if #available(iOS 17.0, *) {
                AVAudioApplication.requestRecordPermission(completionHandler: completion)
            } else {
                AVAudioSession.sharedInstance().requestRecordPermission(completion)
            }
        }

        // MARK: JavaScript -> Core Location bridge
        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.name == "suLocation", let body = message.body as? [String: Any],
                  let command = body["command"] as? String,
                  let id = body["id"] as? String else { return }
            switch command {
            case "get":
                pendingOneShotIDs.insert(id)
                requestLocationPermissionAndUpdates()
            case "watch":
                activeWatchIDs.insert(id)
                requestLocationPermissionAndUpdates()
            case "clear":
                activeWatchIDs.remove(id)
                if activeWatchIDs.isEmpty && pendingOneShotIDs.isEmpty {
                    locationManager.stopUpdatingLocation()
                }
            default:
                break
            }
        }

        private func requestLocationPermissionAndUpdates() {
            DispatchQueue.main.async {
                switch self.locationManager.authorizationStatus {
                case .notDetermined:
                    self.locationManager.requestWhenInUseAuthorization()
                case .authorizedAlways, .authorizedWhenInUse:
                    if !self.activeWatchIDs.isEmpty {
                        self.locationManager.startUpdatingLocation()
                    } else if !self.pendingOneShotIDs.isEmpty {
                        self.locationManager.requestLocation()
                    }
                case .denied, .restricted:
                    self.failPendingLocationRequests(code: 1, message: "Location permission is denied. Enable Location access in iPhone Settings.")
                @unknown default:
                    self.failPendingLocationRequests(code: 2, message: "Location permission status is unavailable.")
                }
            }
        }

        func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
            requestLocationPermissionAndUpdates()
        }

        func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
            guard let location = locations.last else { return }
            let payload: [String: Any] = [
                "coords": [
                    "latitude": location.coordinate.latitude,
                    "longitude": location.coordinate.longitude,
                    "accuracy": max(0, location.horizontalAccuracy),
                    "altitude": location.altitude,
                    "altitudeAccuracy": max(0, location.verticalAccuracy),
                    "heading": location.course >= 0 ? (location.course as Any) : NSNull(),
                    "speed": location.speed >= 0 ? (location.speed as Any) : NSNull()
                ],
                "timestamp": location.timestamp.timeIntervalSince1970 * 1000
            ]
            for id in pendingOneShotIDs {
                sendLocationSuccess(id: id, payload: payload)
            }
            pendingOneShotIDs.removeAll()
            for id in activeWatchIDs {
                sendLocationSuccess(id: id, payload: payload)
            }
            if activeWatchIDs.isEmpty {
                locationManager.stopUpdatingLocation()
            }
        }

        func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
            let clError = error as? CLError
            let code = clError?.code == .denied ? 1 : 2
            failPendingLocationRequests(code: code, message: error.localizedDescription)
        }

        private func sendLocationSuccess(id: String, payload: [String: Any]) {
            guard let data = try? JSONSerialization.data(withJSONObject: payload, options: [.fragmentsAllowed]),
                  let json = String(data: data, encoding: .utf8) else { return }
            let idJSON = "\"\(id)\""
            let script = "window.__suLocationSuccess && window.__suLocationSuccess(\(idJSON), \(json));"
            webView?.evaluateJavaScript(script, completionHandler: nil)
        }

        private func failPendingLocationRequests(code: Int, message: String) {
            let ids = pendingOneShotIDs
            pendingOneShotIDs.removeAll()
            let errorPayload: [String: Any] = ["code": code, "message": message]
            guard let data = try? JSONSerialization.data(withJSONObject: errorPayload),
                  let json = String(data: data, encoding: .utf8) else { return }
            for id in ids {
                let script = "window.__suLocationError && window.__suLocationError(\"\(id)\", \(json));"
                webView?.evaluateJavaScript(script, completionHandler: nil)
            }
        }
    }
}
