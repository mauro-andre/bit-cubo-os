#include "host_window.h"

#include <map>
#include <string>

#include "host_client.h"
#include "host_registry.h"
#include "include/cef_browser.h"
#include "include/cef_command_line.h"
#include "include/views/cef_box_layout.h"
#include "include/views/cef_browser_view.h"
#include "include/views/cef_window.h"
#include "include/wrapper/cef_helpers.h"

namespace bitcubo {
namespace {

constexpr int kBrowserViewId = 1001;

std::map<int, CefRefPtr<CefWindow>>& UiWindows() {
  static std::map<int, CefRefPtr<CefWindow>> windows;
  return windows;
}

class HostPopupWindowDelegate : public CefWindowDelegate {
 public:
  HostPopupWindowDelegate(CefRefPtr<CefBrowserView> browser_view,
                          bool is_floating_popup)
      : browser_view_(browser_view),
        app_id_(is_floating_popup ? "bitcubo-web-browser-popup"
                                  : "bitcubo-web-browser") {}

  void OnWindowCreated(CefRefPtr<CefWindow> window) override {
    CEF_REQUIRE_UI_THREAD();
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
    CEF_REQUIRE_UI_THREAD();
    window_ = nullptr;
    browser_view_ = nullptr;
  }

  bool CanClose(CefRefPtr<CefWindow> window) override {
    if (browser_view_) {
      if (auto browser = browser_view_->GetBrowser()) {
        return browser->GetHost()->TryCloseBrowser();
      }
    }
    return true;
  }

  CefSize GetPreferredSize(CefRefPtr<CefView> view) override {
    return CefSize(720, 560);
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

 private:
  CefRefPtr<CefBrowserView> browser_view_;
  const std::string app_id_;
  CefRefPtr<CefWindow> window_;

  IMPLEMENT_REFCOUNTING(HostPopupWindowDelegate);
};

class HostPopupBrowserViewDelegate : public CefBrowserViewDelegate {
 public:
  static constexpr int kPopupBrowserViewId = 1002;

  explicit HostPopupBrowserViewDelegate(bool with_toolbar)
      : with_toolbar_(with_toolbar) {}

  void OnBrowserCreated(CefRefPtr<CefBrowserView> browser_view,
                        CefRefPtr<CefBrowser> browser) override {
    browser_view_ = browser_view;
    browser_view_->SetID(kPopupBrowserViewId);
  }

  void OnBrowserDestroyed(CefRefPtr<CefBrowserView> browser_view,
                          CefRefPtr<CefBrowser> browser) override {
    browser_view_ = nullptr;
  }

  CefBrowserViewDelegate::ChromeToolbarType GetChromeToolbarType(
      CefRefPtr<CefBrowserView> browser_view) override {
    return with_toolbar_ ? CEF_CTT_NORMAL : CEF_CTT_NONE;
  }

  cef_runtime_style_t GetBrowserRuntimeStyle() override {
    return CEF_RUNTIME_STYLE_CHROME;
  }

  void OnWindowChanged(CefRefPtr<CefView> view, bool added) override {
    if (!added || !with_toolbar_ || toolbar_added_ || !browser_view_ ||
        view->GetID() != kPopupBrowserViewId) {
      return;
    }
    auto window = browser_view_->GetWindow();
    if (!window) {
      return;
    }
    CefRefPtr<CefView> toolbar = browser_view_->GetChromeToolbar();
    if (toolbar) {
      window->AddChildViewAt(toolbar, 0);
      toolbar_added_ = true;
    }
  }

  CefRefPtr<CefBrowserViewDelegate> GetDelegateForPopupBrowserView(
      CefRefPtr<CefBrowserView> browser_view,
      const CefBrowserSettings& settings,
      CefRefPtr<CefClient> client,
      bool is_devtools) override {
    return new HostPopupBrowserViewDelegate(with_toolbar_);
  }

  bool OnPopupBrowserViewCreated(
      CefRefPtr<CefBrowserView> browser_view,
      CefRefPtr<CefBrowserView> popup_browser_view,
      bool is_devtools) override {
    if (is_devtools) {
      return false;
    }
    CefWindow::CreateTopLevelWindow(new HostPopupWindowDelegate(
        popup_browser_view, /*is_floating_popup=*/!with_toolbar_));
    return true;
  }

