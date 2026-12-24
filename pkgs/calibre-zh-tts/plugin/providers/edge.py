#!/usr/bin/env python
# vim:fileencoding=utf-8
# License: GPL v3
'''Edge-TTS 客户端（纯标准库：ssl socket + WebSocket 握手/帧编解码）。

使用微软 Edge 浏览器"大声朗读"的在线语音接口，免费、无需 API key。
协议细节对齐开源 edge-tts 项目（版本常量见下）；若微软接口变动，
优先更新本文件顶部常量。含服务器时钟偏差自动校正（403 重试一次）。
'''

import base64
import hashlib
import json
import os
import secrets
import socket
import ssl
import struct
import threading
import time
import uuid
from email.utils import parsedate_to_datetime

from .edge_v2_token import generate_sec_ms_gec_v2

TRUSTED_CLIENT_TOKEN = '6A5AA1D4EAFF4E9FB37E23D68491D6F4'
BASE_URL = 'speech.platform.bing.com/consumer/speech/synthesize/readaloud'
CHROMIUM_FULL_VERSION = '143.0.3650.75'
CHROMIUM_MAJOR = CHROMIUM_FULL_VERSION.split('.', 1)[0]
GEC_VERSION = '2-' + CHROMIUM_FULL_VERSION
HOST = 'speech.platform.bing.com'
WSS_PATH = ('/consumer/speech/synthesize/readaloud/edge/v1'
            '?TrustedClientToken=' + TRUSTED_CLIENT_TOKEN)
ORIGIN = 'chrome-extension://jdiccldimpdaibmpdkjnbmckianbfold'
USER_AGENT = (
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
    '(KHTML, like Gecko) Chrome/%s.0.0.0 Safari/537.36 Edg/%s.0.0.0'
    % (CHROMIUM_MAJOR, CHROMIUM_MAJOR))
AUDIO_FORMAT = 'audio-24khz-48kbitrate-mono-mp3'

_WEEKDAY = ('Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun')
_MONTH = ('Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
          'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec')

# 服务器时钟偏差（秒），由 403 响应的 Date 头自动校正
_CLOCK_SKEW = 0.0


class EdgeTTSError(Exception):
    pass


class EdgeTTSProtocolError(EdgeTTSError):
    pass


def _http_like_timestamp():
    '''JS 风格："Thu Aug 27 2026 23:32:57 GMT+0000 (Coordinated Universal Time)"'''
    now = time.gmtime(time.time() + _CLOCK_SKEW)
    return '%s %s %d %d %02d:%02d:%02d GMT+0000 (Coordinated Universal Time)' % (
        _WEEKDAY[now.tm_wday], _MONTH[now.tm_mon - 1], now.tm_mday, now.tm_year,
        now.tm_hour, now.tm_min, now.tm_sec)


def sec_ms_gec():
    '''Sec-MS-GEC v2 token, including the locally corrected server clock skew.'''
    return generate_sec_ms_gec_v2(time.time() + _CLOCK_SKEW)


def ssml_for(text, voice, rate=0, volume=0):
    '''与 edge-tts mkssml 逐字节一致（xml:lang 固定 en-US，pitch 必须存在——
    实测缺失 pitch 或使用其他 lang 会导致服务端停滞/断连）'''
    text = text.replace('&', '&amp;').replace('<', '&lt;').replace('>', '&gt;')
    r = '%+d%%' % rate if rate else '+0%'
    v = '%+d%%' % volume if volume else '+0%'
    return (
        "<speak version='1.0' xmlns='http://www.w3.org/2001/10/synthesis' xml:lang='en-US'>"
        "<voice name='%s'><prosody pitch='+0Hz' rate='%s' volume='%s'>%s</prosody></voice></speak>"
        % (voice, r, v, text))


