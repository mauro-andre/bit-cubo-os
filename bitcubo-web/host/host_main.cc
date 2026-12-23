#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <filesystem>
#include <string>

#include "host_app.h"
#include "host_ipc.h"
#include "host_registry.h"
#include "include/base/cef_compiler_specific.h"
#include "include/base/cef_logging.h"
#include "include/cef_app.h"
#include "include/cef_command_line.h"

namespace {

bool NoSandboxRequested(int argc, char* argv[]) {
  for (int i = 1; i < argc; ++i) {
    if (std::strcmp(argv[i], "--no-sandbox") == 0) {
      return true;
    }
  }
  const char* env = std::getenv("BITCUBO_WEB_NO_SANDBOX");
  return env && *env;
}

}  // namespace

NO_STACK_PROTECTOR
int main(int argc, char* argv[]) {
  CefMainArgs main_args(argc, argv);
  int exit_code = CefExecuteProcess(main_args, nullptr, nullptr);
  if (exit_code >= 0) {
    return exit_code;
  }

  const std::string profile_path = bitcubo::DefaultProfilePath();
  std::error_code ec;
  std::filesystem::create_directories(profile_path, ec);

  CefSettings settings;
  settings.no_sandbox = NoSandboxRequested(argc, argv);
  CefString(&settings.root_cache_path) = profile_path;
  CefString(&settings.cache_path) = profile_path + "/cache";

  const std::string socket_path = bitcubo::DefaultSocketPath();
  if (bitcubo::IsSocketActive(socket_path)) {
    std::fprintf(stderr,
                 "bitcubo-web-host: another host is already running (%s)\n",
                 socket_path.c_str());
    return 1;
  }

  CefRefPtr<bitcubo::HostApp> app(new bitcubo::HostApp);

  if (!CefInitialize(main_args, settings, app.get(), nullptr)) {
    return CefGetExitCode();
  }

  CefRunMessageLoop();
  bitcubo::StopHostIpc();
  CefShutdown();
  return 0;
}
