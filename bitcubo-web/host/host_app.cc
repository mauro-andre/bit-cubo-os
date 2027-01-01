#include "host_app.h"

#include <string>

#include "host_ipc.h"
#include "host_registry.h"
#include "host_window.h"
#include "include/base/cef_logging.h"
#include "include/cef_command_line.h"
#include "include/cef_task.h"
#include "include/wrapper/cef_helpers.h"

namespace bitcubo {
namespace {

class QuitHostTask : public CefTask {
 public:
  void Execute() override { CefQuitMessageLoop(); }
  IMPLEMENT_REFCOUNTING(QuitHostTask);
};

}  // namespace

HostApp::HostApp() = default;

void HostApp::OnContextInitialized() {
  CEF_REQUIRE_UI_THREAD();

  std::string error;
  if (!StartHostIpc(&error)) {
    LOG(ERROR) << "[bitcubo-web] failed to start IPC server: " << error;
    ipc_failed_.store(true);
    // Sem IPC não há como abrir janelas: sai em vez de ficar vivo em segundo
    // plano segurando o perfil CEF (o que causaria "Profile error" no próximo
    // lançamento).
    CefPostTask(TID_UI, new QuitHostTask());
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

  WindowInfo info;
  info.id = HostRegistry::Instance().ReserveWindowId();
  info.app_mode = app_mode;
  if (app_mode) {
    info.app_id = app_id.empty() ? "bitcubo-web-app" : app_id;
  } else {
    info.app_id = "bitcubo-web-browser-" + std::to_string(info.id);
  }
  info.url = url;
  HostRegistry::Instance().AddWindow(info);

  OpenHostWindow(info.id, app_mode, info.app_id, url);
}

}  // namespace bitcubo
