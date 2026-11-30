# imkruz Hub — one command on Windows: installs what's missing, gets the code, builds the installer.
# Build only:
#   irm https://raw.githubusercontent.com/DanuloKruz/Imkruz-tools/main/tools/setup-and-build.ps1 | iex
# Build and publish to GitHub (catalog, plugin zips, hub installer → Imkruz-tools):
#   $env:IMKRUZ_PUBLISH = "1"; irm https://raw.githubusercontent.com/DanuloKruz/Imkruz-tools/main/tools/setup-and-build.ps1 | iex
# The code lives in the private repo Imkruz---tools: on the first run Git asks you to sign in to GitHub.
# Re-running is safe: installed tools are skipped, the code is updated, the installer is rebuilt.
$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"
$Dir = Join-Path $HOME "dev\imkruz-dev"
$Pub = Join-Path $HOME "dev\imkruz-public"
$Publish = $env:IMKRUZ_PUBLISH -eq "1"
$Out = Join-Path $HOME "dev\imkruz-Hub-setup.exe"

function Say($t) { Write-Host "`n== $t" -ForegroundColor Cyan }
function Has($cmd) { [bool](Get-Command $cmd -ErrorAction SilentlyContinue) }
function RefreshPath {
  $env:Path = [Environment]::GetEnvironmentVariable("Path", "Machine") + ";" + [Environment]::GetEnvironmentVariable("Path", "User") + ";$HOME\.cargo\bin"
}
function WingetInstall($id, $extra) {
  Write-Host "   ставлю $id ..."
  $wa = @("install", "--id", $id, "-e", "--silent", "--accept-package-agreements", "--accept-source-agreements") + $extra
  & winget @wa | Out-Host
  RefreshPath
}

if (-not (Has winget)) { throw "Нет winget. Обнови «Установщик приложений» (App Installer) из Microsoft Store и запусти снова." }
RefreshPath

Say "1/5 Git"
if (Has git) { Write-Host "   уже есть" } else { WingetInstall "Git.Git" @() }

Say "2/5 Node.js"
if (Has node) { Write-Host "   уже есть: $(node -v)" } else { WingetInstall "OpenJS.NodeJS.LTS" @() }

Say "3/5 Rust"
if (Has cargo) { Write-Host "   уже есть: $(cargo -V)" } else {
  WingetInstall "Rustlang.Rustup" @()
  if (Has rustup) { rustup default stable | Out-Host }
}
if (-not (Has cargo)) { throw "Rust поставился, но cargo не найден. Закрой PowerShell, открой заново и запусти команду ещё раз." }

Say "4/5 Visual Studio Build Tools (C++), самый долгий шаг — до 7 ГБ"
$vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
$vc = if (Test-Path $vswhere) { & $vswhere -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath } else { "" }
if ($vc) { Write-Host "   уже есть: $vc" } else {
  WingetInstall "Microsoft.VisualStudio.2022.BuildTools" @("--override", "--quiet --wait --norestart --add Microsoft.VisualStudio.Workload.VCTools --includeRecommended")
}

Say "5/5 Код и сборка"
if (Test-Path (Join-Path $Dir ".git")) {
  git -C $Dir fetch origin main | Out-Host
  git -C $Dir checkout main | Out-Host
  git -C $Dir reset --hard origin/main | Out-Host
} else {
  New-Item -ItemType Directory (Split-Path $Dir) -Force | Out-Null
  git clone https://github.com/DanuloKruz/Imkruz---tools.git $Dir | Out-Host
  if ($LASTEXITCODE -ne 0) { throw "Не удалось скачать код из Imkruz---tools. Войди в GitHub в окне, которое открыл Git, и запусти снова." }
}
Push-Location (Join-Path $Dir "hub\app")
try {
  npx -y @tauri-apps/cli@2 build --bundles nsis
  if ($LASTEXITCODE -ne 0) { throw "Сборка упала (код $LASTEXITCODE). Скопируй последние строки выше и пришли в чат." }
  $exe = Get-ChildItem target\release\bundle\nsis\*.exe | Sort-Object LastWriteTime -Descending | Select-Object -First 1
  Copy-Item $exe.FullName $Out -Force
} finally { Pop-Location }

if ($Publish) {
  Say "Публикация в Imkruz-tools"
  if (Test-Path (Join-Path $Pub ".git")) { git -C $Pub pull --ff-only | Out-Host } else { git clone https://github.com/DanuloKruz/Imkruz-tools.git $Pub | Out-Host }
  node (Join-Path $Dir "tools\publish.js") --out $Pub --hub-exe $Out
  if ($LASTEXITCODE -ne 0) { throw "publish.js упал" }
  git -C $Pub add -A | Out-Host
  git -C $Pub commit -m "Publish imkruz Hub and catalog" | Out-Host
  git -C $Pub push | Out-Host
  if ($LASTEXITCODE -ne 0) { throw "git push в Imkruz-tools не прошёл" }
  Write-Host "   опубликовано: https://github.com/DanuloKruz/Imkruz-tools"
}

Say "Готово: $Out"
explorer.exe /select,"$Out"
