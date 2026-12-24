#!/usr/bin/env python
# vim:fileencoding=utf-8
# License: GPL v3
'''TTSProvider 抽象层。

一个 Provider 需实现：
    synthesize(text) -> (audio_bytes, words)
其中 words 是 (offset_s, duration_s, text) 三元组序列，相对本句音频起点；
引擎拿不到词级时间戳时返回空序列即可。

能力声明（类属性），界面据此变化，加新引擎不必改 UI 代码：
    name                    稳定标识，存进 prefs，也参与音频缓存键
    label                   设置界面里显示的名字
    audio_ext               产出的音频容器（'mp3' / 'wav'），决定落盘文件名
    needs_api_key           是否需要 API key
    secret_key              需要 key 时，在 secretstore 里的键名
    provides_word_boundaries 是否返回词级时间戳
    voices_for_language(l)  [(voice_id, 显示名), ...]

实例属性 voice / rate 与 name 一起参与磁盘缓存键，换引擎或换音色不会串音。
'''


def _registry():
    from calibre_plugins.zh_tts.providers.edge import EdgeProvider
    from calibre_plugins.zh_tts.providers.mimo import MiMoProvider
    return {p.name: p for p in (EdgeProvider, MiMoProvider)}


def available_providers():
    '''[(name, label, provider_class), ...]，按注册顺序'''
    return [(k, getattr(v, 'label', k), v) for k, v in _registry().items()]


def provider_class(name):
    return _registry().get(name)


def get_provider(provider_name=None):
    from calibre_plugins.zh_tts.config import prefs
    name = provider_name or prefs.get('provider') or 'edge'
    cls = provider_class(name)
    if cls is None:
        raise KeyError('Unknown TTS engine: %s' % name)
    return cls()


def provider_is_ready(name):
    '''引擎是否可用。返回 (可用?, 说明)。需要 key 的引擎没配 key 就不可用。'''
    cls = provider_class(name)
    if cls is None:
        return False, 'Unknown engine'
    if getattr(cls, 'needs_api_key', False):
        from calibre_plugins.zh_tts import secretstore
        if not secretstore.get_secret(cls.secret_key):
            return False, 'API key not configured'
    return True, ''
