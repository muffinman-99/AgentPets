"""The few Win32 calls the app needs, through ctypes so there is nothing to install."""

import ctypes
import queue
import struct
import threading
from ctypes import wintypes
from pathlib import Path

kernel32 = ctypes.WinDLL("kernel32", use_last_error=True)
user32 = ctypes.WinDLL("user32", use_last_error=True)
shell32 = ctypes.WinDLL("shell32", use_last_error=True)
gdi32 = ctypes.WinDLL("gdi32", use_last_error=True)
ntdll = ctypes.WinDLL("ntdll")

HANDLE = wintypes.HANDLE
kernel32.CreateToolhelp32Snapshot.restype = HANDLE
kernel32.OpenProcess.restype = HANDLE
kernel32.OpenProcess.argtypes = [wintypes.DWORD, wintypes.BOOL, wintypes.DWORD]
kernel32.CloseHandle.argtypes = [HANDLE]
kernel32.Process32FirstW.argtypes = [HANDLE, ctypes.c_void_p]
kernel32.Process32NextW.argtypes = [HANDLE, ctypes.c_void_p]
kernel32.QueryFullProcessImageNameW.argtypes = [HANDLE, wintypes.DWORD, wintypes.LPWSTR, ctypes.c_void_p]
kernel32.GetProcessTimes.argtypes = [HANDLE] + [ctypes.c_void_p] * 4
ntdll.NtQueryInformationProcess.argtypes = [HANDLE, ctypes.c_int, ctypes.c_void_p, wintypes.ULONG, ctypes.c_void_p]
user32.GetForegroundWindow.restype = wintypes.HWND
user32.GetParent.restype = wintypes.HWND
user32.GetParent.argtypes = [wintypes.HWND]


# ---------- processes ----------

class PROCESSENTRY32W(ctypes.Structure):
    _fields_ = [
        ("dwSize", wintypes.DWORD), ("cntUsage", wintypes.DWORD),
        ("th32ProcessID", wintypes.DWORD), ("th32DefaultHeapID", ctypes.c_size_t),
        ("th32ModuleID", wintypes.DWORD), ("cntThreads", wintypes.DWORD),
        ("th32ParentProcessID", wintypes.DWORD), ("pcPriClassBase", wintypes.LONG),
        ("dwFlags", wintypes.DWORD), ("szExeFile", wintypes.WCHAR * 260),
    ]


def processes() -> list:
    """[(pid, parent pid, lower-case exe name)]"""
    snapshot = kernel32.CreateToolhelp32Snapshot(0x2, 0)
    entry = PROCESSENTRY32W()
    entry.dwSize = ctypes.sizeof(entry)
    out = []
    more = kernel32.Process32FirstW(snapshot, ctypes.byref(entry))
    while more:
        out.append((entry.th32ProcessID, entry.th32ParentProcessID, entry.szExeFile.lower()))
        more = kernel32.Process32NextW(snapshot, ctypes.byref(entry))
    kernel32.CloseHandle(snapshot)
    return out


def _with_process(pid, fn, default):
    handle = kernel32.OpenProcess(0x1000, False, pid)  # QUERY_LIMITED_INFORMATION
    if not handle:
        return default
    try:
        return fn(handle)
    finally:
        kernel32.CloseHandle(handle)


def exe_path(pid: int) -> str:
    def query(handle):
        buf = ctypes.create_unicode_buffer(1024)
        size = wintypes.DWORD(len(buf))
        ok = kernel32.QueryFullProcessImageNameW(handle, 0, buf, ctypes.byref(size))
        return buf.value if ok else ""
    return _with_process(pid, query, "")


