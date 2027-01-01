#ifndef BITCUBO_WEB_HOST_APP_H_
#define BITCUBO_WEB_HOST_APP_H_

#include <atomic>

#include "include/cef_app.h"

namespace bitcubo {

class HostApp : public CefApp, public CefBrowserProcessHandler {
 public:
  HostApp();

  CefRefPtr<CefBrowserProcessHandler> GetBrowserProcessHandler() override {
    return this;
  }

  void OnContextInitialized() override;

  bool IpcFailed() const { return ipc_failed_.load(); }

 private:
  std::atomic<bool> ipc_failed_{false};
  IMPLEMENT_REFCOUNTING(HostApp);
};

}  // namespace bitcubo

#endif  // BITCUBO_WEB_HOST_APP_H_
