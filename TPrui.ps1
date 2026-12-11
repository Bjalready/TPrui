param([switch]$auto)

$BaseDir = if ($PSScriptRoot) { $PSScriptRoot } else { (Get-Location).Path }
$CurrentDrive = (Get-Item $BaseDir).PSDrive.Name + ":"
$UserProfilesPath = Join-Path $BaseDir "UserProfiles"
$LauncherName = if (Test-Path (Join-Path $BaseDir "TP.bat")) { "TP.bat" } else { "TeknoParrotUi.exe" }
$tpUiExe = Join-Path $BaseDir "TeknoParrotUi.exe"
$LogFile = Join-Path $BaseDir "loader.log"
$SettingsFile = Join-Path $BaseDir "settings.ini"

$SavedRelRoms = ""
$SavedRelRL   = ""
$SavedDrive   = ""
if (Test-Path -Path $SettingsFile -PathType Leaf) {
    foreach ($line in (Get-Content -Path $SettingsFile -Encoding UTF8)) {
        if ($line -match '^RelRoms=(.*)$')     { $SavedRelRoms = $Matches[1].Trim() }
        if ($line -match '^RelRL=(.*)$')       { $SavedRelRL   = $Matches[1].Trim() }
        if ($line -match '^TargetDrive=(.*)$') { $SavedDrive   = $Matches[1].Trim() }
    }
}

$DriveRoot = (Get-Item $BaseDir).Root.FullName
$DefaultRelRoms = ""
if (Test-Path $UserProfilesPath) {
    foreach ($f in (Get-ChildItem -Path $UserProfilesPath -Filter "*.xml" | Select-Object -First 30)) {
        try {
            [xml]$x = Get-Content -Path $f.FullName -Encoding UTF8
            $p = $x.GameProfile.GamePath
            if (-not [string]::IsNullOrWhiteSpace($p) -and $p -match '^[A-Za-z]:\\([^\\]+\\[^\\]+)') {
                $DefaultRelRoms = "\" + $Matches[1]
                break
            }
        } catch {}
    }
}
if ([string]::IsNullOrWhiteSpace($DefaultRelRoms)) {
    $detectedRoms = Get-ChildItem -Path $DriveRoot -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '(?i)roms|games|jeux' } | Select-Object -First 1
    $DefaultRelRoms = if ($detectedRoms) { "\" + $detectedRoms.Name } else { "" }
}

$foundRL = Get-ChildItem -Path $DriveRoot -Filter "Emulators.ini" -Recurse -Depth 3 -ErrorAction SilentlyContinue | Where-Object { $_.FullName -match 'TeknoParrot' } | Select-Object -First 1
$DefaultRelRL = if ($foundRL) { $foundRL.FullName -replace '^[A-Za-z]:', '' } else { "" }

$foundLB = Get-ChildItem -Path $DriveRoot -Filter "Emulators.xml" -Recurse -Depth 2 -ErrorAction SilentlyContinue | Where-Object { $_.Directory.Name -eq 'Data' } | Select-Object -First 1
$DefaultRelLB = if ($foundLB) { $foundLB.FullName -replace '^[A-Za-z]:', '' } else { "" }

if (-not [string]::IsNullOrWhiteSpace($SavedRelRoms)) { $DefaultRelRoms = $SavedRelRoms }
if (-not [string]::IsNullOrWhiteSpace($SavedRelRL))   { $DefaultRelRL   = $SavedRelRL }

function Write-LoaderLog {
    param([string]$Message)
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    Add-Content -Path $LogFile -Value "[$timestamp] $Message" -Encoding UTF8
    if ($script:txtLog) {
        $script:txtLog.AppendText("$Message`r`n")
    }
}

function Backup-UserProfiles {
    if (-not (Test-Path $UserProfilesPath)) { return }
    $backupDir = Join-Path $BaseDir "Backups"
    if (-not (Test-Path $backupDir)) { New-Item -ItemType Directory -Path $backupDir | Out-Null }
    $stamp = Get-Date -Format "yyyyMMdd_HHmmss"
    $dest = Join-Path $backupDir "UserProfiles_$stamp.zip"
    Compress-Archive -Path "$UserProfilesPath\*.xml" -DestinationPath $dest -Force -ErrorAction SilentlyContinue
    Write-LoaderLog "[BACKUP] Sauvegarde creee : Backups\UserProfiles_$stamp.zip"
}

