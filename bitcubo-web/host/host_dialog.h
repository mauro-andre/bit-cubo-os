#ifndef BITCUBO_WEB_HOST_DIALOG_H_
#define BITCUBO_WEB_HOST_DIALOG_H_

#include <string>
#include <vector>

#include "include/cef_dialog_handler.h"

namespace bitcubo {

bool ShowHostFileDialog(CefRefPtr<CefBrowser> browser,
                        CefDialogHandler::FileDialogMode mode,
                        const CefString& title,
                        const CefString& default_file_path,
                        const std::vector<CefString>& accept_filters,
                        const std::vector<CefString>& accept_extensions,
                        const std::vector<CefString>& accept_descriptions,
                        CefRefPtr<CefFileDialogCallback> callback);

}  // namespace bitcubo

#endif  // BITCUBO_WEB_HOST_DIALOG_H_
