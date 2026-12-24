#!/usr/bin/env python
# vim:fileencoding=utf-8
# License: GPL v3
'''小米 MiMo TTS（mimo-v2.5-tts）。

接口是 OpenAI 兼容的 /chat/completions：待合成文本放在 assistant 消息里，
风格指令放在 user 消息里，音频参数在 audio 字段。流式用 SSE，音频在
choices[0].delta.audio.data 里，base64 的 pcm16。

和 Edge 的两点不同：
- 需要 API key（存储见 secretstore.py，Windows 上走 DPAPI 加密）
- 直出 pcm16 而不是 mp3，所以要自己加 WAV 头再交给 QMediaPlayer
'''

import base64
import json
import ssl
import urllib.error
import urllib.request

API_BASE = 'https://api.xiaomimimo.com/v1'
DEFAULT_MODEL = 'mimo-v2.5-tts'
SAMPLE_RATE = 24000            # 文档：pcm16 为 24kHz 单声道
SECRET_KEY = 'mimo_api_key'    # secretstore 里的键名

# 预置音色。中文音色用中文名，英文音色是英文名。
ZH_VOICES = [
    ('冰糖', 'Bingtang (Female)'),
    ('茉莉', 'Moli (Female)'),
    ('苏打', 'Suda (Male)'),
    ('白桦', 'Baihua (Male)'),
    ('mimo_default', 'Default voice'),
]
EN_VOICES = [
    ('Chloe', 'Chloe (Female)'),
    ('Mia', 'Mia (Female)'),
    ('Dean', 'Dean (Male)'),
    ('mimo_default', 'Default'),
]


class MiMoError(Exception):
    pass


def _ssl_context():
    try:
        from calibre.utils.resources import get_path
        import os
        ca = get_path('mozilla-ca-certs.pem')
        if ca and os.path.exists(ca):
            return ssl.create_default_context(cafile=ca)
    except Exception:
        pass
    return ssl.create_default_context()


def api_key():
    from calibre_plugins.zh_tts import secretstore
    return secretstore.get_secret(SECRET_KEY)


def _wav(pcm, sample_rate=SAMPLE_RATE):
    '''给裸 pcm16 套 WAV 头，QMediaPlayer 才认。'''
    try:
        from calibre_extensions.ffmpeg import wav_header_for_pcm_data
        return wav_header_for_pcm_data(len(pcm), sample_rate, 1) + pcm
    except Exception:
        import struct
        n = len(pcm)
        return (b'RIFF' + struct.pack('<I', 36 + n) + b'WAVEfmt ' +
                struct.pack('<IHHIIHH', 16, 1, 1, sample_rate,
                            sample_rate * 2, 2, 16) +
                b'data' + struct.pack('<I', n) + pcm)


class MiMoProvider:
    '''TTSProvider 实现（引擎名：mimo）'''

    name = 'mimo'
    label = 'Xiaomi MiMo (online, API key required)'
    audio_ext = 'wav'          # 我们把 pcm16 包成 WAV
    sample_rate = SAMPLE_RATE
    provides_word_boundaries = False
    needs_api_key = True
    secret_key = SECRET_KEY

    def __init__(self, voice=None, rate=None, volume=None, timeout=60.0):
        from calibre_plugins.zh_tts.config import prefs
        self.voice = voice or prefs.get('mimo_voice') or ZH_VOICES[0][0]
        self.rate = int(prefs.get('rate') or 0) if rate is None else int(rate)
        self.volume = 0 if volume is None else int(volume)
        self.model = str(prefs.get('mimo_model') or DEFAULT_MODEL)
        self.timeout = timeout

    @staticmethod
    def voices_for_language(lang):
        return EN_VOICES if str(lang).lower().startswith('en') else ZH_VOICES

    def _instructions(self):
        '''MiMo 用自然语言描述风格；语速也只能这么表达'''
        if self.rate >= 30:
            return 'Please read at a faster pace.'
        if self.rate <= -20:
            return 'Please read at a slower pace.'
        return 'Please read at a natural, steady pace.'

    def synthesize(self, text):
        '''返回 (wav_bytes, ())。MiMo 不返回词级时间戳。'''
        text = (text or '').strip()
        if not text:
            return b'', ()
        key = api_key()
        if not key:
            raise MiMoError('MiMo API key is not configured; enter it in the plugin settings.')
        body = json.dumps({
            'model': self.model,
            'messages': [
                {'role': 'user', 'content': self._instructions()},
                # 文档明确要求：待合成文本必须放在 assistant 消息里
                {'role': 'assistant', 'content': text},
            ],
            'audio': {'voice': self.voice, 'format': 'pcm16'},
            'stream': True,
        }).encode('utf-8')
        req = urllib.request.Request(
            API_BASE + '/chat/completions', data=body, method='POST',
            headers={'Authorization': 'Bearer ' + key,
                     'Content-Type': 'application/json',
                     'Accept': 'text/event-stream'})
        chunks = []
        try:
            with urllib.request.urlopen(req, timeout=self.timeout,
                                        context=_ssl_context()) as resp:
                for raw_line in resp:
                    line = raw_line.decode('utf-8', 'replace').strip()
                    if not line.startswith('data:'):
                        continue
                    payload = line[5:].strip()
                    if not payload or payload == '[DONE]':
                        continue
                    try:
                        obj = json.loads(payload)
                    except ValueError:
                        continue
                    for choice in obj.get('choices') or ():
                        audio = (choice.get('delta') or {}).get('audio') or {}
                        data = audio.get('data')
                        if data:
                            chunks.append(base64.b64decode(data))
        except urllib.error.HTTPError as e:
            detail = ''
            try:
                detail = e.read().decode('utf-8', 'replace')[:300]
            except Exception:
                pass
            if e.code in (401, 403):
                raise MiMoError('MiMo rejected the request (%d); the API key may be invalid or expired. %s'
                                % (e.code, detail)) from e
            raise MiMoError('MiMo request failed (HTTP %d): %s' % (e.code, detail)) from e
        except OSError as e:
            raise MiMoError('Could not connect to MiMo: %s' % e) from e
        pcm = b''.join(chunks)
        if not pcm:
            raise MiMoError('MiMo returned no audio data')
        return _wav(pcm), ()

    def close(self):
        pass
