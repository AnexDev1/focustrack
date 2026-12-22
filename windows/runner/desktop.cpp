#include "desktop.h"

#include <dwmapi.h>
#include <shellapi.h>
#include <shobjidl.h>
#include <wrl/client.h>

#include <algorithm>
#include <cstdint>
#include <string>

#include "resource.h"

using Microsoft::WRL::ComPtr;

namespace {

constexpr UINT kTrayId = 1;
constexpr UINT_PTR kGuardTimer = 0xF0C5;
constexpr UINT kMenuOpen = 1, kMenuQuit = 2;
constexpr wchar_t kRunKey[] =
    L"Software\\Microsoft\\Windows\\CurrentVersion\\Run";
constexpr wchar_t kRunName[] = L"FocusTrack";

HWND g_window = nullptr;
bool g_locked = false;
bool g_quitting = false;
bool g_told_about_tray = false;
HANDLE g_guard = nullptr;
UINT g_taskbar_created = 0;

std::wstring ExePath() {
  wchar_t path[MAX_PATH * 4];
  const DWORD length = ::GetModuleFileNameW(nullptr, path, ARRAYSIZE(path));
  return std::wstring(path, length);
}

HANDLE Launch(const std::wstring& arguments) {
  std::wstring command = L"\"" + ExePath() + L"\" " + arguments;
  STARTUPINFOW startup = {sizeof(startup)};
  PROCESS_INFORMATION process = {};
  if (!::CreateProcessW(nullptr, command.data(), nullptr, nullptr, FALSE, 0,
                        nullptr, nullptr, &startup, &process)) {
    return nullptr;
  }
  ::CloseHandle(process.hThread);
  return process.hProcess;
}

NOTIFYICONDATAW TrayData() {
  NOTIFYICONDATAW data = {sizeof(data)};
  data.hWnd = g_window;
  data.uID = kTrayId;
  return data;
}

void AddTrayIcon() {
  NOTIFYICONDATAW data = TrayData();
  data.uFlags = NIF_ICON | NIF_MESSAGE | NIF_TIP;
  data.uCallbackMessage = kTrayMessage;
  data.hIcon = static_cast<HICON>(::LoadImageW(
      ::GetModuleHandleW(nullptr), MAKEINTRESOURCEW(IDI_APP_ICON), IMAGE_ICON,
      ::GetSystemMetrics(SM_CXSMICON), ::GetSystemMetrics(SM_CYSMICON),
      LR_SHARED));
  ::wcscpy_s(data.szTip, L"FocusTrack");
  ::Shell_NotifyIconW(NIM_ADD, &data);
}

void Notify(const wchar_t* title, const wchar_t* text) {
  NOTIFYICONDATAW data = TrayData();
  data.uFlags = NIF_INFO;
  data.dwInfoFlags = NIIF_NOSOUND;
  ::wcsncpy_s(data.szInfoTitle, title, _TRUNCATE);
  ::wcsncpy_s(data.szInfo, text, _TRUNCATE);
  ::Shell_NotifyIconW(NIM_MODIFY, &data);
}

void ShowTrayMenu(HWND window) {
  HMENU menu = ::CreatePopupMenu();
  ::AppendMenuW(menu, MF_STRING, kMenuOpen, L"Open FocusTrack");
  ::AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  ::AppendMenuW(menu, g_locked ? MF_STRING | MF_GRAYED : MF_STRING, kMenuQuit,
                g_locked ? L"Quit (remove the lock first)" : L"Quit");
  ::SetMenuDefaultItem(menu, kMenuOpen, FALSE);
  POINT at;
  ::GetCursorPos(&at);
  // Without this the menu stays open when the user clicks elsewhere.
  ::SetForegroundWindow(window);
  const UINT chosen =
      ::TrackPopupMenu(menu, TPM_RETURNCMD | TPM_RIGHTBUTTON | TPM_NONOTIFY,
                       at.x, at.y, 0, window, nullptr);
  ::DestroyMenu(menu);
  if (chosen == kMenuOpen) DesktopShow(window);
  if (chosen == kMenuQuit) {
    g_quitting = true;
    ::PostMessageW(window, WM_CLOSE, 0, 0);
  }
}

// Keeps the second copy running while locked, so ending either one from Task
// Manager brings the app back.
void KeepGuard() {
  if (g_guard && ::WaitForSingleObject(g_guard, 0) == WAIT_OBJECT_0) {
    ::CloseHandle(g_guard);
    g_guard = nullptr;
  }
  if (g_locked && !g_guard) {
    g_guard = Launch(L"--guard " + std::to_wstring(::GetCurrentProcessId()));
  }
}

void StopGuard() {
  if (!g_guard) return;
  ::TerminateProcess(g_guard, 0);
  ::CloseHandle(g_guard);
  g_guard = nullptr;
}

}  // namespace

