#!/usr/bin/env python
# vim:fileencoding=utf-8
# License: GPL v3
'''GUI：工具栏入口 + 自建阅读窗格。本模块只被 actual_plugin 懒加载。'''

import html as _html
import os
import shutil
import traceback

from qt.core import (
    QComboBox, QDockWidget, QIcon, QLabel, QListWidget, QPixmap, QSize, QSlider,
    QSpinBox, Qt, QThread, QTimer, QToolBar, QToolButton, QUrl, QByteArray,
    QCoreApplication, QObject, QMainWindow, pyqtSignal, pyqtSlot,
)
from qt.webengine import QWebEngineView

from calibre.gui2 import error_dialog
from calibre.gui2.actions import InterfaceAction

from calibre_plugins.zh_tts import booktext, icons, textproc, viewerpos
from calibre_plugins.zh_tts.audio import PlaybackController
from calibre_plugins.zh_tts.config import (
    get_position, position_timestamp, prefs, set_position,
)

# 工具栏图标边长（像素）。原来的按钮是 ▶ ⏹ 这种文字符号，太小
_ICON_PX = 26

# 窗口可用下限。工具栏内容实测需要约 656px，再窄控件就会被塞进溢出菜单，
# 留一点余量给不同字体/DPI。用户的 calibre 阅读器只有 569px 宽，照搬会不好用。
_MIN_USABLE_W = 720
_MIN_USABLE_H = 600

# 存档几何的版本。尺寸策略变了就 +1，旧版本存下来的不再沿用
_GEOMETRY_VERSION = 3

# 界面上统一使用的名字（对话框标题、窗口标题）
_DISPLAY_NAME = 'Read Aloud'
# 曾经用过的 InterfaceAction 名字。calibre 的工具栏布局按名字存，改名后旧条目
# 会被静默忽略、按钮凭空消失，所以要在 _ensure_in_toolbar 里原地迁移
_OLD_ACTION_NAMES = ('中文朗读',)

_PAGE_TEMPLATE = (
    '<!DOCTYPE html><html><head><meta charset="utf-8">'
    '<title>__ZTTS_TITLE__</title>'
    '<base href="__ZTTS_BASE__">'
    '<link rel="stylesheet" href="__ZTTS_CSS__">'
    '<script src="__ZTTS_JS__"></script>'
    '</head><body style="font-size:__ZTTS_FS__px">'
    '<div id="ztts-content">__ZTTS_BODY__</div></body></html>'
)


def _resource_bytes(name):
    '''优先取插件 zip 内资源；开发态回退到源码目录文件'''
    import calibre_plugins.zh_tts as pkg

    gr = getattr(pkg, 'get_resources', None)
    if gr is not None:
        try:
            data = gr(name)
            if data:
                return data
        except Exception:
            pass
    base = os.path.dirname(os.path.abspath(pkg.__file__))
    with open(os.path.join(base, *name.split('/')), 'rb') as f:
        return f.read()


class _BookLoader(QObject):
    '''后台线程：ebook-convert 转换 + 解包 + 章节标题'''

    done = pyqtSignal(object, object)  # chapters, error_str

    def __init__(self, book_path, appdirs):
        super().__init__()
        self.book_path = book_path
        self.appdirs = appdirs

    def _convert(self, wd, udir):
        exe = booktext.find_ebook_convert(self.appdirs)
        if exe is None:
            raise RuntimeError('ebook-convert executable not found; cannot convert the book.')
        epub = booktext.convert_to_epub(self.book_path, wd, exe)
        booktext.unpack_epub(epub, udir)

    @pyqtSlot()
    def work(self):
        try:
            wd = booktext.book_work_dir(self.book_path)
            udir = os.path.join(wd, 'unpack')
            chapters = []
            if os.path.isdir(udir):
                chapters = booktext.spine_chapters(udir)
            if not chapters:
                shutil.rmtree(wd, ignore_errors=True)
                os.makedirs(udir, exist_ok=True)
                if booktext.is_epub(self.book_path):
                    # 源本身就是 EPUB：直接解包。再跑一遍 ebook-convert 只是
                    # 把 EPUB 转成 EPUB，白白多等几秒到几十秒。
                    booktext.unpack_epub(self.book_path, udir)
                    chapters = booktext.spine_chapters(udir)
                    if not chapters:
                        # 结构异常的 EPUB：退回 ebook-convert 让它规范化
                        shutil.rmtree(wd, ignore_errors=True)
                        os.makedirs(udir, exist_ok=True)
                        self._convert(wd, udir)
                        chapters = booktext.spine_chapters(udir)
                else:
                    self._convert(wd, udir)
                    chapters = booktext.spine_chapters(udir)
            for c in chapters:
                if c.get('title'):
                    continue          # 目录里的章节名是人写的，优先于 HTML <title>
                try:
                    with open(c['path'], 'rb') as f:
                        raw = f.read()
                    # <title>/h1，再不行用正文开头当标签（好过显示 part0002）
                    c['title'] = (textproc.chapter_title(raw)
                                  or textproc.text_snippet(raw))
                except Exception:
                    c['title'] = ''
            self.done.emit(chapters, None)
        except Exception:
            self.done.emit(None, traceback.format_exc())


