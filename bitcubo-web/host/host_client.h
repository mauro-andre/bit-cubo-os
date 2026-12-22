#ifndef BITCUBO_WEB_HOST_CLIENT_H_
#define BITCUBO_WEB_HOST_CLIENT_H_

#include <string>

#include "include/cef_client.h"

namespace bitcubo {

class HostClient : public CefClient,
                   public CefDisplayHandler,
                   public CefLifeSpanHandler,
                   public CefLoadHandler {
 public:
  HostClient(int window_id, bool app_mode, std::string app_id);
  ~HostClient() override;

  CefRefPtr<CefDisplayHandler> GetDisplayHandler() override { return this; }
  CefRefPtr<CefLifeSpanHandler> GetLifeSpanHandler() override { return this; }
  CefRefPtr<CefLoadHandler> GetLoadHandler() override { return this; }

  void OnTitleChange(CefRefPtr<CefBrowser> browser,
                     const CefString& title) override;
  void OnAddressChange(CefRefPtr<CefBrowser> browser,
                       CefRefPtr<CefFrame> frame,
                       const CefString& url) override;

  void OnAfterCreated(CefRefPtr<CefBrowser> browser) override;
  bool DoClose(CefRefPtr<CefBrowser> browser) override;
  void OnBeforeClose(CefRefPtr<CefBrowser> browser) override;

  void OnLoadError(CefRefPtr<CefBrowser> browser,
                   CefRefPtr<CefFrame> frame,
                   ErrorCode errorCode,
                   const CefString& errorText,
                   const CefString& failedUrl) override;

 private:
  const int window_id_;
  const bool app_mode_;
  const std::string app_id_;
  bool is_closing_ = false;

  IMPLEMENT_REFCOUNTING(HostClient);
};

}  // namespace bitcubo

#endif  // BITCUBO_WEB_HOST_CLIENT_H_
