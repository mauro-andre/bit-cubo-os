#include "host_ipc.h"

#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/time.h>
#include <sys/un.h>
#include <unistd.h>

#include <atomic>
#include <cerrno>
#include <cstdio>
#include <cstring>
#include <string>
#include <thread>
#include <vector>

#include "host_registry.h"
#include "host_window.h"
#include "include/cef_task.h"

namespace bitcubo {
namespace {

int g_listen_fd = -1;
std::atomic<bool> g_running{false};
std::thread g_ipc_thread;
std::string g_socket_path;

std::vector<std::string> SplitTabs(const std::string& line) {
  std::vector<std::string> fields;
  size_t start = 0;
  while (true) {
    size_t tab = line.find('\t', start);
    if (tab == std::string::npos) {
      fields.push_back(line.substr(start));
      break;
    }
    fields.push_back(line.substr(start, tab - start));
    start = tab + 1;
  }
  return fields;
}

void SendAll(int fd, const std::string& data) {
  size_t offset = 0;
  while (offset < data.size()) {
    ssize_t n = send(fd, data.data() + offset, data.size() - offset, MSG_NOSIGNAL);
    if (n <= 0) {
      if (n < 0 && errno == EINTR) continue;
      break;
    }
    offset += static_cast<size_t>(n);
  }
}

std::string HandleRequest(const std::string& line) {
  const std::vector<std::string> fields = SplitTabs(line);
  if (fields.empty() || fields[0].empty()) {
    return "ERR\tempty request\n";
  }

  const std::string& command = fields[0];
  if (command == "PING") {
    return "OK\n";
  }

  if (command == "OPEN") {
    if (fields.size() < 4) {
      return "ERR\tOPEN requires mode, app_id and url\n";
    }
    const std::string mode = fields[1];
    if (mode != "browser" && mode != "app") {
      return "ERR\tinvalid mode\n";
    }
    const bool app_mode = (mode == "app");
    const std::string requested_app_id = PercentDecode(fields[2]);
    const std::string url = PercentDecode(fields[3]);
    if (url.empty()) {
      return "ERR\tempty url\n";
    }

    auto& registry = HostRegistry::Instance();
    if (app_mode && !requested_app_id.empty()) {
      if (auto existing = registry.FindAppWindow(requested_app_id)) {
        PostFocusWindow(*existing);
        return "OK\t" + std::to_string(*existing) + "\tfocused\n";
      }
    }

    WindowInfo info;
    info.id = registry.ReserveWindowId();
    info.app_mode = app_mode;
    if (app_mode) {
      info.app_id = requested_app_id.empty() ? "bitcubo-web-app"
                                             : requested_app_id;
    } else {
      // Every browser window gets a unique app_id so the shell/taskbar can map
      // the compositor window to its logical window and current favicon.
      info.app_id = "bitcubo-web-browser-" + std::to_string(info.id);
    }
    info.url = url;
    registry.AddWindow(info);
    PostOpenWindow(info.id, app_mode, info.app_id, url);
    return "OK\t" + std::to_string(info.id) + "\n";
  }

  if (command == "LIST") {
    const auto windows = HostRegistry::Instance().Snapshot();
    std::string response;
    for (const auto& window : windows) {
      response += "WINDOW\t" + std::to_string(window.id) + "\t";
      response += window.app_mode ? "app" : "browser";
      response += "\t" + PercentEncode(window.app_id);
      response += "\t" + PercentEncode(window.url);
      response += "\t" + PercentEncode(window.title);
      response += "\t" + PercentEncode(window.favicon_path);
      response += window.loading ? "\t1\t" : "\t0\t";
      char progress_buf[32];
      std::snprintf(progress_buf, sizeof(progress_buf), "%.4f", window.progress);
      response += progress_buf;
      response += "\n";
    }
    response += "END\t" + std::to_string(windows.size()) + "\n";
    return response;
  }

  return "ERR\tunknown command\n";
}

void HandleClient(int fd) {
  std::string request;
  char buffer[4096];
  while (request.size() < 65536) {
    ssize_t n = recv(fd, buffer, sizeof(buffer), 0);
    if (n <= 0) break;
    request.append(buffer, static_cast<size_t>(n));
    if (request.find('\n') != std::string::npos) break;
  }
  const size_t newline = request.find('\n');
  if (newline != std::string::npos) {
    request.resize(newline);
  }
  if (!request.empty() && request.back() == '\r') {
    request.pop_back();
  }
  const std::string response = HandleRequest(request);
  SendAll(fd, response);
}

void IpcLoop() {
  while (g_running.load()) {
    int client_fd = accept(g_listen_fd, nullptr, nullptr);
    if (client_fd < 0) {
      if (errno == EINTR) continue;
      if (!g_running.load() || errno == EBADF || errno == EINVAL) break;
      continue;
    }
    timeval timeout{};
    timeout.tv_sec = 5;
    setsockopt(client_fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, sizeof(timeout));
    HandleClient(client_fd);
    close(client_fd);
  }
}

class OpenWindowTask : public CefTask {
 public:
  OpenWindowTask(int window_id,
                 bool app_mode,
                 std::string app_id,
                 std::string url)
      : window_id_(window_id),
        app_mode_(app_mode),
        app_id_(std::move(app_id)),
        url_(std::move(url)) {}

