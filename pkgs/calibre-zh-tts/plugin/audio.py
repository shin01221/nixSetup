#!/usr/bin/env python
# vim:fileencoding=utf-8
# License: GPL v3
'''播放管线：后台合成线程（写临时 mp3）+ QMediaPlayer 顺序播放 + 句子边界。

为什么用 QMediaPlayer 而不是 QAudioSink+PCM：
- 免费版 Edge-TTS 端点实测只输出 mp3（raw/riff pcm 格式会导致服务端停滞）；
- calibre 自带的 ffmpeg 扩展在 9.4.0 二进制中 container_format/output_codec
  参数被忽略（一律输出 m4a），无法用于解码出 PCM；
- QMediaPlayer（Qt FFmpeg 后端）原生解码 mp3，逐句换源；句间间隙远小于
  云端合成延迟，听感自然。
合成在工作线程完成，经 Qt 信号跨线程投递；播放控制全部在主线程。
'''

import hashlib
import json
import os
import shutil
import tempfile
import threading
import time
from collections import deque

from qt.core import (
    QObject, QMediaPlayer, QAudioOutput, QTimer, QUrl, pyqtSignal,
)

from calibre_plugins.zh_tts.providers import get_provider
from calibre_plugins.zh_tts.textproc import Sentence

# 持久缓存上限（字节），超过后按 mtime 淘汰最旧文件
CACHE_MAX_BYTES = 300 * 1024 * 1024

# 缓存键版本。合成参数的语义一旦变化就必须 +1，否则会命中语义不同的旧音频。
# v2: 修掉了把播放音量当成 SSML 音量增益的 bug（旧缓存全是 volume='+100%' 合成的）
CACHE_KEY_VERSION = 2


def _persistent_cache_dir():
    '''持久缓存目录：环境变量覆盖 > calibre 缓存目录 > 系统临时目录，
    逐个尝试创建，全部失败则退回首个候选'''
    candidates = []
    env = os.environ.get('ZTTS_CACHE_DIR')
    if env:
        candidates.append(env)
    try:
        from calibre.utils.config import cache_dir
        candidates.append(os.path.join(cache_dir(), 'zh_tts'))
    except Exception:
        pass
    candidates.append(os.path.join(tempfile.gettempdir(), 'zh_tts_cache'))
    for d in candidates:
        try:
            os.makedirs(d, exist_ok=True)
            return d
        except OSError:
            continue
    return candidates[0] if candidates else os.getcwd()


