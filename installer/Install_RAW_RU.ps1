# Republic at War 1.5 / 1.5.5 Russian language switcher
# Uses the Russian text and speech already present in the user's Workshop copy.
$ErrorActionPreference = 'Stop'
$WorkshopId = '1129810972'
$AppId = '32470'
$ModRelativePath = "steamapps\workshop\content\$AppId\$WorkshopId"
$BackupName = 'Backup_RU_Original_English'

function Get-SteamRoots {
    $roots = [System.Collections.Generic.List[string]]::new()
    foreach ($key in @('HKCU:\Software\Valve\Steam', 'HKLM:\SOFTWARE\WOW6432Node\Valve\Steam', 'HKLM:\SOFTWARE\Valve\Steam')) {
        try {
            $p = (Get-ItemProperty -Path $key -Name SteamPath -ErrorAction Stop).SteamPath
            if ($p) { $roots.Add(($p -replace '/', '\')) }
        } catch {}
    }
    $roots.Add('C:\Program Files (x86)\Steam')
    $roots.Add('C:\Program Files\Steam')

    $all = [System.Collections.Generic.List[string]]::new()
    foreach ($root in ($roots | Select-Object -Unique)) {
        if (-not (Test-Path -LiteralPath $root)) { continue }
        $all.Add($root)
        $vdf = Join-Path $root 'steamapps\libraryfolders.vdf'
        if (Test-Path -LiteralPath $vdf) {
            $content = Get-Content -LiteralPath $vdf -Raw
            foreach ($match in [regex]::Matches($content, '"path"\s*"((?:\\.|[^"])*)"')) {
                $library = $match.Groups[1].Value -replace '\\\\', '\'
                $library = $library -replace '\\"', '"'
                if (Test-Path -LiteralPath $library) { $all.Add($library) }
            }
        }
    }
    return @($all | Select-Object -Unique)
}

function Find-ModPath {
    foreach ($library in (Get-SteamRoots)) {
        $candidate = Join-Path $library $ModRelativePath
        if (Test-Path -LiteralPath (Join-Path $candidate 'Data\Text\MasterTextFile_Russian.dat')) {
            return $candidate
        }
    }
    return $null
}

function Get-ModPath {
    $path = Find-ModPath
    if ($path) {
        Write-Host "Мод найден: $path" -ForegroundColor Green
        $answer = Read-Host 'Использовать эту папку? [Д/н]'
        if ($answer -match '^[Нн]') { $path = $null }
    }
    while (-not $path) {
        $path = (Read-Host 'Вставь полный путь к папке Workshop-мода 1129810972').Trim().Trim('"')
        if (-not (Test-Path -LiteralPath (Join-Path $path 'Data\Text\MasterTextFile_Russian.dat'))) {
            Write-Host 'Не найден Data\Text\MasterTextFile_Russian.dat. Проверь путь и дождись загрузки мода.' -ForegroundColor Red
            $path = $null
        }
    }
    return (Resolve-Path -LiteralPath $path).Path
}

function Copy-FolderContents([string]$Source, [string]$Destination) {
    if (-not (Test-Path -LiteralPath $Source)) { return }
    New-Item -ItemType Directory -Path $Destination -Force | Out-Null
    Get-ChildItem -LiteralPath $Source -Force | Copy-Item -Destination $Destination -Recurse -Force
}

function Install-Russian {
    $mod = Get-ModPath
    $textDir = Join-Path $mod 'Data\Text'
    $ruText = Join-Path $textDir 'MasterTextFile_Russian.dat'
    $enText = Join-Path $textDir 'MasterTextFile_English.dat'
    $backup = Join-Path $mod $BackupName
    if (-not (Test-Path -LiteralPath $enText)) { throw "Не найден английский файл: $enText" }

    $backupText = Join-Path $backup 'MasterTextFile_English.dat'
    if (-not (Test-Path -LiteralPath $backupText)) {
        New-Item -ItemType Directory -Path $backup -Force | Out-Null
        Copy-Item -LiteralPath $enText -Destination $backupText
        $enSpeech = Join-Path $mod 'Data\Audio\Speech\English'
        if (Test-Path -LiteralPath $enSpeech) {
            Copy-FolderContents $enSpeech (Join-Path $backup 'Speech_English')
            Set-Content -LiteralPath (Join-Path $backup 'Speech_English_existed.txt') -Value 'yes' -Encoding ASCII
        } else {
            Set-Content -LiteralPath (Join-Path $backup 'Speech_English_existed.txt') -Value 'no' -Encoding ASCII
        }
        Write-Host "Исходные английские файлы сохранены в $backup" -ForegroundColor Green
    } else {
        Write-Host 'Исходный бэкап уже есть — оставляю его без изменений.' -ForegroundColor Yellow
    }

    $temp = Join-Path $textDir 'MasterTextFile_English.dat.ru-temp'
    Copy-Item -LiteralPath $ruText -Destination $temp -Force
    Move-Item -LiteralPath $temp -Destination $enText -Force

    $ruSpeech = Join-Path $mod 'Data\Audio\Speech\Russian'
    $enSpeech = Join-Path $mod 'Data\Audio\Speech\English'
    if (Test-Path -LiteralPath $ruSpeech) {
        if (Test-Path -LiteralPath $enSpeech) { Remove-Item -LiteralPath $enSpeech -Recurse -Force }
        Copy-FolderContents $ruSpeech $enSpeech
        Write-Host 'Русская озвучка скопирована.' -ForegroundColor Green
    } else {
        Write-Host 'Папки Speech\Russian нет; будет заменён только текст.' -ForegroundColor Yellow
    }
    Write-Host "`nРусский язык установлен для Republic at War $WorkshopId." -ForegroundColor Green
    Write-Host 'В параметрах запуска игры укажи: STEAMMOD=1129810972'
    Write-Host 'Язык игры в Steam оставь English. После обновления мода установку может потребоваться повторить.'
}

function Restore-English {
    $mod = Get-ModPath
    $backup = Join-Path $mod $BackupName
    $backupText = Join-Path $backup 'MasterTextFile_English.dat'
    if (-not (Test-Path -LiteralPath $backupText)) { throw "Бэкап не найден: $backupText. Сначала выполни установку русского." }
    Copy-Item -LiteralPath $backupText -Destination (Join-Path $mod 'Data\Text\MasterTextFile_English.dat') -Force

    $enSpeech = Join-Path $mod 'Data\Audio\Speech\English'
    $speechMarker = Join-Path $backup 'Speech_English_existed.txt'
    if (Test-Path -LiteralPath $speechMarker) {
        $hadSpeech = (Get-Content -LiteralPath $speechMarker -Raw).Trim() -eq 'yes'
        if (Test-Path -LiteralPath $enSpeech) { Remove-Item -LiteralPath $enSpeech -Recurse -Force }
        if ($hadSpeech) { Copy-FolderContents (Join-Path $backup 'Speech_English') $enSpeech }
    } elseif (Test-Path -LiteralPath (Join-Path $backup 'Speech_English')) {
        if (Test-Path -LiteralPath $enSpeech) { Remove-Item -LiteralPath $enSpeech -Recurse -Force }
        Copy-FolderContents (Join-Path $backup 'Speech_English') $enSpeech
    }
    Write-Host 'Английский язык восстановлен из резервной копии.' -ForegroundColor Green
}

while ($true) {
    Clear-Host
    Write-Host '============================================================'
    Write-Host ' Republic at War 1.5 / 1.5.5 — переключатель языка'
    Write-Host '============================================================'
    Write-Host '[1] Установить русский (из файлов, уже входящих в мод)'
    Write-Host '[2] Восстановить английский из резервной копии'
    Write-Host '[3] Выход'
    $choice = Read-Host 'Выбери пункт'
    try {
        switch ($choice) {
            '1' { Install-Russian }
            '2' { Restore-English }
            '3' { exit 0 }
            default { Write-Host 'Неверный пункт.' -ForegroundColor Yellow }
        }
    } catch {
        Write-Host "`nОШИБКА: $($_.Exception.Message)" -ForegroundColor Red
    }
    Read-Host 'Нажми Enter для продолжения' | Out-Null
}