class _FrameReader:
    '''带缓冲的 WebSocket 帧读取器（服务端帧不掩码）'''

    def __init__(self, sock, initial=b''):
        self.sock = sock
        self.buf = initial

    def _read_exact(self, n):
        while len(self.buf) < n:
            chunk = self.sock.recv(65536)
            if not chunk:
                raise EdgeTTSError('Connection closed by remote host')
            self.buf += chunk
        out, self.buf = self.buf[:n], self.buf[n:]
        return out

    def read(self):
        b1, b2 = self._read_exact(2)
        opcode = b1 & 0x0F
        masked = b2 & 0x80
        length = b2 & 0x7F
        if length == 126:
            length = struct.unpack('>H', self._read_exact(2))[0]
        elif length == 127:
            length = struct.unpack('>Q', self._read_exact(8))[0]
        if masked:
            mask = self._read_exact(4)
            payload = bytearray(self._read_exact(length))
            for i in range(length):
                payload[i] ^= mask[i & 3]
        else:
            payload = self._read_exact(length)
        return opcode, bytes(payload)


def _send_frame(sock, payload, opcode=0x1):
    if isinstance(payload, str):
        payload = payload.encode('utf-8')
    header = bytearray([0x80 | opcode])
    n = len(payload)
    if n < 126:
        header.append(0x80 | n)
    elif n < 65536:
        header.append(0x80 | 126)
        header += struct.pack('>H', n)
    else:
        header.append(0x80 | 127)
        header += struct.pack('>Q', n)
    mask = os.urandom(4)
    header += mask
    masked = bytes(b ^ mask[i & 3] for i, b in enumerate(payload))
    sock.sendall(bytes(header) + masked)


def _parse_http_date(s):
    try:
        return parsedate_to_datetime(s).timestamp()
    except Exception:
        return None


def _handshake(timeout):
    '''执行 WebSocket 握手，返回 (sock, leftover_bytes)'''
    ctx = ssl.create_default_context()
    raw = socket.create_connection((HOST, 443), timeout=timeout)
    raw.settimeout(timeout)
    sock = ctx.wrap_socket(raw, server_hostname=HOST)
    try:
        key = base64.b64encode(os.urandom(16)).decode('ascii')
        conn_id = secrets.token_hex(16)
        path = ('%s&ConnectionId=%s&Sec-MS-GEC=%s&Sec-MS-GEC-Version=%s'
                % (WSS_PATH, conn_id, sec_ms_gec(), GEC_VERSION))
        req = ('GET %s HTTP/1.1\r\n'
               'Host: %s\r\n'
               'Connection: Upgrade\r\n'
               'Pragma: no-cache\r\n'
               'Cache-Control: no-cache\r\n'
               'Upgrade: websocket\r\n'
               'Origin: %s\r\n'
               'Accept-Encoding: gzip, deflate, br\r\n'
               'Accept-Language: en-US,en;q=0.9\r\n'
               'User-Agent: %s\r\n'
               'Sec-WebSocket-Version: 13\r\n'
               'Cookie: muid=%s;\r\n'
               'Sec-WebSocket-Key: %s\r\n'
               '\r\n') % (path, HOST, ORIGIN, USER_AGENT,
                          secrets.token_hex(16).upper(), key)
        sock.sendall(req.encode('ascii'))
        resp = b''
        while b'\r\n\r\n' not in resp:
            chunk = sock.recv(4096)
            if not chunk:
                raise EdgeTTSError('Connection closed during WebSocket handshake')
            resp += chunk
        head, _, rest = resp.partition(b'\r\n\r\n')
        lines = head.decode('latin1', 'replace').split('\r\n')
        status_line = lines[0]
        headers = {}
        for line in lines[1:]:
            if ':' in line:
                k, v = line.split(':', 1)
                headers[k.strip().lower()] = v.strip()
        if ' 101' not in status_line:
            try:
                sock.close()
            except Exception:
                pass
            sock = None
            if ' 403' in status_line:
                # 服务器时钟偏差校正后由调用方重试
                server_date = _parse_http_date(headers.get('date', ''))
                if server_date is not None:
                    global _CLOCK_SKEW
                    _CLOCK_SKEW = server_date - (time.time() + _CLOCK_SKEW) + _CLOCK_SKEW
            raise EdgeTTSProtocolError(status_line)
        return sock, rest
    except Exception:
        try:
            if sock is not None:
                sock.close()
        except Exception:
            pass
        raise