class PlaybackController(QObject):
    '''章节播放控制器：合成预取 + 顺序播放 + 句子推进 + 会话缓存'''

    saying = pyqtSignal(int)          # 正在播放的句子索引
    stalled = pyqtSignal(str)         # 播放卡住时的说明（给状态栏用）
    state_changed = pyqtSignal(str)   # 'playing' | 'paused' | 'stopped'
    chapter_finished = pyqtSignal()
    failed = pyqtSignal(str)
    utterance_ready = pyqtSignal(int, int, str)  # 工作线程 -> 主线程 (gen, si, path)
    worker_failed = pyqtSignal(int, str)         # (gen, msg)
    worker_done = pyqtSignal(int)                # gen

    def __init__(self, parent=None, provider=None, prefetch=2):
        super().__init__(parent)
        self.provider = provider or get_provider()
        self._prefetch = max(1, int(prefetch))
        self._player = QMediaPlayer(self)
        self._audio_out = QAudioOutput(self)
        try:
            from calibre_plugins.zh_tts.config import prefs
            vol = int(prefs.get('volume') or 100)
        except Exception:
            vol = 100
        self._audio_out.setVolume(max(0.0, min(1.0, vol / 100.0)))
        self._player.setAudioOutput(self._audio_out)
        self._player.mediaStatusChanged.connect(self._on_media_status)
        self._player.errorOccurred.connect(self._on_player_error)

        self._pending = deque()   # [(si, path), ...] 已合成待播
        self._current_si = -1
        self._have_current = False
        self._state = 'stopped'
        self._sentences = []
        self._chapter_key = None
        self._worker = None
        self._stop_evt = threading.Event()
        self._worker_done_flag = False
        self._gen = 0  # 播放会话代数：旧 worker 的迟到投递按代数丢弃
        self._cache = {}          # si -> mp3 path（会话内复用，跳过重复合成）
        self._cache_lock = threading.Lock()
        self._lang = 'zh'         # 当前书的语言，决定用哪个音色
        self._failed_providers = set()   # 本轮已经失败过的引擎，避免来回切
        self._session_dir = None  # 持久缓存目录（跨会话复用）
        self._tmp_dir = None      # disk_cache 关闭时的临时目录
        # 播放看门狗。QMediaPlayer 在音频设备状态变化时（蓝牙音箱休眠、
        # 默认输出设备被切换等）可能既不报错也不再前进，表现就是"播了一句
        # 就没声了"。position() 不动就说明卡住了，主动往下推一句。
        self._last_pos = -1
        self._last_pos_at = 0.0
        self._watchdog = QTimer(self)
        self._watchdog.setInterval(2000)
        self._watchdog.timeout.connect(self._on_watchdog)
        self._watchdog.start()

        self.utterance_ready.connect(self._on_utterance_ready)
        self.worker_failed.connect(self._on_worker_failed)
        self.worker_done.connect(self._on_worker_done)

    # ---------- 公共控制 ----------
    @property
    def state(self):
        return self._state

    def start(self, sentences, from_si=0):
        '''开始/继续播放整章（from_si 起播）。同章重入复用已合成文件。'''
        self._stop_worker()
        key = id(sentences)
        if sentences and not isinstance(sentences[0], Sentence):
            # 容错：调用方给的是裸字符串列表（老测试脚本），当作原样朗读
            sentences = [Sentence(s, s) for s in sentences]
        self._sentences = sentences
        if key != self._chapter_key:
            self._chapter_key = key
            self._clear_cache()
        self._worker_done_flag = False
        self._stop_evt.clear()
        self._pending.clear()
        self._have_current = False
        self._current_si = -1
        try:
            self._player.stop()
            self._player.setSource(QUrl())
        except Exception:
            pass
        self._set_state('playing')
        self._gen += 1
        gen = self._gen
        self._worker = threading.Thread(
            target=self._work_loop, args=(gen, from_si,), daemon=True)
        self._worker.start()

    def pause(self):
        if self._state == 'playing':
            if self._have_current:
                self._player.pause()
            self._set_state('paused')

    def resume(self):
        if self._state == 'paused':
            if self._have_current:
                self._player.play()
            self._set_state('playing')

    def toggle(self):
        if self._state == 'playing':
            self.pause()
        else:
            self.resume()

    def stop(self):
        self._stop_worker()
        try:
            self._player.stop()
            self._player.setSource(QUrl())
        except Exception:
            pass
        self._pending.clear()
        self._have_current = False
        self._current_si = -1
        self._set_state('stopped')

    def jump_to(self, si):
        '''跳转到指定句继续播放（复用已合成文件）'''
        if not self._sentences:
            return
        si = max(0, min(int(si), len(self._sentences) - 1))
        if self._state in ('playing', 'paused'):
            self.start(self._sentences, si)
        else:
            self.saying.emit(si)

    def current_si(self):
        return self._current_si

    def set_language(self, lang):
        '''按书籍语言切换音色（中文书用中文音色，英文书用英文音色）'''
        from calibre_plugins.zh_tts.config import voice_for_language
        voice = voice_for_language(lang, getattr(self.provider, 'name', None))
        if voice and voice != getattr(self.provider, 'voice', None):
            self.provider.voice = voice
            self._lang = lang
            self._clear_cache()
        else:
            self._lang = lang

    def set_provider(self, name):
        '''运行中切换引擎。会停掉当前播放并清掉内存缓存（磁盘缓存按引擎名
        分键，不会串音，所以不用删）。'''
        if name == getattr(self.provider, 'name', None):
            return
        from calibre_plugins.zh_tts.providers import get_provider
        self.stop()
        try:
            self.provider.close()
        except Exception:
            pass
        self.provider = get_provider(name)
        self._clear_cache()
        self.set_language(self._lang)

    def set_rate(self, rate):
        '''调整语速（-50~+100），对下次 start() 之后的合成生效'''
        rate = max(-50, min(100, int(rate)))
        self.provider.rate = rate
        self._clear_cache()

    def set_volume(self, v):
        self._audio_out.setVolume(max(0.0, min(1.0, float(v))))

    def apply_settings(self):
        '''设置对话框保存后调用：重读偏好（音色/语速/音量/缓存开关）'''
        from calibre_plugins.zh_tts.config import prefs, voice_for_language
        want = str(prefs.get('provider') or 'edge')
        if want != getattr(self.provider, 'name', None):
            self.set_provider(want)          # 设置里换了引擎，热切换
        # 按当前书的语言取音色，而不是一律用中文音色
        voice = voice_for_language(self._lang, getattr(self.provider, 'name', None))
        if voice:
            self.provider.voice = str(voice)
        self.set_rate(int(prefs.get('rate') or 0))
        self.set_volume(int(prefs.get('volume') or 100) / 100.0)

    def shutdown(self):
        '''窗口关闭时彻底释放'''
        self._watchdog.stop()
        self.stop()
        try:
            self._player.mediaStatusChanged.disconnect()
            self._player.errorOccurred.disconnect()
        except Exception:
            pass
        self._player.setSource(QUrl())
        self._clear_cache()

    # ---------- 工作线程 ----------
    def _use_disk_cache(self):
        try:
            from calibre_plugins.zh_tts.config import prefs
            return bool(prefs.get('disk_cache'))
        except Exception:
            return True

    def _path_for(self, si):
        '''返回 (mp3 路径, 是否已存在)。持久缓存键 = sha1(音色|语速|文本)，
        跨会话复用；disk_cache 关闭时退回临时会话目录。'''
        text = self._sentences[si].speech
        key = hashlib.sha1(('%s|%s|%s|%s|%s' % (
            CACHE_KEY_VERSION, getattr(self.provider, 'name', '?'),
            self.provider.voice, self.provider.rate, text)).encode('utf-8')).hexdigest()
        # 扩展名跟着引擎走：Edge 出 mp3，MiMo 出 wav
        ext = '.' + str(getattr(self.provider, 'audio_ext', 'mp3'))
        if self._use_disk_cache():
            d = self._ensure_session_dir()
            path = os.path.join(d, key + ext)
        else:
            d = self._ensure_session_dir(temp=True)
            path = os.path.join(d, '%05d%s' % (si, ext))
        return path, os.path.exists(path)

    def _ensure_session_dir(self, temp=False):
        if temp:
            if self._tmp_dir is None:
                self._tmp_dir = os.path.join(tempfile.gettempdir(), 'zh_tts_audio')
                os.makedirs(self._tmp_dir, exist_ok=True)
            return self._tmp_dir
        if self._session_dir is None:
            self._session_dir = _persistent_cache_dir()
            os.makedirs(self._session_dir, exist_ok=True)
            self._prune_cache()
        return self._session_dir

    def _prune_cache(self):
        try:
            d = self._session_dir
            entries = []
            total = 0
            for fn in os.listdir(d):
                p = os.path.join(d, fn)
                try:
                    st = os.stat(p)
                    entries.append((st.st_mtime, st.st_size, p))
                    total += st.st_size
                except OSError:
                    continue
            if total <= CACHE_MAX_BYTES:
                return
            entries.sort()
            for mtime, size, p in entries:
                if total <= CACHE_MAX_BYTES:
                    break
                try:
                    os.remove(p)
                    total -= size
                except OSError:
                    continue
        except Exception:
            pass

    def _work_loop(self, gen, start_si):
        n = len(self._sentences)
        i = start_si
        while i < n and not self._stop_evt.is_set():
            if not self._sentences[i].speakable:
                # 显示但不朗读（脚注标记、页码、跳过的版权页）：直接跨过去，
                # 句子仍留在列表里，页面上的 data-si 编号才不会错位
                i += 1
                continue
            path = self._cached_path(i)
            if path is None:
                path, exists = self._path_for(i)
                if not exists:
                    try:
                        res = self.provider.synthesize(self._sentences[i].speech)
                        # provider 返回 (audio, words)；只返回 bytes 的旧式 provider 也兼容
                        mp3, words = res if isinstance(res, tuple) else (res, ())
                    except Exception as e:
                        if not self._stop_evt.is_set() and gen == self._gen:
                            self.worker_failed.emit(gen, '%s' % e)
                        return
                    if self._stop_evt.is_set():
                        return
                    try:
                        tmp = path + '.part'
                        with open(tmp, 'wb') as f:
                            f.write(mp3)
                        os.replace(tmp, path)
                        # 词边界随音频一起落盘，命中缓存时也能拿到，供逐词高亮使用
                        if words:
                            with open(path + '.json', 'w', encoding='utf-8') as f:
                                json.dump(words, f, ensure_ascii=False)
                    except Exception as e:
                        if gen == self._gen:
                            self.worker_failed.emit(gen, 'Failed to write audio file: %s' % e)
                        return
                with self._cache_lock:
                    self._cache[i] = path
            # 预取节流：领先播放进度超过 prefetch 句时等待。
            # 基线在尚未播出任何一句时必须回退到 start_si - 1：从中间起播
            # （跳读/上下句/恢复上次位置）时 _current_si 仍是 -1，拿 -1 当基线
            # 会让第一句就被判超前，而 _current_si 又只能靠本循环推进 —— 死锁。
            while not self._stop_evt.is_set():
                played = self._current_si if self._current_si >= 0 else start_si - 1
                if i - played <= self._prefetch:
                    break
                if self._stop_evt.wait(0.15):
                    return
            if self._stop_evt.is_set():
                return
            self.utterance_ready.emit(gen, i, path)
            i += 1
        self.worker_done.emit(gen)

    def _cached_path(self, si):
        with self._cache_lock:
            return self._cache.get(si)

    def words_for(self, si):
        '''该句的词边界 [(offset_s, duration_s, text), ...]；无数据时返回 ()。

        offset 相对本句音频起点，可直接与 QMediaPlayer.position() 比对做逐词高亮。
        '''
        path = self._cached_path(si)
        if not path:
            return ()
        try:
            with open(path + '.json', encoding='utf-8') as f:
                return tuple(tuple(x) for x in json.load(f))
        except Exception:
            return ()

    def _clear_cache(self):
        with self._cache_lock:
            self._cache.clear()
        # 持久缓存文件保留（跨会话复用）；仅清临时目录
        if self._tmp_dir is not None:
            shutil.rmtree(self._tmp_dir, ignore_errors=True)
            self._tmp_dir = None

    def _stop_worker(self):
        self._stop_evt.set()
        w, self._worker = self._worker, None
        if w is not None and w.is_alive():
            # 短等待：残余 worker 是守护线程，其迟到投递由 gen 守卫丢弃
            w.join(timeout=0.5)
        self._stop_evt.clear()

    # ---------- 主线程槽 ----------
    def _on_utterance_ready(self, gen, si, path):
        if gen != self._gen or self._state == 'stopped':
            return
        self._pending.append((si, path))
        if (self._state == 'playing'
                and (not self._have_current
                     or self._player.mediaStatus() == QMediaPlayer.MediaStatus.EndOfMedia)):
            self._play_next()

    def _on_worker_done(self, gen):
        if gen != self._gen:
            return
        self._worker_done_flag = True
        # 边界情况：最后一句在 worker_done 之前已播完
        if (self._state == 'playing' and not self._pending and not self._have_current):
            self._finish_chapter()

    def _fallback_provider(self):
        '''找一个可用的替补引擎（配好了 key、且本轮还没失败过）'''
        from calibre_plugins.zh_tts.config import prefs
        from calibre_plugins.zh_tts.providers import available_providers, provider_is_ready
        if not prefs.get('fallback_on_failure'):
            return None
        cur = getattr(self.provider, 'name', None)
        for name, _label, _cls in available_providers():
            if name == cur or name in self._failed_providers:
                continue
            ok, _why = provider_is_ready(name)
            if ok:
                return name
        return None

    def _on_worker_failed(self, gen, msg):
        if gen != self._gen or self._state == 'stopped':
            return
        cur = getattr(self.provider, 'name', None)
        resume_si = self._current_si if self._current_si >= 0 else 0
        alt = self._fallback_provider()
        if alt:
            # 当前引擎挂了（最典型的是 Edge 403），换一个继续，不打断收听
            self._failed_providers.add(cur)
            sents = self._sentences
            self.stop()
            self.stalled.emit('%s failed; switched to %s to continue reading' % (cur, alt))
            self.set_provider(alt)
            self.start(sents, resume_si)
            return
        self.stop()
        self.failed.emit(msg)

    def _on_media_status(self, status):
        if self._state == 'stopped':
            return
        if status == QMediaPlayer.MediaStatus.EndOfMedia:
            self._have_current = False
            if self._pending:
                self._play_next()
            elif self._worker_done_flag:
                self._finish_chapter()
            # 否则：等下一段合成到达（utterance_ready 会推进）

    def _on_player_error(self, err, msg):
        if self._state != 'stopped' and err != QMediaPlayer.Error.NoError:
            self.stop()
            self.failed.emit('Audio playback failed: %s' % (msg or err))

    #: 播放位置停滞多久算卡住（秒）。要明显大于换句的正常间隔
    STALL_SECONDS = 8.0

    def _on_watchdog(self):
        if self._state != 'playing' or not self._have_current:
            self._last_pos = -1
            return
        pos = self._player.position()
        now = time.monotonic()
        if pos != self._last_pos:
            self._last_pos, self._last_pos_at = pos, now
            return
        if self._last_pos_at and now - self._last_pos_at < self.STALL_SECONDS:
            return
        # 位置卡住了。长句子不会误判——播放中 position() 一直在走。
        self._last_pos, self._last_pos_at = -1, now
        if self._pending:
            self.stalled.emit('Playback stalled; skipped to the next sentence')
            self._have_current = False
            self._play_next()
        else:
            self.stalled.emit('Playback stalled; retrying the current sentence')
            try:
                self._player.stop()
                self._player.play()
            except Exception:
                pass

    def _play_next(self):
        if not self._pending:
            return
        si, path = self._pending.popleft()
        # 有句子真的播出来了，说明当前引擎是好的，清掉失败记录
        self._failed_providers.clear()
        self._current_si = si
        self._have_current = True
        self._last_pos, self._last_pos_at = -1, time.monotonic()
        self._player.setSource(QUrl.fromLocalFile(path))
        self._player.play()
        self.saying.emit(si)

    def _finish_chapter(self):
        self._set_state('stopped')
        self._current_si = -1
        self.chapter_finished.emit()

    def _set_state(self, s):
        if self._state != s:
            self._state = s
            self.state_changed.emit(s)
