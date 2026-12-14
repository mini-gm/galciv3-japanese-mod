#!/usr/bin/env python3
# -*- coding: utf-8 -*-
r"""
Galactic Civilizations III 日本語化インストーラー (DLC対応・独自訳版)

使い方:
  GalCiv3.exe (またはゲームフォルダ) をこのファイルにドラッグ＆ドロップするか、
  ダブルクリックして表示されるメニューから選びます。

このインストーラーが行うこと:
  1. GalCiv3.exe のバックアップを取り、日本語を描画できるように書き換える
     (描画する文字範囲と、フォント画像の大きさ 2048→8192)
  2. 日本語フォント (Noto Sans JP, SIL Open Font License) をゲームの Fonts に置く
  3. 日本語フォント定義 FontDefs.xml を data\English\Fonts と
     DLC\EXP2_Crusade\English\Fonts に置く
  4. 日本語テキスト (Japanese_MOD) を Documents\My Games の Mods に置く
  5. 古いフォント画像 (フォントキャッシュ) を退避し、次回起動時にゲームに作り直させる
元に戻すときはメニュー「2 : アンインストール」を使います。
"""

import hashlib
import os
import re
import shutil
import sys
from datetime import datetime
from pathlib import Path

VERSION = "2.0"
MOD_NAME = "Japanese_MOD"
HERE = Path(__file__).resolve().parent
BACKUP_DIRNAME = "_GalCiv3_日本語化_backup"

EXE_SIZE = 23439016
EXE_SHA256_453 = "74569f7b0c91a5c0ac842c698aeedb8d9367b5ee2c443e805db900c5ab369089"

# 描画するUnicode範囲の表 (開始,終了 ×3)。英語版の Latin-1/キリル文字の範囲を日本語に置き換える。
RANGE_ORIGINAL = bytes.fromhex("20000000 7F000000 80000000 FF000000 00040000 FF040000")
# 句読点・かな U+3000-30FF、漢字 U+4E00-9FFF
RANGE_JAPANESE = bytes.fromhex("20000000 7F000000 00300000 FF300000 004E0000 FF9F0000")
RANGE_OTHER_JP = [  # 他の日本語化で使われている範囲 (見つかれば置き換える)
    bytes.fromhex("20000000 7F000000 40300000 FF300000 004E0000 FF9F0000"),
]

# フォント画像 (グリフアトラス) を 2048x2048 から 8192x8192 に広げる書き換え。
# (ファイル位置, 元のバイト列, 書き換え後) Steam版 4.5.3 の GalCiv3.exe 用。
ATLAS_PATCHES = [
    (0xB32931, "00080000", "00200000"),  # アトラス幅
    (0xB32939, "00080000", "00200000"),  # アトラス高さ
    (0xB3293E, "00004000", "00000004"),  # 作業バッファ確保 4MB -> 64MB
    (0xB3294E, "00004000", "00000004"),  # 作業バッファ初期化
    (0xB329D4, "00080000", "00200000"),  # 配置計算の高さ
    (0xB329DC, "00080000", "00200000"),  # 配置計算の幅
    (0xB32A86, "00080000", "00200000"),  # テクスチャ情報
    (0xB32AC8, "00080000", "00200000"),  # テクスチャ作成
    (0xB32AEA, "00080000", "00200000"),  # エラーメッセージ用
    (0xB32AF2, "00080000", "00200000"),  # エラーメッセージ用
    (0xB331CA, "0b", "0d"),              # 書き込み位置 y*2048 -> y*8192
    (0xB32F91, "0ba95a00", "44ea1d00"),  # 座標計算の定数 1/2048 -> 1/8192
]
# 以前のテスト版が書き換えていた箇所 (見つかれば元に戻す)
REVERT_PATCHES = [(0xB37125, "eb", "74")]

