#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include <algorithm>
#include <cctype>
#include <string>

#include "flutter_window.h"
#include "utils.h"

namespace {

constexpr wchar_t kSingleInstanceMutexName[] = L"Local\\PocketR.SingleInstance";
constexpr wchar_t kWindowTitle[] = L"PocketR";
constexpr ULONG_PTR kOpenFileMessage = 0x50434B54;

std::string BackupPathArgument(const std::vector<std::string>& arguments) {
  for (const auto& argument : arguments) {
    const auto dot = argument.find_last_of('.');
    std::string extension =
        dot == std::string::npos ? std::string() : argument.substr(dot + 1);
    std::transform(extension.begin(), extension.end(), extension.begin(),
                   [](unsigned char character) {
                     return static_cast<char>(std::tolower(character));
                   });
    if (extension == "pcktr" || extension == "db" || extension == "json") {
      return argument;
    }
  }
  return {};
}

int ActivateRunningInstance(const std::string& file_path) {
  HWND window = nullptr;
  for (int attempt = 0; attempt < 100 && window == nullptr; ++attempt) {
    window = FindWindowW(nullptr, kWindowTitle);
    if (window == nullptr) Sleep(100);
  }
  if (window == nullptr) {
    MessageBoxW(nullptr, L"PocketR sedang memulai. Coba buka berkas lagi.",
                L"PocketR", MB_OK | MB_ICONWARNING);
    return EXIT_FAILURE;
  }

  ShowWindow(window, IsIconic(window) ? SW_RESTORE : SW_SHOW);
  SetForegroundWindow(window);
  if (!file_path.empty()) {
    COPYDATASTRUCT message{};
    message.dwData = kOpenFileMessage;
    message.cbData = static_cast<DWORD>(file_path.size() + 1);
    message.lpData = const_cast<char*>(file_path.c_str());
    DWORD_PTR result = 0;
    if (SendMessageTimeoutW(window, WM_COPYDATA, 0,
                            reinterpret_cast<LPARAM>(&message),
                            SMTO_ABORTIFHUNG | SMTO_BLOCK, 15000, &result) ==
        0) {
      MessageBoxW(nullptr, L"Berkas tidak dapat diteruskan ke PocketR.",
                  L"PocketR", MB_OK | MB_ICONERROR);
      return EXIT_FAILURE;
    }
  }
  return EXIT_SUCCESS;
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  SetLastError(ERROR_SUCCESS);
  HANDLE single_instance_mutex =
      CreateMutexW(nullptr, TRUE, kSingleInstanceMutexName);
  if (single_instance_mutex == nullptr) {
    MessageBoxW(nullptr, L"PocketR tidak dapat memeriksa instance aplikasi.",
                L"PocketR", MB_OK | MB_ICONERROR);
    ::CoUninitialize();
    return EXIT_FAILURE;
  }
  if (GetLastError() == ERROR_ALREADY_EXISTS) {
    const int result =
        ActivateRunningInstance(BackupPathArgument(GetCommandLineArguments()));
    CloseHandle(single_instance_mutex);
    ::CoUninitialize();
    return result;
  }

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 720);
  if (!window.Create(L"PocketR", origin, size)) {
    ReleaseMutex(single_instance_mutex);
    CloseHandle(single_instance_mutex);
    ::CoUninitialize();
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ReleaseMutex(single_instance_mutex);
  CloseHandle(single_instance_mutex);
  ::CoUninitialize();
  return EXIT_SUCCESS;
}
