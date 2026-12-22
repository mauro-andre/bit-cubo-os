#include <cstdlib>
#include <string>

#include "include/cef_app.h"
#include "include/cef_command_line.h"
#include "mini_app.h"

int main(int argc, char* argv[]) {
  CefMainArgs main_args(argc, argv);
  int exit_code = CefExecuteProcess(main_args, nullptr, nullptr);
  if (exit_code >= 0) {
    return exit_code;
  }

  CefSettings settings;
  settings.no_sandbox = true;
  const char* root = std::getenv("BITCUBO_WEB_CEF_ROOT");
  const std::string cache_root =
      root && *root ? std::string(root) : std::string("/tmp/bitcubo-web-spike/cef");
  CefString(&settings.root_cache_path) = cache_root;
  CefString(&settings.cache_path) = cache_root + "/cache";

  CefRefPtr<MiniApp> app(new MiniApp);
  if (!CefInitialize(main_args, settings, app.get(), nullptr)) {
    return CefGetExitCode();
  }
  CefRunMessageLoop();
  CefShutdown();
  return 0;
}
