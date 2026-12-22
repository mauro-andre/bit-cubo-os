#include "host_registry.h"

#include <cctype>
#include <cstdio>
#include <cstdlib>
#include <filesystem>
#include <unistd.h>

namespace bitcubo {
namespace {

std::string GetEnvOrEmpty(const char* name) {
  const char* value = std::getenv(name);
  return value && *value ? std::string(value) : std::string();
}

bool IsHexDigit(char c) {
  return (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f') ||
         (c >= 'A' && c <= 'F');
}

int HexValue(char c) {
  if (c >= '0' && c <= '9') return c - '0';
  if (c >= 'a' && c <= 'f') return c - 'a' + 10;
  return c - 'A' + 10;
}

}  // namespace

HostRegistry& HostRegistry::Instance() {
  static HostRegistry instance;
  return instance;
}

int HostRegistry::ReserveWindowId() {
  std::lock_guard<std::mutex> lock(mutex_);
  return next_id_++;
}

void HostRegistry::AddWindow(const WindowInfo& info) {
  std::lock_guard<std::mutex> lock(mutex_);
  windows_[info.id] = info;
}

void HostRegistry::RemoveWindow(int id) {
  std::lock_guard<std::mutex> lock(mutex_);
  windows_.erase(id);
}

void HostRegistry::SetTitle(int id, const std::string& title) {
  std::lock_guard<std::mutex> lock(mutex_);
  auto it = windows_.find(id);
  if (it != windows_.end()) {
    it->second.title = title;
  }
}

void HostRegistry::SetUrl(int id, const std::string& url) {
  std::lock_guard<std::mutex> lock(mutex_);
  auto it = windows_.find(id);
  if (it != windows_.end()) {
    it->second.url = url;
  }
}

std::optional<int> HostRegistry::FindAppWindow(const std::string& app_id) const {
  std::lock_guard<std::mutex> lock(mutex_);
  for (const auto& entry : windows_) {
    if (entry.second.app_mode && entry.second.app_id == app_id) {
      return entry.first;
    }
  }
  return std::nullopt;
}

std::vector<WindowInfo> HostRegistry::Snapshot() const {
  std::lock_guard<std::mutex> lock(mutex_);
  std::vector<WindowInfo> result;
  result.reserve(windows_.size());
  for (const auto& entry : windows_) {
    result.push_back(entry.second);
  }
  return result;
}

std::string PercentEncode(const std::string& input) {
  static const char kHex[] = "0123456789ABCDEF";
  std::string out;
  out.reserve(input.size());
  for (unsigned char c : input) {
    if (std::isalnum(c) || c == '-' || c == '_' || c == '.' || c == '~') {
      out.push_back(static_cast<char>(c));
    } else {
      out.push_back('%');
      out.push_back(kHex[c >> 4]);
      out.push_back(kHex[c & 0x0F]);
    }
  }
  return out;
}

std::string PercentDecode(const std::string& input) {
  std::string out;
  out.reserve(input.size());
  for (size_t i = 0; i < input.size(); ++i) {
    if (input[i] == '%' && i + 2 < input.size() &&
        IsHexDigit(input[i + 1]) && IsHexDigit(input[i + 2])) {
      out.push_back(
          static_cast<char>((HexValue(input[i + 1]) << 4) | HexValue(input[i + 2])));
      i += 2;
    } else {
      out.push_back(input[i]);
    }
  }
  return out;
}

std::string DefaultSocketPath() {
  const std::string override_path = GetEnvOrEmpty("BITCUBO_WEB_SOCKET");
  if (!override_path.empty()) {
    return override_path;
  }
  std::string runtime_dir = GetEnvOrEmpty("XDG_RUNTIME_DIR");
  if (runtime_dir.empty()) {
    runtime_dir = "/tmp/bitcubo-web-" + std::to_string(getuid());
  }
  return runtime_dir + "/bitcubo-web/host.sock";
}

std::string DefaultProfilePath() {
  const std::string override_path = GetEnvOrEmpty("BITCUBO_WEB_PROFILE");
  if (!override_path.empty()) {
    return override_path;
  }
  std::string data_home = GetEnvOrEmpty("XDG_DATA_HOME");
  if (data_home.empty()) {
    const std::string home = GetEnvOrEmpty("HOME");
    data_home = home + "/.local/share";
  }
  return data_home + "/bit-cubo/web/profile";
}

void EnsureParentDirectory(const std::string& file_path) {
  std::error_code ec;
  std::filesystem::path parent = std::filesystem::path(file_path).parent_path();
  if (!parent.empty()) {
    std::filesystem::create_directories(parent, ec);
  }
}

}  // namespace bitcubo
