#!/usr/bin/env python
# vim:fileencoding=utf-8
# License: GPL v3
'''插件配置。本模块只在 GUI 进程中使用（设置对话框除外，均不导入 qt 的部分放这里）。'''

from calibre.utils.config import JSONConfig

prefs = JSONConfig('plugins/zh_tts')
prefs.defaults['provider'] = 'edge'
prefs.defaults['rate'] = 0        # SSML rate 百分比增量 -50..+100
prefs.defaults['volume'] = 100    # 播放音量 0..100
prefs.defaults['font_size'] = 18  # 阅读窗格字号 px
prefs.defaults['prefetch'] = 2    # 预取句数
prefs.defaults['disk_cache'] = True
prefs.defaults['positions'] = {}  # str(book_id) -> {'chapter','sentence','ts'}
prefs.defaults['geometry'] = ''   # 窗口几何（QByteArray hex）
prefs.defaults['geometry_version'] = 0   # 尺寸策略版本，变了就不沿用旧存档
# 是否已把按钮加进主工具栏。只做一次，用户之后自行移除就不再加回
prefs.defaults['toolbar_button_added'] = False
# 夜间模式。None 表示还没手动设过，首次打开跟随 calibre 当前的深浅色
prefs.defaults['dark_mode'] = None
prefs.defaults['sidebar_visible'] = True
# 每个引擎各自的音色：{provider: {'zh': voice, 'en': voice}}
prefs.defaults['voices'] = {}
prefs.defaults['mimo_model'] = 'mimo-v2.5-tts'
prefs.defaults['mimo_voice'] = ''
# 当前引擎失败时（例如 Edge 返回 403）自动切到另一个已配置好的引擎
prefs.defaults['fallback_on_failure'] = True

# 旧版本的扁平音色配置，仅用于迁移
prefs.defaults['edge_voice'] = 'zh-CN-XiaoxiaoNeural'
prefs.defaults['en_voice'] = 'en-US-AvaNeural'


def get_position(book_id):
    pos = prefs.get('positions').get(str(book_id))
    if isinstance(pos, dict):
        try:
            return int(pos.get('chapter', 0)), int(pos.get('sentence', 0))
        except Exception:
            pass
    return 0, 0


def position_timestamp(book_id):
    '''本插件记录该书进度的时间（ISO 8601 UTC）；没有则返回 ''。

    用来和 calibre 阅读器的位置比新旧，谁新用谁。
    '''
    pos = prefs.get('positions').get(str(book_id))
    return (pos or {}).get('ts', '') if isinstance(pos, dict) else ''


def set_position(book_id, chapter, sentence):
    from datetime import datetime, timezone
    p = prefs.get('positions')
    p[str(book_id)] = {'chapter': int(chapter), 'sentence': int(sentence),
                       'ts': datetime.now(timezone.utc).isoformat()}
    # 防止无限增长：最多保留 512 本书的进度
    if len(p) > 512:
        for k in list(p.keys())[: len(p) - 512]:
            p.pop(k, None)
    prefs['positions'] = p


# Edge-TTS 常用中文音色
EDGE_ZH_VOICES = [
    ('zh-CN-XiaoxiaoNeural',     'Xiaoxiao (Female · Gentle)'),
    ('zh-CN-XiaoyiNeural',       'Xiaoyi (Female · Young)'),
    ('zh-CN-YunxiNeural',        'Yunxi (Male · Young)'),
    ('zh-CN-YunjianNeural',      'Yunjian (Male · Mature)'),
    ('zh-CN-YunxiaNeural',       'Yunxia (Male · Youth)'),
    ('zh-CN-YunyangNeural',      'Yunyang (Male · News)'),
    ('zh-CN-liaoning-XiaobeiNeural', 'Xiaobei (Female · Liaoning)'),
    ('zh-CN-shaanxi-XiaoniNeural',   'Xiaoni (Female · Shaanxi)'),
    ('zh-HK-HiuMaanNeural',      'HiuMaan (Female · Cantonese)'),
    ('zh-HK-WanLungNeural',      'WanLung (Male · Cantonese)'),
    ('zh-TW-HsiaoChenNeural',    'HsiaoChen (Female · Taiwan)'),
    ('zh-TW-YunJheNeural',       'YunJhe (Male · Taiwan)'),
]

# 英文书用的音色。书籍语言由 booktext.detect_language() 判断
EDGE_EN_VOICES = [
    ('en-US-AvaNeural',          'Ava (Female · US)'),
    ('en-US-JennyNeural',        'Jenny (Female · US)'),
    ('en-US-AndrewNeural',       'Andrew (Male · US)'),
    ('en-US-GuyNeural',          'Guy (Male · US)'),
    ('en-GB-SoniaNeural',        'Sonia (Female · UK)'),
    ('en-GB-RyanNeural',         'Ryan (Male · UK)'),
]

# 旧名字，外部可能还在引用
EDGE_VOICES = EDGE_ZH_VOICES
EN_VOICES = EDGE_EN_VOICES


def _lang_key(lang):
    return 'en' if str(lang).lower().startswith('en') else 'zh'


def voice_for_language(lang, provider_name=None):
    '''按引擎 + 书籍语言取音色。没设过就用该引擎该语言的第一个。'''
    from calibre_plugins.zh_tts.providers import provider_class
    provider_name = provider_name or str(prefs.get('provider') or 'edge')
    key = _lang_key(lang)
    stored = (prefs.get('voices') or {}).get(provider_name, {}).get(key)
    if stored:
        return str(stored)
    if provider_name == 'edge':
        # 迁移：旧版本只有 edge，音色存在扁平的键里
        legacy = prefs.get('en_voice' if key == 'en' else 'edge_voice')
        if legacy:
            return str(legacy)
    cls = provider_class(provider_name)
    if cls is not None:
        vs = cls.voices_for_language(lang)
        if vs:
            return vs[0][0]
    return ''