function Sync-PortablePaths {
    param(
        [string]$TargetDrive = $CurrentDrive,
        [bool]$RebuildRoms = $false,
        [string]$RelRoms = $DefaultRelRoms,
        [string]$RelRL = $DefaultRelRL,
        [string]$RelLB = $DefaultRelLB
    )
    $stats = @{ Roms = 0; EmuUpdated = @() }
    $relBase = $BaseDir -replace '^[A-Za-z]:', ''
    $targetEmuExe = "$TargetDrive$relBase\$LauncherName"

    if (Test-Path $UserProfilesPath) {
        foreach ($file in (Get-ChildItem -Path $UserProfilesPath -Filter "*.xml")) {
            [xml]$xml = Get-Content -Path $file.FullName -Encoding UTF8
            $mod = $false
            foreach ($tag in @("GamePath", "GamePath2")) {
                $node = $xml.GameProfile.$tag
                if (-not [string]::IsNullOrWhiteSpace($node)) {
                    $cleanNode = $node -replace '(?i)\\TeknoParrotUi\.exe\\?', '\'
                    if (-not $RebuildRoms -or [string]::IsNullOrWhiteSpace($RelRoms)) {
                        $newPath = $cleanNode -replace '^[A-Za-z]:', $TargetDrive
                    } else {
                        $cleanRel = "\" + $RelRoms.Trim('\')
                        $anchorFolder = Split-Path $cleanRel -Leaf
                        if ($cleanNode -match "(?i)\\$([regex]::Escape($anchorFolder))\\(.+)$") {
                            $newPath = "$TargetDrive$cleanRel\$($Matches[1])"
                        } else {
                            $relFromOldDrive = $cleanNode -replace '^[A-Za-z]:\\', ''
                            $parts = $relFromOldDrive -split '\\'
                            if ($parts.Count -gt 1) {
                                $subPath = ($parts[1..($parts.Count - 1)]) -join '\'
                                $newPath = "$TargetDrive$cleanRel\$subPath"
                            } else {
                                $newPath = "$TargetDrive$cleanRel\$($parts[0])"
                            }
                        }
                    }
                    $newPath = $newPath -replace '(?<!:)\\\\', '\'
                    if ($newPath -ne $node) { $xml.GameProfile.$tag = $newPath; $mod = $true }
                }
            }
            if ($mod) { $xml.Save($file.FullName); $stats.Roms++ }
        }
    }

    if (-not [string]::IsNullOrWhiteSpace($RelRL)) {
        $rlPath = "$TargetDrive\" + $RelRL.TrimStart('\')
        if (Test-Path -Path $rlPath -PathType Leaf) {
            $ini = Get-Content -Path $rlPath -Raw -Encoding UTF8
            $newIni = $ini -replace '(?m)^(Emu_Path\s*=\s*).*$', "`$1$targetEmuExe"
            $newIni = $newIni -replace '(?m)^(Rom_Path\s*=\s*)[A-Za-z]:', "`$1$TargetDrive"
            if ($newIni -ne $ini) {
                Set-Content -Path $rlPath -Value $newIni -Encoding UTF8
                $stats.EmuUpdated += "RocketLauncher"
            }
        }
    }

    if (-not [string]::IsNullOrWhiteSpace($RelLB)) {
        $lbPath = "$TargetDrive\" + $RelLB.TrimStart('\')
        if (Test-Path -Path $lbPath -PathType Leaf) {
            [xml]$lbXml = Get-Content -Path $lbPath -Encoding UTF8
            $lbMod = $false
            foreach ($emu in $lbXml.LaunchBox.Emulator) {
                if ($emu.Title -like "*TeknoParrot*" -or $emu.ApplicationPath -like "*TeknoParrot*" -or $emu.ApplicationPath -like "*$LauncherName") {
                    $emu.ApplicationPath = $targetEmuExe
                    $lbMod = $true
                }
            }
            if ($lbMod) { $lbXml.Save($lbPath); $stats.EmuUpdated += "LaunchBox" }
        }
    }
    return $stats
}

