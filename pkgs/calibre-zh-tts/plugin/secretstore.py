#!/usr/bin/env python
# vim:fileencoding=utf-8
# License: GPL v3
'''API key 存储。

calibre 自带的 Ask AI 是这么存的（src/calibre/ai/prefs.py）：
    JSONConfig('ai', permissions=0o600) + encode_secret = as_hex_unicode
但 as_hex_unicode 就是 hexlify —— 纯编码不是加密；而 permissions=0o600 在
Windows 上是空操作（实测 ai.json 的 ACL 完全继承自父目录）。也就是说那些
key 在 Windows 上等同明文。所以这里不照抄。

按平台取能拿到的最强保护：
  Windows  DPAPI(CryptProtectData)：用当前用户账户的凭据加密，换用户、换机器、
           把文件拷走都解不开。纯 ctypes，无额外依赖。
  macOS    Keychain（system 自带的 security 命令）。
  Linux    没有无依赖的方案，退回十六进制 + 0o600（在 Linux 上 0o600 是真的
           有效），并在界面上如实说明。

任何平台都可以用环境变量覆盖，适合不想让 key 落盘的人。
'''

import base64
import json
import os
import subprocess
import sys

_ENV_PREFIX = 'ZTTS_SECRET_'
_KEYCHAIN_SERVICE = 'calibre-zh-tts'


def _store_path():
    from calibre.constants import config_dir
    return os.path.join(config_dir, 'plugins', 'zh_tts_secrets.json')


# ---------------------------------------------------------------- Windows
def _dpapi(func_name, data):
    import ctypes
    from ctypes import wintypes

    class BLOB(ctypes.Structure):
        _fields_ = [('cbData', wintypes.DWORD),
                    ('pbData', ctypes.POINTER(ctypes.c_char))]

    crypt32 = ctypes.WinDLL('crypt32', use_last_error=True)
    kernel32 = ctypes.WinDLL('kernel32', use_last_error=True)
    buf = ctypes.create_string_buffer(data, len(data))
    blob_in = BLOB(len(data), ctypes.cast(buf, ctypes.POINTER(ctypes.c_char)))
    blob_out = BLOB()
    fn = getattr(crypt32, func_name)
    # CRYPTPROTECT_UI_FORBIDDEN：不允许弹任何 UI
    if not fn(ctypes.byref(blob_in), None, None, None, None, 0x01,
              ctypes.byref(blob_out)):
        raise OSError(ctypes.get_last_error(), '%s failed' % func_name)
    try:
        return ctypes.string_at(blob_out.pbData, blob_out.cbData)
    finally:
        kernel32.LocalFree(blob_out.pbData)


def _win_protect(text):
    return base64.b64encode(_dpapi('CryptProtectData', text.encode('utf-8'))).decode('ascii')


def _win_unprotect(blob):
    return _dpapi('CryptUnprotectData', base64.b64decode(blob)).decode('utf-8')


# ---------------------------------------------------------------- macOS
def _mac_security(args, stdin=None):
    return subprocess.run(['security'] + args, input=stdin, capture_output=True,
                          text=True, timeout=20)


# ---------------------------------------------------------------- 通用
def backend_name():
    if sys.platform == 'win32':
        return 'dpapi'
    if sys.platform == 'darwin':
        return 'keychain'
    return 'obfuscated-file'


def backend_description():
    return {
        'dpapi': 'Encrypted with Windows DPAPI (bound to the current Windows account)',
        'keychain': 'Stored in the macOS Keychain',
        'obfuscated-file': 'Hex-encoded in a 0600 file (no dependency-free encryption on Linux)',
    }[backend_name()]


def _read_store():
    try:
        with open(_store_path(), encoding='utf-8') as f:
            return json.load(f)
    except Exception:
        return {}


def _write_store(data):
    path = _store_path()
    os.makedirs(os.path.dirname(path), exist_ok=True)
    tmp = path + '.part'
    with open(tmp, 'w', encoding='utf-8') as f:
        json.dump(data, f)
    os.replace(tmp, path)
    try:
        os.chmod(path, 0o600)      # Windows 上是空操作，靠 DPAPI 保护
    except OSError:
        pass


def set_secret(key, value):
    '''存一个密钥。value 为空串等同删除。'''
    if not value:
        delete_secret(key)
        return
    backend = backend_name()
    if backend == 'keychain':
        _mac_security(['add-generic-password', '-U', '-s', _KEYCHAIN_SERVICE,
                       '-a', key, '-w', value])
        return
    data = _read_store()
    data[key] = (_win_protect(value) if backend == 'dpapi'
                 else base64.b16encode(value.encode('utf-8')).decode('ascii'))
    _write_store(data)


def get_secret(key):
    '''取密钥。环境变量优先，没有再读存储。取不到返回 ''。'''
    env = os.environ.get(_ENV_PREFIX + key.upper())
    if env:
        return env
    backend = backend_name()
    if backend == 'keychain':
        r = _mac_security(['find-generic-password', '-s', _KEYCHAIN_SERVICE,
                           '-a', key, '-w'])
        return r.stdout.strip() if r.returncode == 0 else ''
    raw = _read_store().get(key)
    if not raw:
        return ''
    try:
        if backend == 'dpapi':
            return _win_unprotect(raw)
        return base64.b16decode(raw).decode('utf-8')
    except Exception:
        # 换了机器/账户后 DPAPI 解不开，当作没有
        return ''


def delete_secret(key):
    if backend_name() == 'keychain':
        _mac_security(['delete-generic-password', '-s', _KEYCHAIN_SERVICE, '-a', key])
        return
    data = _read_store()
    if data.pop(key, None) is not None:
        _write_store(data)


def env_var_name(key):
    '''告诉用户可以用哪个环境变量覆盖'''
    return _ENV_PREFIX + key.upper()