FONTS = ["NotoSansJPGC3-Medium.ttf", "NotoSansJPGC3-Bold.ttf"]
FONT_XML_TARGETS = [Path("data/English/Fonts"), Path("DLC/EXP2_Crusade/English/Fonts")]
FONT_CACHE_DIR = Path(os.environ.get("ProgramData", r"C:\ProgramData")) / "Stardock" / "Galactic Civilizations III - Retribution"


# ---------------------------------------------------------------- utilities

def pause():
    try:
        input("\nEnter で終了...")
    except Exception:
        pass


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for b in iter(lambda: f.read(1 << 20), b""):
            h.update(b)
    return h.hexdigest()


def documents_dir():
    try:
        import ctypes
        from ctypes import wintypes
        import uuid
        fid = uuid.UUID("{FDD39AD0-238F-46AF-ADB4-6C85480369C7}")

        class GUID(ctypes.Structure):
            _fields_ = [("a", wintypes.DWORD), ("b", wintypes.WORD), ("c", wintypes.WORD), ("d", ctypes.c_ubyte * 8)]

        g = GUID(fid.time_low, fid.time_mid, fid.time_hi_version, (ctypes.c_ubyte * 8)(*fid.bytes[8:]))
        p = ctypes.c_wchar_p()
        if ctypes.windll.shell32.SHGetKnownFolderPath(ctypes.byref(g), 0, None, ctypes.byref(p)) == 0:
            r = Path(p.value)
            ctypes.windll.ole32.CoTaskMemFree(p)
            return r
    except Exception:
        pass
    return Path.home() / "Documents"


def my_games_dirs():
    base = documents_dir() / "My Games"
    return [base / n for n in ("GC3Crusade", "GalCiv3")]


def find_game(arg):
    if arg:
        p = Path(arg.strip('"')).resolve()
        if p.is_file() and p.name.lower() == "galciv3.exe":
            return p.parent
        if (p / "GalCiv3.exe").exists():
            return p
    # Steam ライブラリから探す
    steam_roots = [Path(r"C:\Program Files (x86)\Steam")]
    vdf = steam_roots[0] / "steamapps" / "libraryfolders.vdf"
    if vdf.exists():
        for m in re.finditer(r'"path"\s+"([^"]+)"', vdf.read_text(encoding="utf-8", errors="replace")):
            steam_roots.append(Path(m.group(1).replace("\\\\", "\\")))
    for r in steam_roots:
        g = r / "steamapps" / "common" / "Galactic Civilizations III"
        if (g / "GalCiv3.exe").exists():
            return g
    raise RuntimeError("Galactic Civilizations III のフォルダが見つかりません。\nGalCiv3.exe をこのファイルにドラッグ＆ドロップしてください。")


def backup_dir(game):
    d = game / BACKUP_DIRNAME
    d.mkdir(exist_ok=True)
    return d


def backup_once(src, dst):
    """純正ファイルを初回だけ退避する。"""
    if src.exists() and not dst.exists():
        dst.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(src, dst)


# ---------------------------------------------------------------- steps

def patch_exe(game):
    exe = game / "GalCiv3.exe"
    data = bytearray(exe.read_bytes())
    if len(data) != EXE_SIZE:
        raise RuntimeError(f"GalCiv3.exe のサイズが想定外です ({len(data):,} bytes)。Steam版 4.5.3 専用です。")
    # 書き換える箇所がすべて想定どおりか先に確かめる
    for off, old, new in ATLAS_PATCHES + REVERT_PATCHES:
        cur = bytes(data[off:off + len(bytes.fromhex(old))])
        if cur not in (bytes.fromhex(old), bytes.fromhex(new)):
            raise RuntimeError("GalCiv3.exe の内容が想定と違います。\nSteam の「ゲームファイルの整合性を確認」で元に戻してから再実行してください。")
    if data.count(RANGE_JAPANESE) != 1:
        targets = [RANGE_ORIGINAL] + RANGE_OTHER_JP
        hit = [(t, data.find(t)) for t in targets if data.count(t) == 1]
        if len(hit) != 1:
            raise RuntimeError("GalCiv3.exe の文字範囲を特定できません。\nSteam の「ゲームファイルの整合性を確認」で元に戻してから再実行してください。")
    before = bytes(data)
    if sha256(exe) == EXE_SHA256_453:
        backup_once(exe, backup_dir(game) / "GalCiv3.exe")
    if data.count(RANGE_JAPANESE) != 1:
        t, off = hit[0]
        data[off:off + len(t)] = RANGE_JAPANESE
    for off, old, new in ATLAS_PATCHES + REVERT_PATCHES:
        n = bytes.fromhex(new)
        data[off:off + len(n)] = n
    if bytes(data) == before:
        return "適用済み"
    exe.write_bytes(data)
    if exe.read_bytes() != bytes(data):
        raise RuntimeError("GalCiv3.exe の書き換えを確認できませんでした。")
    return "今回適用"


