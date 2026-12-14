# Galactic Civilizations III 日本語化インストーラー (DLC対応・独自訳版)
#
# 「インストール.bat」から起動します (Windows 標準の PowerShell で動きます。Python は不要です)。
#
# このインストーラーが行うこと:
#   1. GalCiv3.exe のバックアップを取り、日本語を描画できるように書き換える
#      (描画する文字範囲と、フォント画像の大きさ 2048→8192)
#   2. 日本語フォント (Noto Sans JP, SIL Open Font License) をゲームの Fonts に置く
#   3. 日本語フォント定義 FontDefs.xml を data\English\Fonts と DLC\EXP2_Crusade\English\Fonts に置く
#   4. 日本語テキスト (Japanese_MOD) を Documents\My Games の Mods に置く
#   5. 古いフォント画像 (フォントキャッシュ) を退避し、次回起動時にゲームに作り直させる
# 元に戻すときはメニュー「2 : アンインストール」を使います。

param([string]$Target = "")

$ErrorActionPreference = "Stop"
$VERSION = "2.1"
$MOD_NAME = "Japanese_MOD"
$PKG = Split-Path -Parent $PSScriptRoot          # ZIP を展開したフォルダ
$BACKUP_DIRNAME = "_GalCiv3_日本語化_backup"

$EXE_SIZE = 23439016
$EXE_SHA256_453 = "74569F7B0C91A5C0AC842C698AEEDB8D9367B5EE2C443E805DB900C5AB369089"

function HexBytes([string]$h) {
    $h = $h -replace '\s', ''
    [byte[]]$b = for ($i = 0; $i -lt $h.Length; $i += 2) { [Convert]::ToByte($h.Substring($i, 2), 16) }
    return , $b
}

# 描画する Unicode 範囲の表 (開始,終了 ×3)。Steam版 4.5.3 ではこの位置にある。
$RANGE_OFFSET = 0x1494760
$RANGE_ORIGINAL = HexBytes "20000000 7F000000 80000000 FF000000 00040000 FF040000"
$RANGE_JAPANESE = HexBytes "20000000 7F000000 00300000 FF300000 004E0000 FF9F0000"   # 句読点・かな U+3000-30FF、漢字 U+4E00-9FFF
$RANGE_OTHER_JP = @(, (HexBytes "20000000 7F000000 40300000 FF300000 004E0000 FF9F0000"))  # 他の日本語化で使われている範囲

# フォント画像 (グリフアトラス) を 2048x2048 から 8192x8192 に広げる書き換え (ファイル位置, 元, 書き換え後)
$ATLAS_PATCHES = @(
    @(0xB32931, "00080000", "00200000"),  # アトラス幅
    @(0xB32939, "00080000", "00200000"),  # アトラス高さ
    @(0xB3293E, "00004000", "00000004"),  # 作業バッファ確保 4MB -> 64MB
    @(0xB3294E, "00004000", "00000004"),  # 作業バッファ初期化
    @(0xB329D4, "00080000", "00200000"),  # 配置計算の高さ
    @(0xB329DC, "00080000", "00200000"),  # 配置計算の幅
    @(0xB32A86, "00080000", "00200000"),  # テクスチャ情報
    @(0xB32AC8, "00080000", "00200000"),  # テクスチャ作成
    @(0xB32AEA, "00080000", "00200000"),  # エラーメッセージ用
    @(0xB32AF2, "00080000", "00200000"),  # エラーメッセージ用
    @(0xB331CA, "0b", "0d"),              # 書き込み位置 y*2048 -> y*8192
    @(0xB32F91, "0ba95a00", "44ea1d00")   # 座標計算の定数 1/2048 -> 1/8192
)
# 以前のテスト版が書き換えていた箇所 (見つかれば元に戻す)
$REVERT_PATCHES = @(, @(0xB37125, "eb", "74"))

$FONTS = @("NotoSansJPGC3-Medium.ttf", "NotoSansJPGC3-Bold.ttf")
$FONT_XML_TARGETS = @("data\English\Fonts", "DLC\EXP2_Crusade\English\Fonts")
$PD = if ($env:ProgramData) { $env:ProgramData } else { "C:\ProgramData" }
$FONT_CACHE_DIR = Join-Path $PD "Stardock\Galactic Civilizations III - Retribution"

