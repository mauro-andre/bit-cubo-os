#ifndef BITCUBO_WEB_HOST_REGISTRY_H_
#define BITCUBO_WEB_HOST_REGISTRY_H_

#include <map>
#include <mutex>
#include <optional>
#include <string>
#include <vector>

namespace bitcubo {

struct WindowInfo {
  int id = 0;
  bool app_mode = false;
  std::string app_id;
  std::string url;
  std::string title;
  std::string favicon_url;
  std::string favicon_path;
  bool loading = false;
  double progress = 0.0;
};

class HostRegistry {
 public:
  static HostRegistry& Instance();

  int ReserveWindowId();
  void AddWindow(const WindowInfo& info);
  void RemoveWindow(int id);
  void SetTitle(int id, const std::string& title);
  void SetUrl(int id, const std::string& url);
  void SetFaviconUrl(int id, const std::string& url);
  void SetFaviconPath(int id, const std::string& path);
  void SetLoadingState(int id, bool loading);
  void SetLoadProgress(int id, double progress);
  std::string GetFaviconUrl(int id) const;
  std::optional<int> FindAppWindow(const std::string& app_id) const;
  std::vector<WindowInfo> Snapshot() const;

 private:
  HostRegistry() = default;

  mutable std::mutex mutex_;
  int next_id_ = 1;
  std::map<int, WindowInfo> windows_;
};

std::string PercentEncode(const std::string& input);
std::string PercentDecode(const std::string& input);
std::string UrlOrigin(const std::string& url);

std::string DefaultSocketPath();
std::string DefaultProfilePath();
std::string FaviconCacheDir();
std::string SaveFaviconPng(int window_id, const void* data, size_t size);
void RemoveFaviconFile(int window_id);
void EnsureParentDirectory(const std::string& file_path);

}  // namespace bitcubo

#endif  // BITCUBO_WEB_HOST_REGISTRY_H_
