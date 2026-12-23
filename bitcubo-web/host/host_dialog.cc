#include "host_dialog.h"

#include <gtk/gtk.h>

#include <filesystem>
#include <string>
#include <vector>

#include "include/base/cef_logging.h"
#include "include/cef_parser.h"

namespace bitcubo {
namespace {

std::vector<std::string> SplitSemicolons(const std::string& value) {
  std::vector<std::string> out;
  size_t start = 0;
  while (start <= value.size()) {
    const size_t pos = value.find(';', start);
    if (pos == std::string::npos) {
      const std::string item = value.substr(start);
      if (!item.empty()) out.push_back(item);
      break;
    }
    const std::string item = value.substr(start, pos - start);
    if (!item.empty()) out.push_back(item);
    start = pos + 1;
  }
  return out;
}

void AddFileFilters(GtkFileChooser* chooser,
                    const std::vector<CefString>& accept_filters,
                    const std::vector<CefString>& accept_extensions,
                    const std::vector<CefString>& accept_descriptions) {
  bool added = false;
  for (size_t i = 0; i < accept_filters.size(); ++i) {
    const std::string filter = accept_filters[i].ToString();
    if (filter.empty()) {
      continue;
    }
    std::vector<std::string> extensions;
    if (i < accept_extensions.size()) {
      extensions = SplitSemicolons(accept_extensions[i].ToString());
    }
    if (extensions.empty()) {
      if (filter[0] == '.') {
        extensions.push_back(filter);
      } else {
        std::vector<CefString> mime_extensions;
        CefGetExtensionsForMimeType(filter, mime_extensions);
        for (const auto& ext : mime_extensions) {
          extensions.push_back("." + ext.ToString());
        }
      }
    }
    if (extensions.empty()) {
      continue;
    }
    GtkFileFilter* gtk_filter = gtk_file_filter_new();
    std::string patterns;
    for (const auto& ext : extensions) {
      const std::string pattern = "*" + ext;
      gtk_file_filter_add_pattern(gtk_filter, pattern.c_str());
      if (!patterns.empty()) patterns += ";";
      patterns += pattern;
    }
    std::string description =
        i < accept_descriptions.size() ? accept_descriptions[i].ToString() : "";
    if (description.empty()) {
      description = patterns;
    } else {
      description += " (" + patterns + ")";
    }
    gtk_file_filter_set_name(gtk_filter, description.c_str());
    gtk_file_chooser_add_filter(chooser, gtk_filter);
    added = true;
  }
  if (added) {
    GtkFileFilter* all = gtk_file_filter_new();
    gtk_file_filter_add_pattern(all, "*");
    gtk_file_filter_set_name(all, "All Files (*)");
    gtk_file_chooser_add_filter(chooser, all);
  }
}

}  // namespace

bool ShowHostFileDialog(CefRefPtr<CefBrowser> browser,
                        CefDialogHandler::FileDialogMode mode,
                        const CefString& title,
                        const CefString& default_file_path,
                        const std::vector<CefString>& accept_filters,
                        const std::vector<CefString>& accept_extensions,
                        const std::vector<CefString>& accept_descriptions,
                        CefRefPtr<CefFileDialogCallback> callback) {
  static const bool gtk_ready = gtk_init_check(nullptr, nullptr);
  if (!gtk_ready) {
    LOG(ERROR) << "[bitcubo-web] GTK init failed for file dialog";
    if (callback) callback->Cancel();
    return true;
  }

  GtkFileChooserAction action = GTK_FILE_CHOOSER_ACTION_OPEN;
  const char* accept_label = "_Open";
  bool multiple = false;
  switch (mode) {
    case FILE_DIALOG_OPEN:
      action = GTK_FILE_CHOOSER_ACTION_OPEN;
      break;
    case FILE_DIALOG_OPEN_MULTIPLE:
      action = GTK_FILE_CHOOSER_ACTION_OPEN;
      multiple = true;
      break;
    case FILE_DIALOG_OPEN_FOLDER:
      action = GTK_FILE_CHOOSER_ACTION_SELECT_FOLDER;
      break;
    case FILE_DIALOG_SAVE:
      action = GTK_FILE_CHOOSER_ACTION_SAVE;
      accept_label = "_Save";
      break;
    default:
      if (callback) callback->Cancel();
      return true;
  }

  std::string title_str = title.ToString();
  if (title_str.empty()) {
    title_str = mode == FILE_DIALOG_SAVE ? "Save File" : "Open File";
  }

  GtkFileChooserNative* native = gtk_file_chooser_native_new(
      title_str.c_str(), nullptr, action, accept_label, "_Cancel");
  GtkFileChooser* chooser = GTK_FILE_CHOOSER(native);
  if (multiple) {
    gtk_file_chooser_set_select_multiple(chooser, TRUE);
  }

  const std::string default_path = default_file_path.ToString();
  if (!default_path.empty()) {
    std::error_code ec;
    const std::filesystem::path path(default_path);
    if (std::filesystem::is_directory(path, ec)) {
      gtk_file_chooser_set_current_folder(chooser, default_path.c_str());
    } else if (mode == FILE_DIALOG_SAVE) {
      if (std::filesystem::exists(path, ec)) {
        gtk_file_chooser_set_filename(chooser, default_path.c_str());
      } else {
        gtk_file_chooser_set_current_name(
            chooser, path.filename().string().c_str());
      }
    } else if (std::filesystem::exists(path, ec)) {
      gtk_file_chooser_set_filename(chooser, default_path.c_str());
    }
  }

  AddFileFilters(chooser, accept_filters, accept_extensions,
                 accept_descriptions);

  std::vector<CefString> files;
  const gint response = gtk_native_dialog_run(GTK_NATIVE_DIALOG(native));
  if (response == GTK_RESPONSE_ACCEPT) {
    if (multiple) {
      GSList* filenames = gtk_file_chooser_get_filenames(chooser);
      for (GSList* item = filenames; item != nullptr; item = item->next) {
        files.emplace_back(static_cast<const char*>(item->data));
        g_free(item->data);
      }
      if (filenames) g_slist_free(filenames);
    } else {
      char* filename = gtk_file_chooser_get_filename(chooser);
      if (filename) {
        files.emplace_back(filename);
        g_free(filename);
      }
    }
  }
  g_object_unref(native);

  if (callback) {
    if (files.empty()) {
      callback->Cancel();
    } else {
      callback->Continue(files);
    }
  }
  return true;
}

}  // namespace bitcubo