def set_voice_for_language(provider_name, lang, voice):
    voices = dict(prefs.get('voices') or {})
    per = dict(voices.get(provider_name) or {})
    per[_lang_key(lang)] = str(voice)
    voices[provider_name] = per
    prefs['voices'] = voices


def config_widget_class():
    '''延迟导入 qt，创建设置对话框类'''
    from qt.core import (
        QCheckBox, QComboBox, QDialog, QDialogButtonBox, QFormLayout, QLabel,
        QLineEdit, QSpinBox,
    )

    from calibre_plugins.zh_tts import secretstore
    from calibre_plugins.zh_tts.providers import available_providers, provider_class

    class ConfigWidget(QDialog):
        def __init__(self, parent=None):
            super().__init__(parent)
            self.setWindowTitle('Read Aloud (zh-tts) Settings')
            form = QFormLayout(self)

            self.engine = QComboBox()
            for name, label, _cls in available_providers():
                self.engine.addItem(label, name)
            idx = self.engine.findData(prefs.get('provider') or 'edge')
            if idx >= 0:
                self.engine.setCurrentIndex(idx)
            self.engine.currentIndexChanged.connect(self._engine_changed)
            form.addRow('Engine:', self.engine)

            self.zh_voice = QComboBox()
            form.addRow('Chinese voice:', self.zh_voice)
            self.en_voice = QComboBox()
            self.en_voice.setToolTip('Used automatically for English books (detected from the text)')
            form.addRow('English voice:', self.en_voice)

            self.key_edit = QLineEdit()
            self.key_edit.setEchoMode(QLineEdit.EchoMode.Password)
            self.key_edit.setPlaceholderText('Leave blank to keep the saved key')
            form.addRow('API key:', self.key_edit)
            self.key_note = QLabel()
            self.key_note.setWordWrap(True)
            form.addRow('', self.key_note)

            self.rate = QSpinBox()
            self.rate.setRange(-50, 100)
            self.rate.setSuffix(' %')
            self.rate.setValue(int(prefs.get('rate') or 0))
            form.addRow('Speed:', self.rate)

            self.volume = QSpinBox()
            self.volume.setRange(0, 100)
            self.volume.setSuffix(' %')
            self.volume.setValue(
                int(prefs.get('volume') if prefs.get('volume') is not None else 100))
            form.addRow('Volume:', self.volume)

            self.font_size = QSpinBox()
            self.font_size.setRange(12, 40)
            self.font_size.setValue(int(prefs.get('font_size') or 18))
            form.addRow('Reading font size:', self.font_size)

            self.disk_cache = QCheckBox()
            self.disk_cache.setChecked(bool(prefs.get('disk_cache')))
            form.addRow('Cache synthesized audio:', self.disk_cache)

            self.fallback = QCheckBox()
            self.fallback.setChecked(bool(prefs.get('fallback_on_failure')))
            self.fallback.setToolTip(
                'If the current engine fails (for example Edge returns 403), automatically use another configured engine')
            form.addRow('Switch engine on failure:', self.fallback)

            bb = QDialogButtonBox(QDialogButtonBox.StandardButton.Ok
                                  | QDialogButtonBox.StandardButton.Cancel)
            bb.accepted.connect(self.accept)
            bb.rejected.connect(self.reject)
            form.addRow(bb)
            self._engine_changed()

        def _current_engine(self):
            return str(self.engine.currentData() or 'edge')

        def _engine_changed(self, *a):
            name = self._current_engine()
            cls = provider_class(name)
            for combo, lang in ((self.zh_voice, 'zh'), (self.en_voice, 'en')):
                combo.blockSignals(True)
                combo.clear()
                for vid, label in (cls.voices_for_language(lang) if cls else ()):
                    combo.addItem(label, vid)
                i = combo.findData(voice_for_language(lang, name))
                if i >= 0:
                    combo.setCurrentIndex(i)
                combo.blockSignals(False)
            needs = bool(cls and getattr(cls, 'needs_api_key', False))
            self.key_edit.setEnabled(needs)
            if not needs:
                self.key_note.setText('This engine does not require an API key.')
                return
            have = bool(secretstore.get_secret(cls.secret_key))
            note = ('A key is saved (%s).' % secretstore.backend_description()) if have \
                else 'No key configured; this engine is unavailable.'
            self.key_note.setText(
                note + '\nYou can also override it with the %s environment variable (not written to disk).'
                % secretstore.env_var_name(cls.secret_key))

        def save_settings(self):
            name = self._current_engine()
            prefs['provider'] = name
            for combo, lang in ((self.zh_voice, 'zh'), (self.en_voice, 'en')):
                v = combo.currentData()
                if v:
                    set_voice_for_language(name, lang, v)
            cls = provider_class(name)
            if cls is not None and getattr(cls, 'needs_api_key', False):
                typed = self.key_edit.text().strip()
                if typed:                    # 留空表示不改动已保存的 key
                    secretstore.set_secret(cls.secret_key, typed)
            prefs['rate'] = int(self.rate.value())
            prefs['volume'] = int(self.volume.value())
            prefs['font_size'] = int(self.font_size.value())
            prefs['disk_cache'] = bool(self.disk_cache.isChecked())
            prefs['fallback_on_failure'] = bool(self.fallback.isChecked())

    return ConfigWidget
