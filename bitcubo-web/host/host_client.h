#ifndef BITCUBO_WEB_HOST_CLIENT_H_
#define BITCUBO_WEB_HOST_CLIENT_H_

#include <map>
#include <string>
#include <vector>

#include "include/cef_client.h"

namespace bitcubo {

class HostClient : public CefClient,
                   public CefCommandHandler,
                   public CefContextMenuHandler,
                   public CefDialogHandler,
                   public CefDisplayHandler,
                   public CefLifeSpanHandler,
                   public CefLoadHandler,
                   public CefRequestHandler {
 public:
  HostClient(int window_id,
             bool app_mode,
             std::string app_id,
             bool toolbar_enabled,
             bool floating_popup,
             std::string app_origin);
  ~HostClient() override;

  CefRefPtr<CefCommandHandler> GetCommandHandler() override { return this; }
  CefRefPtr<CefContextMenuHandler> GetContextMenuHandler() override {
    return this;
  }
  CefRefPtr<CefDialogHandler> GetDialogHandler() override { return this; }
  CefRefPtr<CefDisplayHandler> GetDisplayHandler() override { return this; }
  CefRefPtr<CefLifeSpanHandler> GetLifeSpanHandler() override { return this; }
  CefRefPtr<CefLoadHandler> GetLoadHandler() override { return this; }
  CefRefPtr<CefRequestHandler> GetRequestHandler() override { return this; }

  bool OnFileDialog(
      CefRefPtr<CefBrowser> browser,
      CefDialogHandler::FileDialogMode mode,
      const CefString& title,
      const CefString& default_file_path,
      const std::vector<CefString>& accept_filters,
      const std::vector<CefString>& accept_extensions,
      const std::vector<CefString>& accept_descriptions,
      CefRefPtr<CefFileDialogCallback> callback) override;

  bool OnOpenURLFromTab(
      CefRefPtr<CefBrowser> browser,
      CefRefPtr<CefFrame> frame,
      const CefString& target_url,
      CefRequestHandler::WindowOpenDisposition target_disposition,
      bool user_gesture) override;

  void OnTitleChange(CefRefPtr<CefBrowser> browser,
                     const CefString& title) override;
  void OnAddressChange(CefRefPtr<CefBrowser> browser,
                       CefRefPtr<CefFrame> frame,
                       const CefString& url) override;
  void OnFaviconURLChange(
      CefRefPtr<CefBrowser> browser,
      const std::vector<CefString>& icon_urls) override;
  void OnLoadingProgressChange(CefRefPtr<CefBrowser> browser,
                               double progress) override;

  void OnAfterCreated(CefRefPtr<CefBrowser> browser) override;
  bool DoClose(CefRefPtr<CefBrowser> browser) override;
  void OnBeforeClose(CefRefPtr<CefBrowser> browser) override;

  bool OnBeforePopup(
      CefRefPtr<CefBrowser> browser,
      CefRefPtr<CefFrame> frame,
      int popup_id,
      const CefString& target_url,
      const CefString& target_frame_name,
      CefLifeSpanHandler::WindowOpenDisposition target_disposition,
      bool user_gesture,
      const CefPopupFeatures& popup_features,
      CefWindowInfo& window_info,
      CefRefPtr<CefClient>& client,
      CefBrowserSettings& settings,
      CefRefPtr<CefDictionaryValue>& extra_info,
      bool* no_javascript_access) override;

  int window_id() const { return window_id_; }
  bool app_mode() const { return app_mode_; }
  const std::string& app_id() const { return app_id_; }
  bool toolbar_enabled() const { return toolbar_enabled_; }
  bool floating_popup() const { return floating_popup_; }
  const std::string& app_origin() const { return app_origin_; }

  void OnBeforePopupAborted(CefRefPtr<CefBrowser> browser,
                            int popup_id) override;

  void OnLoadingStateChange(CefRefPtr<CefBrowser> browser,
                            bool isLoading,
                            bool canGoBack,
                            bool canGoForward) override;
  void OnLoadStart(CefRefPtr<CefBrowser> browser,
                   CefRefPtr<CefFrame> frame,
                   TransitionType transition_type) override;
  void OnLoadError(CefRefPtr<CefBrowser> browser,
                   CefRefPtr<CefFrame> frame,
                   ErrorCode errorCode,
                   const CefString& errorText,
                   const CefString& failedUrl) override;

  bool OnChromeCommand(CefRefPtr<CefBrowser> browser,
                       int command_id,
                       cef_window_open_disposition_t disposition) override;
  bool IsChromeAppMenuItemVisible(CefRefPtr<CefBrowser> browser,
                                  int command_id) override;

  void OnBeforeContextMenu(CefRefPtr<CefBrowser> browser,
                           CefRefPtr<CefFrame> frame,
                           CefRefPtr<CefContextMenuParams> params,
                           CefRefPtr<CefMenuModel> model) override;

  bool OnContextMenuCommand(CefRefPtr<CefBrowser> browser,
                            CefRefPtr<CefFrame> frame,
                            CefRefPtr<CefContextMenuParams> params,
                            int command_id,
                            CefContextMenuHandler::EventFlags event_flags) override;

 private:
  void OpenWindowForTarget(const std::string& url);

  const int window_id_;
  const bool app_mode_;
  const std::string app_id_;
  const std::string app_origin_;
  const bool toolbar_enabled_;
  const bool floating_popup_;
  bool is_closing_ = false;
  std::map<int, int> pending_popup_windows_;

  IMPLEMENT_REFCOUNTING(HostClient);
};

}  // namespace bitcubo

#endif  // BITCUBO_WEB_HOST_CLIENT_H_
