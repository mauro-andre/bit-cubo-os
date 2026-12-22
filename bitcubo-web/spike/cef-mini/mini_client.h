#ifndef BITCUBO_WEB_MINI_CLIENT_H_
#define BITCUBO_WEB_MINI_CLIENT_H_

#include <string>

#include "include/cef_client.h"

class MiniClient : public CefClient,
                   public CefDisplayHandler,
                   public CefLifeSpanHandler,
                   public CefLoadHandler {
 public:
  MiniClient(bool app_mode, std::string app_id);
  ~MiniClient() override;

  CefRefPtr<CefDisplayHandler> GetDisplayHandler() override { return this; }
  CefRefPtr<CefLifeSpanHandler> GetLifeSpanHandler() override { return this; }
  CefRefPtr<CefLoadHandler> GetLoadHandler() override { return this; }

  void OnTitleChange(CefRefPtr<CefBrowser> browser,
                     const CefString& title) override;
  void OnAfterCreated(CefRefPtr<CefBrowser> browser) override;
  bool DoClose(CefRefPtr<CefBrowser> browser) override;
  void OnBeforeClose(CefRefPtr<CefBrowser> browser) override;
  void OnLoadError(CefRefPtr<CefBrowser> browser,
                   CefRefPtr<CefFrame> frame,
                   ErrorCode errorCode,
                   const CefString& errorText,
                   const CefString& failedUrl) override;

 private:
  const bool app_mode_;
  const std::string app_id_;
  bool is_closing_ = false;

  IMPLEMENT_REFCOUNTING(MiniClient);
};

#endif  // BITCUBO_WEB_MINI_CLIENT_H_
