"""Makes build/template/windows_release_x86_64.exe, which export_presets.cfg uses.

Takes only that file out of Godot's official export templates, without installing
them, and gives it the game's icon. Godot 4.4 can't do that by itself. Run it on
Windows from the project folder: python tools/make_export_template.py
"""

import ctypes
import io
import struct
import urllib.request
import zipfile
from ctypes import wintypes
from pathlib import Path

URL = ("https://github.com/godotengine/godot/releases/download/4.4.1-stable/"
       "Godot_v4.4.1-stable_export_templates.tpz")
MEMBER = "templates/windows_release_x86_64.exe"
ICON = Path("assets/sprites/game_icon.ico")
TARGET = Path("build/template/windows_release_x86_64.exe").resolve()
RT_ICON, RT_GROUP_ICON = 3, 14


class RemoteFile(io.RawIOBase):
    """A file on a server, of which only the parts that are read are downloaded."""

    def __init__(self, url):
        with urllib.request.urlopen(urllib.request.Request(url, method="HEAD")) as answer:
            self.url, self.size = answer.url, int(answer.headers["Content-Length"])
        self.place = 0

    def seekable(self):
        return True

    def readable(self):
        return True

    def tell(self):
        return self.place

    def seek(self, offset, whence=0):
        self.place = offset + (0, self.place, self.size)[whence]
        return self.place

    def readinto(self, buffer):
        end = min(self.place + len(buffer), self.size)
        if end <= self.place:
            return 0
        request = urllib.request.Request(self.url, headers={"Range": f"bytes={self.place}-{end - 1}"})
        with urllib.request.urlopen(request) as answer:
            data = answer.read()
        buffer[:len(data)] = data
        self.place += len(data)
        return len(data)


def download():
    remote = io.BufferedReader(RemoteFile(URL), 4 << 20)
    with zipfile.ZipFile(remote) as templates:  # Checks the CRC of what it reads.
        TARGET.parent.mkdir(parents=True, exist_ok=True)
        TARGET.write_bytes(templates.read(MEMBER))


def find_icons(kernel, path):
    """The (name, language) of every icon group and icon that is in there now."""
    found = []
    module = kernel.LoadLibraryExW(str(path), None, 0x2 | 0x20)
    if not module:
        raise ctypes.WinError(ctypes.get_last_error())
    for_language = ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HMODULE, ctypes.c_void_p, ctypes.c_void_p, wintypes.WORD, ctypes.c_void_p)
    for_name = ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HMODULE, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p)

    def on_language(_module, kind, name, language, _extra):
        found.append((kind, name if name < 0x10000 else ctypes.wstring_at(name), language))
        return True

    def on_name(handle, kind, name, _extra):
        kernel.EnumResourceLanguagesW(handle, ctypes.c_void_p(kind), ctypes.c_void_p(name), language_callback, None)
        return True

    language_callback, name_callback = for_language(on_language), for_name(on_name)
    kernel.EnumResourceNamesW.argtypes = [wintypes.HMODULE, ctypes.c_void_p, for_name, ctypes.c_void_p]
    kernel.EnumResourceLanguagesW.argtypes = [wintypes.HMODULE, ctypes.c_void_p, ctypes.c_void_p, for_language, ctypes.c_void_p]
    for kind in (RT_GROUP_ICON, RT_ICON):
        kernel.EnumResourceNamesW(module, ctypes.c_void_p(kind), name_callback, None)
    kernel.FreeLibrary(module)
    return found


def set_icon():
    kernel = ctypes.WinDLL("kernel32", use_last_error=True)
    kernel.LoadLibraryExW.restype = wintypes.HMODULE
    kernel.FreeLibrary.argtypes = [wintypes.HMODULE]
    kernel.BeginUpdateResourceW.restype = wintypes.HANDLE
    kernel.UpdateResourceW.argtypes = [wintypes.HANDLE, ctypes.c_void_p, ctypes.c_void_p, wintypes.WORD, ctypes.c_char_p, wintypes.DWORD]
    kernel.EndUpdateResourceW.argtypes = [wintypes.HANDLE, wintypes.BOOL]
    old = find_icons(kernel, TARGET)
    groups = [(name, language) for kind, name, language in old if kind == RT_GROUP_ICON]
    data = ICON.read_bytes()
    count = struct.unpack_from("<HHH", data)[2]
    handle = kernel.BeginUpdateResourceW(str(TARGET), False)
    if not handle:
        raise ctypes.WinError(ctypes.get_last_error())

    def update(kind, name, language, content):
        text = ctypes.c_wchar_p(name) if isinstance(name, str) else ctypes.c_void_p(name)
        name = ctypes.cast(text, ctypes.c_void_p)
        if not kernel.UpdateResourceW(handle, kind, name, language, content, len(content) if content else 0):
            raise ctypes.WinError(ctypes.get_last_error())

    language = groups[0][1]
    for kind, name, old_language in old:
        update(kind, name, old_language, None)
    entries = b""
    for index in range(count):
        entry = data[6 + 16 * index:22 + 16 * index]
        size, offset = struct.unpack_from("<II", entry, 8)
        update(RT_ICON, index + 1, language, data[offset:offset + size])
        entries += entry[:12] + struct.pack("<H", index + 1)
    for name, group_language in groups:
        update(RT_GROUP_ICON, name, group_language, struct.pack("<HHH", 0, 1, count) + entries)
    if not kernel.EndUpdateResourceW(handle, False):
        raise ctypes.WinError(ctypes.get_last_error())


if __name__ == "__main__":
    download()
    set_icon()
    print("Made", TARGET, TARGET.stat().st_size, "bytes")
