#include "host_client.h"

#include <atomic>

#include "host_registry.h"
#include "include/base/cef_logging.h"
#include "include/cef_app.h"
#include "include/views/cef_browser_view.h"
#include "include/views/cef_window.h"
#include "include/wrapper/cef_helpers.h"

namespace bitcubo {
namespace {
std::atomic<int> g_open_browsers{0};
}

HostClient::HostClient(int window_id, bool app_mode, std::string app_id)
    : window_id_(window_id), app_mode_(app_mode), app_id_(std::move(app_id)) {}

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

}  // namespace bitcubo