class ZhTTSAction(InterfaceAction):

    name = 'Chinese Read Aloud'
    action_spec = ('Read Aloud', None, 'Read the selected book aloud with cloud TTS', None)
    action_type = 'current'

    def genesis(self):
        try:
            from calibre_plugins.zh_tts import get_icons
            icon = get_icons('icon.png')
            if icon is not None and not icon.isNull():
                self.qaction.setIcon(icon)
        except Exception:
            try:
                pm = QPixmap()
                if pm.loadFromData(_resource_bytes('icon.png')):
                    self.qaction.setIcon(QIcon(pm))
            except Exception:
                pass
        self.qaction.triggered.connect(self.start_reading)
        self._ensure_in_toolbar()

    def _ensure_in_toolbar(self):
        '''calibre 默认不会把第三方插件按钮放到主工具栏（用户找不到入口的原因）。

        genesis 先于工具栏构建执行（gui2/ui.py 里 do_genesis() 早于
        init_main_window_mixin()），此时写 action-layout-toolbar 本次启动即生效。

        只在首次安装后添加一次：之后用户若自行移除按钮，不再强行加回去。
        '''
        try:
            # gprefs 在 calibre.gui2，不在 calibre.utils.config；
            # 之前写错位置导致 ImportError 被吞掉，按钮一直没被加进去。
            from calibre.gui2 import gprefs
            key = 'action-layout-toolbar'
            names = list(gprefs.get(key) or [])
            before = list(names)

            # 迁移：插件曾用中文动作名。calibre 的工具栏布局按名字存
            # （bars.py 里是 `elif what in self.gui.iactions`），改名后旧条目
            # 匹配不上会被静默忽略，用户看到的就是"升级后按钮不见了"。
            # 原地替换以保留用户把按钮拖到的位置。
            names = [self.name if n in _OLD_ACTION_NAMES else n for n in names]

            # 去重（万一新旧名字同时存在）。None 是分隔符，可以有多个，不能去重
            seen, deduped = set(), []
            for n in names:
                if n is None or n not in seen:
                    deduped.append(n)
                    if n is not None:
                        seen.add(n)
            names = deduped

            # 首次安装才自动加；用户后来自己移除了就不再加回去
            if self.name not in names and not prefs.get('toolbar_button_added'):
                names.append(self.name)

            if names != before:
                gprefs[key] = names
            prefs['toolbar_button_added'] = True
        except Exception:
            # 加不进去不该让插件起不来，但要能看见原因
            traceback.print_exc()

    def start_reading(self):
        gui = self.gui
        rows = gui.library_view.selectionModel().selectedRows()
        if not rows:
            error_dialog(gui, _DISPLAY_NAME, 'Select a book in the library first.', show=True)
            return
        book_id = gui.library_view.model().id(rows[0])
        db = gui.current_db.new_api
        fmts = {str(f).upper() for f in (db.formats(book_id, verify_formats=True) or [])}
        fmt = next((f for f in booktext.CONVERT_ORDER if f in fmts), None)
        if fmt is None:
            error_dialog(
                gui, _DISPLAY_NAME,
                'The selected book has no convertible format.\nSupported: EPUB/AZW3/MOBI/DOCX/TXT/RTF/FB2/PDF, etc.',
                show=True)
            return
        path = db.format_abspath(book_id, fmt)
        if not path or not os.path.exists(path):
            error_dialog(gui, _DISPLAY_NAME, 'Book file not found: %s' % path, show=True)
            return
        title = db.field_for('title', book_id) or ''
        w = getattr(self, '_window', None)
        if w is not None:
            w.load_book(book_id, path, title)
            w.show(); w.raise_(); w.activateWindow()
            return
        w = ReaderWindow(self, book_id, path, title)
        self._window = w
        w.show()


