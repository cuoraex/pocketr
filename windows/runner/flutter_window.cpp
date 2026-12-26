#include "flutter_window.h"

#include <dwmapi.h>

#include <cmath>
#include <cstdint>
#include <cstdlib>
#include <cwchar>
#include <future>
#include <optional>
#include <thread>
#include <utility>
#include <vector>

#include "flutter/generated_plugin_registrant.h"

namespace {

constexpr char kWindowStateChannelName[] = "pocketr/window_state";
constexpr ULONG_PTR kOpenFileMessage = 0x50434B54;

HHOOK g_mouse_hook = nullptr;
HWND g_owner_window = nullptr;
DWORD g_mouse_hook_thread_id = 0;
std::thread g_mouse_hook_thread;

void StopDialogDismissHook();

#ifdef _MSC_VER
#pragma comment(lib, "msimg32.lib")
#endif

#ifndef PW_RENDERFULLCONTENT
#define PW_RENDERFULLCONTENT 0x00000002
#endif

#ifndef DWMWA_TRANSITIONS_FORCEDISABLED
#define DWMWA_TRANSITIONS_FORCEDISABLED 3
#endif

// Maximize / restore tanpa animasi bawaan Windows: animasi bawaan mencampur
// gambar jendela lama dengan isi baru (isi aplikasi terlihat dobel). Jendela
// langsung berubah ukuran; animasi halusnya dibuat di sisi Flutter.
void SetDwmTransitionsEnabled(HWND window, bool enabled) {
  const BOOL disabled = enabled ? FALSE : TRUE;
  DwmSetWindowAttribute(window, DWMWA_TRANSITIONS_FORCEDISABLED, &disabled,
                        sizeof(disabled));
}

// ---------------------------------------------------------------------------
// "Penutup" transisi maximize / restore: jendela overlay.
//
// Begitu jendela berubah ukuran, Flutter butuh beberapa frame untuk menggambar
// ulang di ukuran baru. Selama itu jendela terlihat putih transparan (desktop
// di belakangnya tembus), itu yang terlihat sebagai kedip. Versi sebelumnya
// menyembunyikan view Flutter lalu menggambar foto lewat GDI di jendela induk;
// cara itu masih berkedip di dua titik: (1) sesaat setelah view disembunyikan,
// karena hasil gambar GDI di induk belum sempat tampil, dan (2) saat view
// ditampilkan lagi, karena surface Flutter dibuat ulang dan kosong dulu.
//
// Sekarang view Flutter TIDAK PERNAH disembunyikan. Sebagai gantinya:
//   1. isi jendela saat ini difoto dari layar,
//   2. jendela overlay tersendiri (layered, per-pixel alpha, tidak bisa
//      diklik) menampilkan foto itu tepat di atas jendela aplikasi, lalu
//      DwmFlush() memastikan overlay sudah benar-benar tampil,
//   3. baru jendela aplikasi di-maximize / restore. Apa pun yang tergambar di
//      bawah overlay (putih, kosong, surface dibuat ulang) tidak terlihat,
//   4. overlay dipindah ke ukuran baru: latar aplikasi + foto di tengah (zoom
//      di sisi Flutter juga berpusat di tengah, jadi serah-terimanya mulus).
// Setelah frame pertama ukuran baru siap, Flutter memanggil endTransitionCover:
// overlay dilepas setelah beberapa kali DwmFlush supaya frame Flutter itu sudah
// sampai di layar. Timer pengaman melepas overlay sendiri kalau panggilan itu
// tidak pernah datang.
// ---------------------------------------------------------------------------
constexpr COLORREF kCoverBackground = RGB(0xc8, 0xe0, 0xe8);
constexpr UINT_PTR kCoverSafetyTimerId = 0x50434B56;
constexpr UINT kCoverSafetyTimeoutMs = 1500;
// Animasi mengecil baru dimulai setelah Flutter selesai menggambar layout
// ukuran baru (Dart memanggil startShrinkAnimation). Kalau panggilan itu tidak
// datang, animasi dimulai sendiri setelah jeda ini.
constexpr UINT_PTR kShrinkStartTimerId = 0x50434B57;
// Cukup longgar supaya Dart sempat memotret layout baru (toImage) lebih dulu.
constexpr UINT kShrinkStartFallbackMs = 900;
// Berapa kali menunggu komposisi DWM sebelum overlay dilepas. Naikkan kalau
// masih ada kedip di akhir transisi, turunkan kalau ada "lompatan" kecil di
// awal animasi zoom.
constexpr int kCoverReleaseFlushes = 3;
constexpr int kWindowCornerRadius = 8;  // radius sudut Windows 11 pada 96 DPI
constexpr wchar_t kCoverClassName[] = L"POCKETR_TRANSITION_COVER";

// Animasi mengecil (maximize -> ukuran default): overlay sendiri yang mengecil
// bertahap dari ukuran maximize ke ukuran default, karena ukuran jendela asli
// berubah seketika. Durasi dan kurvanya (easeOutCubic) disamakan dengan zoom
// membesar di sisi Flutter (_WindowZoomAnimation), supaya maximize dan restore
// terasa simetris.
constexpr UINT kCoverAnimMessage = WM_APP + 0x51;
constexpr double kCoverShrinkMs = 300.0;
// Hanya cara cadangan (kalau PrintWindow gagal): bagian akhir animasi (0..1)
// tempat overlay memudar menampakkan isi Flutter.
constexpr double kCoverFadeStart = 0.85;
// Foto lama bergeser penuh ke foto baru pada titik ini (0..1) dari animasi.
// Sengaja singkat: foto lama = layout maximize (masih ada baris bawah seperti
// "Omzet harian"), foto baru = layout ukuran default yang lebih pendek. Kalau
// foto lama dipertahankan lama, halaman terlihat utuh lalu tiba-tiba terpotong
// saat diganti. Dengan peralihan singkat, hampir seluruh animasi sudah memakai
// layout yang sama dengan hasil akhirnya (seperti zoom membesar di Flutter).
constexpr double kCoverMixEnd = 0.12;
// Foto hampir tidak pernah punya rasio sisi yang sama dengan bingkai animasi.
// Selisihnya dibagi dua cara: sebagian dipotong di tepi foto, sisanya diregangkan.
// 0 = semuanya diregangkan (isi agak gepeng), 1 = semuanya dipotong (tepi foto
// hilang sedikit). Nilai tengah membuat keduanya nyaris tidak terlihat. Tidak
// ada pita kosong dan di awal/akhir animasi (rasio sama) tidak ada efeknya.
constexpr double kCropShare = 0.5;

bool g_cover_active = false;
bool g_photo_rounded = false;
bool g_anim_active = false;
bool g_shrink_pending = false;
RECT g_cover_old_rect{};
RECT g_anim_to{};
LARGE_INTEGER g_anim_start{};
// Sumber daya animasi mengecil. Semuanya dibuat sekali di awal animasi supaya
// tiap frame hanya menggambar (alokasi per frame bikin frame terlewat).
// Foto "baru" = isi jendela setelah ukurannya berubah (layout baru), diambil
// dengan PrintWindow; animasi bergeser dari foto lama ke foto baru selagi
// gerakannya masih cepat, jadi saat selesai overlay identik dengan jendela
// asli dan bisa dilepas tanpa loncatan.
HBITMAP g_new_photo = nullptr;
SIZE g_new_photo_size{};
HDC g_old_dc = nullptr;
HDC g_new_dc = nullptr;
HDC g_frame_dc = nullptr;
void* g_frame_bits = nullptr;
HBITMAP g_frame_dib = nullptr;
HGDIOBJ g_old_previous = nullptr;
HGDIOBJ g_new_previous = nullptr;
HGDIOBJ g_frame_previous = nullptr;
SIZE g_frame_size{};
HWND g_cover_window = nullptr;
HBITMAP g_cover_bitmap = nullptr;
SIZE g_cover_bitmap_size{};

void ReleaseCoverBitmap() {
  if (g_cover_bitmap != nullptr) {
    DeleteObject(g_cover_bitmap);
    g_cover_bitmap = nullptr;
  }
  g_cover_bitmap_size.cx = 0;
  g_cover_bitmap_size.cy = 0;
}

void DestroyCoverWindow() {
  if (g_cover_window != nullptr) {
    DestroyWindow(g_cover_window);
    g_cover_window = nullptr;
  }
}

LRESULT CALLBACK CoverWindowProc(HWND window, UINT message, WPARAM wparam,
                                 LPARAM lparam) {
  switch (message) {
    case WM_NCHITTEST:
      return HTTRANSPARENT;
    case WM_MOUSEACTIVATE:
      return MA_NOACTIVATE;
  }
  return DefWindowProc(window, message, wparam, lparam);
}

bool EnsureCoverWindowClass() {
  static bool attempted = false;
  static bool registered = false;
  if (!attempted) {
    attempted = true;
    WNDCLASS window_class{};
    window_class.lpfnWndProc = CoverWindowProc;
    window_class.hInstance = GetModuleHandle(nullptr);
    window_class.hCursor = LoadCursor(nullptr, IDC_ARROW);
    window_class.lpszClassName = kCoverClassName;
    registered = RegisterClass(&window_class) != 0;
  }
  return registered;
}

// Menyiapkan kanal alpha overlay (premultiplied): semua piksel buram, empat
// sudut dibulatkan dengan tepi halus (antialias) seperti sudut jendela Windows
// 11. GDI tidak menulis alpha, jadi ini harus dijalankan setelah menggambar.
void ApplyRoundedAlpha(uint32_t* pixels, int stride, int width, int height,
                       int radius) {
  for (int y = 0; y < height; ++y) {
    uint32_t* row = pixels + static_cast<size_t>(y) * stride;
    for (int x = 0; x < width; ++x) row[x] |= 0xFF000000u;
  }
  int r = radius;
  if (r > width / 2) r = width / 2;
  if (r > height / 2) r = height / 2;
  if (r <= 0) return;
  for (int dy = 0; dy < r; ++dy) {
    for (int dx = 0; dx < r; ++dx) {
      // Jarak titik tengah piksel ke pusat lingkaran sudut di (r, r).
      const double ox = r - dx - 0.5;
      const double oy = r - dy - 0.5;
      const double distance = std::sqrt(ox * ox + oy * oy);
      double coverage = r - distance + 0.5;
      if (coverage >= 1.0) continue;
      if (coverage < 0.0) coverage = 0.0;
      const int xs[2] = {dx, width - 1 - dx};
      const int ys[2] = {dy, height - 1 - dy};
      for (int yi = 0; yi < 2; ++yi) {
        for (int xi = 0; xi < 2; ++xi) {
          uint32_t& pixel = pixels[static_cast<size_t>(ys[yi]) * stride + xs[xi]];
          const uint32_t red = (pixel >> 16) & 0xFF;
          const uint32_t green = (pixel >> 8) & 0xFF;
          const uint32_t blue = pixel & 0xFF;
          const uint32_t a = static_cast<uint32_t>(coverage * 255 + 0.5);
          pixel = (a << 24) | ((red * a / 255) << 16) |
                  ((green * a / 255) << 8) | (blue * a / 255);
        }
      }
    }
  }
}

// Foto isi jendela dari layar (hasil susunan DWM, jadi isi Flutter ikut
// terambil). Kalau gagal, penutup tetap jalan hanya dengan warna latar.
void CaptureWindowContent(HWND window) {
  ReleaseCoverBitmap();
  RECT client{};
  POINT origin{0, 0};
  if (!GetClientRect(window, &client) || !ClientToScreen(window, &origin)) {
    return;
  }
  const int width = client.right - client.left;
  const int height = client.bottom - client.top;
  if (width <= 0 || height <= 0) return;

  HDC screen_dc = GetDC(nullptr);
  if (screen_dc == nullptr) return;
  HDC memory_dc = CreateCompatibleDC(screen_dc);
  HBITMAP bitmap = memory_dc != nullptr
                       ? CreateCompatibleBitmap(screen_dc, width, height)
                       : nullptr;
  bool copied = false;
  if (bitmap != nullptr) {
    HGDIOBJ previous = SelectObject(memory_dc, bitmap);
    copied = BitBlt(memory_dc, 0, 0, width, height, screen_dc, origin.x,
                    origin.y, SRCCOPY | CAPTUREBLT) != FALSE;
    SelectObject(memory_dc, previous);
  }
  if (memory_dc != nullptr) DeleteDC(memory_dc);
  ReleaseDC(nullptr, screen_dc);

  if (copied) {
    g_cover_bitmap = bitmap;
    g_cover_bitmap_size.cx = width;
    g_cover_bitmap_size.cy = height;
  } else if (bitmap != nullptr) {
    DeleteObject(bitmap);
  }
}

// Menggambar ulang overlay di |target| (koordinat layar): latar aplikasi +
// foto isi lama di tengah. Seluruh |target| buram; kalau |rounded_shape|, empat
// sudutnya transparan supaya cocok dengan sudut bulat jendela Windows 11.
bool UpdateCover(const RECT& target, bool rounded_shape) {
  if (g_cover_window == nullptr) return false;
  const int width = target.right - target.left;
  const int height = target.bottom - target.top;
  if (width <= 0 || height <= 0) return false;

  HDC screen_dc = GetDC(nullptr);
  if (screen_dc == nullptr) return false;
  HDC memory_dc = CreateCompatibleDC(screen_dc);

  BITMAPINFO info{};
  info.bmiHeader.biSize = sizeof(info.bmiHeader);
  info.bmiHeader.biWidth = width;
  info.bmiHeader.biHeight = -height;  // top-down
  info.bmiHeader.biPlanes = 1;
  info.bmiHeader.biBitCount = 32;
  info.bmiHeader.biCompression = BI_RGB;
  void* bits = nullptr;
  HBITMAP dib = memory_dc != nullptr
                    ? CreateDIBSection(screen_dc, &info, DIB_RGB_COLORS, &bits,
                                       nullptr, 0)
                    : nullptr;

  bool ok = false;
  if (dib != nullptr && bits != nullptr) {
    HGDIOBJ previous = SelectObject(memory_dc, dib);
    const int dpi = GetDeviceCaps(screen_dc, LOGPIXELSX);
    const int radius = MulDiv(kWindowCornerRadius, dpi, 96);

    RECT local{0, 0, width, height};
    HBRUSH brush = CreateSolidBrush(kCoverBackground);
    if (brush != nullptr) {
      FillRect(memory_dc, &local, brush);
      DeleteObject(brush);
    }

    if (g_cover_bitmap != nullptr) {
      HDC photo_dc = CreateCompatibleDC(screen_dc);
      if (photo_dc != nullptr) {
        HGDIOBJ previous_photo = SelectObject(photo_dc, g_cover_bitmap);
        const int photo_width = g_cover_bitmap_size.cx;
        const int photo_height = g_cover_bitmap_size.cy;
        const int left = (width - photo_width) / 2;
        const int top = (height - photo_height) / 2;
        HRGN clip = nullptr;
        if (g_photo_rounded) {
          // Foto layar ikut membawa piksel desktop di keempat sudut yang
          // dibulatkan DWM; dipotong supaya tidak muncul bercak.
          clip = CreateRoundRectRgn(left, top, left + photo_width + 1,
                                    top + photo_height + 1, radius * 2,
                                    radius * 2);
          if (clip != nullptr) SelectClipRgn(memory_dc, clip);
        }
        BitBlt(memory_dc, left, top, photo_width, photo_height, photo_dc, 0,
               0, SRCCOPY);
        if (clip != nullptr) {
          SelectClipRgn(memory_dc, nullptr);
          DeleteObject(clip);
        }
        SelectObject(photo_dc, previous_photo);
        DeleteDC(photo_dc);
      }
    }
    GdiFlush();

    ApplyRoundedAlpha(static_cast<uint32_t*>(bits), width, width, height,
                      rounded_shape ? radius : 0);

    POINT destination{target.left, target.top};
    SIZE size{width, height};
    POINT source{0, 0};
    BLENDFUNCTION blend{AC_SRC_OVER, 0, 255, AC_SRC_ALPHA};
    ok = UpdateLayeredWindow(g_cover_window, screen_dc, &destination, &size,
                             memory_dc, &source, 0, &blend,
                             ULW_ALPHA) != FALSE;
    SelectObject(memory_dc, previous);
  }
  if (dib != nullptr) DeleteObject(dib);
  if (memory_dc != nullptr) DeleteDC(memory_dc);
  ReleaseDC(nullptr, screen_dc);
  return ok;
}

// Foto jendela lama, lalu tampilkan overlay di atasnya. Untuk maximize overlay
// langsung dibuat seluas area kerja (jendela akan membesar ke sana); untuk
// restore overlay persis menimpa jendela lama, jadi tidak ada yang berubah di
// layar sampai ukuran jendela diganti. Mengembalikan false kalau gagal.
bool BeginTransitionCover(HWND window, bool maximize) {
  CaptureWindowContent(window);
  g_photo_rounded = IsZoomed(window) == FALSE;

  RECT first{};
  if (!GetWindowRect(window, &first)) {
    OutputDebugStringW(L"[PocketR] cover: GetWindowRect gagal\n");
    return false;
  }
  g_cover_old_rect = first;
  bool first_rounded = g_photo_rounded;
  if (maximize) {
    MONITORINFO monitor_info{};
    monitor_info.cbSize = sizeof(monitor_info);
    const HMONITOR monitor = MonitorFromWindow(window, MONITOR_DEFAULTTONEAREST);
    if (GetMonitorInfo(monitor, &monitor_info)) {
      first = monitor_info.rcWork;
      first_rounded = false;
      // Foto lama digambar di TENGAH penutup (supaya serah-terimanya cocok
      // dengan zoom Flutter yang berpusat di tengah). Itu hanya benar kalau
      // jendela lama memang utuh di layar dan berada di tengah area kerja.
      // Kalau tidak (misalnya layar potrait: jendela 1459 px lebih lebar dari
      // layar, sebagian di luar layar dan hasil foto layarnya hitam), foto
      // akan melompat atau berisi area hitam. Dalam kasus itu penutup cukup
      // memakai warna latar saja.
      const RECT& work = monitor_info.rcWork;
      const RECT& old_rect = g_cover_old_rect;
      const bool inside = old_rect.left >= work.left &&
                          old_rect.top >= work.top &&
                          old_rect.right <= work.right &&
                          old_rect.bottom <= work.bottom;
      const int center_dx =
          (old_rect.left + old_rect.right) - (work.left + work.right);
      const int center_dy =
          (old_rect.top + old_rect.bottom) - (work.top + work.bottom);
      const bool centered = std::abs(center_dx) <= 16 && std::abs(center_dy) <= 16;
      if (!inside || !centered) ReleaseCoverBitmap();
    }
  }

  if (!EnsureCoverWindowClass()) {
    OutputDebugStringW(L"[PocketR] cover: register class gagal\n");
    return false;
  }
  g_cover_window = CreateWindowEx(
      WS_EX_LAYERED | WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE | WS_EX_TRANSPARENT,
      kCoverClassName, L"", WS_POPUP, first.left, first.top,
      first.right - first.left, first.bottom - first.top, window, nullptr,
      GetModuleHandle(nullptr), nullptr);
  if (g_cover_window == nullptr) {
    OutputDebugStringW(L"[PocketR] cover: CreateWindowEx gagal\n");
    return false;
  }

  if (!UpdateCover(first, first_rounded)) {
    OutputDebugStringW(L"[PocketR] cover: UpdateLayeredWindow gagal\n");
    DestroyCoverWindow();
    return false;
  }
  ShowWindow(g_cover_window, SW_SHOWNOACTIVATE);
  // Tunggu sampai overlay benar-benar tampil sebelum jendela asli diubah.
  DwmFlush();
  g_cover_active = true;
  SetTimer(window, kCoverSafetyTimerId, kCoverSafetyTimeoutMs, nullptr);
  return true;
}

// Aman dipanggil berulang kali.
void FreeAnimResources() {
  if (g_old_dc != nullptr) {
    SelectObject(g_old_dc, g_old_previous);
    DeleteDC(g_old_dc);
    g_old_dc = nullptr;
  }
  if (g_new_dc != nullptr) {
    SelectObject(g_new_dc, g_new_previous);
    DeleteDC(g_new_dc);
    g_new_dc = nullptr;
  }
  if (g_frame_dc != nullptr) {
    SelectObject(g_frame_dc, g_frame_previous);
    DeleteDC(g_frame_dc);
    g_frame_dc = nullptr;
  }
  if (g_frame_dib != nullptr) {
    DeleteObject(g_frame_dib);
    g_frame_dib = nullptr;
  }
  if (g_new_photo != nullptr) {
    DeleteObject(g_new_photo);
    g_new_photo = nullptr;
  }
  g_new_photo_size.cx = 0;
  g_new_photo_size.cy = 0;
  g_frame_size.cx = 0;
  g_frame_size.cy = 0;
  g_frame_bits = nullptr;
}

// Selama animasi mengecil berjalan, panggilan dari Dart (force = false)
// diabaikan: animasi native melepas overlay sendiri saat selesai.
void EndTransitionCover(HWND window, bool force = false) {
  if (!g_cover_active) return;
  if ((g_anim_active || g_shrink_pending) && !force) return;
  g_anim_active = false;
  g_shrink_pending = false;
  g_cover_active = false;
  if (window != nullptr) {
    KillTimer(window, kCoverSafetyTimerId);
    KillTimer(window, kShrinkStartTimerId);
  }
  // Frame Flutter terakhir harus sudah sampai di layar sebelum overlay lepas.
  for (int i = 0; i < kCoverReleaseFlushes; ++i) DwmFlush();
  DestroyCoverWindow();
  FreeAnimResources();
  ReleaseCoverBitmap();
  if (window != nullptr) SetDwmTransitionsEnabled(window, true);
}

// Dipakai saat jendela dihancurkan: tidak menyentuh HWND induk (sudah tidak
// valid).
void ResetTransitionCover() {
  g_anim_active = false;
  g_shrink_pending = false;
  g_cover_active = false;
  DestroyCoverWindow();
  FreeAnimResources();
  ReleaseCoverBitmap();
}

double ShrinkEase(double progress) {
  if (progress <= 0) return 0;
  if (progress >= 1) return 1;
  // easeOutCubic, sama dengan Curves.easeOutCubic di zoom Flutter.
  const double u = 1 - progress;
  return 1 - u * u * u;
}

// Bagian foto BARU yang digambar ke bingkai |dst_w| x |dst_h|. Selama bentuk
// bingkai tidak jauh beda dari foto, seluruh foto dipakai (diregangkan) tanpa
// dipotong sedikit pun, persis seperti zoom Flutter yang menskala X dan Y
// sendiri-sendiri. Kalau bentuknya sangat beda (misalnya layar potrait), pakai
// skala seragam dan potong tepi foto supaya isi tidak gepeng.
RECT FitNewSourceRect(int src_w, int src_h, int dst_w, int dst_h) {
  const double scale_x = static_cast<double>(dst_w) / src_w;
  const double scale_y = static_cast<double>(dst_h) / src_h;
  const double stretch = scale_x / scale_y;
  if (stretch >= 0.7 && stretch <= 1.43) {
    return RECT{0, 0, src_w, src_h};
  }
  const double scale = scale_x > scale_y ? scale_x : scale_y;
  int crop_w = static_cast<int>(dst_w / scale + 0.5);
  int crop_h = static_cast<int>(dst_h / scale + 0.5);
  if (crop_w > src_w) crop_w = src_w;
  if (crop_h > src_h) crop_h = src_h;
  const int left = (src_w - crop_w) / 2;
  const int top = (src_h - crop_h) / 2;
  return RECT{left, top, left + crop_w, top + crop_h};
}

// Foto isi jendela yang SUDAH berukuran baru. PrintWindow dengan
// PW_RENDERFULLCONTENT mengambil hasil susunan DWM walau jendela tertutup
// overlay. Kalau gagal atau hasilnya hitam polos, animasi memakai cara
// cadangan (foto lama memudar di akhir).
void CaptureNewContent(HWND window) {
  RECT client{};
  if (!GetClientRect(window, &client)) return;
  const int width = client.right - client.left;
  const int height = client.bottom - client.top;
  if (width <= 0 || height <= 0) return;

  HDC screen_dc = GetDC(nullptr);
  if (screen_dc == nullptr) return;
  HDC memory_dc = CreateCompatibleDC(screen_dc);
  BITMAPINFO info{};
  info.bmiHeader.biSize = sizeof(info.bmiHeader);
  info.bmiHeader.biWidth = width;
  info.bmiHeader.biHeight = -height;
  info.bmiHeader.biPlanes = 1;
  info.bmiHeader.biBitCount = 32;
  info.bmiHeader.biCompression = BI_RGB;
  void* bits = nullptr;
  HBITMAP dib = memory_dc != nullptr
                    ? CreateDIBSection(screen_dc, &info, DIB_RGB_COLORS, &bits,
                                       nullptr, 0)
                    : nullptr;
  bool usable = false;
  if (dib != nullptr && bits != nullptr) {
    HGDIOBJ previous = SelectObject(memory_dc, dib);
    if (PrintWindow(window, memory_dc, PW_RENDERFULLCONTENT)) {
      const auto* pixels = static_cast<const uint32_t*>(bits);
      const size_t count = static_cast<size_t>(width) * height;
      // Foto dianggap valid hanya kalau cukup banyak piksel yang BUKAN hitam
      // dan BUKAN warna latar (#c8e0e8), artinya isi Flutter sudah tergambar.
      const int samples = 1024;
      int content_pixels = 0;
      for (int k = 0; k < samples; ++k) {
        const uint32_t px = pixels[static_cast<size_t>(k) * count / samples];
        if ((px & 0x00FFFFFFu) == 0) continue;
        const int r = (px >> 16) & 0xFF;
        const int g = (px >> 8) & 0xFF;
        const int b = px & 0xFF;
        if (std::abs(r - 0xc8) > 4 || std::abs(g - 0xe0) > 4 ||
            std::abs(b - 0xe8) > 4) {
          ++content_pixels;
        }
      }
      usable = content_pixels >= samples / 20;  // minimal 5% piksel isi
    }
    SelectObject(memory_dc, previous);
  }
  if (memory_dc != nullptr) DeleteDC(memory_dc);
  ReleaseDC(nullptr, screen_dc);
  if (usable) {
    g_new_photo = dib;
    g_new_photo_size.cx = width;
    g_new_photo_size.cy = height;
  } else if (dib != nullptr) {
    DeleteObject(dib);
  }
}

// Bagian foto (koordinat foto) yang digambar memenuhi bingkai |dst_w| x
// |dst_h|. Foto dipotong rata di tepinya sebanyak kCropShare dari potongan yang
// dibutuhkan agar rasionya pas; sisa selisih rasio diselesaikan dengan
// peregangan.
RECT FitSourceRect(int src_w, int src_h, int dst_w, int dst_h) {
  const double scale_x = static_cast<double>(dst_w) / src_w;
  const double scale_y = static_cast<double>(dst_h) / src_h;
  const double scale = scale_x > scale_y ? scale_x : scale_y;
  const double full_crop_w = dst_w / scale;
  const double full_crop_h = dst_h / scale;
  // Selisih rasio kecil (landscape ke landscape): bagi dua antara potong dan
  // regang. Selisih besar (misalnya layar potrait): makin condong ke potong
  // penuh, karena regangan sebesar itu terlihat sangat gepeng.
  double share = kCropShare;
  const double mismatch = std::fabs(std::log(scale_x / scale_y));
  const double extra = mismatch / 0.7;
  share += (1.0 - kCropShare) * (extra > 1.0 ? 1.0 : extra);
  int crop_w = static_cast<int>(src_w - (src_w - full_crop_w) * share + 0.5);
  int crop_h = static_cast<int>(src_h - (src_h - full_crop_h) * share + 0.5);
  if (crop_w > src_w) crop_w = src_w;
  if (crop_h > src_h) crop_h = src_h;
  const int left = (src_w - crop_w) / 2;
  const int top = (src_h - crop_h) / 2;
  return RECT{left, top, left + crop_w, top + crop_h};
}

// Satu frame animasi mengecil, digambar ke bitmap yang dipakai ulang: foto
// lama diregangkan ke |target| (koordinat layar); |mix| (0..1) = seberapa
// banyak foto baru yang dicampur; sudut dibulatkan lewat region jendela;
// |alpha| untuk memudar (hanya cara cadangan).
bool RenderShrinkFrame(const RECT& target, int radius, BYTE alpha,
                       double mix) {
  if (g_cover_window == nullptr || g_frame_dc == nullptr) return false;
  const int width = target.right - target.left;
  const int height = target.bottom - target.top;
  if (width <= 0 || height <= 0 || width > g_frame_size.cx ||
      height > g_frame_size.cy) {
    return false;
  }

  HDC dc = g_frame_dc;
  SetStretchBltMode(dc, COLORONCOLOR);
  RECT new_src{};
  if (g_new_dc != nullptr) {
    new_src = FitNewSourceRect(g_new_photo_size.cx, g_new_photo_size.cy, width,
                               height);
  }
  if (g_new_dc != nullptr && mix >= 1.0) {
    StretchBlt(dc, 0, 0, width, height, g_new_dc, new_src.left, new_src.top,
               new_src.right - new_src.left, new_src.bottom - new_src.top,
               SRCCOPY);
  } else {
    if (g_old_dc != nullptr) {
      const RECT old_src = FitSourceRect(g_cover_bitmap_size.cx,
                                         g_cover_bitmap_size.cy, width, height);
      StretchBlt(dc, 0, 0, width, height, g_old_dc, old_src.left,
                 old_src.top, old_src.right - old_src.left,
                 old_src.bottom - old_src.top, SRCCOPY);
    } else {
      RECT local{0, 0, width, height};
      HBRUSH brush = CreateSolidBrush(kCoverBackground);
      if (brush != nullptr) {
        FillRect(dc, &local, brush);
        DeleteObject(brush);
      }
    }
    if (g_new_dc != nullptr && mix > 0.0) {
      BLENDFUNCTION blend{AC_SRC_OVER, 0, static_cast<BYTE>(mix * 255 + 0.5),
                          0};
      AlphaBlend(dc, 0, 0, width, height, g_new_dc, new_src.left, new_src.top,
                 new_src.right - new_src.left, new_src.bottom - new_src.top,
                 blend);
    }
  }
  GdiFlush();
  if (g_frame_bits == nullptr) return false;
  ApplyRoundedAlpha(static_cast<uint32_t*>(g_frame_bits), g_frame_size.cx,
                    width, height, radius);

  POINT destination{target.left, target.top};
  SIZE size{width, height};
  POINT source{0, 0};
  BLENDFUNCTION blend{AC_SRC_OVER, 0, alpha, AC_SRC_ALPHA};
  return UpdateLayeredWindow(g_cover_window, nullptr, &destination, &size, dc,
                             &source, 0, &blend, ULW_ALPHA) != FALSE;
}

// Satu langkah animasi; langkah berikutnya dijadwalkan lewat pesan jendela dan
// dipatok ke vsync dengan DwmFlush supaya gerakannya rata.
void StepShrinkAnimation(HWND window) {
  if (!g_anim_active || !g_cover_active) return;
  LARGE_INTEGER now{}, frequency{};
  QueryPerformanceCounter(&now);
  QueryPerformanceFrequency(&frequency);
  const double elapsed_ms =
      (now.QuadPart - g_anim_start.QuadPart) * 1000.0 / frequency.QuadPart;
  const double progress = elapsed_ms >= kCoverShrinkMs
                              ? 1.0
                              : elapsed_ms / kCoverShrinkMs;
  const double eased = ShrinkEase(progress);

  auto lerp = [eased](LONG from, LONG to) {
    return static_cast<LONG>(from + (to - from) * eased + 0.5);
  };
  RECT rect{lerp(g_cover_old_rect.left, g_anim_to.left),
            lerp(g_cover_old_rect.top, g_anim_to.top),
            lerp(g_cover_old_rect.right, g_anim_to.right),
            lerp(g_cover_old_rect.bottom, g_anim_to.bottom)};
  const int dpi = GetDpiForWindow(window);
  // Sudut cepat membulat penuh (dalam ~25% gerakan pertama).
  const double round_amount = eased * 4 > 1.0 ? 1.0 : eased * 4;
  const int radius = static_cast<int>(
      MulDiv(kWindowCornerRadius, dpi > 0 ? dpi : 96, 96) * round_amount +
      0.5);

  double alpha = 255;
  double mix = 0;
  if (g_new_dc != nullptr) {
    // Geser dari foto lama ke foto baru selagi gerakan masih cepat.
    const double x = progress / kCoverMixEnd;
    mix = x >= 1 ? 1 : x * x * (3 - 2 * x);
  } else if (progress > kCoverFadeStart) {
    // Cara cadangan: foto lama memudar di akhir.
    alpha = 255 * (1 - (progress - kCoverFadeStart) / (1 - kCoverFadeStart));
  }
  RenderShrinkFrame(
      rect, radius,
      static_cast<BYTE>(alpha < 0 ? 0 : (alpha > 255 ? 255 : alpha)), mix);

  if (progress >= 1.0) {
    EndTransitionCover(window, true);
    return;
  }
  DwmFlush();
  PostMessage(window, kCoverAnimMessage, 0, 0);
}

// Foto "baru" dari piksel RGBA yang digambar Flutter sendiri (tidak lewat
// PrintWindow, jadi tidak bergantung pada susunan DWM). Mengembalikan false
// kalau datanya tidak valid.
bool SetNewPhotoFromRgba(const std::vector<uint8_t>& rgba, int width,
                         int height) {
  if (width <= 0 || height <= 0 ||
      rgba.size() < static_cast<size_t>(width) * height * 4) {
    return false;
  }
  HDC screen_dc = GetDC(nullptr);
  if (screen_dc == nullptr) return false;
  BITMAPINFO info{};
  info.bmiHeader.biSize = sizeof(info.bmiHeader);
  info.bmiHeader.biWidth = width;
  info.bmiHeader.biHeight = -height;
  info.bmiHeader.biPlanes = 1;
  info.bmiHeader.biBitCount = 32;
  info.bmiHeader.biCompression = BI_RGB;
  void* bits = nullptr;
  HBITMAP dib = CreateDIBSection(screen_dc, &info, DIB_RGB_COLORS, &bits,
                                 nullptr, 0);
  ReleaseDC(nullptr, screen_dc);
  if (dib == nullptr || bits == nullptr) {
    if (dib != nullptr) DeleteObject(dib);
    return false;
  }
  // Komposit di atas warna latar aplikasi supaya piksel transparan tidak
  // jadi hitam.
  // Sama dengan kCoverBackground (RGB 0xc8, 0xe0, 0xe8). Tidak pakai
  // GetRValue/GetGValue/GetBValue: makro itu men-cast konstanta ke BYTE dan
  // memicu warning C4310 (dianggap error oleh /WX).
  const int bg_r = 0xc8;
  const int bg_g = 0xe0;
  const int bg_b = 0xe8;
  auto* out = static_cast<uint32_t*>(bits);
  const size_t count = static_cast<size_t>(width) * height;
  for (size_t i = 0; i < count; ++i) {
    const int r = rgba[i * 4 + 0];
    const int g = rgba[i * 4 + 1];
    const int b = rgba[i * 4 + 2];
    const int a = rgba[i * 4 + 3];
    const int ir = (r * a + bg_r * (255 - a)) / 255;
    const int ig = (g * a + bg_g * (255 - a)) / 255;
    const int ib = (b * a + bg_b * (255 - a)) / 255;
    out[i] = 0xFF000000u | (static_cast<uint32_t>(ir) << 16) |
             (static_cast<uint32_t>(ig) << 8) | static_cast<uint32_t>(ib);
  }
  if (g_new_photo != nullptr) DeleteObject(g_new_photo);
  g_new_photo = dib;
  g_new_photo_size.cx = width;
  g_new_photo_size.cy = height;
  return true;
}

// Mengembalikan jalur yang dipakai untuk foto baru (dilaporkan ke Dart untuk
// debug): 0 = animasi tidak dimulai, 1 = foto dari Flutter, 2 = PrintWindow,
// 3 = tidak ada foto baru (cara cadangan: foto lama memudar), 4 = animasi
// dimulai tapi buffer frame gagal.
int StartShrinkAnimation(HWND window,
                         const std::vector<uint8_t>* photo_rgba = nullptr,
                         int photo_width = 0, int photo_height = 0) {
  int mode = 0;
  g_shrink_pending = false;
  KillTimer(window, kShrinkStartTimerId);
  if (!g_cover_active) return 0;
  RECT now{};
  if (!GetWindowRect(window, &now)) {
    EndTransitionCover(window, true);
    return 0;
  }
  g_anim_to = now;

  const int frame_width = (g_cover_old_rect.right - g_cover_old_rect.left) >
                                  (now.right - now.left)
                              ? g_cover_old_rect.right - g_cover_old_rect.left
                              : now.right - now.left;
  const int frame_height = (g_cover_old_rect.bottom - g_cover_old_rect.top) >
                                   (now.bottom - now.top)
                               ? g_cover_old_rect.bottom - g_cover_old_rect.top
                               : now.bottom - now.top;
  HDC screen_dc = GetDC(nullptr);
  if (screen_dc != nullptr && frame_width > 0 && frame_height > 0) {
    BITMAPINFO info{};
    info.bmiHeader.biSize = sizeof(info.bmiHeader);
    info.bmiHeader.biWidth = frame_width;
    info.bmiHeader.biHeight = -frame_height;
    info.bmiHeader.biPlanes = 1;
    info.bmiHeader.biBitCount = 32;
    info.bmiHeader.biCompression = BI_RGB;
    void* bits = nullptr;
    g_frame_dib = CreateDIBSection(screen_dc, &info, DIB_RGB_COLORS, &bits,
                                   nullptr, 0);
    g_frame_bits = bits;
    g_frame_dc = CreateCompatibleDC(screen_dc);
    if (g_frame_dib != nullptr && g_frame_dc != nullptr) {
      g_frame_previous = SelectObject(g_frame_dc, g_frame_dib);
      g_frame_size.cx = frame_width;
      g_frame_size.cy = frame_height;
    }
    if (g_cover_bitmap != nullptr) {
      g_old_dc = CreateCompatibleDC(screen_dc);
      if (g_old_dc != nullptr) {
        g_old_previous = SelectObject(g_old_dc, g_cover_bitmap);
      }
    }
    // Utamakan foto dari Flutter; PrintWindow hanya cadangan.
    if (photo_rgba != nullptr &&
        SetNewPhotoFromRgba(*photo_rgba, photo_width, photo_height)) {
      mode = 1;
    } else {
      CaptureNewContent(window);
      if (g_new_photo != nullptr) mode = 2;
    }
    if (g_new_photo != nullptr) {
      g_new_dc = CreateCompatibleDC(screen_dc);
      if (g_new_dc != nullptr) {
        g_new_previous = SelectObject(g_new_dc, g_new_photo);
      }
    }
  }
  if (screen_dc != nullptr) ReleaseDC(nullptr, screen_dc);

  if (g_frame_size.cx == 0) {
    OutputDebugStringW(L"[PocketR] shrink: buffer frame gagal dibuat\n");
    EndTransitionCover(window, true);
    return 4;
  }
  if (g_new_dc == nullptr) {
    OutputDebugStringW(
        L"[PocketR] shrink: foto baru tidak valid, pakai cara cadangan\n");
  }
  if (g_new_dc == nullptr) mode = 3;
  g_anim_active = true;
  // Jam animasi mulai setelah semua foto siap, supaya tidak ada gerakan yang
  // terpotong.
  QueryPerformanceCounter(&g_anim_start);
  PostMessage(window, kCoverAnimMessage, 0, 0);
  return mode;
}

// Mengembalikan false kalau tidak bisa (misalnya jendela sedang minimize);
// pemanggil lalu memakai cara biasa.
bool ChangeMaximizeWithoutTransition(HWND window, bool maximize) {
  if (window == nullptr || IsIconic(window)) return false;
  if (maximize == (IsZoomed(window) != FALSE)) return true;
  EndTransitionCover(window, true);
  const bool covered = BeginTransitionCover(window, maximize);
  SetDwmTransitionsEnabled(window, false);
  ShowWindow(window, maximize ? SW_MAXIMIZE : SW_RESTORE);
  if (!covered) {
    OutputDebugStringW(
        L"[PocketR] cover tidak jalan, pakai maximize/restore biasa (akan "
        L"kedip)\n");
    SetDwmTransitionsEnabled(window, true);
    return true;
  }
  // Animasi DWM bawaan tetap dimatikan sampai overlay dilepas
  // (EndTransitionCover), supaya animasinya tidak mulai terlambat di balik
  // overlay.
  if (maximize) {
    // Membesar: overlay sudah seluas area kerja; isi Flutter yang zoom.
    RECT now{};
    if (GetWindowRect(window, &now)) {
      UpdateCover(now, IsZoomed(window) == FALSE);
    }
  } else {
    // Mengecil: tunggu Flutter menggambar layout ukuran baru (Dart memanggil
    // startShrinkAnimation); timer cadangan memulai sendiri kalau tidak datang.
    g_shrink_pending = true;
    SetTimer(window, kShrinkStartTimerId, kShrinkStartFallbackMs, nullptr);
  }
  return true;
}

bool IsOwnedFileDialog(HWND window) {
  if (window == g_owner_window || !IsWindowVisible(window) ||
      GetAncestor(window, GA_ROOTOWNER) != g_owner_window) {
    return false;
  }
  wchar_t class_name[64]{};
  return GetClassName(window, class_name, ARRAYSIZE(class_name)) > 0 &&
         wcscmp(class_name, L"#32770") == 0;
}

void RequestFileDialogClose(HWND window) {
  PostMessage(window, WM_COMMAND, MAKEWPARAM(IDCANCEL, BN_CLICKED), 0);
  PostMessage(window, WM_CLOSE, 0, 0);
}

BOOL CALLBACK CancelOwnedFileDialog(HWND window, LPARAM) {
  if (IsOwnedFileDialog(window)) {
    RequestFileDialogClose(window);
  }
  return TRUE;
}

BOOL CALLBACK CloseDialogIfClickedOutside(HWND window, LPARAM lparam) {
  const auto* point = reinterpret_cast<const POINT*>(lparam);
  if (!IsOwnedFileDialog(window)) {
    return TRUE;
  }
  RECT bounds{};
  if (GetWindowRect(window, &bounds) && !PtInRect(&bounds, *point)) {
    RequestFileDialogClose(window);
  }
  return TRUE;
}

LRESULT CALLBACK DialogMouseHook(int code, WPARAM wparam, LPARAM lparam) {
  if (code == HC_ACTION && wparam == WM_LBUTTONDOWN &&
      g_owner_window != nullptr) {
    const auto* info = reinterpret_cast<const MSLLHOOKSTRUCT*>(lparam);
    POINT point = info->pt;
    EnumWindows(CloseDialogIfClickedOutside, reinterpret_cast<LPARAM>(&point));
  }
  return CallNextHookEx(g_mouse_hook, code, wparam, lparam);
}

bool StartDialogDismissHook(HWND owner_window) {
  StopDialogDismissHook();
  g_owner_window = owner_window;
  std::promise<bool> hook_installed;
  auto hook_result = hook_installed.get_future();
  g_mouse_hook_thread = std::thread(
      [promise = std::move(hook_installed)]() mutable {
        g_mouse_hook_thread_id = GetCurrentThreadId();
        g_mouse_hook = SetWindowsHookEx(WH_MOUSE_LL, DialogMouseHook,
                                        GetModuleHandle(nullptr), 0);
        MSG message{};
        PeekMessage(&message, nullptr, WM_USER, WM_USER, PM_NOREMOVE);
        promise.set_value(g_mouse_hook != nullptr);
        if (g_mouse_hook == nullptr) return;

        while (GetMessage(&message, nullptr, 0, 0) > 0) {
        }
        UnhookWindowsHookEx(g_mouse_hook);
        g_mouse_hook = nullptr;
      });
  if (!hook_result.get()) {
    if (g_mouse_hook_thread.joinable()) g_mouse_hook_thread.join();
    g_owner_window = nullptr;
    g_mouse_hook_thread_id = 0;
    return false;
  }
  return true;
}

void StopDialogDismissHook() {
  if (g_owner_window != nullptr) {
    EnumWindows(CancelOwnedFileDialog, 0);
  }
  if (g_mouse_hook_thread.joinable()) {
    if (g_mouse_hook_thread_id != 0) {
      PostThreadMessage(g_mouse_hook_thread_id, WM_QUIT, 0, 0);
    }
    g_mouse_hook_thread.join();
  }
  g_mouse_hook = nullptr;
  g_owner_window = nullptr;
  g_mouse_hook_thread_id = 0;
}

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  window_state_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), kWindowStateChannelName,
          &flutter::StandardMethodCodec::GetInstance());
  window_state_channel_->SetMethodCallHandler(
      [this](const auto& call, auto result) {
        if (call.method_name() == "readyForFileOpen") {
          dart_file_open_handler_ready_ = true;
          for (const auto& path : pending_file_opens_) {
            window_state_channel_->InvokeMethod(
                "openFile",
                std::make_unique<flutter::EncodableValue>(path));
          }
          pending_file_opens_.clear();
          result->Success(flutter::EncodableValue(true));
          return;
        }
        if (call.method_name() == "dismissDialogOnOutsideClick") {
          result->Success(
              flutter::EncodableValue(StartDialogDismissHook(GetHandle())));
          return;
        }
        if (call.method_name() == "animateMaximize") {
          const auto* animate_arguments =
              std::get_if<flutter::EncodableMap>(call.arguments());
          bool maximize = false;
          if (animate_arguments != nullptr) {
            const auto found =
                animate_arguments->find(flutter::EncodableValue("maximize"));
            if (found != animate_arguments->end()) {
              if (const auto* value = std::get_if<bool>(&found->second)) {
                maximize = *value;
              }
            }
          }
          result->Success(flutter::EncodableValue(
              !is_fullscreen_ &&
              ChangeMaximizeWithoutTransition(GetHandle(), maximize)));
          return;
        }
        if (call.method_name() == "endTransitionCover") {
          EndTransitionCover(GetHandle());
          result->Success(flutter::EncodableValue(true));
          return;
        }
        if (call.method_name() == "startShrinkAnimation") {
          int shrink_mode = -1;  // -1 = tidak ada shrink yang menunggu
          if (g_shrink_pending) {
            const std::vector<uint8_t>* pixels = nullptr;
            int photo_width = 0;
            int photo_height = 0;
            if (const auto* photo_arguments =
                    std::get_if<flutter::EncodableMap>(call.arguments())) {
              const auto width_it =
                  photo_arguments->find(flutter::EncodableValue("width"));
              const auto height_it =
                  photo_arguments->find(flutter::EncodableValue("height"));
              const auto pixels_it =
                  photo_arguments->find(flutter::EncodableValue("pixels"));
              if (width_it != photo_arguments->end() &&
                  height_it != photo_arguments->end() &&
                  pixels_it != photo_arguments->end()) {
                const auto* w = std::get_if<int32_t>(&width_it->second);
                const auto* h = std::get_if<int32_t>(&height_it->second);
                pixels = std::get_if<std::vector<uint8_t>>(&pixels_it->second);
                if (w != nullptr && h != nullptr) {
                  photo_width = *w;
                  photo_height = *h;
                } else {
                  pixels = nullptr;
                }
              }
            }
            shrink_mode = StartShrinkAnimation(GetHandle(), pixels, photo_width,
                                               photo_height);
          }
          result->Success(flutter::EncodableValue(shrink_mode));
          return;
        }
        if (call.method_name() == "stopDismissDialog") {
          StopDialogDismissHook();
          result->Success(flutter::EncodableValue(true));
          return;
        }
        if (call.method_name() != "setFullScreen") {
          result->NotImplemented();
          return;
        }

        const auto* arguments =
            std::get_if<flutter::EncodableMap>(call.arguments());
        if (arguments == nullptr) {
          result->Error("invalid_arguments",
                        "Expected fullscreen arguments.");
          return;
        }

        const auto fullscreen_iterator =
            arguments->find(flutter::EncodableValue("isFullScreen"));
        const auto maximize_iterator =
            arguments->find(flutter::EncodableValue("maximize"));
        if (fullscreen_iterator == arguments->end() ||
            maximize_iterator == arguments->end()) {
          result->Error("invalid_arguments",
                        "Missing fullscreen state arguments.");
          return;
        }

        const auto* fullscreen =
            std::get_if<bool>(&fullscreen_iterator->second);
        const auto* maximize = std::get_if<bool>(&maximize_iterator->second);
        if (fullscreen == nullptr || maximize == nullptr) {
          result->Error("invalid_arguments",
                        "Fullscreen state arguments must be booleans.");
          return;
        }

        if (!SetFullScreen(*fullscreen, *maximize)) {
          result->Error("window_transition_failed",
                        "Could not change the window display mode.");
          return;
        }
        result->Success(flutter::EncodableValue(true));
      });

  return true;
}