def install_fonts(game):
    fonts = game / "Fonts"
    for f in FONTS + ["OFL.txt"]:
        shutil.copy2(HERE / "Fonts" / f, fonts / (f if f != "OFL.txt" else "NotoSansJP_OFL.txt"))
    placed = []
    for rel in FONT_XML_TARGETS:
        d = game / rel
        if rel.parts[0] == "DLC" and not d.parent.parent.exists():
            continue
        d.mkdir(parents=True, exist_ok=True)
        for x in ("FontDefs.xml", "FontSizes.xml"):
            backup_once(d / x, backup_dir(game) / rel / x)
        shutil.copy2(HERE / "Fonts" / "FontDefs.xml", d / "FontDefs.xml")
        if not (d / "FontSizes.xml").exists():
            shutil.copy2(game / "data/English/Fonts/FontSizes.xml", d / "FontSizes.xml")
        placed.append(d)
    return placed


def install_text():
    src = HERE / MOD_NAME / "Text"
    done = []
    for g in my_games_dirs():
        if not g.exists() and g.name == "GalCiv3":
            continue
        mod = g / "Mods" / MOD_NAME
        if mod.exists():
            shutil.rmtree(mod)
        for sub in ("Text", "Core", "Game", "ParticleScriptDefs"):
            (mod / sub).mkdir(parents=True, exist_ok=True)
        for f in src.iterdir():
            shutil.copy2(f, mod / "Text" / f.name)
        done.append(mod)
    return done


def set_prefs(game):
    """MODを有効にする。"""
    changed = []
    for g in my_games_dirs():
        p = g / "Prefs.ini"
        if not p.exists():
            continue
        backup_once(p, backup_dir(game) / "Prefs" / g.name / "Prefs.ini")
        t = p.read_text(encoding="utf-8", errors="replace")
        t2 = re.sub(r"(?m)^EnableMods=.*$", "EnableMods=1", t)
        if t2 != t:
            p.write_text(t2, encoding="utf-8")
            changed.append(p)
    return changed


def reset_font_cache(game):
    """今あるフォントキャッシュを退避する (次回起動時にゲームが作り直す)。"""
    if not FONT_CACHE_DIR.exists():
        return []
    moved = []
    dst = backup_dir(game) / "fontcache" / datetime.now().strftime("%Y%m%d-%H%M%S")
    for f in FONT_CACHE_DIR.glob("K2Font*"):
        dst.mkdir(parents=True, exist_ok=True)
        shutil.move(str(f), str(dst / f.name))
        moved.append(f.name)
    return moved


# ---------------------------------------------------------------- menu actions

def install(game):
    print(f"ゲーム: {game}")
    print(f"EXE    : {patch_exe(game)}")
    for d in install_fonts(game):
        print(f"FontDefs: {d}")
    for m in install_text():
        print(f"MOD    : {m}")
    for p in set_prefs(game):
        print(f"設定   : {p}")
    moved = reset_font_cache(game)
    print(f"フォント画像: {'古い画像を退避 (' + str(len(moved)) + ' ファイル)。' if moved else ''}次回起動時に作成されます")
    print()
    print("インストールが完了しました。")
    print("Steam からゲームを起動してください。MOD一覧で Japanese_MOD が有効になっていることを確認します。")
    print("初回起動時は日本語フォント画像の作成とテキストの読み込みに少し時間がかかります。")


