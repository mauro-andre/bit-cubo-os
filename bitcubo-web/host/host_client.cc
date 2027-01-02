#include "host_client.h"

#include <atomic>
#include <string>
#include <vector>

#include "host_dialog.h"
#include "host_registry.h"
#include "host_window.h"
#include "include/base/cef_logging.h"
#include "include/cef_app.h"
#include "include/cef_command_handler.h"
#include "include/cef_context_menu_handler.h"
#include "include/cef_id_mappers.h"
#include "include/cef_image.h"
#include "include/cef_request_handler.h"
#include "include/views/cef_browser_view.h"
#include "include/views/cef_window.h"
#include "include/wrapper/cef_helpers.h"

namespace bitcubo {
namespace {

std::atomic<int> g_open_browsers{0};

int ChromeCommand(const char* name) {
  return cef_id_for_command_id_name(name);
}

bool OpenChromePageCommand(int command_id) {
  struct CommandUrl {
    const char* command_name;
    const char* url;
  };
  static const CommandUrl kPageCommands[] = {
      {"IDC_SHOW_HISTORY", "chrome://history/"},
      {"IDC_SHOW_BOOKMARK_MANAGER", "chrome://bookmarks/"},
      {"IDC_SHOW_DOWNLOADS", "chrome://downloads/"},
      {"IDC_OPTIONS", "chrome://settings/"},
      {"IDC_MANAGE_EXTENSIONS", "chrome://extensions/"},
      {"IDC_EXTENSIONS_SUBMENU_MANAGE_EXTENSIONS", "chrome://extensions/"},
      {"IDC_SHOW_PASSWORD_MANAGER", "chrome://password-manager/passwords"},
      {"IDC_CLEAR_BROWSING_DATA", "chrome://settings/clearBrowserData"},
      {"IDC_ABOUT", "chrome://settings/help"},
      {"IDC_SHOW_CHROME_LABS", "chrome://flags/"},
      {"IDC_PERFORMANCE", "chrome://settings/performance"},
      {"IDC_SHOW_MANAGEMENT_PAGE", "chrome://management/"},
      {"IDC_EXTENSIONS_SUBMENU_VISIT_CHROME_WEB_STORE",
       "https://chromewebstore.google.com/"},
  };
  for (const auto& entry : kPageCommands) {
    if (command_id == ChromeCommand(entry.command_name)) {
      OpenBrowserWindow(entry.url);
      return true;
    }
  }
  return false;
}

class FaviconDownloadCallback : public CefDownloadImageCallback {
 public:
  FaviconDownloadCallback(int window_id, std::string url)
      : window_id_(window_id), url_(std::move(url)) {}

  void OnDownloadImageFinished(const CefString& image_url,
                               int http_status_code,
                               CefRefPtr<CefImage> image) override {
    CEF_REQUIRE_UI_THREAD();
    if (!image || image->IsEmpty()) {
      return;
    }
    if (HostRegistry::Instance().GetFaviconUrl(window_id_) != url_) {
      return;
    }
    int width = 0;
    int height = 0;
    CefRefPtr<CefBinaryValue> png =
        image->GetAsPNG(1.0f, true, width, height);
    if (!png) {
      return;
    }
    const size_t size = png->GetSize();
    if (size == 0 || size > 4 * 1024 * 1024) {
      return;
    }
    std::string bytes(size, '\0');
    if (png->GetData(bytes.data(), size, 0) != size) {
      return;
    }
    const std::string path =
        SaveFaviconPng(window_id_, bytes.data(), bytes.size());
    if (!path.empty()) {
      HostRegistry::Instance().SetFaviconPath(window_id_, path);
    }
  }

