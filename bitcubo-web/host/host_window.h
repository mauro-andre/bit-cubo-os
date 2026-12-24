#ifndef BITCUBO_WEB_HOST_WINDOW_H_
#define BITCUBO_WEB_HOST_WINDOW_H_

#include <string>

namespace bitcubo {

void OpenHostWindow(int window_id,
                    bool app_mode,
                    const std::string& app_id,
                    const std::string& url);
void OpenBrowserWindow(const std::string& url);
void OpenAppWindow(const std::string& app_id, const std::string& url);
void OpenSiteAppWindow(const std::string& url);
void FocusHostWindow(int window_id);

}  // namespace bitcubo

#endif  // BITCUBO_WEB_HOST_WINDOW_H_