def uninstall(game):
    bk = game / BACKUP_DIRNAME
    if (bk / "GalCiv3.exe").exists():
        shutil.copy2(bk / "GalCiv3.exe", game / "GalCiv3.exe")
        print("GalCiv3.exe を元に戻しました。")
    for rel in FONT_XML_TARGETS:
        for x in ("FontDefs.xml", "FontSizes.xml"):
            b = bk / rel / x
            if b.exists():
                shutil.copy2(b, game / rel / x)
    crusade_fonts = game / FONT_XML_TARGETS[1]
    if crusade_fonts.exists() and not (bk / FONT_XML_TARGETS[1] / "FontDefs.xml").exists():
        shutil.rmtree(crusade_fonts)
    for f in FONTS + ["NotoSansJP_OFL.txt"]:
        p = game / "Fonts" / f
        if p.exists():
            p.unlink()
    for g in my_games_dirs():
        mod = g / "Mods" / MOD_NAME
        if mod.exists():
            shutil.rmtree(mod)
        b = bk / "Prefs" / g.name / "Prefs.ini"
        if b.exists():
            shutil.copy2(b, g / "Prefs.ini")
    reset_font_cache(game)
    print("アンインストールしました。念のため Steam の「ゲームファイルの整合性を確認」も実行してください。")


def status(game):
    exe = game / "GalCiv3.exe"
    d = exe.read_bytes()
    print(f"ゲーム : {game}")
    atlas = all(d[o:o + len(bytes.fromhex(n))] == bytes.fromhex(n) for o, _, n in ATLAS_PATCHES)
    if d.count(RANGE_JAPANESE) == 1 and atlas:
        print("EXE    : 日本語化済み")
    elif d.count(RANGE_JAPANESE) == 1 or atlas:
        print("EXE    : 一部のみ適用 (メニュー1を実行してください)")
    elif d.count(RANGE_ORIGINAL) == 1:
        print("EXE    : 未適用 (英語版のまま)")
    else:
        print("EXE    : 不明 (他の日本語化が適用されている可能性)")
    for rel in FONT_XML_TARGETS:
        p = game / rel / "FontDefs.xml"
        jp = p.exists() and "NotoSansJP" in p.read_text(encoding="utf-8", errors="replace")
        print(f"FontDefs: {rel} {'日本語' if jp else '-'}")
    for g in my_games_dirs():
        mod = g / "Mods" / MOD_NAME / "Text"
        print(f"MOD    : {g.name} {str(len(list(mod.iterdir()))) + ' files' if mod.exists() else '-'}")
    caches = sorted(f.name for f in FONT_CACHE_DIR.glob("K2Font*")) if FONT_CACHE_DIR.exists() else []
    print(f"フォントキャッシュ: {', '.join(caches) or 'なし (次回起動時に作成)'}")


def main():
    print("=" * 70)
    print(f" Galactic Civilizations III 日本語化インストーラー v{VERSION}")
    print("=" * 70)
    game = find_game(sys.argv[1] if len(sys.argv) > 1 else None)
    print("1 : インストール (更新・Steamアップデート後の再適用もこれ)")
    print("2 : アンインストール")
    print("3 : 状態確認")
    print("4 : フォント画像の作り直し (日本語が表示されなくなったとき)")
    print("0 : 終了")
    c = input("選択: ").strip()
    if c == "1":
        install(game)
    elif c == "2":
        uninstall(game)
    elif c == "3":
        status(game)
    elif c == "4":
        moved = reset_font_cache(game)
        print(f"退避: {len(moved)} ファイル。次回の起動時に作り直されます。")
    pause()


if __name__ == "__main__":
    try:
        main()
    except Exception as e:
        print("\nERROR:", e)
        pause()