class ReaderWindow(QMainWindow):

    def __init__(self, action, book_id, book_path, title=''):
        super().__init__()
        self.action = action
        self._book_id = None
        self._book_path = None
        self.chapters = []
        self._cache = {}  # ci -> (title, inner, n_sentences, sentences)
        self._cur_chapter = -1
        self._cur_sentence = 0
        self._assets_dir = None
        self._pages_dir = None
        self._thread = None
        self._worker = None
        self._pending_autostart = False
        self._jump_note = ''      # 从阅读器位置续读时给状态栏的提示
        self._book_lang = 'zh'    # 书籍语言, 决定音色
        self._geometry_clamped = False

        self.setWindowTitle(_DISPLAY_NAME + ((' - ' + title) if title else ''))
        self._setup_geometry()

        self._dark = self._initial_dark_mode()

        # 章节侧边栏。长书里下拉框根本没法用（书库里有 170 章的书）
        self.chapter_list = QListWidget()
        self.chapter_list.setAlternatingRowColors(True)
        self.chapter_list.currentRowChanged.connect(self._on_chapter_row_changed)
        self.chapter_dock = QDockWidget('Chapters', self)
        self.chapter_dock.setObjectName('ztts-chapters')
        self.chapter_dock.setWidget(self.chapter_list)
        self.chapter_dock.setAllowedAreas(
            Qt.DockWidgetArea.LeftDockWidgetArea | Qt.DockWidgetArea.RightDockWidgetArea)
        self.addDockWidget(Qt.DockWidgetArea.LeftDockWidgetArea, self.chapter_dock)
        if prefs.get('sidebar_visible') is False:
            self.chapter_dock.hide()

        tb = QToolBar('Controls')
        tb.setMovable(False)
        tb.setIconSize(QSize(_ICON_PX, _ICON_PX))
        tb.setToolButtonStyle(Qt.ToolButtonStyle.ToolButtonIconOnly)
        self.addToolBar(tb)

        act = self.chapter_dock.toggleViewAction()
        act.setIcon(QIcon.ic('toc.png'))
        act.setToolTip('Show/hide chapter list')
        tb.addAction(act)
        tb.addSeparator()

        self.btn_play = self._mk_btn(tb, 'play', 'Start reading', self._on_play_clicked)
        self.btn_play.setEnabled(False)
        self.btn_stop = self._mk_btn(tb, 'stop', 'Stop reading', self._on_stop_clicked)
        self.btn_stop.setEnabled(False)
        self.btn_prev_s = self._mk_btn(tb, 'prev', 'Previous sentence', lambda: self._step_sentence(-1))
        self.btn_next_s = self._mk_btn(tb, 'next', 'Next sentence', lambda: self._step_sentence(1))

        tb.addSeparator()
        self.btn_prev_ch = self._mk_btn(tb, None, 'Previous chapter', self._prev_chapter,
                                        qt_icon='previous.png')
        self.btn_next_ch = self._mk_btn(tb, None, 'Next chapter', self._next_chapter,
                                        qt_icon='next.png')

        self._player = PlaybackController(self, prefetch=int(prefs.get('prefetch') or 2))
        self._player.saying.connect(self._on_player_saying)
        self._player.state_changed.connect(self._on_player_state)
        self._player.chapter_finished.connect(self._on_chapter_finished)
        self._player.failed.connect(self._on_player_failed)
        self._player.stalled.connect(
            lambda msg: self.statusBar().showMessage(msg, 6000))

        tb.addSeparator()
        self.btn_settings = self._mk_btn(
            tb, None, 'Settings (engine, voice, API key…)', self._open_settings,
            qt_icon='config.png')
        self.btn_dark = self._mk_btn(tb, 'moon', 'Dark mode', self._toggle_dark)
        self.btn_dark.setCheckable(True)
        self.btn_dark.setChecked(self._dark)

        self.sleep_combo = QComboBox()
        self.sleep_combo.setToolTip('Sleep timer: stop reading automatically')
        for label, minutes in (('Off', 0), ('15 min', 15), ('30 min', 30),
                               ('45 min', 45), ('60 min', 60), ('90 min', 90)):
            self.sleep_combo.addItem(label, minutes)
        self.sleep_combo.activated.connect(self._on_sleep_changed)
        tb.addWidget(QLabel(' Timer '))
        tb.addWidget(self.sleep_combo)
        self._sleep_timer = QTimer(self)
        self._sleep_timer.setSingleShot(True)
        self._sleep_timer.timeout.connect(self._on_sleep_expired)
        self._sleep_deadline = None

        tb.addSeparator()
        tb.addWidget(QLabel(' Speed:'))
        self.rate_spin = QSpinBox()
        self.rate_spin.setRange(-50, 100)
        self.rate_spin.setSingleStep(10)
        self.rate_spin.setSuffix(' %')
        self.rate_spin.setValue(int(prefs.get('rate') or 0))
        self.rate_spin.setToolTip('Speed adjustment (negative is slower), applies to subsequent sentences')
        self.rate_spin.valueChanged.connect(self._on_rate_changed)
        tb.addWidget(self.rate_spin)

        tb.addWidget(QLabel(' 🔊'))
        self.vol_slider = QSlider(Qt.Orientation.Horizontal)
        self.vol_slider.setRange(0, 100)
        self.vol_slider.setValue(int(prefs.get('volume') if prefs.get('volume') is not None else 100))
        self.vol_slider.setFixedWidth(90)
        self.vol_slider.setToolTip('Playback volume')
        self.vol_slider.valueChanged.connect(self._on_volume_changed)
        tb.addWidget(self.vol_slider)

        self.view = QWebEngineView(self)
        self.setCentralWidget(self.view)
        self.view.loadFinished.connect(self._on_load_finished)

        self._poll = QTimer(self)
        self._poll.setInterval(250)
        self._poll.timeout.connect(self._on_poll)

        self.statusBar().showMessage('Opening book…')
        self.load_book(book_id, book_path, title)

    # ---------- 入口 ----------

    def _mk_btn(self, tb, kind, tip, cb, qt_icon=None):
        '''kind 是 icons.py 里自绘的图标名；qt_icon 用 calibre 图标主题里的'''
        b = QToolButton()
        b.setToolTip(tip)
        b.setIcon(QIcon.ic(qt_icon) if qt_icon else icons.icon(kind, _ICON_PX))
        b.setIconSize(QSize(_ICON_PX, _ICON_PX))
        b.setAutoRaise(True)
        b._ztts_kind = kind          # 切换深浅色后要按新配色重画
        if cb is not None:
            b.clicked.connect(cb)
        tb.addWidget(b)
        return b

    def _viewer_window_size(self):
        '''读 calibre 自带阅读器的窗口尺寸，作为我们的默认值。

        比自己按屏幕比例瞎算靠谱：用户把阅读器调成多大，就是他习惯的阅读窗口
        大小，而且多显示器下也不会算错。存在
        %APPDATA%/calibre/viewer-webengine.json 的
        geometry-of-main_window_geometry 里。
        '''
        import json
        from calibre.constants import config_dir
        try:
            path = os.path.join(config_dir, 'viewer-webengine.json')
            with open(path, encoding='utf-8') as f:
                g = json.load(f).get('geometry-of-main_window_geometry') or {}
            for key in ('normal_geometry', 'geometry', 'frame_geometry'):
                r = g.get(key) or {}
                w, h = int(r.get('width') or 0), int(r.get('height') or 0)
                if w > 200 and h > 200:
                    return w, h
        except Exception:
            pass
        return 0, 0

    def _setup_geometry(self):
        '''窗口大小。

        默认取 calibre 阅读器的窗口尺寸。它可能比我们的工具栏还窄（实测有
        569px 的），所以留一个下限，否则工具栏全挤进溢出菜单里。
        存档的几何带版本号：尺寸策略变过，旧版本存下来的不再沿用。
        '''
        from qt.core import QApplication
        app = QApplication.instance()
        screen = self.screen() or app.primaryScreen()
        avail = screen.availableGeometry()

        w, h = self._viewer_window_size()
        if not w:
            w, h = 900, 700
        # 下限保证工具栏放得下；上限防止超出屏幕
        w = max(_MIN_USABLE_W, min(w, int(avail.width() * 0.92)))
        h = max(_MIN_USABLE_H, min(h, int(avail.height() * 0.92)))
        self.setMinimumSize(680, 460)
        self.resize(w, h)

        g = prefs.get('geometry')
        if g and int(prefs.get('geometry_version') or 0) == _GEOMETRY_VERSION:
            try:
                geom = QByteArray.fromHex(str(g).encode('ascii'))
                if hasattr(app, 'safe_restore_geometry'):
                    app.safe_restore_geometry(self, geom)   # 顺带保证不跑到屏幕外
                else:
                    self.restoreGeometry(geom)
            except Exception:
                pass
        if self.width() < 600 or self.height() < 420:
            self.resize(w, h)


    def _open_settings(self):
        '''就地打开插件设置。原本只能从 首选项->插件->自定义插件 进去，太深了。

        改完如果引擎/音色/语速变了，就从当前句重新开始，让新设置立刻生效
        （已经合成好的音频是旧音色的，继续播下去会前后不一致）。
        '''
        from qt.core import QDialog
        from calibre_plugins.zh_tts.config import config_widget_class
        p = self._player
        before = (getattr(p.provider, 'name', None), getattr(p.provider, 'voice', None),
                  getattr(p.provider, 'rate', None))
        d = config_widget_class()(self)
        if d.exec() != QDialog.DialogCode.Accepted:
            return
        try:
            d.save_settings()
        except Exception:
            traceback.print_exc()
            return
        was_playing = p.state == 'playing'
        resume_si = p.current_si() if p.current_si() >= 0 else self._cur_sentence
        p.apply_settings()
        self.rate_spin.blockSignals(True)
        self.rate_spin.setValue(int(prefs.get('rate') or 0))
        self.rate_spin.blockSignals(False)
        self.vol_slider.blockSignals(True)
        self.vol_slider.setValue(int(prefs.get('volume') or 100))
        self.vol_slider.blockSignals(False)
        after = (getattr(p.provider, 'name', None), getattr(p.provider, 'voice', None),
                 getattr(p.provider, 'rate', None))
        if after != before:
            self.statusBar().showMessage(
                'Switched to %s · %s' % (after[0], after[1]), 5000)
            if was_playing:
                p.stop()
                self._start_playing(max(0, resume_si))

    # ---------- 夜间模式 ----------

    def _initial_dark_mode(self):
        '''没手动设过就跟随 calibre 当前的深浅色'''
        v = prefs.get('dark_mode')
        if isinstance(v, bool):
            return v
        try:
            from qt.core import QApplication
            pal = QApplication.instance().palette()
            c = pal.color(pal.ColorRole.Window)
            return (c.red() + c.green() + c.blue()) / 3 < 128
        except Exception:
            return False

    def _toggle_dark(self):
        self._dark = not self._dark
        prefs['dark_mode'] = self._dark
        self.btn_dark.setChecked(self._dark)
        self._apply_dark()

    def _apply_dark(self):
        self.view.page().runJavaScript(
            'window.__ztts && window.__ztts.setDark(%s)'
            % ('true' if self._dark else 'false'))

    # ---------- 睡眠定时 ----------

    def _on_sleep_changed(self, _idx):
        minutes = int(self.sleep_combo.currentData() or 0)
        self._sleep_timer.stop()
        self._sleep_deadline = None
        if minutes > 0:
            self._sleep_timer.start(minutes * 60 * 1000)
            self._sleep_deadline = minutes
            self.statusBar().showMessage('Reading will stop in %d minutes' % minutes, 5000)
        else:
            self.statusBar().showMessage('Sleep timer cancelled', 3000)

    def _on_sleep_expired(self):
        self._sleep_deadline = None
        self.sleep_combo.setCurrentIndex(0)
        if self._player.state in ('playing', 'paused'):
            self._player.stop()
        self.statusBar().showMessage('Sleep timer expired; reading stopped')

    # ---------- 章节列表 ----------

    def _on_chapter_row_changed(self, row):
        if 0 <= row < len(self.chapters) and row != self._cur_chapter:
            self._cur_sentence = 0
            self._load_chapter(row)

    def _select_chapter_row(self, ci):
        '''只改选中项，不触发重新加载'''
        self.chapter_list.blockSignals(True)
        self.chapter_list.setCurrentRow(ci)
        self.chapter_list.blockSignals(False)

    def load_book(self, book_id, path, title=''):
        if self._book_id == book_id:
            return
        self._save_position()
        self._book_id = book_id
        self._book_path = path
        self.chapters = []
        self._cache.clear()
        self._cur_chapter = -1
        self._cur_sentence = 0
        self.setWindowTitle(_DISPLAY_NAME + ((' - ' + title) if title else ''))
        self.chapter_list.clear()
        self.chapter_list.addItem('(Loading…)')
        self.statusBar().showMessage('Converting book (first open uses ebook-convert)…')
        self._start_loader(path)

    def _start_loader(self, path):
        appdir = QCoreApplication.applicationDirPath()
        appdirs = (appdir, os.path.join(appdir, 'app', 'bin'), os.path.join(appdir, 'bin'))
        self._thread = QThread(self)
        self._worker = _BookLoader(path, appdirs)
        self._worker.moveToThread(self._thread)
        self._thread.started.connect(self._worker.work)
        self._worker.done.connect(self._on_loaded)
        self._worker.done.connect(self._thread.quit)
        self._thread.finished.connect(self._worker.deleteLater)
        self._thread.finished.connect(self._thread.deleteLater)
        self._thread.start()

    @pyqtSlot(object, object)
    def _on_loaded(self, chapters, err):
        self._thread = self._worker = None
        if err:
            self.statusBar().showMessage('Failed to open book')
            error_dialog(self, _DISPLAY_NAME, 'Failed to open book: conversion or parsing failed.',
                         det_msg=str(err), show=True)
            return
        if not chapters:
            self.statusBar().showMessage('Failed to open book: no text content')
            error_dialog(self, _DISPLAY_NAME, 'No chapters were found after conversion.', show=True)
            return
        self.chapters = chapters
        # 按正文判断书籍语言，据此挑音色（英文书不该用中文音色读）
        try:
            self._book_lang = booktext.detect_language(chapters)
        except Exception:
            self._book_lang = 'zh'
        self._player.set_language(self._book_lang)
        self.chapter_list.clear()
        for i, c in enumerate(chapters):
            name = c.get('title') or os.path.splitext(os.path.basename(c['path']))[0]
            self.chapter_list.addItem('%d. %s' % (i + 1, name))
        wd = os.path.dirname(chapters[0]['path'])
        self._assets_dir = os.path.join(wd, '_ztts')
        self._pages_dir = os.path.join(self._assets_dir, 'pages')
        os.makedirs(self._pages_dir, exist_ok=True)
        for name in ('page.css', 'page.js'):
            with open(os.path.join(self._assets_dir, name), 'wb') as f:
                f.write(_resource_bytes('reader_ui/' + name))
        ci, si = get_position(self._book_id)
        # calibre 自带阅读器的进度更新的话，从那里接着读
        try:
            vp = viewerpos.resolve_position(self._book_path, chapters)
        except Exception:
            vp = None
        if vp is not None:
            v_ci, v_si, v_ts, exact = vp
            if (v_ts or '') > (position_timestamp(self._book_id) or ''):
                ci, si = v_ci, v_si
                self._jump_note = ('Resumed from the last position in Calibre Viewer'
                                   if exact else
                                   'Resumed from the last chapter in Calibre Viewer (exact position could not be restored)')
        ci = max(0, min(ci, len(chapters) - 1))
        self._select_chapter_row(ci)
        self._cur_sentence = si
        self._load_chapter(ci)

    # ---------- 章节加载与渲染 ----------

    def _prev_chapter(self):
        if self._cur_chapter > 0:
            self._cur_sentence = 0
            self._load_chapter(self._cur_chapter - 1)

    def _next_chapter(self):
        if 0 <= self._cur_chapter < len(self.chapters) - 1:
            self._cur_sentence = 0
            self._load_chapter(self._cur_chapter + 1)

    def _load_chapter(self, ci):
        if not (0 <= ci < len(self.chapters)) or self._assets_dir is None:
            return
        if self._player.state in ('playing', 'paused'):
            # 手动切换章节时停止朗读（自动续播路径走 chapter_finished，状态已是 stopped）
            self._player.stop()
        self._cur_chapter = ci
        if ci not in self._cache:
            with open(self.chapters[ci]['path'], 'rb') as f:
                raw = f.read()
            try:
                title, inner, n, sentences = textproc.annotate_chapter(
                    raw, lang=self._book_lang)
            except Exception:
                self.statusBar().showMessage('Failed to parse chapter: %s' % self.chapters[ci]['path'])
                return
            # 目录里的章节名优先于章节 HTML 自带的 <title>
            self._cache[ci] = (
                self.chapters[ci].get('title') or title, inner, n, sentences)
        title, inner, n, sentences = self._cache[ci]
        chapter_dir = os.path.dirname(self.chapters[ci]['path'])
        base_url = QUrl.fromLocalFile(os.path.join(chapter_dir, '')).toString()
        css_url = QUrl.fromLocalFile(os.path.join(self._assets_dir, 'page.css')).toString()
        js_url = QUrl.fromLocalFile(os.path.join(self._assets_dir, 'page.js')).toString()
        page_html = (_PAGE_TEMPLATE
                     .replace('__ZTTS_TITLE__', _html.escape(title or ''))
                     .replace('__ZTTS_BASE__', base_url)
                     .replace('__ZTTS_CSS__', css_url)
                     .replace('__ZTTS_JS__', js_url)
                     .replace('__ZTTS_FS__', str(int(prefs.get('font_size') or 18)))
                     .replace('__ZTTS_BODY__', inner))
        pf = os.path.join(self._pages_dir, '%d.html' % ci)
        with open(pf, 'w', encoding='utf-8') as f:
            f.write(page_html)
        self.statusBar().showMessage('Rendering chapter %d/%d…' % (ci + 1, len(self.chapters)))
        self.view.load(QUrl.fromLocalFile(pf))

    def _on_load_finished(self, ok):
        if not ok:
            self.statusBar().showMessage('Failed to load page')
            return
        if self._cur_chapter < 0:
            return
        self._poll.start()
        self._apply_dark()
        n = self._cache.get(self._cur_chapter, ('', '', 0, []))[2]
        self.btn_play.setEnabled(n > 0)
        self._highlight(min(self._cur_sentence, max(0, n - 1)), scroll=True)
        if self._jump_note:
            # _highlight 会写状态栏，所以放在它后面
            self.statusBar().showMessage(self._jump_note, 10000)
            self._jump_note = ''
        if self._pending_autostart:
            self._pending_autostart = False
            self._start_playing(0)

    # ---------- 句子导航 ----------

    def _highlight(self, si, scroll=True):
        if self._cur_chapter < 0:
            return
        n = self._cache.get(self._cur_chapter, ('', '', 0, []))[2]
        if not n:
            return
        si = max(0, min(int(si), n - 1))
        self._cur_sentence = si
        self.view.page().runJavaScript(
            'window.__ztts && window.__ztts.highlight(%d, %s)' % (si, 'true' if scroll else 'false'))
        title, _, _, _ = self._cache[self._cur_chapter]
        self.statusBar().showMessage(
            'Chapter %d/%d · %s · Sentence %d/%d' % (
                self._cur_chapter + 1, len(self.chapters), title or '', si + 1, n))
        set_position(self._book_id, self._cur_chapter, si)

    @pyqtSlot()
    def _on_poll(self):
        if self._cur_chapter < 0 or not self.view.isVisible():
            return
        self.view.page().runJavaScript(
            'window.__ztts ? window.__ztts.take() : -1', self._on_poll_result)

    def _on_poll_result(self, r):
        if isinstance(r, int) and r >= 0:
            self._highlight(r)
            if self._player.state in ('playing', 'paused'):
                # 播放中点击句子：立即跳转朗读该句（缓存命中则近乎即时）
                self._player.jump_to(r)

    def _on_font_changed(self, v):
        prefs['font_size'] = int(v)
        self.view.page().runJavaScript(
            "document.body && (document.body.style.fontSize = '%dpx')" % int(v))

    def _on_rate_changed(self, v):
        prefs['rate'] = int(v)
        self._player.set_rate(int(v))

    def _on_volume_changed(self, v):
        prefs['volume'] = int(v)
        self._player.set_volume(int(v) / 100.0)

    def showEvent(self, ev):
        if not self._geometry_clamped:
            self._geometry_clamped = True
            # 显示之后才知道窗口落在哪块屏上。多显示器下副屏往往比主屏小，
            # 显示前按主屏算出来的尺寸可能超出副屏。
            try:
                from qt.core import QApplication
                app = QApplication.instance()
                if hasattr(app, 'ensure_window_on_screen'):
                    app.ensure_window_on_screen(self)
            except Exception:
                pass
        # 设置对话框保存后回到窗格时热应用新配置
        try:
            self._player.apply_settings()
            self.rate_spin.blockSignals(True)
            self.rate_spin.setValue(int(prefs.get('rate') or 0))
            self.rate_spin.blockSignals(False)
            self.vol_slider.blockSignals(True)
            self.vol_slider.setValue(int(prefs.get('volume') or 100))
            self.vol_slider.blockSignals(False)
        except Exception:
            pass
        super().showEvent(ev)

    # ---------- 播放控制 ----------

    def _chapter_sentences(self):
        e = self._cache.get(self._cur_chapter)
        return e[3] if e else []

    def _start_playing(self, from_si):
        sentences = self._chapter_sentences()
        if not sentences:
            return
        self._player.start(sentences, from_si)

    def _on_play_clicked(self):
        if self._player.state in ('playing', 'paused'):
            self._player.toggle()
            return
        if any(s.speakable for s in self._chapter_sentences()):
            self._start_playing(self._cur_sentence)
            return
        # 当前章没有可朗读内容（封面、扉页、纯图片页）：往后找一章能读的，
        # 否则按下播放会毫无反应
        nxt = self._next_playable_chapter(self._cur_chapter + 1)
        if nxt < 0:
            self.statusBar().showMessage('No more readable text in this book')
            return
        self.statusBar().showMessage('No text in this chapter; jumped to chapter %d' % (nxt + 1), 4000)
        self._pending_autostart = True
        self._cur_sentence = 0
        self._select_chapter_row(nxt)
        self._load_chapter(nxt)

    def _on_stop_clicked(self):
        self._player.stop()
        self.btn_stop.setEnabled(False)

    def _step_sentence(self, delta):
        if self._player.state in ('playing', 'paused'):
            self._player.jump_to(self._cur_sentence + delta)
        else:
            self._highlight(self._cur_sentence + delta)

    def _on_player_saying(self, si):
        if si >= 0:
            self._highlight(si)

    def _on_player_state(self, s):
        # 按钮已经是纯图标，setText 不再有任何效果，必须换图标
        self.btn_play.setIcon(icons.icon('pause' if s == 'playing' else 'play', _ICON_PX))
        self.btn_play.setToolTip('Pause' if s == 'playing' else 'Resume reading')
        self.btn_stop.setEnabled(s != 'stopped')
        if s == 'playing':
            self.statusBar().showMessage('Reading aloud…')

    def _next_playable_chapter(self, start_ci, limit=120):
        '''从 start_ci 起找第一个有内容可朗读的章节，没有则返回 -1。

        封面、扉页、分隔页解析出来是 0 句，版权页则整章静音。直接翻到这种
        章节的话 _start_playing() 会一声不响地返回，播放就此终止 —— 像
        《The Gay Science》这种 501 章、每章一条格言的书，几乎必然撞上。
        '''
        for ci in range(max(0, start_ci), min(len(self.chapters), start_ci + limit)):
            ent = self._cache.get(ci)
            if ent is not None:
                if any(s.speakable for s in ent[3]):
                    return ci
                continue
            try:
                with open(self.chapters[ci]['path'], 'rb') as f:
                    raw = f.read()
                # 只探测，不入缓存：_load_chapter 会正经解析并缓存选中的那一章
                _t, _i, _n, sents = textproc.annotate_chapter(raw, lang=self._book_lang)
            except Exception:
                continue
            if any(s.speakable for s in sents):
                return ci
        return -1

    def _on_chapter_finished(self):
        self.statusBar().showMessage('Finished this chapter')
        nxt = self._next_playable_chapter(self._cur_chapter + 1)
        if nxt < 0:
            self.statusBar().showMessage('Finished the whole book')
            return
        if nxt > self._cur_chapter + 1:
            self.statusBar().showMessage(
                'Skipped %d chapters with no text' % (nxt - self._cur_chapter - 1), 4000)
        self._pending_autostart = True
        self._cur_sentence = 0
        self._select_chapter_row(nxt)
        self._load_chapter(nxt)

    def _on_player_failed(self, msg):
        self.btn_play.setIcon(icons.icon('play', _ICON_PX))
        self.btn_stop.setEnabled(False)
        self.statusBar().showMessage('Reading error: %s' % msg)
        error_dialog(self, _DISPLAY_NAME, 'Reading error: %s' % msg, show=True)

    # ---------- 生命周期 ----------

    def _save_position(self):
        if self._book_id is not None and self._cur_chapter >= 0:
            set_position(self._book_id, self._cur_chapter, self._cur_sentence)

    def closeEvent(self, ev):
        self._save_position()
        try:
            prefs['geometry'] = bytes(self.saveGeometry().toHex()).decode('ascii')
            prefs['geometry_version'] = _GEOMETRY_VERSION
        except Exception:
            pass
        self._poll.stop()
        self._sleep_timer.stop()
        try:
            prefs['sidebar_visible'] = bool(self.chapter_dock.isVisible())
        except Exception:
            pass
        try:
            self._player.shutdown()
        except Exception:
            pass
        super().closeEvent(ev)
