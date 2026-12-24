#!/usr/bin/env python
# vim:fileencoding=utf-8
# License: GPL v3
'''书籍文本抽取：ebook-convert 子进程 → EPUB → 按 spine 顺序的章节列表。

本模块禁止导入 qt。
'''

import os
import posixpath
import shutil
import subprocess
import zipfile
from urllib.parse import unquote

from lxml import etree

from calibre.constants import iswindows

# 把书转成 EPUB 时优先使用的源格式（都是 calibre 支持的输入）
CONVERT_ORDER = ['EPUB', 'KEPUB', 'AZW3', 'MOBI', 'DOCX', 'TXT', 'RTF', 'FB2', 'HTMLZ', 'PDF']

_HTML_EXT = ('.xhtml', '.html', '.htm')
_CREATE_NO_WINDOW = 0x08000000 if iswindows else 0


def find_ebook_convert(extra_dirs=()):
    name = 'ebook-convert.exe' if iswindows else 'ebook-convert'
    import sys

    cands = list(extra_dirs)
    el = getattr(sys, 'executables_location', None)
    if el:
        cands.append(el)
        parent = os.path.dirname(el)
        if parent:
            cands.append(parent)
    exe = getattr(sys, 'executable', '')
    if exe:
        cands.append(os.path.dirname(os.path.abspath(exe)))
    found = shutil.which(name)
    if found:
        cands.append(found)
    for base in cands:
        if not base:
            continue
        p = base if os.path.isfile(base) else os.path.join(base, name)
        if os.path.isfile(p):
            return p
    return None


def is_epub(path):
    '''源文件本身就是 EPUB 吗（按内容判断，不只看扩展名）'''
    if not path.lower().endswith('.epub'):
        return False
    try:
        with zipfile.ZipFile(path) as zf:
            return zf.read('mimetype').strip() == b'application/epub+zip'
    except Exception:
        # 没有 mimetype 条目也可能是合法 EPUB，有 OPF 就认
        try:
            with zipfile.ZipFile(path) as zf:
                return any(n.lower().endswith('.opf') for n in zf.namelist())
        except Exception:
            return False


def convert_to_epub(src_path, out_dir, exe, timeout=1200):
    os.makedirs(out_dir, exist_ok=True)
    dst = os.path.join(out_dir, 'book.epub')
    p = subprocess.run(
        [exe, src_path, dst], capture_output=True, timeout=timeout,
        creationflags=_CREATE_NO_WINDOW)
    if p.returncode != 0 or not os.path.exists(dst):
        err = (p.stderr or b'').decode('utf-8', 'replace').strip()
        out = (p.stdout or b'').decode('utf-8', 'replace').strip()
        raise RuntimeError('ebook-convert failed (exit code %s):\n%s' % (
            p.returncode, (err or out)[-4000:]))
    return dst


def unpack_epub(epub_path, dest):
    os.makedirs(dest, exist_ok=True)
    with zipfile.ZipFile(epub_path) as zf:
        for name in zf.namelist():
            n = name.replace('\\', '/')
            parts = [x for x in n.split('/') if x not in ('', '.')]
            if not parts or any(x == '..' for x in parts):
                continue
            target = os.path.join(dest, *parts)
            if n.endswith('/'):
                # zip 里的目录条目必须建成目录。写成同名空文件的话，解同目录下
                # 的文件时 makedirs 会撞 WinError 183，任何书都打不开。
                os.makedirs(target, exist_ok=True)
                continue
            d = os.path.dirname(target)
            if d:
                os.makedirs(d, exist_ok=True)
            with open(target, 'wb') as f:
                f.write(zf.read(name))
    return dest


def _local(el, name):
    return isinstance(el.tag, str) and etree.QName(el).localname == name


def _iter_local(root, name):
    for el in root.iter():
        if _local(el, name):
            yield el


def _text_of(el):
    return _clean_ws(''.join(el.itertext()))


def _clean_ws(s):
    return ' '.join((s or '').split())


def _toc_titles(opf, base):
    '''从 EPUB 的目录里取 {章节绝对路径: 标题}。

    章节 HTML 自带的 <title> 往往是 ebook-convert 填的占位符（"Unknown"），
    目录里的标签才是人写的章节名，所以优先用它。EPUB3 用 nav.xhtml，
    EPUB2 用 toc.ncx；同一文件有多个目录项时取第一个（即该章的标题）。
    '''
    out = {}

    def record(href, label):
        label = _clean_ws(label)
        if not href or not label:
            return
        href = unquote(href.split('#', 1)[0])
        if not href:
            return
        p = os.path.normpath(os.path.join(base, *href.split('/')))
        out.setdefault(p, label[:80])

    nav_path = ncx_path = None
    for it in _iter_local(opf, 'item'):
        props = (it.get('properties') or '').split()
        href = it.get('href') or ''
        if 'nav' in props:
            nav_path = os.path.join(base, *unquote(href).split('/'))
        mt = (it.get('media-type') or '').lower()
        if 'dtbncx' in mt or href.lower().endswith('.ncx'):
            ncx_path = os.path.join(base, *unquote(href).split('/'))

    if nav_path and os.path.isfile(nav_path):
        try:
            nav = etree.parse(nav_path).getroot()
            for navel in _iter_local(nav, 'nav'):
                for a in _iter_local(navel, 'a'):
                    record(a.get('href'), _text_of(a))
        except Exception:
            pass
    if ncx_path and os.path.isfile(ncx_path):
        ncx_base = os.path.dirname(ncx_path)
        try:
            ncx = etree.parse(ncx_path).getroot()
            for np in _iter_local(ncx, 'navPoint'):
                label = ''
                for nl in _iter_local(np, 'navLabel'):
                    label = _text_of(nl)
                    break
                src = ''
                for c in _iter_local(np, 'content'):
                    src = c.get('src') or ''
                    break
                if src:
                    href = unquote(src.split('#', 1)[0])
                    p = os.path.normpath(os.path.join(ncx_base, *href.split('/')))
                    if _clean_ws(label):
                        out.setdefault(p, _clean_ws(label)[:80])
        except Exception:
            pass
    return out