void DesktopAttach(HWND window) {
  g_window = window;
  g_taskbar_created = ::RegisterWindowMessageW(L"TaskbarCreated");
  AddTrayIcon();
}

void DesktopDetach() {
  if (!g_window) return;
  StopGuard();
  NOTIFYICONDATAW data = TrayData();
  ::Shell_NotifyIconW(NIM_DELETE, &data);
  g_window = nullptr;
}

void DesktopShow(HWND window) {
  ::ShowWindow(window, ::IsIconic(window) ? SW_RESTORE : SW_SHOW);
  // Windows only lets the app in front hand over the front. Sharing its input
  // state for a moment counts as that.
  const DWORD ours = ::GetCurrentThreadId();
  const DWORD theirs =
      ::GetWindowThreadProcessId(::GetForegroundWindow(), nullptr);
  const bool attached =
      theirs && theirs != ours && ::AttachThreadInput(ours, theirs, TRUE);
  ::SetWindowPos(window, HWND_TOPMOST, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE);
  ::SetWindowPos(window, HWND_NOTOPMOST, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE);
  ::SetForegroundWindow(window);
  if (attached) ::AttachThreadInput(ours, theirs, FALSE);
}

bool DesktopHandleMessage(HWND window, UINT message, WPARAM wparam,
                          LPARAM lparam) {
  if (message == g_taskbar_created && g_taskbar_created) {
    AddTrayIcon();
    return false;
  }
  switch (message) {
    case kTrayMessage:
      if (LOWORD(lparam) == WM_LBUTTONUP) DesktopShow(window);
      if (LOWORD(lparam) == WM_RBUTTONUP) ShowTrayMenu(window);
      return true;
    case WM_CLOSE:
      if (g_quitting && !g_locked) return false;
      // Closing the window keeps recording and blocking.
      ::ShowWindow(window, SW_HIDE);
      if (!g_told_about_tray) {
        g_told_about_tray = true;
        Notify(L"FocusTrack is still running",
               L"Open or quit it from the icon near the clock.");
      }
      return true;
    case WM_TIMER:
      if (wparam != kGuardTimer) return false;
      KeepGuard();
      return true;
  }
  return false;
}

int DesktopRunGuard(DWORD pid) {
  HANDLE app = ::OpenProcess(
      SYNCHRONIZE | PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid);
  if (!app) return EXIT_FAILURE;
  ::WaitForSingleObject(app, INFINITE);
  DWORD code = 0;
  ::GetExitCodeProcess(app, &code);
  ::CloseHandle(app);
  if (code != 0) {
    // A pause, so a copy that can't start doesn't spin.
    ::Sleep(1500);
    if (HANDLE started = Launch(L"--hidden")) ::CloseHandle(started);
  }
  return EXIT_SUCCESS;
}

#define EXPORT extern "C" __declspec(dllexport)

// Puts the blocked window away and FocusTrack in front.
EXPORT void FocusTrackBlock(intptr_t blocked) {
  ::ShowWindowAsync(reinterpret_cast<HWND>(blocked), SW_FORCEMINIMIZE);
  if (g_window) DesktopShow(g_window);
}