 private:
  const int window_id_;
  const std::string url_;
  IMPLEMENT_REFCOUNTING(FaviconDownloadCallback);
};

}  // namespace

HostClient::HostClient(int window_id,
                       bool app_mode,
                       std::string app_id,
                       bool toolbar_enabled,
                       bool floating_popup,
                       std::string app_origin)
    : window_id_(window_id),
      app_mode_(app_mode),
      app_id_(std::move(app_id)),
      app_origin_(std::move(app_origin)),
      toolbar_enabled_(toolbar_enabled),
      floating_popup_(floating_popup) {}

HostClient::~HostClient() = default;

void HostClient::OnTitleChange(CefRefPtr<CefBrowser> browser,
                               const CefString& title) {
  CEF_REQUIRE_UI_THREAD();
  const std::string title_str = title.ToString();
  HostRegistry::Instance().SetTitle(window_id_, title_str);
  if (auto browser_view = CefBrowserView::GetForBrowser(browser)) {
    if (auto window = browser_view->GetWindow()) {
      window->SetTitle(title);
    }
  }
}

void HostClient::OnAddressChange(CefRefPtr<CefBrowser> browser,
                                 CefRefPtr<CefFrame> frame,
                                 const CefString& url) {
  CEF_REQUIRE_UI_THREAD();
  if (frame && frame->IsMain()) {
    HostRegistry::Instance().SetUrl(window_id_, url.ToString());
  }
}

void HostClient::OnFaviconURLChange(
    CefRefPtr<CefBrowser> browser,
    const std::vector<CefString>& icon_urls) {
  CEF_REQUIRE_UI_THREAD();
  std::string url;
  for (const auto& item : icon_urls) {
    std::string candidate = item.ToString();
    if (!candidate.empty()) {
      url = candidate;
      break;
    }
  }
  if (HostRegistry::Instance().GetFaviconUrl(window_id_) == url) {
    return;
  }
  HostRegistry::Instance().SetFaviconUrl(window_id_, url);
  if (url.empty() || !browser) {
    return;
  }
  browser->GetHost()->DownloadImage(
      CefString(url), true, 256, false,
      new FaviconDownloadCallback(window_id_, url));
}

void HostClient::OnLoadingProgressChange(CefRefPtr<CefBrowser> browser,
                                         double progress) {
  CEF_REQUIRE_UI_THREAD();
  HostRegistry::Instance().SetLoadProgress(window_id_, progress);
}

void HostClient::OnAfterCreated(CefRefPtr<CefBrowser> browser) {
  CEF_REQUIRE_UI_THREAD();
  g_open_browsers.fetch_add(1);
}

bool HostClient::DoClose(CefRefPtr<CefBrowser> browser) {
  CEF_REQUIRE_UI_THREAD();
  if (g_open_browsers.load() == 1) {
    is_closing_ = true;
  }
  return false;
}

void HostClient::OnBeforeClose(CefRefPtr<CefBrowser> browser) {
  CEF_REQUIRE_UI_THREAD();
  const int remaining = g_open_browsers.fetch_sub(1) - 1;
  if (remaining <= 0) {
    CefQuitMessageLoop();
  }
}

bool HostClient::OnFileDialog(
    CefRefPtr<CefBrowser> browser,
    CefDialogHandler::FileDialogMode mode,
    const CefString& title,
    const CefString& default_file_path,
    const std::vector<CefString>& accept_filters,
    const std::vector<CefString>& accept_extensions,
    const std::vector<CefString>& accept_descriptions,
    CefRefPtr<CefFileDialogCallback> callback) {
  CEF_REQUIRE_UI_THREAD();
  return ShowHostFileDialog(browser, mode, title, default_file_path,
                            accept_filters, accept_extensions,
                            accept_descriptions, callback);
}

void HostClient::OpenWindowForTarget(const std::string& url) {
  if (!app_mode_) {
    OpenBrowserWindow(url);
    return;
  }
  const std::string target_origin = UrlOrigin(url);
  if (!target_origin.empty() && !app_origin_.empty() &&
      target_origin != app_origin_) {
    // A web app opened a link to another site: keep app mode without a
    // toolbar, but give the new window its own site identity so the shell
    // shows that site's favicon and title instead of the parent app's.
    OpenSiteAppWindow(url);
  } else {
    OpenAppWindow(app_id_, url);
  }
}

bool HostClient::OnOpenURLFromTab(
    CefRefPtr<CefBrowser> browser,
    CefRefPtr<CefFrame> frame,
    const CefString& target_url,
    CefRequestHandler::WindowOpenDisposition target_disposition,
    bool user_gesture) {
  CEF_REQUIRE_UI_THREAD();
  const std::string url = target_url.ToString();
  if (url.empty()) {
    return false;
  }
  switch (target_disposition) {
    case CEF_WOD_CURRENT_TAB:
    case CEF_WOD_UNKNOWN:
    case CEF_WOD_IGNORE_ACTION:
    case CEF_WOD_SAVE_TO_DISK:
      return false;
    case CEF_WOD_NEW_BACKGROUND_TAB:
    case CEF_WOD_NEW_FOREGROUND_TAB:
    case CEF_WOD_SINGLETON_TAB:
    case CEF_WOD_NEW_WINDOW:
    case CEF_WOD_NEW_POPUP:
    case CEF_WOD_OFF_THE_RECORD:
    case CEF_WOD_SWITCH_TO_TAB:
    case CEF_WOD_NEW_PICTURE_IN_PICTURE:
    case CEF_WOD_NEW_SPLIT_VIEW:
      OpenWindowForTarget(url);
      return true;
    default:
      return false;
  }
}

bool HostClient::OnBeforePopup(
    CefRefPtr<CefBrowser> browser,
    CefRefPtr<CefFrame> frame,
    int popup_id,
    const CefString& target_url,
    const CefString& target_frame_name,
    CefLifeSpanHandler::WindowOpenDisposition target_disposition,
    bool user_gesture,
    const CefPopupFeatures& popup_features,
    CefWindowInfo& window_info,
    CefRefPtr<CefClient>& client,
    CefBrowserSettings& settings,
    CefRefPtr<CefDictionaryValue>& extra_info,
    bool* no_javascript_access) {
  CEF_REQUIRE_UI_THREAD();
  const std::string url = target_url.ToString();
  const bool script_popup =
      popup_features.isPopup != 0 ||
      target_disposition == CEF_WOD_NEW_POPUP;
  const bool floating_popup = script_popup;
  const bool with_toolbar = !app_mode_ && !script_popup;

  const std::string target_origin = UrlOrigin(url);
  WindowInfo info;
  info.id = HostRegistry::Instance().ReserveWindowId();
  info.url = url;
  if (floating_popup) {
    info.app_mode = app_mode_;
    info.app_id =
        "bitcubo-web-browser-popup-" + std::to_string(info.id);
  } else if (app_mode_) {
    info.app_mode = true;
    if (!target_origin.empty() && !app_origin_.empty() &&
        target_origin != app_origin_) {
      info.app_id =
          "bitcubo-web-app-site-" + std::to_string(info.id);
    } else {
      info.app_id = app_id_;
    }
  } else {
    info.app_mode = false;
    info.app_id = "bitcubo-web-browser-" + std::to_string(info.id);
  }
  HostRegistry::Instance().AddWindow(info);
  pending_popup_windows_[popup_id] = info.id;

  const std::string window_origin =
      target_origin.empty() ? app_origin_ : target_origin;
  client = new HostClient(info.id, info.app_mode, info.app_id,
                          with_toolbar, floating_popup, window_origin);
  return false;
}

void HostClient::OnBeforePopupAborted(CefRefPtr<CefBrowser> browser,
                                      int popup_id) {
  CEF_REQUIRE_UI_THREAD();
  auto it = pending_popup_windows_.find(popup_id);
  if (it == pending_popup_windows_.end()) {
    return;
  }
  const int window_id = it->second;
  pending_popup_windows_.erase(it);
  HostRegistry::Instance().RemoveWindow(window_id);
  RemoveFaviconFile(window_id);
}

void HostClient::OnLoadingStateChange(CefRefPtr<CefBrowser> browser,
                                      bool isLoading,
                                      bool canGoBack,
                                      bool canGoForward) {
  CEF_REQUIRE_UI_THREAD();
  HostRegistry::Instance().SetLoadingState(window_id_, isLoading);
}

void HostClient::OnLoadStart(CefRefPtr<CefBrowser> browser,
                             CefRefPtr<CefFrame> frame,
                             TransitionType transition_type) {
  CEF_REQUIRE_UI_THREAD();
  if (frame && frame->IsMain()) {
    HostRegistry::Instance().SetLoadProgress(window_id_, 0.0);
  }
}

void HostClient::OnLoadError(CefRefPtr<CefBrowser> browser,
                             CefRefPtr<CefFrame> frame,
                             ErrorCode errorCode,
                             const CefString& errorText,
                             const CefString& failedUrl) {
  CEF_REQUIRE_UI_THREAD();
  if (errorCode == ERR_ABORTED) {
    return;
  }
  LOG(WARNING) << "[bitcubo-web] load error url=" << failedUrl.ToString()
               << " code=" << errorCode << " text=" << errorText.ToString();
}

bool HostClient::OnChromeCommand(
    CefRefPtr<CefBrowser> browser,
    int command_id,
    cef_window_open_disposition_t disposition) {
  CEF_REQUIRE_UI_THREAD();

  // All "exit/close app" entry points must close only the current window.
  // The host process exits naturally when its last browser closes.
  if (command_id == ChromeCommand("IDC_EXIT") ||
      command_id == ChromeCommand("IDC_CLOSE_WINDOW") ||
      command_id == ChromeCommand("IDC_CLOSE_TAB")) {
    if (browser && browser->GetHost()) {
      browser->GetHost()->TryCloseBrowser();
    }
    return true;
  }

  if (command_id == ChromeCommand("IDC_NEW_TAB") ||
      command_id == ChromeCommand("IDC_NEW_WINDOW")) {
    OpenBrowserWindow("chrome://newtab/");
    return true;
  }

  if (OpenChromePageCommand(command_id)) {
    return true;
  }

  // Tab-only commands don't make sense in a tabless host and may cause the
  // Chrome runtime to create a Chrome UI window with its own tab strip.
  static const char* kBlockedCommands[] = {
      "IDC_NEW_INCOGNITO_WINDOW",
      "IDC_NEW_TAB_TO_RIGHT",
      "IDC_DUPLICATE_TAB",
      "IDC_RESTORE_TAB",
      "IDC_MOVE_TAB_TO_NEW_WINDOW",
      "IDC_SHOW_AS_TAB",
      "IDC_NEW_SPLIT_TAB",
      "IDC_SELECT_NEXT_TAB",
      "IDC_SELECT_PREVIOUS_TAB",
      "IDC_TAB_SEARCH",
      "IDC_ORGANIZE_TABS",
      "IDC_CREATE_NEW_TAB_GROUP",
  };
  for (const char* name : kBlockedCommands) {
    if (command_id == ChromeCommand(name)) {
      return true;
    }
  }

  return false;
}

bool HostClient::IsChromeAppMenuItemVisible(CefRefPtr<CefBrowser> browser,
                                            int command_id) {
  CEF_REQUIRE_UI_THREAD();
  if (command_id == ChromeCommand("IDC_NEW_TAB") ||
      command_id == ChromeCommand("IDC_NEW_INCOGNITO_WINDOW")) {
    return false;
  }
  return true;
}

void HostClient::OnBeforeContextMenu(
    CefRefPtr<CefBrowser> browser,
    CefRefPtr<CefFrame> frame,
    CefRefPtr<CefContextMenuParams> params,
    CefRefPtr<CefMenuModel> model) {
  CEF_REQUIRE_UI_THREAD();
  if (!model) {
    return;
  }
  // Incognito windows are not implemented in the host; don't offer them.
  const int incognito =
      ChromeCommand("IDC_CONTENT_CONTEXT_OPENLINKOFFTHERECORD");
  if (model->GetIndexOf(incognito) >= 0) {
    model->Remove(incognito);
  }
  const int split_view =
      ChromeCommand("IDC_CONTENT_CONTEXT_OPENLINKSPLITVIEW");
  if (model->GetIndexOf(split_view) >= 0) {
    model->Remove(split_view);
  }
}

bool HostClient::OnContextMenuCommand(
    CefRefPtr<CefBrowser> browser,
    CefRefPtr<CefFrame> frame,
    CefRefPtr<CefContextMenuParams> params,
    int command_id,
    CefContextMenuHandler::EventFlags event_flags) {
  CEF_REQUIRE_UI_THREAD();

  if (command_id ==
      ChromeCommand("IDC_CONTENT_CONTEXT_OPENLINKOFFTHERECORD")) {
    return true;
  }

  if (command_id == ChromeCommand("IDC_CONTENT_CONTEXT_OPENLINKNEWTAB") ||
      command_id == ChromeCommand("IDC_CONTENT_CONTEXT_OPENLINKNEWWINDOW")) {
    const std::string url = params->GetLinkUrl().ToString();
    if (!url.empty()) {
      OpenWindowForTarget(url);
      return true;
    }
    return false;
  }

  if (command_id == ChromeCommand("IDC_CONTENT_CONTEXT_OPENIMAGENEWTAB") ||
      command_id ==
          ChromeCommand("IDC_CONTENT_CONTEXT_OPEN_ORIGINAL_IMAGE_NEW_TAB") ||
      command_id == ChromeCommand("IDC_CONTENT_CONTEXT_OPENAVNEWTAB")) {
    const std::string url = params->GetSourceUrl().ToString();
    if (!url.empty()) {
      OpenWindowForTarget(url);
      return true;
    }
    return false;
  }

  return false;
}

}  // namespace bitcubo
