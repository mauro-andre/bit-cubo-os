#include "mini_app.h"

#include <string>

#include "include/cef_browser.h"
#include "include/cef_command_line.h"
#include "include/views/cef_browser_view.h"
#include "include/views/cef_box_layout.h"
#include "include/views/cef_window.h"
#include "include/wrapper/cef_helpers.h"
#include "mini_client.h"

namespace {

// Single object implements both delegates so it can add the Chrome toolbar
// after the CefBrowserView is attached to the CefWindow (CEF requirement).
class MiniWindowDelegate : public CefWindowDelegate,
                           public CefBrowserViewDelegate {
 public:
  MiniWindowDelegate(CefRefPtr<MiniClient> client,
                     const std::string& url,
                     bool app_mode,
                     std::string app_id)
      : client_(client), app_mode_(app_mode), app_id_(std::move(app_id)) {
    CefBrowserSettings browser_settings;
    browser_view_ = CefBrowserView::CreateBrowserView(
        client_, url, browser_settings, nullptr, nullptr, this);
    browser_view_->SetID(1001);
  }

  // CefWindowDelegate:
  void OnWindowCreated(CefRefPtr<CefWindow> window) override {
    window_ = window;
    CefBoxLayoutSettings layout_settings;
    layout_settings.horizontal = false;
    layout_settings.between_child_spacing = 0;
    CefRefPtr<CefBoxLayout> layout =
        window_->SetToBoxLayout(layout_settings);
    window_->AddChildView(browser_view_);
    layout->SetFlexForView(browser_view_, 1);
    window_->Show();
  }

  void OnWindowDestroyed(CefRefPtr<CefWindow> window) override {
    window_ = nullptr;
    browser_view_ = nullptr;
  }

  bool CanClose(CefRefPtr<CefWindow> window) override {
    if (browser_view_) {
      CefRefPtr<CefBrowser> browser = browser_view_->GetBrowser();
      if (browser) {
        return browser->GetHost()->TryCloseBrowser();
      }
    }
    return true;
  }

  CefSize GetPreferredSize(CefRefPtr<CefView> view) override {
    return CefSize(900, 700);
  }

  cef_runtime_style_t GetWindowRuntimeStyle() override {
    return CEF_RUNTIME_STYLE_CHROME;
  }

#if defined(OS_LINUX)
  bool GetLinuxWindowProperties(
      CefRefPtr<CefWindow> window,
      CefLinuxWindowProperties& properties) override {
    const CefString id(app_id_);
    CefString(&properties.wayland_app_id) = id;
    CefString(&properties.wm_class_class) = id;
    CefString(&properties.wm_class_name) = id;
    CefString(&properties.wm_role_name) = id;
    return true;
  }
#endif

  // CefBrowserViewDelegate:
  CefBrowserViewDelegate::ChromeToolbarType GetChromeToolbarType(
      CefRefPtr<CefBrowserView> browser_view) override {
    return app_mode_ ? CEF_CTT_NONE : CEF_CTT_NORMAL;
  }

  cef_runtime_style_t GetBrowserRuntimeStyle() override {
    return CEF_RUNTIME_STYLE_CHROME;
  }

  // CefViewDelegate (via CefBrowserViewDelegate):
  void OnWindowChanged(CefRefPtr<CefView> view, bool added) override {
    if (!added || app_mode_ || toolbar_added_ || !window_ || !browser_view_) {
      return;
    }
    if (view->GetID() != 1001) {
      return;
    }
    CefRefPtr<CefView> toolbar = browser_view_->GetChromeToolbar();
    if (toolbar) {
      window_->AddChildViewAt(toolbar, 0);
      toolbar_added_ = true;
    }
  }

  bool OnPopupBrowserViewCreated(CefRefPtr<CefBrowserView> browser_view,
                                 CefRefPtr<CefBrowserView> popup_browser_view,
                                 bool is_devtools) override {
    // Let CEF create the default Chrome-style popup window for now.
    return false;
  }

 private:
  CefRefPtr<MiniClient> client_;
  const bool app_mode_;
  const std::string app_id_;
  CefRefPtr<CefBrowserView> browser_view_;
  CefRefPtr<CefWindow> window_;
  bool toolbar_added_ = false;

  IMPLEMENT_REFCOUNTING(MiniWindowDelegate);
};

void OpenMiniWindow(const std::string& url,
                    bool app_mode,
                    const std::string& app_id) {
  CefRefPtr<MiniClient> client(new MiniClient(app_mode, app_id));
  CefRefPtr<MiniWindowDelegate> delegate(
      new MiniWindowDelegate(client, url, app_mode, app_id));
  CefWindow::CreateTopLevelWindow(delegate);
}

}  // namespace

MiniApp::MiniApp() = default;

void MiniApp::OnContextInitialized() {
  CEF_REQUIRE_UI_THREAD();

  CefRefPtr<CefCommandLine> command_line =
      CefCommandLine::GetGlobalCommandLine();

  if (command_line->HasSwitch("demo-multi")) {
    OpenMiniWindow("https://example.com", false, "bitcubo-web-browser");
    OpenMiniWindow("https://example.org", true, "bitcubo-web-app");
    return;
  }

  const bool app_mode = command_line->HasSwitch("app-mode");
  std::string app_id = command_line->GetSwitchValue("app-id").ToString();
  if (app_id.empty()) {
    app_id = app_mode ? "bitcubo-web-app" : "bitcubo-web-browser";
  }
  std::string url = command_line->GetSwitchValue("url").ToString();
  if (url.empty()) {
    url = "https://example.com";
  }
  OpenMiniWindow(url, app_mode, app_id);
}
