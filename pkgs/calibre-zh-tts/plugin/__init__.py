#!/usr/bin/env python
# vim:fileencoding=utf-8
# License: GPL v3
'''Calibre cloud TTS reading plugin (zh-tts).

Default engine is free Edge-TTS (Microsoft online voices); Xiaomi MiMo
(API key required) is also available. Engines use the TTSProvider abstract
layer with live switching and automatic fallback on failure.
'''

__license__ = 'GPL v3'
__version__ = (0, 5, 2)

from calibre.customize import InterfaceActionBase


class ZhTTSPlugin(InterfaceActionBase):
    # 这个名字会出现在 calibre 的插件列表和官方插件索引里（英文社区），所以用
    # 英文。改名后工具栏配置的迁移见 reader.py 的 _ensure_in_toolbar
    name = 'Chinese Read Aloud (zh-tts)'
    description = (
        'Read ebooks aloud with streaming cloud TTS: sentence-by-sentence '
        'synthesis, live playback, sentence highlighting, click-to-jump, '
        'position memory and a sleep timer. Uses the free Microsoft Edge '
        'voices by default, no API key needed.'
    )
    # 只在 Windows 上验证过。macOS/Linux 理论上可用（依赖的都是 calibre 跨平台
    # 的 API），但作者没有环境测试，见 README 的"已知限制"
    supported_platforms = ['windows', 'osx', 'linux']
    author = 'hmfen'
    version = __version__
    # 分句依赖 calibre.spell.break_iterator.split_into_sentences_for_tts，
    # 该函数自 calibre 7.18 才有（更早的版本会退回本插件自带的正则分句，
    # 效果差一截）。实际只在 9.4 上完整验证过。
    minimum_calibre_version = (7, 18, 0)
    type = 'Interface action'
    # GUI 代码懒加载，插件加载阶段不导入 qt
    actual_plugin = 'calibre_plugins.zh_tts.reader:ZhTTSAction'

    def is_customizable(self):
        return True

    def config_widget(self):
        from calibre_plugins.zh_tts.config import config_widget_class
        return config_widget_class()()

    def save_settings(self, config_widget):
        config_widget.save_settings()
