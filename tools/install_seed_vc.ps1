param(
    [string]$InstallRoot = "$env:LOCALAPPDATA\Auralis\providers\seed-vc"
)

$ErrorActionPreference = "Stop"
$repo = "https://github.com/Plachtaa/seed-vc.git"

if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    throw "Git is required to install the optional Seed-VC provider."
}
if (-not (Get-Command py -ErrorAction SilentlyContinue)) {
    throw "The Python launcher is required."
}

# Windows PowerShell does not stop when a program such as pip fails, so check each one.
function Assert-Ok([string]$Step) {
    if ($LASTEXITCODE -ne 0) {
        throw "$Step failed (exit code $LASTEXITCODE). See the messages above."
    }
}

New-Item -ItemType Directory -Force -Path (Split-Path $InstallRoot) | Out-Null
if (-not (Test-Path "$InstallRoot\.git")) {
    git clone --depth 1 $repo $InstallRoot
    Assert-Ok "Downloading Seed-VC"
}

if (-not (Test-Path "$InstallRoot\.venv\Scripts\python.exe")) {
    py -3.11 -m venv "$InstallRoot\.venv"
    Assert-Ok "Creating the Python 3.11 environment (is Python 3.11 installed?)"
}

$python = "$InstallRoot\.venv\Scripts\python.exe"
& $python -m pip install --upgrade pip wheel setuptools
Assert-Ok "Updating pip"
& $python -m pip install torch==2.4.0 torchvision==0.19.0 torchaudio==2.4.0 --index-url https://download.pytorch.org/whl/cu121
Assert-Ok "Installing PyTorch"

$filtered = Join-Path $env:TEMP "auralis-seed-vc-requirements.txt"
Get-Content "$InstallRoot\requirements.txt" |
    Where-Object { $_ -notmatch '^(torch|torchvision|torchaudio)(\s|=|$)' } |
    Set-Content -Encoding utf8 $filtered

# Seed-VC does not pin accelerate, and newer releases need a newer PyTorch: pip then
# swaps the CUDA build above for a CPU-only one. Hold both at versions that work together.
$constraints = Join-Path $env:TEMP "auralis-seed-vc-constraints.txt"
@("torch==2.4.0", "torchvision==0.19.0", "torchaudio==2.4.0", "accelerate==1.2.1") |
    Set-Content -Encoding ascii $constraints
& $python -m pip install -r $filtered -c $constraints
Assert-Ok "Installing the Seed-VC packages"
& $python -m pip install "setuptools<81"
Assert-Ok "Installing setuptools"
& $python -m pip check
Assert-Ok "Checking package versions"

$build = & $python -c "import torch; print(torch.version.cuda or 'cpu')"
Assert-Ok "Loading PyTorch"
if ($build -eq "cpu") {
    throw "A CPU-only PyTorch was installed instead of the CUDA build. Seed-VC would not use the GPU."
}

& $python -c "import torch; print('Seed-VC ready. CUDA:', torch.cuda.is_available(), torch.cuda.get_device_name(0) if torch.cuda.is_available() else 'CPU')"
Assert-Ok "Checking the GPU"
