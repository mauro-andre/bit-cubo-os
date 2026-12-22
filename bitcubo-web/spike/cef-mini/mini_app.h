#ifndef BITCUBO_WEB_MINI_APP_H_
#define BITCUBO_WEB_MINI_APP_H_

#include "include/cef_app.h"

class MiniApp : public CefApp, public CefBrowserProcessHandler {
 public:
  MiniApp();

  CefRefPtr<CefBrowserProcessHandler> GetBrowserProcessHandler() override {
    return this;
  }

  void OnContextInitialized() override;

 private:
  IMPLEMENT_REFCOUNTING(MiniApp);
};

#endif  // BITCUBO_WEB_MINI_APP_H_