def command_line(pid: int) -> str:
    """Needed for CLIs that run as node.exe or python.exe."""
    def query(handle):
        buf = ctypes.create_string_buffer(8192)
        if ntdll.NtQueryInformationProcess(handle, 60, buf, len(buf), None) != 0:
            return ""
        length = struct.unpack_from("H", buf)[0]
        address = ctypes.c_void_p.from_buffer(buf, ctypes.sizeof(ctypes.c_void_p)).value
        return ctypes.wstring_at(address, length // 2) if address else ""
    return _with_process(pid, query, "")


def cpu_seconds(pid: int):
    def query(handle):
        times = [wintypes.FILETIME() for _ in range(4)]
        if not kernel32.GetProcessTimes(handle, *(ctypes.byref(t) for t in times)):
            return None
        return sum((t.dwHighDateTime << 32 | t.dwLowDateTime) for t in times[2:]) / 1e7
    return _with_process(pid, query, None)


# ---------- foreground, idle, windows ----------

class LASTINPUTINFO(ctypes.Structure):
    _fields_ = [("cbSize", wintypes.UINT), ("dwTime", wintypes.DWORD)]


def frontmost_exe() -> str:
    pid = wintypes.DWORD()
    user32.GetWindowThreadProcessId(user32.GetForegroundWindow(), ctypes.byref(pid))
    return Path(exe_path(pid.value)).name.lower()


def user_idle_seconds() -> float:
    info = LASTINPUTINFO(ctypes.sizeof(LASTINPUTINFO), 0)
    user32.GetLastInputInfo(ctypes.byref(info))
    return ((kernel32.GetTickCount() - info.dwTime) & 0xFFFFFFFF) / 1000


def activate_window(exes) -> bool:
    """Bring the top-most titled window of the first matching program to the front."""
    windows = []

    @ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HWND, wintypes.LPARAM)
    def visit(hwnd, _):
        if user32.IsWindowVisible(wintypes.HWND(hwnd)) and user32.GetWindowTextLengthW(wintypes.HWND(hwnd)):
            pid = wintypes.DWORD()
            user32.GetWindowThreadProcessId(wintypes.HWND(hwnd), ctypes.byref(pid))
            windows.append((Path(exe_path(pid.value)).name.lower(), hwnd))
        return True

    user32.EnumWindows(visit, 0)
    for exe in exes:  # in order of preference
        for name, found in windows:
            if name == exe:
                hwnd = wintypes.HWND(found)
                if user32.IsIconic(hwnd):
                    user32.ShowWindow(hwnd, 9)  # SW_RESTORE
                user32.SetForegroundWindow(hwnd)
                return True
    return False


def work_area() -> tuple:
    rect = wintypes.RECT()
    user32.SystemParametersInfoW(0x30, 0, ctypes.byref(rect), 0)
    return rect.left, rect.top, rect.right, rect.bottom


def toplevel_handle(widget) -> int:
    return user32.GetParent(wintypes.HWND(widget.winfo_id())) or widget.winfo_id()


def round_corners(widget, width: int, height: int, radius: int) -> None:
    region = gdi32.CreateRoundRectRgn(0, 0, width + 1, height + 1, radius, radius)
    user32.SetWindowRgn(wintypes.HWND(toplevel_handle(widget)), HANDLE(region), True)


def blur_behind(widget) -> None:
    """Frosted glass. Undocumented but stable; a plain translucent plate remains if it fails."""
    class Accent(ctypes.Structure):
        _fields_ = [("state", ctypes.c_int), ("flags", ctypes.c_int), ("color", wintypes.DWORD), ("anim", ctypes.c_int)]

    class Data(ctypes.Structure):
        _fields_ = [("attribute", ctypes.c_int), ("data", ctypes.c_void_p), ("size", ctypes.c_size_t)]

    try:
        accent = Accent(3, 0, 0, 0)  # ACCENT_ENABLE_BLURBEHIND
        data = Data(19, ctypes.cast(ctypes.byref(accent), ctypes.c_void_p), ctypes.sizeof(accent))
        user32.SetWindowCompositionAttribute(wintypes.HWND(toplevel_handle(widget)), ctypes.byref(data))
    except (AttributeError, OSError):
        pass


# ---------- tray icon and notifications ----------

def write_icon(path: Path, grid: list, palette: dict) -> None:
    """A 32x32 .ico from a 16x16 pixel grid."""
    pixels = bytearray()
    for row in reversed(grid):
        line = bytearray()
        for ch in row.ljust(16, ".")[:16]:
            color = palette.get(ch)
            bgra = bytes((int(color[5:7], 16), int(color[3:5], 16), int(color[1:3], 16), 255)) if color else b"\0" * 4
            line += bgra * 2
        pixels += line * 2
    header = struct.pack("<IiiHHIIiiII", 40, 32, 64, 1, 32, 0, len(pixels), 0, 0, 0, 0)
    image = header + bytes(pixels) + b"\0" * (4 * 32)
    path.write_bytes(struct.pack("<HHH", 0, 1, 1) + struct.pack("<BBBBHHII", 32, 32, 0, 0, 1, 32, len(image), 22) + image)


WNDPROC = ctypes.WINFUNCTYPE(ctypes.c_ssize_t, wintypes.HWND, wintypes.UINT, wintypes.WPARAM, wintypes.LPARAM)
user32.DefWindowProcW.restype = ctypes.c_ssize_t
user32.DefWindowProcW.argtypes = [wintypes.HWND, wintypes.UINT, wintypes.WPARAM, wintypes.LPARAM]
user32.CreateWindowExW.restype = wintypes.HWND
user32.LoadImageW.restype = HANDLE
user32.PostMessageW.argtypes = [wintypes.HWND, wintypes.UINT, wintypes.WPARAM, wintypes.LPARAM]


