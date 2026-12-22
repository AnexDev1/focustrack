#ifndef RUNNER_DESKTOP_H_
#define RUNNER_DESKTOP_H_

#include <windows.h>

// What the app needs from Windows beyond drawing: the tray icon, bringing
// itself forward over a blocked app, and starting again if it is ended while
// a friend's lock is on. The Dart side is lib/services/windows_desktop.dart.

// Message the tray icon sends to the window.
constexpr UINT kTrayMessage = WM_APP + 1;

void DesktopAttach(HWND window);
void DesktopDetach();

// Handles tray and timer messages. Returns true when there is nothing left to
// do for |message|.
bool DesktopHandleMessage(HWND window, UINT message, WPARAM wparam,
                          LPARAM lparam);

// Shows the window and puts it in front.
void DesktopShow(HWND window);

// Runs in the second, windowless copy: waits for the app with |pid| and starts
// it again if it was ended by force.
int DesktopRunGuard(DWORD pid);

#endif  // RUNNER_DESKTOP_H_
