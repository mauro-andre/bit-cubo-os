#include "mini_client.h"

#include <atomic>

#include "include/base/cef_logging.h"
#include "include/cef_app.h"
#include "include/views/cef_browser_view.h"
#include "include/views/cef_window.h"
#include "include/wrapper/cef_helpers.h"

namespace {
std::atomic<int> g_open_browsers{0};
}

MiniClient::MiniClient(bool app_mode, std::string app_id)
    : app_mode_(app_mode), app_id_(std::move(app_id)) {}

MiniClient::~MiniClient() = default;

void MiniClient::OnTitleChange(CefRefPtr<CefBrowser> browser,
                               const CefString& title) {
  CEF_REQUIRE_UI_THREAD();
  LOG(INFO) << "[mini] title app_id=" << app_id_
            << " url=" << browser->GetMainFrame()->GetURL().ToString()
            << " title=" << title.ToString();
  if (auto browser_view = CefBrowserView::GetForBrowser(browser)) {
    if (auto window = browser_view->GetWindow()) {
      window->SetTitle(title);
    }
  }
}

void MiniClient::OnAfterCreated(CefRefPtr<CefBrowser> browser) {
  CEF_REQUIRE_UI_THREAD();
  g_open_browsers.fetch_add(1);
  VLOG(1) << "[mini] browser created app_id=" << app_id_
          << " app_mode=" << (app_mode_ ? "1" : "0");
}

bool MiniClient::DoClose(CefRefPtr<CefBrowser> browser) {
  CEF_REQUIRE_UI_THREAD();
  if (g_open_browsers.load() == 1) {
    is_closing_ = true;
  }
  return false;
}

void MiniClient::OnBeforeClose(CefRefPtr<CefBrowser> browser) {
  CEF_REQUIRE_UI_THREAD();
  if (g_open_browsers.fetch_sub(1) == 1) {
    CefQuitMessageLoop();
  }
}

void MiniClient::OnLoadError(CefRefPtr<CefBrowser> browser,
                             CefRefPtr<CefFrame> frame,
                             ErrorCode errorCode,
                             const CefString& errorText,
                             const CefString& failedUrl) {
  CEF_REQUIRE_UI_THREAD();
  LOG(WARNING) << "[mini] load error url=" << failedUrl.ToString()
               << " code=" << errorCode << " text=" << errorText.ToString();
}