if ($auto) {
    Get-Process -Name "TeknoParrotUi" -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    Start-Sleep -Milliseconds 500

    $res = Sync-PortablePaths -TargetDrive $CurrentDrive
    $emuInfo = if ($res.EmuUpdated.Count -gt 0) { $res.EmuUpdated -join ", " } else { "aucun" }
    Write-LoaderLog "[AUTO] Lecteur $CurrentDrive | $($res.Roms) XML mis a jour | Frontends : $emuInfo"

    $targetProfile = ""
    foreach ($a in $args) {
        if ($a -match '--profile=(.+)') {
            $targetProfile = $Matches[1].Trim('"')
        } elseif ($a -notmatch '^-') {
            $cleanArg = [System.IO.Path]::GetFileNameWithoutExtension($a.Trim('"'))
            if (Test-Path (Join-Path $UserProfilesPath "$cleanArg.xml")) {
                $targetProfile = "$cleanArg.xml"
            }
        }
    }

    if (Test-Path $tpUiExe) {
        $argList = if (-not [string]::IsNullOrWhiteSpace($targetProfile)) { "--profile=`"$targetProfile`"" } else { "--startMinimized" }
        Write-LoaderLog "[AUTO] Lancement furtif : $argList"
        $proc = Start-Process -FilePath $tpUiExe -ArgumentList $argList -WorkingDirectory $BaseDir -WindowStyle Hidden -PassThru

        Add-Type -Name Win32 -Namespace Native -MemberDefinition '[DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);'
        for ($i = 0; $i -lt 50; $i++) {
            $proc.Refresh()
            if ($proc.MainWindowHandle -ne [IntPtr]::Zero) {
                [Native.Win32]::ShowWindow($proc.MainWindowHandle, 0) | Out-Null
                break
            }
            Start-Sleep -Milliseconds 100
        }
    } else {
        Write-LoaderLog "[ERREUR] TeknoParrotUi.exe introuvable dans $BaseDir"
    }
    exit
}

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

$form = New-Object System.Windows.Forms.Form
$form.Text = "TeknoParrot Builder Manager"
$form.Size = New-Object System.Drawing.Size(560, 560)
$form.StartPosition = "CenterScreen"
$form.FormBorderStyle = "FixedDialog"
$form.MaximizeBox = $false
$form.BackColor = [System.Drawing.Color]::FromArgb(30, 30, 30)
$form.ForeColor = [System.Drawing.Color]::White

$toolTip = New-Object System.Windows.Forms.ToolTip
$toolTip.AutoPopDelay = 10000
$toolTip.InitialDelay = 300
$toolTip.ReshowDelay = 200
$toolTip.ShowAlways = $true

$lblDriveSel = New-Object System.Windows.Forms.Label
$lblDriveSel.Location = New-Object System.Drawing.Point(20, 18)
$lblDriveSel.Size = New-Object System.Drawing.Size(135, 22)
$lblDriveSel.Font = New-Object System.Drawing.Font("Segoe UI", 9.5, [System.Drawing.FontStyle]::Bold)
$lblDriveSel.Text = "Disque cible :"
$form.Controls.Add($lblDriveSel)

$cmbDrives = New-Object System.Windows.Forms.ComboBox
$cmbDrives.Location = New-Object System.Drawing.Point(155, 15)
$cmbDrives.Size = New-Object System.Drawing.Size(75, 25)
$cmbDrives.DropDownStyle = "DropDownList"
$cmbDrives.Font = New-Object System.Drawing.Font("Segoe UI", 9.5, [System.Drawing.FontStyle]::Bold)
$allDrives = @("C:", "D:", "E:", "F:", "G:", "H:", "I:", "J:", "K:", "L:", "M:", "N:", "O:", "P:", "Q:", "R:", "S:", "T:", "U:", "V:", "W:", "X:", "Y:", "Z:")
foreach ($d in $allDrives) { [void]$cmbDrives.Items.Add($d) }
if (-not [string]::IsNullOrWhiteSpace($SavedDrive) -and ($allDrives -contains $SavedDrive)) {
    $cmbDrives.SelectedItem = $SavedDrive
} else {
    $cmbDrives.SelectedItem = $CurrentDrive
}
$form.Controls.Add($cmbDrives)

$initialDrive = $cmbDrives.SelectedItem

function Save-ManagerSettings {
    $content = @(
        "TargetDrive=$($cmbDrives.SelectedItem)"
        "RelRoms=$($txtRelRoms.Text.Trim())"
        "RelRL=$($txtRelRL.Text.Trim())"
    )
    Set-Content -Path $SettingsFile -Value $content -Encoding UTF8
}

$lblHeader = New-Object System.Windows.Forms.Label
$lblHeader.Location = New-Object System.Drawing.Point(240, 18)
$lblHeader.Size = New-Object System.Drawing.Size(285, 22)
$lblHeader.Font = New-Object System.Drawing.Font("Segoe UI", 9)
$lblHeader.ForeColor = [System.Drawing.Color]::LightGray
$lblHeader.Text = "(Actuel : $CurrentDrive | $LauncherName)"
$form.Controls.Add($lblHeader)

$grpPort = New-Object System.Windows.Forms.GroupBox
$grpPort.Location = New-Object System.Drawing.Point(20, 52)
$grpPort.Size = New-Object System.Drawing.Size(505, 190)
$grpPort.Text = " 1. Synchronisation Portable (EmuPath + RomsPath) "
$grpPort.ForeColor = [System.Drawing.Color]::LightSkyBlue
$form.Controls.Add($grpPort)

$rbDrive = New-Object System.Windows.Forms.RadioButton
$rbDrive.Location = New-Object System.Drawing.Point(15, 24)
$rbDrive.Size = New-Object System.Drawing.Size(475, 22)
$rbDrive.Text = "Mode simple : remplacer la lettre de lecteur vers $initialDrive"
$rbDrive.ForeColor = [System.Drawing.Color]::White
$rbDrive.Checked = $true
$grpPort.Controls.Add($rbDrive)

$rbRel = New-Object System.Windows.Forms.RadioButton
$rbRel.Location = New-Object System.Drawing.Point(15, 50)
$rbRel.Size = New-Object System.Drawing.Size(475, 22)
$rbRel.Text = "Mode dossier fixe : forcer le RomsPath relatif sur $initialDrive :"
$rbRel.ForeColor = [System.Drawing.Color]::White
$grpPort.Controls.Add($rbRel)

$txtRelRoms = New-Object System.Windows.Forms.TextBox
$txtRelRoms.Location = New-Object System.Drawing.Point(35, 76)
$txtRelRoms.Size = New-Object System.Drawing.Size(365, 23)
$txtRelRoms.Text = $DefaultRelRoms
$txtRelRoms.Enabled = $false
$grpPort.Controls.Add($txtRelRoms)

if (-not [string]::IsNullOrWhiteSpace($SavedRelRoms)) {
    $rbRel.Checked = $true
    $txtRelRoms.Enabled = $true
    $txtRelRoms.Text = $SavedRelRoms
}

$btnBrowseRomsRoot = New-Object System.Windows.Forms.Button
$btnBrowseRomsRoot.Location = New-Object System.Drawing.Point(405, 75)
$btnBrowseRomsRoot.Size = New-Object System.Drawing.Size(80, 25)
$btnBrowseRomsRoot.Text = "Dossier..."
$btnBrowseRomsRoot.BackColor = [System.Drawing.Color]::FromArgb(65, 65, 65)
$btnBrowseRomsRoot.ForeColor = [System.Drawing.Color]::White
$btnBrowseRomsRoot.FlatStyle = "Flat"
$grpPort.Controls.Add($btnBrowseRomsRoot)
$toolTip.SetToolTip($btnBrowseRomsRoot, "Choisir dynamiquement le dossier racine contenant vos jeux.")

$rbRel.Add_CheckedChanged({ $txtRelRoms.Enabled = $rbRel.Checked })

$lblRL = New-Object System.Windows.Forms.Label
$lblRL.Location = New-Object System.Drawing.Point(15, 108)
$lblRL.Size = New-Object System.Drawing.Size(140, 20)
$lblRL.Text = "RocketLauncher INI :"
$lblRL.ForeColor = [System.Drawing.Color]::LightGray
$grpPort.Controls.Add($lblRL)

$txtRelRL = New-Object System.Windows.Forms.TextBox
$txtRelRL.Location = New-Object System.Drawing.Point(155, 105)
$txtRelRL.Size = New-Object System.Drawing.Size(245, 23)
$txtRelRL.Text = $DefaultRelRL
$grpPort.Controls.Add($txtRelRL)

$btnBrowseRL = New-Object System.Windows.Forms.Button
$btnBrowseRL.Location = New-Object System.Drawing.Point(405, 104)
$btnBrowseRL.Size = New-Object System.Drawing.Size(80, 25)
$btnBrowseRL.Text = "INI..."
$btnBrowseRL.BackColor = [System.Drawing.Color]::FromArgb(65, 65, 65)
$btnBrowseRL.ForeColor = [System.Drawing.Color]::White
$btnBrowseRL.FlatStyle = "Flat"
$grpPort.Controls.Add($btnBrowseRL)
$toolTip.SetToolTip($btnBrowseRL, "Sélectionner manuellement le fichier Emulators.ini de RocketLauncher.")

$btnSyncAll = New-Object System.Windows.Forms.Button
$btnSyncAll.Location = New-Object System.Drawing.Point(15, 142)
$btnSyncAll.Size = New-Object System.Drawing.Size(470, 32)
$btnSyncAll.Text = "Mettre a jour EmuPath + tous les RomsPath vers $initialDrive"
$btnSyncAll.BackColor = [System.Drawing.Color]::FromArgb(0, 120, 215)
$btnSyncAll.ForeColor = [System.Drawing.Color]::White
$btnSyncAll.FlatStyle = "Flat"
$grpPort.Controls.Add($btnSyncAll)
$grpGame = New-Object System.Windows.Forms.GroupBox
$grpGame.Location = New-Object System.Drawing.Point(20, 255)
$grpGame.Size = New-Object System.Drawing.Size(505, 125)
$grpGame.Text = " 2. Verifier / Modifier / Trier les jeux "
$grpGame.ForeColor = [System.Drawing.Color]::LightGoldenrodYellow
$form.Controls.Add($grpGame)

$cmbGames = New-Object System.Windows.Forms.ComboBox
$cmbGames.Location = New-Object System.Drawing.Point(15, 24)
$cmbGames.Size = New-Object System.Drawing.Size(470, 25)
$cmbGames.DropDownStyle = "DropDownList"
$grpGame.Controls.Add($cmbGames)

$txtGamePath = New-Object System.Windows.Forms.TextBox
$txtGamePath.Location = New-Object System.Drawing.Point(15, 56)
$txtGamePath.Size = New-Object System.Drawing.Size(385, 23)
$grpGame.Controls.Add($txtGamePath)

$btnBrowse = New-Object System.Windows.Forms.Button
$btnBrowse.Location = New-Object System.Drawing.Point(405, 55)
$btnBrowse.Size = New-Object System.Drawing.Size(80, 25)
$btnBrowse.Text = "Parcourir"
$btnBrowse.BackColor = [System.Drawing.Color]::FromArgb(65, 65, 65)
$btnBrowse.ForeColor = [System.Drawing.Color]::White
$btnBrowse.FlatStyle = "Flat"
$grpGame.Controls.Add($btnBrowse)

$btnSaveGame = New-Object System.Windows.Forms.Button
$btnSaveGame.Location = New-Object System.Drawing.Point(15, 86)
$btnSaveGame.Size = New-Object System.Drawing.Size(115, 28)
$btnSaveGame.Text = "Enregistrer"
$btnSaveGame.BackColor = [System.Drawing.Color]::FromArgb(180, 110, 20)
$btnSaveGame.ForeColor = [System.Drawing.Color]::White
$btnSaveGame.FlatStyle = "Flat"
$grpGame.Controls.Add($btnSaveGame)

$btnCheckMissing = New-Object System.Windows.Forms.Button
$btnCheckMissing.Location = New-Object System.Drawing.Point(135, 86)
$btnCheckMissing.Size = New-Object System.Drawing.Size(115, 28)
$btnCheckMissing.Text = "Manquants"
$btnCheckMissing.BackColor = [System.Drawing.Color]::FromArgb(140, 45, 45)
$btnCheckMissing.ForeColor = [System.Drawing.Color]::White
$btnCheckMissing.FlatStyle = "Flat"
$grpGame.Controls.Add($btnCheckMissing)

$btnRepairPaths = New-Object System.Windows.Forms.Button
$btnRepairPaths.Location = New-Object System.Drawing.Point(255, 86)
$btnRepairPaths.Size = New-Object System.Drawing.Size(115, 28)
$btnRepairPaths.Text = "Reparer"
$btnRepairPaths.BackColor = [System.Drawing.Color]::FromArgb(110, 60, 160)
$btnRepairPaths.ForeColor = [System.Drawing.Color]::White
$btnRepairPaths.FlatStyle = "Flat"
$grpGame.Controls.Add($btnRepairPaths)
$toolTip.SetToolTip($btnRepairPaths, "Scanne le dossier Roms pour retrouver les exécutables manquants.")

$btnSortFiles = New-Object System.Windows.Forms.Button
$btnSortFiles.Location = New-Object System.Drawing.Point(375, 86)
$btnSortFiles.Size = New-Object System.Drawing.Size(110, 28)
$btnSortFiles.Text = "Trier fichiers"
$btnSortFiles.BackColor = [System.Drawing.Color]::FromArgb(30, 130, 130)
$btnSortFiles.ForeColor = [System.Drawing.Color]::White
$btnSortFiles.FlatStyle = "Flat"
$grpGame.Controls.Add($btnSortFiles)
$toolTip.SetToolTip($btnSortFiles, "Trie et renomme les dossiers de jeux selon le nom officiel du profil XML.")

$script:txtLog = New-Object System.Windows.Forms.TextBox
$script:txtLog.Location = New-Object System.Drawing.Point(20, 392)
$script:txtLog.Size = New-Object System.Drawing.Size(505, 78)
$script:txtLog.Multiline = $true
$script:txtLog.ScrollBars = "Vertical"
$script:txtLog.ReadOnly = $true
$script:txtLog.BackColor = [System.Drawing.Color]::FromArgb(15, 15, 15)
$script:txtLog.ForeColor = [System.Drawing.Color]::LightGreen
$script:txtLog.Font = New-Object System.Drawing.Font("Consolas", 8.5)
$form.Controls.Add($script:txtLog)

$btnLaunch = New-Object System.Windows.Forms.Button
$btnLaunch.Location = New-Object System.Drawing.Point(20, 478)
$btnLaunch.Size = New-Object System.Drawing.Size(505, 36)
$btnLaunch.Text = "Lancer TeknoParrotUi.exe (Masque)"
$btnLaunch.Font = New-Object System.Drawing.Font("Segoe UI", 10, [System.Drawing.FontStyle]::Bold)
$btnLaunch.BackColor = [System.Drawing.Color]::FromArgb(40, 160, 80)
$btnLaunch.ForeColor = [System.Drawing.Color]::White
$btnLaunch.FlatStyle = "Flat"
$form.Controls.Add($btnLaunch)

$cmbDrives.Add_SelectedIndexChanged({
    $d = $cmbDrives.SelectedItem
    $rbDrive.Text = "Mode simple : remplacer la lettre de lecteur vers $d sur EmuPath & RomsPath"
    $rbRel.Text = "Mode dossier fixe : forcer le RomsPath relatif sur $d :"
    $btnSyncAll.Text = "Mettre a jour EmuPath + tous les RomsPath vers $d"
    Save-ManagerSettings
})

$btnBrowseRomsRoot.Add_Click({
    $fbd = New-Object System.Windows.Forms.FolderBrowserDialog
    $fbd.Description = "Selectionnez le dossier racine contenant vos jeux TeknoParrot"
    $fbd.SelectedPath = "$($cmbDrives.SelectedItem)"
    if ($fbd.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        $chosenDrive = (Get-Item $fbd.SelectedPath).PSDrive.Name + ":"
        $cmbDrives.SelectedItem = $chosenDrive
        $txtRelRoms.Text = $fbd.SelectedPath -replace '^[A-Za-z]:', ''
        $rbRel.Checked = $true
        $txtRelRoms.Enabled = $true
        Write-LoaderLog "[DOSSIER] Racine ROMs definie et memorisee : $($fbd.SelectedPath)"
        Save-ManagerSettings
    }
})

$btnBrowseRL.Add_Click({
    $dlg = New-Object System.Windows.Forms.OpenFileDialog
    $dlg.InitialDirectory = "$($cmbDrives.SelectedItem)"
    $dlg.Filter = "RocketLauncher Emulators.ini (Emulators.ini)|Emulators.ini|Fichiers INI (*.ini)|*.ini"
    $dlg.Title = "Selectionnez le fichier Emulators.ini de RocketLauncher"
    if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        $chosenDrive = (Get-Item $dlg.FileName).PSDrive.Name + ":"
        $cmbDrives.SelectedItem = $chosenDrive
        $txtRelRL.Text = $dlg.FileName -replace '^[A-Za-z]:', ''
        Write-LoaderLog "[RL] Fichier INI selectionne : $($dlg.FileName)"
        Save-ManagerSettings
    }
})

$script:GameMap = @{}
function Load-Games {
    $cmbGames.Items.Clear(); $script:GameMap.Clear()
    if (-not (Test-Path $UserProfilesPath)) { return }
    foreach ($f in (Get-ChildItem -Path $UserProfilesPath -Filter "*.xml" | Sort-Object Name)) {
        try {
            [xml]$x = Get-Content -Path $f.FullName -Encoding UTF8
            $gPath = $x.GameProfile.GamePath
            $tag = if (-not [string]::IsNullOrWhiteSpace($gPath) -and (Test-Path $gPath)) { "[OK]" } else { "[!]" }
            $label = "$tag $($x.GameProfile.GameName) ($($f.Name))"
            $script:GameMap[$label] = $f.FullName
            [void]$cmbGames.Items.Add($label)
        } catch {}
    }
    if ($cmbGames.Items.Count -gt 0) { $cmbGames.SelectedIndex = 0 }
}

$cmbGames.Add_SelectedIndexChanged({
    $sel = $cmbGames.SelectedItem
    if ($sel -and $script:GameMap.ContainsKey($sel)) {
        [xml]$xml = Get-Content -Path $script:GameMap[$sel] -Encoding UTF8
        $txtGamePath.Text = $xml.GameProfile.GamePath
    }
})

$btnBrowse.Add_Click({
    $dlg = New-Object System.Windows.Forms.OpenFileDialog
    $cleanRel = if ([string]::IsNullOrWhiteSpace($txtRelRoms.Text)) { "" } else { "\" + $txtRelRoms.Text.Trim('\') }
    $startDir = "$($cmbDrives.SelectedItem)$cleanRel"
    $dlg.InitialDirectory = if (Test-Path $startDir) { $startDir } else { "$($cmbDrives.SelectedItem)" }
    $dlg.DereferenceLinks = $true
    $dlg.Filter = "Jeux TeknoParrot (*.exe;*.elf;*.bin;*.bat;*.cmd;*.lnk;*.zip;*.7z)|*.exe;*.elf;*.bin;*.bat;*.cmd;*.lnk;*.zip;*.7z|Tous les fichiers (*.*)|*.*"
    if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) { $txtGamePath.Text = $dlg.FileName }
})

$btnSaveGame.Add_Click({
    $sel = $cmbGames.SelectedItem
    if (-not $sel) { return }
    $path = $script:GameMap[$sel]
    [xml]$xml = Get-Content -Path $path -Encoding UTF8
    $xml.GameProfile.GamePath = $txtGamePath.Text
    $xml.Save($path)
    if ([string]::IsNullOrWhiteSpace($txtRelRoms.Text) -and $txtGamePath.Text -match '^[A-Za-z]:\\([^\\]+\\[^\\]+)') {
        $txtRelRoms.Text = "\" + $Matches[1]
    }
    Save-ManagerSettings
    Write-LoaderLog "[OK] RomsPath sauvegarde ($sel) -> $($txtGamePath.Text)"
    $i = $cmbGames.SelectedIndex; Load-Games; $cmbGames.SelectedIndex = $i
})

$btnCheckMissing.Add_Click({
    if (-not (Test-Path $UserProfilesPath)) { return }
    $missing = @()
    $empty = 0
    foreach ($f in (Get-ChildItem -Path $UserProfilesPath -Filter "*.xml" | Sort-Object Name)) {
        try {
            [xml]$x = Get-Content -Path $f.FullName -Encoding UTF8
            $gPath = $x.GameProfile.GamePath
            if ([string]::IsNullOrWhiteSpace($gPath)) {
                $empty++
            } elseif (-not (Test-Path $gPath)) {
                $missing += "$($f.Name) -> $gPath"
            }
        } catch {}
    }
    Write-LoaderLog "[VERIF] $($missing.Count) introuvable(s) | $empty non configure(s)"
    foreach ($m in $missing) {
        Write-LoaderLog "  [MANQUANT] $m"
    }
})

$btnRepairPaths.Add_Click({
    $targetD = $cmbDrives.SelectedItem
    $cleanRel = if ([string]::IsNullOrWhiteSpace($txtRelRoms.Text)) { "" } else { "\" + $txtRelRoms.Text.Trim('\') }
    $romsRoot = "$targetD$cleanRel"
    if ([string]::IsNullOrWhiteSpace($cleanRel) -or -not (Test-Path $romsRoot)) {
        $fbd = New-Object System.Windows.Forms.FolderBrowserDialog
        $fbd.Description = "Dossier Roms non detecte. Selectionnez le dossier contenant vos jeux :"
        $fbd.SelectedPath = "$targetD"
        if ($fbd.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { return }
        $romsRoot = $fbd.SelectedPath
        $txtRelRoms.Text = $romsRoot -replace '^[A-Za-z]:', ''
        $rbRel.Checked = $true
        $txtRelRoms.Enabled = $true
        Save-ManagerSettings
    }
    Backup-UserProfiles
    Write-LoaderLog "[REPARATION] Indexation de $romsRoot en cours..."
    $form.Cursor = [System.Windows.Forms.Cursors]::WaitCursor
    [System.Windows.Forms.Application]::DoEvents()
    $allFiles = Get-ChildItem -Path $romsRoot -Recurse -File -ErrorAction SilentlyContinue
    $fileIndex = @{}
    $gameFolders = Get-ChildItem -Path $romsRoot -Directory -ErrorAction SilentlyContinue
    foreach ($item in $allFiles) {
        $key = $item.Name.ToLower()
        if (-not $fileIndex.ContainsKey($key)) { $fileIndex[$key] = @() }
        $fileIndex[$key] += $item
    }
    function Get-MatchScore {
        param([string]$CandidateDir, [string]$XmlBase, [string]$GameTitle, [string]$OldParent)
        $relDir = $CandidateDir.Substring($romsRoot.Length).ToLower()
        $normDir = $relDir -replace '[^a-z0-9]', ''
        $score = 0
        $cleanXml = ($XmlBase -replace '(?i)(Nesica|APM3|Exboard|Ver\d+|EXP|SIGN|BR|R2|NSE|TypeArcade)$', '' -replace '[^a-zA-Z0-9]', '').ToLower()
        $cleanTitle = ($GameTitle -replace '[^a-zA-Z0-9]', '').ToLower()
        if ($cleanXml.Length -ge 3 -and $normDir -match [regex]::Escape($cleanXml)) { $score += 50 }
        if ($cleanTitle.Length -ge 4 -and $normDir -match [regex]::Escape($cleanTitle)) { $score += 50 }
        $tokens = @()
        if (-not [string]::IsNullOrWhiteSpace($GameTitle)) {
            $tokens += ($GameTitle -split '[^a-zA-Z0-9]+' | Where-Object { $_.Length -ge 3 })
        }
        $tokens += (($XmlBase -creplace '([A-Z])', ' $1') -split '[^a-zA-Z0-9]+' | Where-Object { $_.Length -ge 3 })
        $tokens = $tokens | ForEach-Object { $_.ToLower() } | Select-Object -Unique
        foreach ($t in $tokens) {
            if ($t -notin @('the', 'and', 'for', 'ver', 'edition', 'arcade', 'game', 'win64', 'win32')) {
                if ($relDir -match [regex]::Escape($t)) { $score += 15 }
            }
        }
        if (-not [string]::IsNullOrWhiteSpace($OldParent) -and $OldParent -notmatch '^(TeknoParrot|game|bin|win64|win32|usrdir|data|system|package|elf|exe|rawart)$') {
            if ($relDir -match [regex]::Escape($OldParent.ToLower())) { $score += 25 }
        }
        return $score
    }
    $fixed = 0; $ambiguous = 0; $notFound = 0
    foreach ($f in (Get-ChildItem -Path $UserProfilesPath -Filter "*.xml" | Sort-Object Name)) {
        try {
            [xml]$x = Get-Content -Path $f.FullName -Encoding UTF8
            $gPath = $x.GameProfile.GamePath
            if ([string]::IsNullOrWhiteSpace($gPath) -or (Test-Path $gPath)) { continue }
            $exeName = Split-Path $gPath -Leaf
            $parentName = Split-Path (Split-Path $gPath -Parent) -Leaf
            $gameTitle = $x.GameProfile.GameName
            $xmlBase = $f.BaseName
            $key = $exeName.ToLower()
            $bestMatch = $null
            if ($fileIndex.ContainsKey($key)) {
                $candidates = @($fileIndex[$key] | Where-Object { $_.DirectoryName -notmatch '(?i)\\TeknoParrot[^\\]*\\' })
                if ($candidates.Count -eq 0) { $candidates = $fileIndex[$key] }
                if ($candidates.Count -eq 1) {
                    $bestMatch = $candidates[0].FullName
                } else {
                    $scored = $candidates | ForEach-Object {
                        [PSCustomObject]@{
                            Path  = $_.FullName
                            Score = Get-MatchScore -CandidateDir $_.DirectoryName -XmlBase $xmlBase -GameTitle $gameTitle -OldParent $parentName
                        }
                    } | Sort-Object Score -Descending
                    if ($scored[0].Score -gt 0 -and ($scored.Count -eq 1 -or $scored[0].Score -gt $scored[1].Score)) {
                        $bestMatch = $scored[0].Path
                    }
                }
            }
            if (-not $bestMatch) {
                $bestFolder = $null
                $bestFolderScore = 0
                foreach ($gf in $gameFolders) {
                    $s = Get-MatchScore -CandidateDir $gf.FullName -XmlBase $xmlBase -GameTitle $gameTitle -OldParent $parentName
                    if ($s -gt $bestFolderScore) {
                        $bestFolderScore = $s
                        $bestFolder = $gf.FullName
                    }
                }
                if ($bestFolder -and $bestFolderScore -ge 30) {
                    $altFile = Get-ChildItem -Path $bestFolder -Recurse -File -ErrorAction SilentlyContinue |
                        Where-Object { $_.Name -eq $exeName -or $_.Extension -match '^\.(bat|cmd)$' } |
                        Sort-Object { if ($_.Name -eq $exeName) { 0 } else { 1 } } |
                        Select-Object -First 1
                    if ($altFile) { $bestMatch = $altFile.FullName }
                }
            }
            if ($bestMatch) {
                $x.GameProfile.GamePath = $bestMatch
                $x.Save($f.FullName)
                $fixed++
                Write-LoaderLog "  [REPARE] $($f.Name) -> $bestMatch"
            } elseif ($fileIndex.ContainsKey($key)) {
                $ambiguous++
                Write-LoaderLog "  [AMBIGU] $($f.Name) ($($fileIndex[$key].Count) fichiers '$exeName' trouves)"
            } else {
                $notFound++
                Write-LoaderLog "  [INTROUVABLE] $($f.Name) (attendu : $exeName)"
            }
        } catch {}
    }
    $form.Cursor = [System.Windows.Forms.Cursors]::Default
    Write-LoaderLog "[BILAN] $fixed repare(s) | $ambiguous ambigu(s) | $notFound introuvable(s)"
    $i = $cmbGames.SelectedIndex; Load-Games; if ($i -ge 0) { $cmbGames.SelectedIndex = $i }
})

$btnSortFiles.Add_Click({
    $targetD = $cmbDrives.SelectedItem
    $cleanRel = if ([string]::IsNullOrWhiteSpace($txtRelRoms.Text)) { "" } else { "\" + $txtRelRoms.Text.Trim('\') }
    $romsRoot = "$targetD$cleanRel"
    if ([string]::IsNullOrWhiteSpace($cleanRel) -or -not (Test-Path $romsRoot)) {
        [System.Windows.Forms.MessageBox]::Show("Veuillez d'abord definir le dossier racine des ROMs (Mode dossier fixe).", "Dossier manquant", "OK", "Warning") | Out-Null
        return
    }
    $confirm = [System.Windows.Forms.MessageBox]::Show("Voulez-vous ranger chaque dossier de jeu dans '$romsRoot\[Nom du Jeu]' et mettre a jour les XML ?", "Tri des dossiers ROMs", "YesNo", "Question")
    if ($confirm -ne [System.Windows.Forms.DialogResult]::Yes) { return }

    Backup-UserProfiles
    $sortedCount = 0
    $movedMap = @{}

    foreach ($f in (Get-ChildItem -Path $UserProfilesPath -Filter "*.xml" | Sort-Object Name)) {
        try {
            [xml]$x = Get-Content -Path $f.FullName -Encoding UTF8
            $gPath = $x.GameProfile.GamePath
            $gName = $x.GameProfile.GameName
            if ([string]::IsNullOrWhiteSpace($gPath) -or [string]::IsNullOrWhiteSpace($gName)) { continue }

            $safeName = ($gName -replace '[\\/:*?"<>|]', '').Trim()
            if ([string]::IsNullOrWhiteSpace($safeName)) { continue }

            if ($gPath.StartsWith($romsRoot, [System.StringComparison]::OrdinalIgnoreCase)) {
                $relPath = $gPath.Substring($romsRoot.Length).TrimStart('\')
                $topFolder = ($relPath -split '\\')[0]
                $currentGameRoot = Join-Path $romsRoot $topFolder
                $targetGameRoot  = Join-Path $romsRoot $safeName

                if ($movedMap.ContainsKey($currentGameRoot)) {
                    $mappedTarget = $movedMap[$currentGameRoot]
                    foreach ($tag in @("GamePath", "GamePath2")) {
                        if (-not [string]::IsNullOrWhiteSpace($x.GameProfile.$tag)) {
                            $x.GameProfile.$tag = $x.GameProfile.$tag -replace ("^" + [regex]::Escape($currentGameRoot)), $mappedTarget
                        }
                    }
                    $x.Save($f.FullName)
                    Write-LoaderLog "  [XML LIE MAJ] $($f.Name) -> $mappedTarget"
                    continue
                }

                if ((Test-Path $gPath) -and (Test-Path $currentGameRoot -PathType Container) -and ($currentGameRoot -ne $targetGameRoot) -and (-not (Test-Path $targetGameRoot))) {
                    Move-Item -Path $currentGameRoot -Destination $targetGameRoot -Force
                    $movedMap[$currentGameRoot] = $targetGameRoot
                    foreach ($tag in @("GamePath", "GamePath2")) {
                        if (-not [string]::IsNullOrWhiteSpace($x.GameProfile.$tag)) {
                            $x.GameProfile.$tag = $x.GameProfile.$tag -replace ("^" + [regex]::Escape($currentGameRoot)), $targetGameRoot
                        }
                    }
                    $x.Save($f.FullName)
                    $sortedCount++
                    Write-LoaderLog "  [TRIE] $topFolder -> $safeName"
                }
            }
        } catch {}
    }
    Write-LoaderLog "[TRI TERMINE] $sortedCount dossier(s) de jeu renomme(s) et mis a jour."
    $i = $cmbGames.SelectedIndex; Load-Games; if ($i -ge 0) { $cmbGames.SelectedIndex = $i }
})

$btnSyncAll.Add_Click({
    Save-ManagerSettings
    Backup-UserProfiles
$targetD = $cmbDrives.SelectedItem
$res = Sync-PortablePaths -TargetDrive $targetD -RebuildRoms $rbRel.Checked -RelRoms $txtRelRoms.Text -RelRL $txtRelRL.Text
$emuInfo = if ($res.EmuUpdated.Count -gt 0) { $res.EmuUpdated -join ", " } else { "aucun frontend detecte" }
Write-LoaderLog "[SYNC -> $targetD] $($res.Roms) RomsPath XML mis a jour | EmuPath : $emuInfo"
$i = $cmbGames.SelectedIndex; Load-Games; if ($i -ge 0) { $cmbGames.SelectedIndex = $i }
})
$btnLaunch.Add_Click({
Get-Process -Name "TeknoParrotUi" -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
if (Test-Path $tpUiExe) {
Write-LoaderLog "[LAUNCH] Lancement masque de TeknoParrotUi.exe"
Start-Process -FilePath $tpUiExe -ArgumentList "--startMinimized" -WorkingDirectory $BaseDir -WindowStyle Hidden
$form.Close()
} else {
Write-LoaderLog "[ERREUR] TeknoParrotUi.exe introuvable dans $BaseDir"
}
})
Load-Games
Write-LoaderLog "Pret sur $CurrentDrive ($($cmbGames.Items.Count) profils). Disque cible : $initialDrive."
[void]$form.ShowDialog()
