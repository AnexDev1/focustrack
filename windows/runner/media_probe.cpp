#include <windows.h>

#include <audiopolicy.h>
#include <endpointvolume.h>
#include <mmdeviceapi.h>
#include <wrl/client.h>

#include <cstdint>

using Microsoft::WRL::ComPtr;

namespace {

// Below this a stream is open but effectively silent.
constexpr float kAudiblePeak = 0.0005f;

bool ProcessHasPath(DWORD pid, const wchar_t* path) {
  HANDLE process = ::OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid);
  if (!process) return false;
  wchar_t buffer[1024];
  DWORD size = ARRAYSIZE(buffer);
  const bool ok = ::QueryFullProcessImageNameW(process, 0, buffer, &size) != 0;
  ::CloseHandle(process);
  return ok && ::CompareStringOrdinal(buffer, -1, path, -1, TRUE) == CSTR_EQUAL;
}

bool DeviceIsPlaying(IMMDevice* device, const wchar_t* path) {
  ComPtr<IAudioSessionManager2> manager;
  if (FAILED(device->Activate(__uuidof(IAudioSessionManager2), CLSCTX_ALL,
                              nullptr, &manager))) {
    return false;
  }
  ComPtr<IAudioSessionEnumerator> sessions;
  int count = 0;
  if (FAILED(manager->GetSessionEnumerator(&sessions)) ||
      FAILED(sessions->GetCount(&count))) {
    return false;
  }
  for (int i = 0; i < count; ++i) {
    ComPtr<IAudioSessionControl> control;
    ComPtr<IAudioSessionControl2> control2;
    ComPtr<IAudioMeterInformation> meter;
    float peak = 0.0f;
    DWORD pid = 0;
    if (FAILED(sessions->GetSession(i, &control)) ||
        FAILED(control.As(&meter)) || FAILED(meter->GetPeakValue(&peak)) ||
        peak < kAudiblePeak || FAILED(control.As(&control2)) ||
        FAILED(control2->GetProcessId(&pid)) || pid == 0) {
      continue;
    }
    if (ProcessHasPath(pid, path)) return true;
  }
  return false;
}

bool AnyDeviceIsPlaying(const wchar_t* path) {
  ComPtr<IMMDeviceEnumerator> enumerator;
  if (FAILED(::CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr,
                                CLSCTX_ALL, IID_PPV_ARGS(&enumerator)))) {
    return false;
  }
  ComPtr<IMMDeviceCollection> devices;
  UINT count = 0;
  if (FAILED(enumerator->EnumAudioEndpoints(eRender, DEVICE_STATE_ACTIVE,
                                            &devices)) ||
      FAILED(devices->GetCount(&count))) {
    return false;
  }
  for (UINT i = 0; i < count; ++i) {
    ComPtr<IMMDevice> device;
    if (SUCCEEDED(devices->Item(i, &device)) &&
        DeviceIsPlaying(device.Get(), path)) {
      return true;
    }
  }
  return false;
}

}  // namespace

// Called from Dart through FFI. Returns 1 when any process running the
// executable at |path| is making sound. Matching by path rather than process id
// matters because browsers play audio from a helper process.
extern "C" __declspec(dllexport) int32_t
FocusTrackIsPlayingAudio(const wchar_t* path) {
  if (!path || !*path) return 0;
  const HRESULT init = ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
  const bool playing = AnyDeviceIsPlaying(path);
  if (SUCCEEDED(init)) ::CoUninitialize();
  return playing ? 1 : 0;
}
