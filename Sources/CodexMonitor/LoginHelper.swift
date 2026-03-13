import AppKit
import WebKit

final class LoginHelperWindowController: NSWindowController, WKScriptMessageHandler, NSWindowDelegate, WKNavigationDelegate {
    private let webView: WKWebView
    private let onAuthorizationCaptured: @MainActor (String) -> Void
    private let onCaptureStateChanged: @MainActor (String) -> Void
    var onClose: (() -> Void)?

    init(
        isDarkTheme: Bool,
        onAuthorizationCaptured: @escaping @MainActor (String) -> Void,
        onCaptureStateChanged: @escaping @MainActor (String) -> Void
    ) {
        self.onAuthorizationCaptured = onAuthorizationCaptured
        self.onCaptureStateChanged = onCaptureStateChanged

        let userContentController = WKUserContentController()
        let configuration = WKWebViewConfiguration()
        configuration.userContentController = userContentController

        let script = WKUserScript(
            source: Self.authorizationCaptureScript,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: false
        )
        userContentController.addUserScript(script)

        webView = WKWebView(frame: .zero, configuration: configuration)
        webView.allowsBackForwardNavigationGestures = true

        let viewController = NSViewController()
        viewController.view = webView

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1120, height: 780),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.contentViewController = viewController
        window.title = "Codex 登录辅助"
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: isDarkTheme ? .darkAqua : .aqua)

        super.init(window: window)

        window.delegate = self
        webView.navigationDelegate = self
        userContentController.add(self, name: Self.messageHandlerName)
        userContentController.add(self, name: Self.statusHandlerName)
        webView.load(URLRequest(url: URL(string: "https://codex-for.me/dashboard.html")!))
    }

    deinit {
        webView.configuration.userContentController.removeScriptMessageHandler(forName: Self.messageHandlerName)
        webView.configuration.userContentController.removeScriptMessageHandler(forName: Self.statusHandlerName)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func present() {
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applyTheme(isDarkTheme: Bool) {
        window?.appearance = NSAppearance(named: isDarkTheme ? .darkAqua : .aqua)
    }

    func windowWillClose(_ notification: Notification) {
        onClose?()
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        if message.name == Self.messageHandlerName,
           let token = message.body as? String,
           token.hasPrefix("Bearer ") {
            Task { @MainActor in
                onAuthorizationCaptured(token)
            }
            return
        }

        if message.name == Self.statusHandlerName,
           let status = message.body as? String {
            Task { @MainActor in
                onCaptureStateChanged(status)
            }
        }
    }

    private static let messageHandlerName = "codexAuthorization"
    private static let statusHandlerName = "codexAuthorizationStatus"

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        webView.evaluateJavaScript(Self.reinstallScript, completionHandler: nil)
        Task { @MainActor in
            onCaptureStateChanged("页面已加载，等待带 authorization 的请求。")
        }
    }

    private static let authorizationCaptureScript = #"""
    (() => {
      if (window.__codexCaptureInstalled) return;
      window.__codexCaptureInstalled = true;
      var lastToken = null;
      const status = (value) => {
        try {
          window.webkit.messageHandlers.codexAuthorizationStatus.postMessage(String(value));
        } catch (_) {}
      };
      const notify = (value) => {
        try {
          if (typeof value === 'string' && value.startsWith('Bearer ') && value !== lastToken) {
            lastToken = value;
            status('已捕获 authorization 请求头');
            window.webkit.messageHandlers.codexAuthorization.postMessage(value);
          }
        } catch (_) {}
      };

      const readHeader = (headers) => {
        if (!headers) return null;
        if (typeof headers.get === 'function') {
          return headers.get('authorization') || headers.get('Authorization');
        }
        if (Array.isArray(headers)) {
          for (const entry of headers) {
            if (Array.isArray(entry) && String(entry[0]).toLowerCase() === 'authorization') {
              return entry[1];
            }
          }
        }
        for (const key of Object.keys(headers)) {
          if (String(key).toLowerCase() === 'authorization') {
            return headers[key];
          }
        }
        return null;
      };

      const scanRequestParts = (input, init) => {
        const requestHeader = input && input.headers ? readHeader(input.headers) : null;
        const initHeader = init && init.headers ? readHeader(init.headers) : null;
        const found = initHeader || requestHeader;
        if (found) {
          notify(found);
        }
      };

      const OriginalRequest = window.Request;
      window.Request = function(input, init) {
        scanRequestParts(input, init);
        return new OriginalRequest(input, init);
      };
      window.Request.prototype = OriginalRequest.prototype;

      const originalHeadersSet = Headers.prototype.set;
      Headers.prototype.set = function(name, value) {
        if (String(name).toLowerCase() === 'authorization') {
          notify(value);
        }
        return originalHeadersSet.call(this, name, value);
      };

      const originalHeadersAppend = Headers.prototype.append;
      Headers.prototype.append = function(name, value) {
        if (String(name).toLowerCase() === 'authorization') {
          notify(value);
        }
        return originalHeadersAppend.call(this, name, value);
      };

      const originalFetch = window.fetch;
      window.fetch = function(input, init) {
        scanRequestParts(input, init);
        return originalFetch.apply(this, arguments);
      };

      const originalSetRequestHeader = XMLHttpRequest.prototype.setRequestHeader;
      XMLHttpRequest.prototype.setRequestHeader = function(name, value) {
        if (String(name).toLowerCase() === 'authorization') {
          notify(value);
        }
        return originalSetRequestHeader.apply(this, arguments);
      };

      status('authorization 捕获钩子已安装');
      window.__codexCaptureReinstallTimer = window.__codexCaptureReinstallTimer || window.setInterval(() => {
        try {
          if (!window.__codexCaptureInstalled) {
            return;
          }
          const currentFetch = window.fetch;
          if (!currentFetch.__codexWrapped) {
            window.fetch = function(input, init) {
              scanRequestParts(input, init);
              return currentFetch.apply(this, arguments);
            };
            window.fetch.__codexWrapped = true;
          }
        } catch (_) {}
      }, 1200);
    })();
    """#

    private static let reinstallScript = #"""
    (() => {
      window.__codexCaptureInstalled = false;
    })();
    """# + authorizationCaptureScript
}