# ---------------------------------------------------------------- utilities

function Wait-Exit { Write-Host ""; Read-Host "Enter で終了" | Out-Null }

function Test-BytesAt([byte[]]$data, [int]$off, [byte[]]$pat) {
    if ($off + $pat.Length -gt $data.Length) { return $false }
    for ($i = 0; $i -lt $pat.Length; $i++) { if ($data[$off + $i] -ne $pat[$i]) { return $false } }
    return $true
}

function Set-BytesAt([byte[]]$data, [int]$off, [byte[]]$pat) {
    [Array]::Copy($pat, 0, $data, $off, $pat.Length)
}

function Get-MyGamesDirs {
    $base = Join-Path ([Environment]::GetFolderPath("MyDocuments")) "My Games"
    return @((Join-Path $base "GC3Crusade"), (Join-Path $base "GalCiv3"))
}

function Find-Game([string]$arg) {
    if ($arg) {
        $p = $arg.Trim('"')
        if ((Test-Path -LiteralPath $p -PathType Leaf) -and ((Split-Path -Leaf $p) -ieq "GalCiv3.exe")) { return (Split-Path -Parent (Resolve-Path -LiteralPath $p).Path) }
        if (Test-Path -LiteralPath (Join-Path $p "GalCiv3.exe")) { return (Resolve-Path -LiteralPath $p).Path }
    }
    $roots = New-Object System.Collections.Generic.List[string]
    try {
        $sp = (Get-ItemProperty -Path "HKCU:\Software\Valve\Steam" -Name SteamPath -ErrorAction Stop).SteamPath
        if ($sp) { $roots.Add(($sp -replace '/', '\')) }
    } catch { }
    $roots.Add("C:\Program Files (x86)\Steam")
    foreach ($r in @($roots)) {
        $vdf = Join-Path $r "steamapps\libraryfolders.vdf"
        if (Test-Path -LiteralPath $vdf) {
            $t = [IO.File]::ReadAllText($vdf, [Text.Encoding]::UTF8)
            foreach ($m in [regex]::Matches($t, '"path"\s+"([^"]+)"')) { $roots.Add(($m.Groups[1].Value -replace '\\\\', '\')) }
        }
    }
    foreach ($r in $roots) {
        $g = Join-Path $r "steamapps\common\Galactic Civilizations III"
        if (Test-Path -LiteralPath (Join-Path $g "GalCiv3.exe")) { return $g }
    }
    throw "Galactic Civilizations III のフォルダが見つかりません。`nGalCiv3.exe を「インストール.bat」にドラッグ＆ドロップしてください。"
}

function Get-BackupDir([string]$game) {
    $d = Join-Path $game $BACKUP_DIRNAME
    if (-not (Test-Path -LiteralPath $d)) { New-Item -ItemType Directory -Path $d | Out-Null }
    return $d
}

function Backup-Once([string]$src, [string]$dst) {
    # 純正ファイルを初回だけ退避する
    if ((Test-Path -LiteralPath $src) -and -not (Test-Path -LiteralPath $dst)) {
        $dd = Split-Path -Parent $dst
        if (-not (Test-Path -LiteralPath $dd)) { New-Item -ItemType Directory -Path $dd -Force | Out-Null }
        Copy-Item -LiteralPath $src -Destination $dst
    }
}

function Ensure-Dir([string]$d) { if (-not (Test-Path -LiteralPath $d)) { New-Item -ItemType Directory -Path $d -Force | Out-Null } }

# ---------------------------------------------------------------- steps

function Invoke-PatchExe([string]$game) {
    $exe = Join-Path $game "GalCiv3.exe"
    [byte[]]$data = [IO.File]::ReadAllBytes($exe)
    if ($data.Length -ne $EXE_SIZE) { throw ("GalCiv3.exe のサイズが想定外です ({0:N0} bytes)。Steam版 4.5.3 専用です。" -f $data.Length) }
    $ng = "GalCiv3.exe の内容が想定と違います。`nSteam の「ゲームファイルの整合性を確認」で元に戻してから再実行してください。"
    # 書き換える箇所がすべて想定どおりか先に確かめる
    foreach ($p in ($ATLAS_PATCHES + $REVERT_PATCHES)) {
        if (-not ((Test-BytesAt $data $p[0] (HexBytes $p[1])) -or (Test-BytesAt $data $p[0] (HexBytes $p[2])))) { throw $ng }
    }
    $rangeOk = Test-BytesAt $data $RANGE_OFFSET $RANGE_JAPANESE
    if (-not $rangeOk) {
        $known = @(, $RANGE_ORIGINAL) + $RANGE_OTHER_JP
        if (-not ($known | Where-Object { Test-BytesAt $data $RANGE_OFFSET $_ })) { throw "GalCiv3.exe の文字範囲を特定できません。`nSteam の「ゲームファイルの整合性を確認」で元に戻してから再実行してください。" }
    }
    if ((Get-FileHash -LiteralPath $exe -Algorithm SHA256).Hash -eq $EXE_SHA256_453) {
        Backup-Once $exe (Join-Path (Get-BackupDir $game) "GalCiv3.exe")
    }
    $changed = $false
    if (-not $rangeOk) { Set-BytesAt $data $RANGE_OFFSET $RANGE_JAPANESE; $changed = $true }
    foreach ($p in ($ATLAS_PATCHES + $REVERT_PATCHES)) {
        $n = HexBytes $p[2]
        if (-not (Test-BytesAt $data $p[0] $n)) { Set-BytesAt $data $p[0] $n; $changed = $true }
    }
    if (-not $changed) { return "適用済み" }
    [IO.File]::WriteAllBytes($exe, $data)
    [byte[]]$check = [IO.File]::ReadAllBytes($exe)
    if (-not (Test-BytesAt $check $RANGE_OFFSET $RANGE_JAPANESE)) { throw "GalCiv3.exe の書き換えを確認できませんでした。" }
    return "今回適用"
}

function Install-Fonts([string]$game) {
    $fontDir = Join-Path $game "Fonts"
    foreach ($f in $FONTS) { Copy-Item -LiteralPath (Join-Path $PKG "Fonts\$f") -Destination (Join-Path $fontDir $f) -Force }
    Copy-Item -LiteralPath (Join-Path $PKG "Fonts\OFL.txt") -Destination (Join-Path $fontDir "NotoSansJP_OFL.txt") -Force
    $placed = @()
    foreach ($rel in $FONT_XML_TARGETS) {
        $d = Join-Path $game $rel
        if ($rel.StartsWith("DLC") -and -not (Test-Path -LiteralPath (Join-Path $game "DLC\EXP2_Crusade"))) { continue }
        Ensure-Dir $d
        foreach ($x in @("FontDefs.xml", "FontSizes.xml")) { Backup-Once (Join-Path $d $x) (Join-Path (Get-BackupDir $game) "$rel\$x") }
        Copy-Item -LiteralPath (Join-Path $PKG "Fonts\FontDefs.xml") -Destination (Join-Path $d "FontDefs.xml") -Force
        if (-not (Test-Path -LiteralPath (Join-Path $d "FontSizes.xml"))) {
            Copy-Item -LiteralPath (Join-Path $game "data\English\Fonts\FontSizes.xml") -Destination (Join-Path $d "FontSizes.xml")
        }
        $placed += $d
    }
    return $placed
}

function Install-Text {
    $src = Join-Path $PKG "$MOD_NAME\Text"
    $done = @()
    foreach ($g in Get-MyGamesDirs) {
        if (-not (Test-Path -LiteralPath $g) -and (Split-Path -Leaf $g) -eq "GalCiv3") { continue }
        $mod = Join-Path $g "Mods\$MOD_NAME"
        if (Test-Path -LiteralPath $mod) { Remove-Item -LiteralPath $mod -Recurse -Force }
        foreach ($sub in @("Text", "Core", "Game", "ParticleScriptDefs")) { Ensure-Dir (Join-Path $mod $sub) }
        Copy-Item -Path (Join-Path $src "*") -Destination (Join-Path $mod "Text") -Force
        $done += $mod
    }
    return $done
}

function Set-Prefs([string]$game) {
    # MOD を有効にする
    $changed = @()
    $enc = New-Object System.Text.UTF8Encoding($false)
    foreach ($g in Get-MyGamesDirs) {
        $p = Join-Path $g "Prefs.ini"
        if (-not (Test-Path -LiteralPath $p)) { continue }
        Backup-Once $p (Join-Path (Get-BackupDir $game) ("Prefs\" + (Split-Path -Leaf $g) + "\Prefs.ini"))
        $t = [IO.File]::ReadAllText($p, $enc)
        $t2 = [regex]::Replace($t, '(?m)^EnableMods=.*$', 'EnableMods=1')
        if ($t2 -ne $t) { [IO.File]::WriteAllText($p, $t2, $enc); $changed += $p }
    }
    return $changed
}

function Reset-FontCache([string]$game) {
    # 今あるフォントキャッシュを退避する (次回起動時にゲームが作り直す)
    if (-not (Test-Path -LiteralPath $FONT_CACHE_DIR)) { return @() }
    $files = @(Get-ChildItem -LiteralPath $FONT_CACHE_DIR -Filter "K2Font*" -File)
    if ($files.Count -eq 0) { return @() }
    $dst = Join-Path (Get-BackupDir $game) ("fontcache\" + (Get-Date -Format "yyyyMMdd-HHmmss"))
    Ensure-Dir $dst
    foreach ($f in $files) { Move-Item -LiteralPath $f.FullName -Destination (Join-Path $dst $f.Name) }
    return $files
}

# ---------------------------------------------------------------- menu actions

function Install-All([string]$game) {
    Write-Host "ゲーム : $game"
    Write-Host ("EXE    : " + (Invoke-PatchExe $game))
    foreach ($d in Install-Fonts $game) { Write-Host "FontDefs: $d" }
    foreach ($m in Install-Text) { Write-Host "MOD    : $m" }
    foreach ($p in Set-Prefs $game) { Write-Host "設定   : $p" }
    $moved = @(Reset-FontCache $game)
    $msg = if ($moved.Count -gt 0) { "古い画像を退避 ($($moved.Count) ファイル)。" } else { "" }
    Write-Host "フォント画像: ${msg}次回起動時に作成されます"
    Write-Host ""
    Write-Host "インストールが完了しました。" -ForegroundColor Green
    Write-Host "Steam からゲームを起動してください。MOD一覧で Japanese_MOD が有効になっていることを確認します。"
    Write-Host "初回起動時は日本語フォント画像の作成とテキストの読み込みに少し時間がかかります。"
}

function Uninstall-All([string]$game) {
    $bk = Join-Path $game $BACKUP_DIRNAME
    if (Test-Path -LiteralPath (Join-Path $bk "GalCiv3.exe")) {
        Copy-Item -LiteralPath (Join-Path $bk "GalCiv3.exe") -Destination (Join-Path $game "GalCiv3.exe") -Force
        Write-Host "GalCiv3.exe を元に戻しました。"
    }
    foreach ($rel in $FONT_XML_TARGETS) {
        foreach ($x in @("FontDefs.xml", "FontSizes.xml")) {
            $b = Join-Path $bk "$rel\$x"
            if (Test-Path -LiteralPath $b) { Copy-Item -LiteralPath $b -Destination (Join-Path $game "$rel\$x") -Force }
        }
    }
    $crusadeFonts = Join-Path $game $FONT_XML_TARGETS[1]
    if ((Test-Path -LiteralPath $crusadeFonts) -and -not (Test-Path -LiteralPath (Join-Path $bk "$($FONT_XML_TARGETS[1])\FontDefs.xml"))) {
        Remove-Item -LiteralPath $crusadeFonts -Recurse -Force
    }
    foreach ($f in ($FONTS + @("NotoSansJP_OFL.txt"))) {
        $p = Join-Path $game "Fonts\$f"
        if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force }
    }
    foreach ($g in Get-MyGamesDirs) {
        $mod = Join-Path $g "Mods\$MOD_NAME"
        if (Test-Path -LiteralPath $mod) { Remove-Item -LiteralPath $mod -Recurse -Force }
        $b = Join-Path $bk ("Prefs\" + (Split-Path -Leaf $g) + "\Prefs.ini")
        if (Test-Path -LiteralPath $b) { Copy-Item -LiteralPath $b -Destination (Join-Path $g "Prefs.ini") -Force }
    }
    Reset-FontCache $game | Out-Null
    Write-Host "アンインストールしました。念のため Steam の「ゲームファイルの整合性を確認」も実行してください。"
}

function Show-Status([string]$game) {
    [byte[]]$d = [IO.File]::ReadAllBytes((Join-Path $game "GalCiv3.exe"))
    Write-Host "ゲーム : $game"
    $atlas = $true
    foreach ($p in $ATLAS_PATCHES) { if (-not (Test-BytesAt $d $p[0] (HexBytes $p[2]))) { $atlas = $false } }
    $jp = ($d.Length -eq $EXE_SIZE) -and (Test-BytesAt $d $RANGE_OFFSET $RANGE_JAPANESE)
    if ($d.Length -ne $EXE_SIZE) { Write-Host "EXE    : 不明 (Steam版 4.5.3 ではありません)" }
    elseif ($jp -and $atlas) { Write-Host "EXE    : 日本語化済み" }
    elseif ($jp -or $atlas) { Write-Host "EXE    : 一部のみ適用 (メニュー1を実行してください)" }
    elseif (Test-BytesAt $d $RANGE_OFFSET $RANGE_ORIGINAL) { Write-Host "EXE    : 未適用 (英語版のまま)" }
    else { Write-Host "EXE    : 不明 (他の日本語化が適用されている可能性)" }
    foreach ($rel in $FONT_XML_TARGETS) {
        $p = Join-Path $game "$rel\FontDefs.xml"
        $isJp = (Test-Path -LiteralPath $p) -and ([IO.File]::ReadAllText($p).Contains("NotoSansJP"))
        Write-Host ("FontDefs: $rel " + $(if ($isJp) { "日本語" } else { "-" }))
    }
    foreach ($g in Get-MyGamesDirs) {
        $mod = Join-Path $g "Mods\$MOD_NAME\Text"
        $n = if (Test-Path -LiteralPath $mod) { "$(@(Get-ChildItem -LiteralPath $mod -File).Count) files" } else { "-" }
        Write-Host ("MOD    : " + (Split-Path -Leaf $g) + " $n")
    }
    $caches = if (Test-Path -LiteralPath $FONT_CACHE_DIR) { @(Get-ChildItem -LiteralPath $FONT_CACHE_DIR -Filter "K2Font*" -File | ForEach-Object Name) } else { @() }
    Write-Host ("フォントキャッシュ: " + $(if ($caches.Count) { $caches -join ", " } else { "なし (次回起動時に作成)" }))
}

function Main {
    Write-Host ("=" * 70)
    Write-Host " Galactic Civilizations III 日本語化インストーラー v$VERSION"
    Write-Host ("=" * 70)
    $game = Find-Game $Target
    Write-Host "1 : インストール (更新・Steamアップデート後の再適用もこれ)"
    Write-Host "2 : アンインストール"
    Write-Host "3 : 状態確認"
    Write-Host "4 : フォント画像の作り直し (日本語が表示されなくなったとき)"
    Write-Host "0 : 終了"
    $c = (Read-Host "選択").Trim()
    switch ($c) {
        "1" { Install-All $game }
        "2" { Uninstall-All $game }
        "3" { Show-Status $game }
        "4" { $moved = @(Reset-FontCache $game); Write-Host "退避: $($moved.Count) ファイル。次回の起動時に作り直されます。" }
    }
}

try {
    if (Get-Process -Name GalCiv3 -ErrorAction SilentlyContinue) { throw "ゲームが起動中です。ゲームを終了してから実行してください。" }
    Main
} catch {
    Write-Host ""
    Write-Host ("ERROR: " + $_.Exception.Message) -ForegroundColor Red
}
Wait-Exit