def _message(text, path, content_type, request_id=None):
    '''按微软接口约定拼消息头。ssml 消息的 X-Timestamp 必须带 Z 后缀
    （微软自家客户端的已知怪癖，服务端按此解析）'''
    ts = _http_like_timestamp()
    if request_id:
        head = ('X-RequestId:%s\r\nContent-Type:%s\r\nX-Timestamp:%sZ\r\nPath:%s\r\n\r\n'
                % (request_id, content_type, ts, path))
    else:
        head = 'X-Timestamp:%s\r\nContent-Type:%s\r\nPath:%s\r\n\r\n' % (ts, content_type, path)
    return head + text


class EdgeSession:
    '''持久 WebSocket 会话：一条连接跑多个 turn（浏览器同款用法）。
    实测每句合成 0.4~0.6s；逐句新建握手则容易被服务端限流/停滞。'''

    def __init__(self, timeout=30.0):
        self.timeout = timeout
        self._sock = None
        self._fr = None
        self._lock = threading.Lock()

    def _open(self):
        self.close()
        # 403 直接以 EdgeTTSProtocolError 抛出，由 synthesize() 在时钟校正后重试一次。
        self._sock, rest = _handshake(self.timeout)
        self._fr = _FrameReader(self._sock, rest)
        # 开词边界：每句会回传 3~19 条 WordBoundary（offset/duration/text），
        # 是做逐词高亮的唯一数据来源，且免费。句边界用不上（我们本来就按句发）。
        cfg = json.dumps({
            'context': {'synthesis': {'audio': {'metadataoptions': {
                'sentenceBoundaryEnabled': 'false', 'wordBoundaryEnabled': 'true'},
                'outputFormat': AUDIO_FORMAT}}}},
            separators=(',', ':')) + '\r\n'
        _send_frame(self._sock, _message(cfg, 'speech.config', 'application/json; charset=utf-8'))

    def _ensure(self):
        if self._sock is None:
            self._open()

    def close(self):
        if self._sock is not None:
            try:
                self._sock.close()
            except Exception:
                pass
            self._sock = None
            self._fr = None

    def synthesize(self, text, voice, rate=0, volume=0):
        '''返回 (mp3_bytes, words)，words 为 (offset_s, duration_s, text) 元组序列'''
        text = (text or '').strip()
        if not text:
            return b'', ()
        with self._lock:
            last_err = None
            for attempt in (0, 1):
                try:
                    # _ensure() 必须在 try 内：首次握手 403 时 _handshake 已从
                    # 响应的 Date 头校正了 _CLOCK_SKEW，重开一条连接才用得上。
                    self._ensure()
                    return self._one_turn(text, voice, rate, volume)
                except (EdgeTTSError, EdgeTTSProtocolError, OSError, ssl.SSLError) as e:
                    last_err = e
                    # 只关闭；重连交给下一轮的 _ensure()，避免在 except 里再抛
                    self.close()
            if '403' in str(last_err):
                raise EdgeTTSError(
                    'Edge-TTS handshake rejected (403) even after clock correction. '
                    'The Sec-MS-GEC-Version is probably stale (current %s): update '
                    'CHROMIUM_FULL_VERSION at the top of providers/edge.py to the '
                    'latest Edge version, or switch to another engine.'
                    % CHROMIUM_FULL_VERSION)
            raise EdgeTTSError('Edge-TTS synthesis failed: %s' % last_err)

    def _one_turn(self, text, voice, rate, volume):
        _send_frame(self._sock, _message(
            ssml_for(text, voice, rate, volume), 'ssml', 'application/ssml+xml',
            request_id=uuid.uuid4().hex).encode('utf-8'))
        deadline = time.monotonic() + self.timeout
        audio = []
        words = []
        self._sock.settimeout(max(1.0, self.timeout))
        while True:
            if time.monotonic() > deadline:
                raise EdgeTTSError('Speech synthesis timed out (%ds)' % int(self.timeout))
            opcode, payload = self._fr.read()
            if opcode == 0x8:
                raise EdgeTTSProtocolError('Server closed the connection')
            if opcode == 0x9:
                _send_frame(self._sock, payload, opcode=0xA)
                continue
            if opcode not in (0x1, 0x2):
                continue
            if opcode == 0x1:
                head, _, body = payload.partition(b'\r\n\r\n')
                if b'turn.end' in head:
                    break
                if b'audio.metadata' in head:
                    _collect_word_boundaries(body, words)
                continue
            if len(payload) < 2:
                continue
            (hlen,) = struct.unpack('>H', payload[:2])
            headers = payload[2:2 + hlen].decode('utf-8', 'replace')
            if 'Path:audio' in headers and len(payload) > 2 + hlen:
                audio.append(payload[2 + hlen:])
        if not audio:
            raise EdgeTTSError('Server returned no audio data')
        return b''.join(audio), tuple(words)


