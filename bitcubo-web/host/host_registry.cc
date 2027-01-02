#include "host_registry.h"

#include <atomic>
#include <cctype>
#include <cstdio>
#include <cstdlib>
#include <filesystem>
#include <fstream>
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
  if (it != windows_.end() && it->second.url != url) {
    it->second.url = url;
    it->second.favicon_url.clear();
    it->second.favicon_path.clear();
  }
}

void HostRegistry::SetFaviconUrl(int id, const std::string& url) {
  std::lock_guard<std::mutex> lock(mutex_);
  auto it = windows_.find(id);
  if (it != windows_.end()) {
    it->second.favicon_url = url;
    if (url.empty()) {
      it->second.favicon_path.clear();
    }
  }
}

void HostRegistry::SetFaviconPath(int id, const std::string& path) {
  std::string old_path;
  {
    std::lock_guard<std::mutex> lock(mutex_);
    auto it = windows_.find(id);
    if (it == windows_.end()) {
      return;
    }
    old_path = it->second.favicon_path;
    it->second.favicon_path = path;
  }
  if (!old_path.empty() && old_path != path) {
    std::error_code ec;
    std::filesystem::remove(old_path, ec);
  }
}

void HostRegistry::SetLoadingState(int id, bool loading) {
  std::lock_guard<std::mutex> lock(mutex_);
  auto it = windows_.find(id);
  if (it == windows_.end()) {
    return;
  }
  if (it->second.loading == loading) {
    return;
  }
  it->second.loading = loading;
  it->second.progress = loading ? 0.0 : 1.0;
}

void HostRegistry::SetLoadProgress(int id, double progress) {
  if (!(progress >= 0.0)) {
    progress = 0.0;
  }
  if (progress > 1.0) {
    progress = 1.0;
  }
  std::lock_guard<std::mutex> lock(mutex_);
  auto it = windows_.find(id);
  if (it != windows_.end()) {
    it->second.progress = progress;
  }
}

std::string HostRegistry::GetFaviconUrl(int id) const {
  std::lock_guard<std::mutex> lock(mutex_);
  auto it = windows_.find(id);
  return it == windows_.end() ? std::string() : it->second.favicon_url;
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

std::string UrlOrigin(const std::string& url) {
  const size_t scheme_end = url.find("://");
  if (scheme_end == std::string::npos || scheme_end == 0) {
    return {};
  }
  std::string scheme = url.substr(0, scheme_end);
  for (char& c : scheme) {
    c = static_cast<char>(std::tolower(static_cast<unsigned char>(c)));
  }
  if (scheme != "http" && scheme != "https") {
    return {};
  }
  const size_t authority_start = scheme_end + 3;
  size_t authority_end = url.find_first_of("/?#", authority_start);
  if (authority_end == std::string::npos) {
    authority_end = url.size();
  }
  std::string authority = url.substr(authority_start, authority_end - authority_start);
  const size_t at = authority.rfind('@');
  if (at != std::string::npos) {
    authority.erase(0, at + 1);
  }
  if (authority.empty()) {
    return {};
  }

  std::string host;
  std::string port;
  if (authority.front() == '[') {
    const size_t close = authority.find(']');
    if (close == std::string::npos) {
      return {};
    }
    host = authority.substr(0, close + 1);
    if (close + 1 < authority.size() && authority[close + 1] == ':') {
      port = authority.substr(close + 2);
    }
  } else {
    const size_t colon = authority.rfind(':');
    if (colon != std::string::npos &&
        authority.find(':') == colon) {
      host = authority.substr(0, colon);
      port = authority.substr(colon + 1);
    } else {
      host = authority;
    }
  }
  if (host.empty()) {
    return {};
  }
  for (char& c : host) {
    c = static_cast<char>(std::tolower(static_cast<unsigned char>(c)));
  }
  if (!port.empty()) {
    bool numeric = true;
    for (char c : port) {
      if (!std::isdigit(static_cast<unsigned char>(c))) {
        numeric = false;
        break;
      }
    }
    if (!numeric) {
      port.clear();
    }
  }
  while (port.size() > 1 && port.front() == '0') {
    port.erase(port.begin());
  }
  if ((scheme == "http" && port == "80") ||
      (scheme == "https" && port == "443")) {
    port.clear();
  }
  std::string origin = scheme + "://" + host;
  if (!port.empty()) {
    origin += ":" + port;
  }
  return origin;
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

std::string FaviconCacheDir() {
  const std::string override_dir = GetEnvOrEmpty("BITCUBO_WEB_FAVICON_DIR");
  if (!override_dir.empty()) {
    return override_dir;
  }
  std::string cache_home = GetEnvOrEmpty("XDG_CACHE_HOME");
  if (cache_home.empty()) {
    cache_home = GetEnvOrEmpty("HOME") + "/.cache";
  }
  return cache_home + "/bit-cubo/web/favicons";
}

std::string SaveFaviconPng(int window_id, const void* data, size_t size) {
  if (!data || size == 0) {
    return std::string();
  }
  static std::atomic<unsigned long> next_seq{1};
  const unsigned long seq = next_seq.fetch_add(1);
  const std::string path = FaviconCacheDir() + "/window-" +
                           std::to_string(window_id) + "-" +
                           std::to_string(seq) + ".png";
  EnsureParentDirectory(path);
  const std::string tmp = path + ".tmp";
  {
    std::ofstream out(tmp, std::ios::binary | std::ios::trunc);
    if (!out) {
      return std::string();
    }
    out.write(static_cast<const char*>(data), static_cast<std::streamsize>(size));
    if (!out.good()) {
      return std::string();
    }
  }
  std::error_code ec;
  std::filesystem::rename(tmp, path, ec);
  if (ec) {
    std::filesystem::remove(tmp, ec);
    return std::string();
  }
  return path;
}

void RemoveFaviconFile(int window_id) {
  std::error_code ec;
  const std::string dir = FaviconCacheDir();
  std::filesystem::directory_iterator it(dir, ec);
  if (ec) {
    return;
  }
  const std::string prefix = "window-" + std::to_string(window_id) + "-";
  for (const auto& entry : it) {
    if (!entry.is_regular_file(ec)) {
      continue;
    }
    const std::string name = entry.path().filename().string();
    if (name.rfind(prefix, 0) == 0 && name.size() > 4 &&
        name.compare(name.size() - 4, 4, ".png") == 0) {
      std::filesystem::remove(entry.path(), ec);
    }
  }
}

}  // namespace bitcubo
