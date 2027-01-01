#include <fcntl.h>
#include <sys/file.h>
#include <unistd.h>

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
  // Instância única: segura um flock durante toda a vida do processo para que
  // dois hosts nunca abram o mesmo perfil CEF (em corrida com o CLI antigo ou
  // lançamento manual). O lock é liberado automaticamente pelo kernel na saída.
  const std::string lock_path = socket_path + ".lock";
  std::error_code lock_ec;
  std::filesystem::create_directories(
      std::filesystem::path(lock_path).parent_path(), lock_ec);
  int lock_fd = open(lock_path.c_str(), O_CREAT | O_RDWR | O_CLOEXEC, 0600);
  if (lock_fd < 0) {
    std::fprintf(stderr, "bitcubo-web-host: cannot open lock %s\n",
                 lock_path.c_str());
    return 1;
  }
  if (flock(lock_fd, LOCK_EX | LOCK_NB) != 0) {
    std::fprintf(stderr,
                 "bitcubo-web-host: another host is already running (%s)\n",
                 socket_path.c_str());
    close(lock_fd);
    return 1;
  }

  if (bitcubo::IsSocketActive(socket_path)) {
    std::fprintf(stderr,
                 "bitcubo-web-host: another host is already running (%s)\n",
                 socket_path.c_str());
    close(lock_fd);
    return 1;
  }

  CefRefPtr<bitcubo::HostApp> app(new bitcubo::HostApp);

  if (!CefInitialize(main_args, settings, app.get(), nullptr)) {
    close(lock_fd);
    return CefGetExitCode();
  }

  if (!app->IpcFailed()) {
    CefRunMessageLoop();
  }
  bitcubo::StopHostIpc();
  CefShutdown();
  close(lock_fd);
  return app->IpcFailed() ? 1 : 0;
}