  void Execute() override {
    OpenHostWindow(window_id_, app_mode_, app_id_, url_);
  }

 private:
  const int window_id_;
  const bool app_mode_;
  const std::string app_id_;
  const std::string url_;
  IMPLEMENT_REFCOUNTING(OpenWindowTask);
};

class FocusWindowTask : public CefTask {
 public:
  explicit FocusWindowTask(int window_id) : window_id_(window_id) {}
  void Execute() override { FocusHostWindow(window_id_); }

 private:
  const int window_id_;
  IMPLEMENT_REFCOUNTING(FocusWindowTask);
};

}  // namespace

bool IsSocketActive(const std::string& socket_path) {
  int fd = socket(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0);
  if (fd < 0) return false;
  sockaddr_un addr{};
  addr.sun_family = AF_UNIX;
  if (socket_path.size() >= sizeof(addr.sun_path)) {
    close(fd);
    return false;
  }
  std::strncpy(addr.sun_path, socket_path.c_str(), sizeof(addr.sun_path) - 1);
  const bool active =
      (connect(fd, reinterpret_cast<sockaddr*>(&addr), sizeof(addr)) == 0);
  close(fd);
  return active;
}

bool StartHostIpc(std::string* error) {
  const std::string socket_path = DefaultSocketPath();
  if (IsSocketActive(socket_path)) {
    if (error) *error = "another host is already listening on " + socket_path;
    return false;
  }
  EnsureParentDirectory(socket_path);
  unlink(socket_path.c_str());

  int fd = socket(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0);
  if (fd < 0) {
    if (error) *error = std::string("socket: ") + std::strerror(errno);
    return false;
  }

  sockaddr_un addr{};
  addr.sun_family = AF_UNIX;
  if (socket_path.size() >= sizeof(addr.sun_path)) {
    close(fd);
    if (error) *error = "socket path too long";
    return false;
  }
  std::strncpy(addr.sun_path, socket_path.c_str(), sizeof(addr.sun_path) - 1);
  if (bind(fd, reinterpret_cast<sockaddr*>(&addr), sizeof(addr)) != 0) {
    const int saved = errno;
    close(fd);
    if (error) *error = std::string("bind: ") + std::strerror(saved);
    return false;
  }
  chmod(socket_path.c_str(), 0600);
  if (listen(fd, 16) != 0) {
    const int saved = errno;
    close(fd);
    unlink(socket_path.c_str());
    if (error) *error = std::string("listen: ") + std::strerror(saved);
    return false;
  }

  g_listen_fd = fd;
  g_socket_path = socket_path;
  g_running.store(true);
  g_ipc_thread = std::thread(IpcLoop);
  return true;
}

void StopHostIpc() {
  if (!g_running.exchange(false)) {
    return;
  }
  if (g_listen_fd >= 0) {
    shutdown(g_listen_fd, SHUT_RDWR);
    close(g_listen_fd);
    g_listen_fd = -1;
  }
  if (g_ipc_thread.joinable()) {
    g_ipc_thread.join();
  }
  if (!g_socket_path.empty()) {
    unlink(g_socket_path.c_str());
    g_socket_path.clear();
  }
}

void PostOpenWindow(int window_id,
                    bool app_mode,
                    const std::string& app_id,
                    const std::string& url) {
  CefPostTask(TID_UI, new OpenWindowTask(window_id, app_mode, app_id, url));
}

void PostFocusWindow(int window_id) {
  CefPostTask(TID_UI, new FocusWindowTask(window_id));
}

}  // namespace bitcubo
