# Galactic Civilizations III 日本語化MOD

SF宇宙4Xゲーム『Galactic Civilizations III』（Steam版 4.5.3）の非公式日本語化MODです。
本体と DLC（Crusade、Retribution、Intrigue など）のテキストを日本語化します。

作者: mini（note: https://note.com/mini_mini3655 ）

## ダウンロード

[Releases](../../releases/latest) から `GalCiv3_Japanese_v2.2.zip` をダウンロードしてください。

## 特徴

- 英語版から新たに翻訳した独自訳です。
- 固有名詞や用語は『Galactic Civilizations IV』日本語化MODとそろえています（例: ドレンジン、宇宙基地、慈悲／悪意／実用主義）。一覧は [docs/固有名詞.md](docs/固有名詞.md)。
- このMODだけで導入できます。ほかの日本語化ファイルは必要ありません。
- 日本語フォントは Noto Sans JP（SIL Open Font License）を同梱しています。

## 必要なもの

- Steam版 Galactic Civilizations III（バージョン 4.5.3）
- Windows 10 / 11（インストーラーは Windows 標準の PowerShell で動きます。Python などは不要です）

## 導入方法

1. ゲームを一度起動し、OPTIONS → GAMEPLAY → Enable Mods にチェックを入れて終了します（初回のみ）。
2. ZIP を展開し、`インストール.bat` をダブルクリックします。
   「Windows によって PC が保護されました」と出たら「詳細情報」→「実行」を押します。
   ゲームフォルダが見つからない場合は、`GalCiv3.exe` を `インストール.bat` にドラッグ＆ドロップします。
3. ゲームを終了した状態で、メニューの `1` を選びます。
4. Steam からゲームを起動します。初回はフォントの準備に少し時間がかかります。

Steam のアップデート後に日本語が表示されなくなった場合は、手順 2〜3 をもう一度行ってください。
アンインストールはメニュー `2` です。詳しくは [README.txt](README.txt) を参照してください。

## インストーラーが行うこと

- `GalCiv3.exe` の書き換え（約30バイト）: 日本語の文字範囲を描画できるようにし、フォント画像の大きさを 2048 から 8192 に広げます。変更前の EXE はゲームフォルダの `_GalCiv3_日本語化_backup` に保存します。
- ゲームの `Fonts` に日本語フォントを追加し、`FontDefs.xml` を日本語フォント用に置き換えます（元のファイルは退避）。
- `ドキュメント\My Games\GC3Crusade`（と `GalCiv3`）の `Mods` に `Japanese_MOD` を置き、MOD を有効にします。
- フォントキャッシュを退避し、次回起動時にゲームに日本語入りで作り直させます。

## 構成

```
インストール.bat                   インストーラーの起動用
installer/GalCiv3_JP_Installer.ps1 インストーラー本体 (PowerShell)
README.txt                         利用者向けの説明
Japanese_MOD/Text/                 翻訳テキスト (XML)
Fonts/                             日本語フォント、フォント定義、OFL ライセンス
docs/固有名詞.md                   固有名詞・主要用語の対訳表
```

## 更新履歴

- v2.2: 翻訳全体を英語原文と照らし合わせて校正し、約2,700件の訳を直しました（誤訳、訳抜け、用語の不統一、不自然な日本語）。インストーラーの動作は v2.1.1 と同じです。
- v2.1.1: PowerShell 7 から起動したときにインストーラーが止まる不具合を修正しました。翻訳テキストは v2.1 と同じです。
- v2.1: インストーラーを PowerShell 版に置き換え、Python が不要になりました。翻訳テキストは v2.0 と同じです。
- v2.0: 初公開。

## 注意

- 翻訳には AI を利用しています。誤訳や表示の崩れを見つけたら Issues か note のコメントでお知らせください。
- フォントは本MODのテキストで使う文字（約2,200字）だけを収録しています。プレイヤーが入力した名前などで、それ以外の漢字は表示されません。
- Worlds in Crisis DLC と Villains of Star Control: Origins DLC の固有テキストは未対応です。
- 本MODは非公式のファンメイドです。Stardock Entertainment とは関係ありません。利用は自己責任でお願いします。

## ライセンス・クレジット

- Galactic Civilizations III の著作権は Stardock Entertainment に帰属します。
- 同梱フォント `NotoSansJPGC3-*.ttf` は Noto Sans JP（Copyright 2014-2021 Adobe, with Reserved Font Name 'Source'）を本MODで使う文字だけに絞った改変版で、SIL Open Font License 1.1 に従います（[Fonts/OFL.txt](Fonts/OFL.txt)）。
- 翻訳テキストとインストーラーは、再配布・改変ともに自由です（連絡不要）。フォントは OFL の条件に従ってください。