def _collect_word_boundaries(body, out):
    '''把一条 audio.metadata 消息体里的 WordBoundary 追加到 out。

    Offset/Duration 的单位是 100ns 刻度，换算成秒后是相对本句音频起点的偏移。
    '''
    try:
        meta = json.loads(body.decode('utf-8', 'replace'))
    except Exception:
        return
    for item in meta.get('Metadata') or ():
        if item.get('Type') != 'WordBoundary':
            continue
        data = item.get('Data') or {}
        try:
            out.append((data['Offset'] / 1e7, data['Duration'] / 1e7,
                        data['text']['Text']))
        except Exception:
            continue


def synthesize(text, voice='zh-CN-XiaoxiaoNeural', rate=0, volume=0, timeout=60.0):
    '''一次性合成（独立连接，供测试用），返回 (mp3_bytes, words)'''
    s = EdgeSession(timeout=timeout)
    try:
        return s.synthesize(text, voice, rate, volume)
    finally:
        s.close()


class EdgeProvider:
    '''TTSProvider 实现（引擎名：edge）。实例在播放会话内复用同一条连接。'''

    name = 'edge'
    label = 'Microsoft Edge (online, free, no key required)'
    audio_format = 'mp3'
    audio_ext = 'mp3'
    sample_rate = 24000
    provides_word_boundaries = True
    needs_api_key = False
    secret_key = ''

    @staticmethod
    def voices_for_language(lang):
        from calibre_plugins.zh_tts.config import EDGE_EN_VOICES, EDGE_ZH_VOICES
        return (EDGE_EN_VOICES if str(lang).lower().startswith('en')
                else EDGE_ZH_VOICES)

    def __init__(self, voice=None, rate=None, volume=None):
        from calibre_plugins.zh_tts.config import prefs
        self.voice = voice or prefs.get('edge_voice') or 'zh-CN-XiaoxiaoNeural'
        self.rate = int(prefs.get('rate') or 0) if rate is None else int(rate)
        # 注意：这是 SSML 的音量增益，不是播放音量。播放音量由 QAudioOutput
        # 控制（prefs['volume']），拿它当增益会让每次请求都发 volume='+100%'。
        self.volume = 0 if volume is None else int(volume)
        self._session = EdgeSession()

    def synthesize(self, text):
        '''返回 (mp3_bytes, words)'''
        return self._session.synthesize(text, self.voice, self.rate, self.volume)

    def close(self):
        self._session.close()
