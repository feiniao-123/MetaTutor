$ErrorActionPreference = 'Stop'
Push-Location $PSScriptRoot
try {
    if (!(Test-Path '.venv\Scripts\python.exe')) {
        uv venv --python 3.13 .venv
        if ($LASTEXITCODE) { throw 'uv venv failed' }
    }
    uv pip install --python .venv\Scripts\python.exe pyinstaller==6.22.3 pypdf==7.4.2
    if ($LASTEXITCODE) { throw 'Install failed' }
    .\.venv\Scripts\python.exe -m unittest discover -s tests
    if ($LASTEXITCODE) { throw 'Python tests failed' }
    .\.venv\Scripts\python.exe -m PyInstaller --noconfirm --onedir --name graph_bridge --paths . --workpath dist/build --specpath dist backend/app/graph_bridge.py
    if ($LASTEXITCODE) { throw 'Packaging failed' }
    Set-Location frontend
    flutter pub get
    if ($LASTEXITCODE) { throw 'Pub get failed' }
    flutter test --no-pub
    if ($LASTEXITCODE) { throw 'Flutter tests failed' }
    flutter build windows --release --no-pub
    if ($LASTEXITCODE) { throw 'Windows build failed' }
    Compress-Archive -Path build\windows\x64\runner\Release\* -DestinationPath ..\dist\MetaTutor-Windows-x64.zip -Force
} finally {
    Pop-Location
}