 private:
  const bool with_toolbar_;
  CefRefPtr<CefBrowserView> browser_view_;
  bool toolbar_added_ = false;
  IMPLEMENT_REFCOUNTING(HostPopupBrowserViewDelegate);
};

class HostWindowDelegate : public CefWindowDelegate,
                           public CefBrowserViewDelegate {
 public:
  HostWindowDelegate(CefRefPtr<HostClient> client,
                     const std::string& url,
                     bool app_mode,
                     std::string app_id,
                     int window_id)
      : client_(client),
        app_mode_(app_mode),
        app_id_(std::move(app_id)),
        window_id_(window_id) {
    CefBrowserSettings browser_settings;
    browser_view_ = CefBrowserView::CreateBrowserView(
        client_, url, browser_settings, nullptr, nullptr, this);
    browser_view_->SetID(kBrowserViewId);
  }

  // CefWindowDelegate:
  void OnWindowCreated(CefRefPtr<CefWindow> window) override {
    CEF_REQUIRE_UI_THREAD();
    window_ = window;
    UiWindows()[window_id_] = window;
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
    CEF_REQUIRE_UI_THREAD();
    UiWindows().erase(window_id_);
    HostRegistry::Instance().RemoveWindow(window_id_);
    RemoveFaviconFile(window_id_);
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
    return CefSize(960, 740);
  }

  cef_runtime_style_t GetWindowRuntimeStyle() override {
    return CEF_RUNTIME_STYLE_CHROME;
  }

#if defined(OS_LINUX)
  bool GetLinuxWindowProperties(
      CefRefPtr<CefWindow> window,
      CefLinuxWindowProperties& properties) override {
    const std::string id =
        app_id_.empty() ? "bitcubo-web" : app_id_;
    const CefString cef_id(id);
    CefString(&properties.wayland_app_id) = cef_id;
    CefString(&properties.wm_class_class) = cef_id;
    CefString(&properties.wm_class_name) = cef_id;
    CefString(&properties.wm_role_name) = cef_id;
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
    if (!added || app_mode_ || toolbar_added_ || !window_ || !browser_view_ ||
        view->GetID() != kBrowserViewId) {
      return;
    }
    CefRefPtr<CefView> toolbar = browser_view_->GetChromeToolbar();
    if (toolbar) {
      window_->AddChildViewAt(toolbar, 0);
      toolbar_added_ = true;
    }
  }

  CefRefPtr<CefBrowserViewDelegate> GetDelegateForPopupBrowserView(
      CefRefPtr<CefBrowserView> browser_view,
      const CefBrowserSettings& settings,
      CefRefPtr<CefClient> client,
      bool is_devtools) override {
    if (is_devtools) {
      return nullptr;
    }
    const bool with_toolbar = client_ && client_->ConsumePopupToolbar();
    pending_popup_with_toolbar_ = with_toolbar;
    return new HostPopupBrowserViewDelegate(with_toolbar);
  }

  bool OnPopupBrowserViewCreated(CefRefPtr<CefBrowserView> browser_view,
                                 CefRefPtr<CefBrowserView> popup_browser_view,
                                 bool is_devtools) override {
    if (is_devtools) {
      return false;
    }
    const bool with_toolbar = pending_popup_with_toolbar_;
    pending_popup_with_toolbar_ = false;
    CefWindow::CreateTopLevelWindow(new HostPopupWindowDelegate(
        popup_browser_view, /*is_floating_popup=*/!with_toolbar));
    return true;
  }

 private:
  CefRefPtr<HostClient> client_;
  const bool app_mode_;
  const std::string app_id_;
  const int window_id_;
  CefRefPtr<CefBrowserView> browser_view_;
  CefRefPtr<CefWindow> window_;
  bool toolbar_added_ = false;
  bool pending_popup_with_toolbar_ = false;

  IMPLEMENT_REFCOUNTING(HostWindowDelegate);
};

}  // namespace

void OpenHostWindow(int window_id,
                    bool app_mode,
                    const std::string& app_id,
                    const std::string& url) {
  CEF_REQUIRE_UI_THREAD();
  CefRefPtr<HostClient> client(new HostClient(window_id, app_mode, app_id));
  CefRefPtr<HostWindowDelegate> delegate(new HostWindowDelegate(
      client, url, app_mode, app_id, window_id));
  CefWindow::CreateTopLevelWindow(delegate);
}

void OpenBrowserWindow(const std::string& url) {
  CEF_REQUIRE_UI_THREAD();
  WindowInfo info;
  info.id = HostRegistry::Instance().ReserveWindowId();
  info.app_mode = false;
  info.app_id = "bitcubo-web-browser-" + std::to_string(info.id);
  info.url = url;
  HostRegistry::Instance().AddWindow(info);
  OpenHostWindow(info.id, false, info.app_id, url);
}

void FocusHostWindow(int window_id) {
  CEF_REQUIRE_UI_THREAD();
  auto it = UiWindows().find(window_id);
  if (it != UiWindows().end() && it->second) {
    it->second->Show();
    it->second->Activate();
  }
}

}  // namespace bitcubo
