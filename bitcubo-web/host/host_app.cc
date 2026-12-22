#include "host_app.h"

#include <string>

#include "host_ipc.h"
#include "host_registry.h"
#include "host_window.h"
#include "include/base/cef_logging.h"
#include "include/cef_command_line.h"
#include "include/wrapper/cef_helpers.h"

namespace bitcubo {

HostApp::HostApp() = default;

void HostApp::OnContextInitialized() {
  CEF_REQUIRE_UI_THREAD();

  std::string error;
  if (!StartHostIpc(&error)) {
    LOG(ERROR) << "[bitcubo-web] failed to start IPC server: " << error;
    return;
  }

  CefRefPtr<CefCommandLine> command_line =
      CefCommandLine::GetGlobalCommandLine();
  std::string url = command_line->GetSwitchValue("url").ToString();
  if (url.empty()) {
    return;
  }

  const bool app_mode = command_line->HasSwitch("app-mode");
  std::string app_id = command_line->GetSwitchValue("app-id").ToString();
  if (app_id.empty()) {
    app_id = app_mode ? "bitcubo-web-app" : "bitcubo-web-browser";
  }

  WindowInfo info;
  info.id = HostRegistry::Instance().ReserveWindowId();
  info.app_mode = app_mode;
  info.app_id = app_id;
  info.url = url;
  HostRegistry::Instance().AddWindow(info);

  OpenHostWindow(info.id, app_mode, app_id, url);
}

}  // namespace bitcubo
