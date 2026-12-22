#ifndef BITCUBO_WEB_HOST_IPC_H_
#define BITCUBO_WEB_HOST_IPC_H_

#include <string>

namespace bitcubo {

bool IsSocketActive(const std::string& socket_path);
bool StartHostIpc(std::string* error);
void StopHostIpc();

void PostOpenWindow(int window_id,
                    bool app_mode,
                    const std::string& app_id,
                    const std::string& url);
void PostFocusWindow(int window_id);

}  // namespace bitcubo

#endif  // BITCUBO_WEB_HOST_IPC_H_
