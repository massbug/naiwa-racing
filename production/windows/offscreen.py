"""Run the Windows release on a private, never activated Win32 desktop.

Godot 4.7.2's --embedded mode is macOS-only. --headless has no D3D12
renderer. Fail closed if the private desktop can't be created.
"""
import ctypes as ct
from ctypes import wintypes as w
import os
import subprocess
import time
import uuid


class StartupInfo(ct.Structure):
    _fields_ = [("cb", w.DWORD), ("lpReserved", w.LPWSTR), ("lpDesktop", w.LPWSTR),
                ("lpTitle", w.LPWSTR), ("dimensions_and_flags", w.DWORD * 8),
                ("wShowWindow", w.WORD), ("cbReserved2", w.WORD),
                ("lpReserved2", ct.c_void_p), ("std_handles", w.HANDLE * 3)]


class ProcessInfo(ct.Structure):
    _fields_ = [("process", w.HANDLE), ("thread", w.HANDLE),
                ("pid", w.DWORD), ("tid", w.DWORD)]


def run(args, env, timeout):
    if os.name != "nt":
        raise RuntimeError("The D3D12 probe requires Windows.")
    user = ct.WinDLL("user32", use_last_error=True)
    kernel = ct.WinDLL("kernel32", use_last_error=True)
    user.CreateDesktopW.argtypes = [w.LPCWSTR, w.LPCWSTR, ct.c_void_p, w.DWORD,
                                    w.DWORD, ct.c_void_p]
    user.CreateDesktopW.restype = w.HANDLE
    user.CloseDesktop.argtypes = [w.HANDLE]
    kernel.CreateProcessW.argtypes = [w.LPCWSTR, w.LPWSTR, ct.c_void_p, ct.c_void_p,
                                      w.BOOL, w.DWORD, ct.c_void_p, w.LPCWSTR,
                                      ct.POINTER(StartupInfo), ct.POINTER(ProcessInfo)]
    kernel.WaitForSingleObject.argtypes = [w.HANDLE, w.DWORD]
    kernel.WaitForSingleObject.restype = w.DWORD
    kernel.GetExitCodeProcess.argtypes = [w.HANDLE, ct.POINTER(w.DWORD)]
    kernel.TerminateProcess.argtypes = [w.HANDLE, w.UINT]
    kernel.CloseHandle.argtypes = [w.HANDLE]

    info = StartupInfo(cb=ct.sizeof(StartupInfo), lpDesktop="Naiwa-" + uuid.uuid4().hex)
    # DESKTOP_CREATEWINDOW is required by CreateDesktop. Do not grant SWITCHDESKTOP.
    desktop = user.CreateDesktopW(info.lpDesktop, None, None, 0, 0x0002, None)
    if not desktop:
        raise ct.WinError(ct.get_last_error())
    proc = ProcessInfo()
    try:
        command = ct.create_unicode_buffer(subprocess.list2cmdline(args))
        block = ct.create_unicode_buffer("".join(
            f"{k}={v}\0" for k, v in sorted(env.items(), key=lambda x: x[0].upper())))
        flags = subprocess.CREATE_NO_WINDOW | 0x400  # CREATE_UNICODE_ENVIRONMENT
        started_ns = time.time_ns()
        if not kernel.CreateProcessW(str(args[0]), command, None, None, False, flags,
                                     block, str(args[0].parent), ct.byref(info), ct.byref(proc)):
            raise ct.WinError(ct.get_last_error())
        result = kernel.WaitForSingleObject(proc.process, timeout * 1000)
        if result != 0:
            error = ct.get_last_error()
            kernel.TerminateProcess(proc.process, 1)
            kernel.WaitForSingleObject(proc.process, 10000)
            if result == 258:  # WAIT_TIMEOUT
                raise subprocess.TimeoutExpired(args, timeout)
            raise ct.WinError(error)
        code = w.DWORD()
        if not kernel.GetExitCodeProcess(proc.process, ct.byref(code)):
            raise ct.WinError(ct.get_last_error())
        if code.value:
            raise subprocess.CalledProcessError(code.value, args)
        return started_ns
    finally:
        if proc.process:
            kernel.CloseHandle(proc.process)
            kernel.CloseHandle(proc.thread)
        user.CloseDesktop(desktop)
