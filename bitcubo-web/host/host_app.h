#ifndef BITCUBO_WEB_HOST_APP_H_
#define BITCUBO_WEB_HOST_APP_H_

#include "include/cef_app.h"

namespace bitcubo {

class HostApp : public CefApp, public CefBrowserProcessHandler {
 public:
  HostApp();

  CefRefPtr<CefBrowserProcessHandler> GetBrowserProcessHandler() override {
    return this;
  }

  void OnContextInitialized() override;

 private:
  IMPLEMENT_REFCOUNTING(HostApp);
};

}  // namespace bitcubo

#endif  // BITCUBO_WEB_HOST_APP_H_