class WNDCLASSW(ctypes.Structure):
    _fields_ = [("style", wintypes.UINT), ("lpfnWndProc", WNDPROC), ("cbClsExtra", ctypes.c_int),
                ("cbWndExtra", ctypes.c_int), ("hInstance", HANDLE), ("hIcon", HANDLE), ("hCursor", HANDLE),
                ("hbrBackground", HANDLE), ("lpszMenuName", wintypes.LPCWSTR), ("lpszClassName", wintypes.LPCWSTR)]


class NOTIFYICONDATAW(ctypes.Structure):
    _fields_ = [("cbSize", wintypes.DWORD), ("hWnd", wintypes.HWND), ("uID", wintypes.UINT),
                ("uFlags", wintypes.UINT), ("uCallbackMessage", wintypes.UINT), ("hIcon", HANDLE),
                ("szTip", wintypes.WCHAR * 128), ("dwState", wintypes.DWORD), ("dwStateMask", wintypes.DWORD),
                ("szInfo", wintypes.WCHAR * 256), ("uVersion", wintypes.UINT), ("szInfoTitle", wintypes.WCHAR * 64),
                ("dwInfoFlags", wintypes.DWORD), ("guidItem", ctypes.c_byte * 16), ("hBalloonIcon", HANDLE)]


class Tray:
    """Runs on its own thread so its window procedure never re-enters Tk. Clicks arrive in `events`."""

    CALLBACK, UPDATE, STOP = 0x8001, 0x8002, 0x8003

    def __init__(self):
        self.events = queue.Queue()
        self.pending = queue.Queue()
        self.hwnd = None
        self.ready = threading.Event()
        self.thread = threading.Thread(target=self._run, daemon=True)
        self.thread.start()
        self.ready.wait(3)

    def _send(self, message):
        if self.hwnd:
            user32.PostMessageW(self.hwnd, message, 0, 0)

    def set_icon(self, path: Path, tip: str):
        self.pending.put(("icon", str(path), tip))
        self._send(self.UPDATE)

    def notify(self, title: str, body: str):
        self.pending.put(("notify", title, body))
        self._send(self.UPDATE)

    def stop(self):
        self._send(self.STOP)
        self.thread.join(2)

    def _run(self):
        data = NOTIFYICONDATAW()
        data.cbSize = ctypes.sizeof(data)
        data.uID = 1
        data.uCallbackMessage = self.CALLBACK
        added = [False]
        restarted = user32.RegisterWindowMessageW("TaskbarCreated")  # Explorer restarted

        def shell(action, flags):
            data.uFlags = flags
            return shell32.Shell_NotifyIconW(action, ctypes.byref(data))

        def apply():
            while not self.pending.empty():
                item = self.pending.get()
                if item[0] == "icon":
                    old = data.hIcon
                    data.hIcon = user32.LoadImageW(None, item[1], 1, 0, 0, 0x10)
                    data.szTip = item[2][:127]
                    added[0] = shell(1 if added[0] else 0, 0x87) or added[0]
                    if old:
                        user32.DestroyIcon(HANDLE(old))
                else:
                    data.szInfoTitle, data.szInfo = item[1][:63], item[2][:255] or " "
                    data.dwInfoFlags = 0x10  # NIIF_NOSOUND: the app plays its own
                    shell(1, 0x10)

        def proc(hwnd, message, wparam, lparam):
            if message == self.CALLBACK:
                if lparam in (0x202, 0x205):  # left or right button up
                    self.events.put("menu")
            elif message == self.UPDATE:
                apply()
            elif message == self.STOP:
                shell(2, 0)
                user32.PostQuitMessage(0)
            elif message == restarted:
                added[0] = shell(0, 0x87)
            else:
                return user32.DefWindowProcW(hwnd, message, wparam, lparam)
            return 0

        self._proc = WNDPROC(proc)
        cls = WNDCLASSW()
        cls.lpfnWndProc = self._proc
        cls.lpszClassName = "AgentPetsTray"
        user32.RegisterClassW(ctypes.byref(cls))
        self.hwnd = user32.CreateWindowExW(0, cls.lpszClassName, "AgentPets", 0, 0, 0, 0, 0, None, None, None, None)
        data.hWnd = self.hwnd
        self.ready.set()
        msg = wintypes.MSG()
        while user32.GetMessageW(ctypes.byref(msg), None, 0, 0) > 0:
            user32.TranslateMessage(ctypes.byref(msg))
            user32.DispatchMessageW(ctypes.byref(msg))