EXPORT void FocusTrackSetLocked(int32_t locked) {
  g_locked = locked != 0;
  if (!g_window) return;
  if (g_locked) {
    KeepGuard();
    ::SetTimer(g_window, kGuardTimer, 2000, nullptr);
  } else {
    ::KillTimer(g_window, kGuardTimer);
    StopGuard();
  }
}

EXPORT void FocusTrackNotify(const wchar_t* title, const wchar_t* text) {
  if (g_window) Notify(title, text);
}

// Paints the title bar in the app's own colours (0xRRGGBB).
EXPORT void FocusTrackSetTitleBar(uint32_t fill, uint32_t ink, int32_t dark) {
  if (!g_window) return;
  const BOOL is_dark = dark != 0;
  ::DwmSetWindowAttribute(g_window, 20 /* DWMWA_USE_IMMERSIVE_DARK_MODE */,
                          &is_dark, sizeof(is_dark));
  const COLORREF colors[] = {
      RGB((fill >> 16) & 0xFF, (fill >> 8) & 0xFF, fill & 0xFF),
      RGB((ink >> 16) & 0xFF, (ink >> 8) & 0xFF, ink & 0xFF)};
  // Windows 11 only; older versions ignore these.
  ::DwmSetWindowAttribute(g_window, 35 /* DWMWA_CAPTION_COLOR */, &colors[0],
                          sizeof(COLORREF));
  ::DwmSetWindowAttribute(g_window, 36 /* DWMWA_TEXT_COLOR */, &colors[1],
                          sizeof(COLORREF));
}

EXPORT int32_t FocusTrackStartsWithWindows() {
  return ::RegGetValueW(HKEY_CURRENT_USER, kRunKey, kRunName, RRF_RT_REG_SZ,
                        nullptr, nullptr, nullptr) == ERROR_SUCCESS;
}

EXPORT void FocusTrackSetStartsWithWindows(int32_t on) {
  if (on) {
    const std::wstring command = L"\"" + ExePath() + L"\" --hidden";
    ::RegSetKeyValueW(HKEY_CURRENT_USER, kRunKey, kRunName, REG_SZ,
                      command.c_str(),
                      static_cast<DWORD>((command.size() + 1) * sizeof(wchar_t)));
  } else {
    ::RegDeleteKeyValueW(HKEY_CURRENT_USER, kRunKey, kRunName);
  }
}

// Draws the icon of the program at |path| into |size| x |size| premultiplied
// BGRA pixels. Returns 0 if it has none.
EXPORT int32_t FocusTrackIcon(const wchar_t* path, int32_t size,
                              uint8_t* pixels) {
  ComPtr<IShellItemImageFactory> factory;
  if (FAILED(::SHCreateItemFromParsingName(path, nullptr,
                                           IID_PPV_ARGS(&factory)))) {
    return 0;
  }
  HBITMAP bitmap = nullptr;
  if (FAILED(factory->GetImage({size, size},
                               SIIGBF_ICONONLY | SIIGBF_BIGGERSIZEOK,
                               &bitmap))) {
    return 0;
  }
  BITMAP info = {};
  ::GetObjectW(bitmap, sizeof(info), &info);
  int32_t ok = 0;
  if (info.bmWidth == size && std::abs(info.bmHeight) == size) {
    BITMAPINFO format = {};
    format.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
    format.bmiHeader.biWidth = size;
    format.bmiHeader.biHeight = -size;  // Top row first.
    format.bmiHeader.biPlanes = 1;
    format.bmiHeader.biBitCount = 32;
    format.bmiHeader.biCompression = BI_RGB;
    HDC dc = ::GetDC(nullptr);
    ok = ::GetDIBits(dc, bitmap, 0, size, pixels, &format, DIB_RGB_COLORS) ==
         size;
    ::ReleaseDC(nullptr, dc);
  }
  ::DeleteObject(bitmap);
  return ok;
}