def spine_chapters(unpack_dir):
    '''返回按 spine 顺序的章节列表 [{path, title}]，仅含 html 文档'''
    cpath = os.path.join(unpack_dir, 'META-INF', 'container.xml')
    opf_rel = None
    if os.path.isfile(cpath):
        croot = etree.parse(cpath).getroot()
        for rf in _iter_local(croot, 'rootfile'):
            opf_rel = rf.get('full-path')
            if opf_rel:
                break
    chapters = []
    if opf_rel:
        opf_path = os.path.join(unpack_dir, *opf_rel.split('/'))
        try:
            opf = etree.parse(opf_path).getroot()
        except Exception:
            opf = None
        if opf is not None:
            base = os.path.dirname(opf_path)
            toc = _toc_titles(opf, base)
            items = {}
            for it in _iter_local(opf, 'item'):
                mt = (it.get('media-type') or '').lower()
                href = it.get('href') or ''
                is_html = 'html' in mt or href.lower().endswith(_HTML_EXT)
                if is_html and it.get('id'):
                    items[it.get('id')] = href
            for ir in _iter_local(opf, 'itemref'):
                href = items.get(ir.get('idref'))
                if not href:
                    continue
                p = os.path.join(base, *unquote(href).split('/'))
                if os.path.isfile(p):
                    chapters.append(
                        {'path': p, 'title': toc.get(os.path.normpath(p))})
    if not chapters:
        # 兜底：所有 html 文件（排除目录/封面类）按文件名排序
        for root, _, files in os.walk(unpack_dir):
            for fn in sorted(files):
                low = fn.lower()
                if low.endswith(_HTML_EXT) and not low.startswith(('toc', 'nav', 'cover')):
                    chapters.append({'path': os.path.join(root, fn), 'title': None})
    return chapters


def _chapter_text(path, limit=4000):
    '''取章节正文。必须和 textproc 用同一条解析路径 —— etree.HTMLParser 不认
    这些文件的编码声明，中文会被当 latin-1 解出乱码，统计就全废了。'''
    from calibre_plugins.zh_tts.textproc import parse_html
    with open(path, 'rb') as f:
        raw = f.read()
    root = parse_html(raw)
    for bad in root.xpath('//script|//style'):
        parent = bad.getparent()
        if parent is not None:
            parent.remove(bad)
    return (root.text_content() or '')[:limit]


def detect_language(chapters, sample_chapters=12, min_chars=80):
    '''按正文字符构成判断书籍语言，返回 'zh' 或 'en'。

    不看 OPF 的 dc:language：转换过的书里它经常缺失或干脆是错的，而中文和
    英文在字符层面区分度极高，直接数字符更可靠。

    按章投票而不是全书累加：中译本常带一章全英文的参考文献/原著书目附录，
    累加的话这一章就能把整本书带偏（实测《世界史纲》就是这么被判成英文的）。
    '''
    zh_votes = en_votes = 0
    picked = 0
    for c in chapters:
        if picked >= sample_chapters:
            break
        try:
            text = _chapter_text(c['path'])
        except Exception:
            continue
        if len(text.strip()) < min_chars:
            continue          # 封面、空白页、目录之类不参与投票
        cjk = latin = 0
        for ch in text:
            o = ord(ch)
            if 0x4E00 <= o <= 0x9FFF or 0x3400 <= o <= 0x4DBF:
                cjk += 1
            elif ch.isascii() and ch.isalpha():
                latin += 1
        if cjk < 10 and latin < 40:
            continue          # 内容太少，不足以判断
        picked += 1
        # 英文一个词平均 4~5 个字母，除以 4 才能和汉字按"信息量"比较
        if cjk * 4 >= latin:
            zh_votes += 1
        else:
            en_votes += 1
    return 'zh' if zh_votes >= en_votes and zh_votes > 0 else 'en'


def book_work_dir(book_path):
    '''按书籍文件名+大小生成稳定的工作目录（跨会话复用转换结果）'''
    key = '%s-%d' % (posixpath.basename(book_path)[:48], os.path.getsize(book_path))
    safe = ''.join(c if c.isalnum() or c in '-_.' else '_' for c in key)
    import tempfile
    return os.path.join(tempfile.gettempdir(), 'zh_tts', safe)