void FlutterWindow::OnDestroy() {
  StopDialogDismissHook();
  ResetTransitionCover();
  if (window_state_channel_) {
    window_state_channel_->SetMethodCallHandler({});
    window_state_channel_.reset();
  }

  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

bool FlutterWindow::SetFullScreen(bool is_fullscreen, bool maximize_on_exit) {
  HWND window = GetHandle();
  if (window == nullptr) return false;
  if (is_fullscreen == is_fullscreen_) return true;

  if (is_fullscreen) {
    WINDOWPLACEMENT placement{};
    placement.length = sizeof(placement);
    if (!GetWindowPlacement(window, &placement)) return false;

    const LONG_PTR style = GetWindowLongPtr(window, GWL_STYLE);
    MONITORINFO monitor_info{};
    monitor_info.cbSize = sizeof(monitor_info);
    const HMONITOR monitor =
        MonitorFromWindow(window, MONITOR_DEFAULTTONEAREST);
    if (!GetMonitorInfo(monitor, &monitor_info)) return false;

    window_placement_before_fullscreen_ = placement;
    window_style_before_fullscreen_ = style;
    SetLastError(ERROR_SUCCESS);
    SetWindowLongPtr(window, GWL_STYLE,
                     style & ~(WS_MAXIMIZE | WS_CAPTION | WS_THICKFRAME |
                               WS_MAXIMIZEBOX));
    if (GetLastError() != ERROR_SUCCESS) return false;

    const RECT& bounds = monitor_info.rcMonitor;
    if (!SetWindowPos(window, HWND_TOP, bounds.left, bounds.top,
                      bounds.right - bounds.left,
                      bounds.bottom - bounds.top,
                      SWP_NOACTIVATE | SWP_NOOWNERZORDER | SWP_FRAMECHANGED)) {
      SetWindowLongPtr(window, GWL_STYLE, style & ~WS_MAXIMIZE);
      SetWindowPos(window, nullptr, 0, 0, 0, 0,
                   SWP_NOACTIVATE | SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER |
                       SWP_FRAMECHANGED);
      return false;
    }

    is_fullscreen_ = true;
    return true;
  }

  SetLastError(ERROR_SUCCESS);
  SetWindowLongPtr(window, GWL_STYLE,
                   window_style_before_fullscreen_ & ~WS_MAXIMIZE);
  if (GetLastError() != ERROR_SUCCESS) return false;

  if (!SetWindowPos(window, nullptr, 0, 0, 0, 0,
                    SWP_NOACTIVATE | SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER |
                        SWP_FRAMECHANGED)) {
    return false;
  }

  if (maximize_on_exit) {
    ShowWindow(window, SW_MAXIMIZE);

    WINDOWPLACEMENT placement{};
    placement.length = sizeof(placement);
    if (!GetWindowPlacement(window, &placement)) return false;
    placement.rcNormalPosition =
        window_placement_before_fullscreen_.rcNormalPosition;
    if (!SetWindowPlacement(window, &placement)) return false;
  } else {
    WINDOWPLACEMENT placement = window_placement_before_fullscreen_;
    placement.length = sizeof(placement);
    placement.showCmd = SW_SHOWNORMAL;
    if (!SetWindowPlacement(window, &placement)) return false;
  }

  is_fullscreen_ = false;
  return true;
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  if (message == WM_GETMINMAXINFO) {
    auto* min_max_info = reinterpret_cast<MINMAXINFO*>(lparam);
    MONITORINFO monitor_info{};
    monitor_info.cbSize = sizeof(monitor_info);
    HMONITOR monitor = MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
    if (min_max_info != nullptr && GetMonitorInfo(monitor, &monitor_info)) {
      min_max_info->ptMaxPosition.x =
          monitor_info.rcWork.left - monitor_info.rcMonitor.left;
      min_max_info->ptMaxPosition.y =
          monitor_info.rcWork.top - monitor_info.rcMonitor.top;
      min_max_info->ptMaxSize.x =
          monitor_info.rcWork.right - monitor_info.rcWork.left;
      min_max_info->ptMaxSize.y =
          monitor_info.rcWork.bottom - monitor_info.rcWork.top;
      return 0;
    }
  }

  if (message == WM_COPYDATA) {
    const auto* data = reinterpret_cast<const COPYDATASTRUCT*>(lparam);
    if (data == nullptr || data->dwData != kOpenFileMessage ||
        data->lpData == nullptr || data->cbData == 0 ||
        data->cbData > 131072) {
      return FALSE;
    }
    const auto* path = static_cast<const char*>(data->lpData);
    if (path[data->cbData - 1] != '\0') return FALSE;
    std::string file_path(path, data->cbData - 1);
    if (file_path.find('\0') != std::string::npos) return FALSE;
    ShowWindow(hwnd, IsIconic(hwnd) ? SW_RESTORE : SW_SHOW);
    SetForegroundWindow(hwnd);
    if (dart_file_open_handler_ready_) {
      window_state_channel_->InvokeMethod(
          "openFile", std::make_unique<flutter::EncodableValue>(file_path));
    } else {
      pending_file_opens_.push_back(std::move(file_path));
    }
    return TRUE;
  }

  // Penutup transisi sekarang jendela overlay tersendiri, jadi induk tidak
  // perlu menggambar apa pun; cukup timer pengaman supaya overlay pasti lepas.
  if (message == WM_TIMER && wparam == kShrinkStartTimerId) {
    KillTimer(hwnd, kShrinkStartTimerId);
    if (g_shrink_pending) StartShrinkAnimation(hwnd);
    return 0;
  }
  if (message == WM_TIMER && g_cover_active && wparam == kCoverSafetyTimerId) {
    EndTransitionCover(hwnd, true);
    return 0;
  }
  if (message == kCoverAnimMessage) {
    StepShrinkAnimation(hwnd);
    return 0;
  }

  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
